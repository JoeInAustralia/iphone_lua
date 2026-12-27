#if canImport(SwiftUI)
import Foundation
import LuaRuntime
import Observation

/// The app's side of the `graphics` library's canvas: its options, its size
/// on the screen, the latest picture, and the touches, keys and frames that
/// go back to the script. Part of a `LuaInterfaceSession`.
@MainActor
@Observable
public final class LuaCanvasController {
    /// What the script asked for, while its canvas is shown.
    public private(set) var options: LuaCanvasOptions?

    /// The size used when no view shows the canvas, in tests for example.
    nonisolated static let fallbackSize = LuaCanvasSize(width: 390, height: 700, scale: 2)
    /// How long a script waits for its canvas to appear, in seconds.
    @ObservationIgnored var patience = 3.0

    @ObservationIgnored nonisolated let host: any LuaCanvasHost
    @ObservationIgnored private let bridge: CanvasBridge
    @ObservationIgnored var onEvent: (LuaInterfaceEvent) -> Void = { _ in }
    @ObservationIgnored var onOpen: () -> Void = {}
    @ObservationIgnored var onClose: () -> Void = {}

    /// The view that shows the canvas.
    @ObservationIgnored weak var view: (any CanvasDisplaying)? {
        didSet { if let latest { view?.display(latest) } }
    }
    @ObservationIgnored private(set) var latest: LuaCanvasFrame?

    /// The size on the screen, once there is one.
    @ObservationIgnored private var size: LuaCanvasSize?
    /// The size the script was last told.
    @ObservationIgnored private var knownSize: LuaCanvasSize?
    @ObservationIgnored private var waiting: [CheckedContinuation<LuaCanvasSize, Never>] = []
    @ObservationIgnored private var settling: Task<Void, Never>?

    nonisolated init() {
        let bridge = CanvasBridge()
        self.bridge = bridge
        self.host = bridge
        bridge.controller = self
    }

    /// Whether the script has a canvas. Safe to read from any thread.
    nonisolated var isShown: Bool { bridge.isShown }

    // MARK: From the script

    fileprivate func open(_ options: LuaCanvasOptions) async -> LuaCanvasSize {
        guard bridge.isShown else { return Self.fallbackSize }  // stopped already
        latest = nil
        let isNew = self.options == nil
        self.options = options
        if isNew { onOpen() }
        if let size {
            knownSize = size
            return size
        }
        let patience = patience
        settling = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(patience * 1_000_000_000))
            if !Task.isCancelled { self?.answerWaiting() }
        }
        return await withCheckedContinuation { waiting.append($0) }
    }

    fileprivate func present(_ frame: LuaCanvasFrame) {
        guard options != nil else { return }
        latest = frame
        view?.display(frame)
    }

    fileprivate func close() {
        clear()
        onClose()
    }

    // MARK: From the session

    /// Events reach the script from now on.
    func eventsStarted() {
        // The size may have changed while the script was still running.
        if options != nil, let size, size != knownSize {
            knownSize = size
            onEvent(.canvasResized(size))
        }
    }

    func reset() {
        bridge.reset()
        clear()
    }

    private func clear() {
        options = nil
        latest = nil
        size = nil
        answerWaiting()
        knownSize = nil
    }

    private func answerWaiting() {
        settling?.cancel()
        settling = nil
        let answer = size ?? Self.fallbackSize
        knownSize = answer
        let continuations = waiting
        waiting = []
        for continuation in continuations { continuation.resume(returning: answer) }
    }

    // MARK: From the view

    /// The view has this size. A canvas is laid out more than once as it
    /// appears, so a script that waits is told the size it settles on.
    func laidOut(_ new: LuaCanvasSize) {
        guard options != nil, new.width >= 1, new.height >= 1, new != size else { return }
        size = new
        if waiting.isEmpty {
            // Dropped while the script's first run lasts: see eventsStarted.
            if knownSize != nil { onEvent(.canvasResized(new)) }
        } else {
            settling?.cancel()
            settling = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 60_000_000)
                if !Task.isCancelled { self?.answerWaiting() }
            }
        }
    }

    /// The screen is about to be drawn, at this time.
    func frameTick(at time: Double) {
        if options?.isAnimated == true { onEvent(.frame(time: time)) }
    }

    func touch(_ id: Int, _ phase: LuaInterfaceEvent.TouchPhase, x: Double, y: Double) {
        touch(LuaTouch(id: id, phase: phase, x: x, y: y))
    }

    func touch(_ touch: LuaTouch) {
        onEvent(.touch(touch))
    }

    func key(_ event: LuaInterfaceEvent) {
        onEvent(event)
    }
}

/// A view that shows the canvas's pictures.
@MainActor
protocol CanvasDisplaying: AnyObject {
    func display(_ frame: LuaCanvasFrame)
}

/// Receives the `graphics` library's requests on the interpreter's thread
/// and passes them to the controller on the main thread.
private final class CanvasBridge: LuaCanvasHost, @unchecked Sendable {
    private let lock = NSLock()
    private weak var _controller: LuaCanvasController?
    private var shown = false
    /// The newest picture on its way to the main thread. Older ones that
    /// have not got there are skipped.
    private var pending: LuaCanvasFrame?

    var controller: LuaCanvasController? {
        get { lock.withLock { _controller } }
        set { lock.withLock { _controller = newValue } }
    }

    var isShown: Bool { lock.withLock { shown } }

    func reset() {
        lock.withLock {
            shown = false
            pending = nil
        }
    }

    func openCanvas(_ options: LuaCanvasOptions) async -> LuaCanvasSize {
        lock.withLock {
            shown = true
            pending = nil
        }
        return await controller?.open(options) ?? LuaCanvasController.fallbackSize
    }

    func presentFrame(_ frame: LuaCanvasFrame) {
        let isFirst = lock.withLock {
            defer { pending = frame }
            return pending == nil
        }
        guard isFirst else { return }
        DispatchQueue.main.async { [self] in
            let frame = lock.withLock {
                defer { pending = nil }
                return pending
            }
            guard let frame, let controller else { return }
            MainActor.assumeIsolated { controller.present(frame) }
        }
    }

    func closeCanvas() {
        reset()
        DispatchQueue.main.async { [self] in
            guard let controller else { return }
            MainActor.assumeIsolated {
                // Not when the script has shown another one meanwhile.
                if !isShown { controller.close() }
            }
        }
    }
}
#endif
