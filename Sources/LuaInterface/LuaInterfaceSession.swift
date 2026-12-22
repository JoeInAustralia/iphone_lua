#if canImport(SwiftUI)
import Foundation
import LuaRuntime
import Observation

/// The app's side of a script's interface: holds the screens that the `ui`
/// library shows, delivers the person's actions back to the script and runs
/// its timers and dialogs. `LuaInterfaceView` draws it.
///
/// Give `host` to the interpreter's configuration (`interface`), run the
/// script, then call `start` if `wasShown` says the script showed a screen,
/// so that events reach it.
@MainActor
@Observable
public final class LuaInterfaceSession {
    /// The screens, bottom of the navigation stack first.
    public private(set) var screens: [LuaWidget] = []
    /// The dialog waiting for an answer, if any.
    public private(set) var dialog: LuaDialog?
    /// Where `image` widgets' relative `file` paths start. Images outside
    /// it are not shown.
    public var fileDirectory: URL?

    /// Give this to `LuaConfiguration.interface`.
    @ObservationIgnored public nonisolated let host: any LuaInterfaceHost
    @ObservationIgnored private let bridge: Bridge
    /// The `graphics` library's canvas, shown over any screens.
    @ObservationIgnored public nonisolated let canvas: LuaCanvasController

    @ObservationIgnored private var interpreter: LuaInterpreter?
    @ObservationIgnored private var onEnd: (@MainActor (Result<Void, Error>) -> Void)?
    @ObservationIgnored private let events = EventQueue()
    @ObservationIgnored private var timers: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private var dialogContinuation: CheckedContinuation<LuaDialogResponse, Never>?

    public init(fileDirectory: URL? = nil) {
        self.fileDirectory = fileDirectory
        let bridge = Bridge()
        canvas = LuaCanvasController()
        self.bridge = bridge
        self.host = bridge
        bridge.session = self
        canvas.onEvent = { [weak self] in self?.send($0) }
        canvas.onClose = { [weak self] in self?.closeRequested() }
    }

    /// Give this to `LuaConfiguration.canvas`.
    public nonisolated var canvasHost: any LuaCanvasHost { canvas.host }

    /// Whether the script has shown a screen or a canvas and not closed it.
    /// Safe to read from any thread.
    public nonisolated var wasShown: Bool { bridge.isShown || canvas.isShown }

    /// Starts delivering events to `interpreter`, which ran the script.
    /// `onEnd` is called once, when the script closes the interface or
    /// calls `os.exit` (success) or a callback fails.
    public func start(_ interpreter: LuaInterpreter,
                      onEnd: @escaping @MainActor (Result<Void, Error>) -> Void) {
        self.interpreter = interpreter
        self.onEnd = onEnd
        events.start()
        if wasShown {
            canvas.eventsStarted()
        } else {
            end(.success(()))
        }
    }

    /// Stops the script: cancels a running callback, its timers and any
    /// dialog, and delivers no more events. `onEnd` is not called.
    public func stop() {
        onEnd = nil
        finish()
        interpreter?.cancel()
        interpreter = nil
    }

    // MARK: Actions

    /// Sends the person's action to the script.
    public func send(_ event: LuaInterfaceEvent) {
        guard let interpreter else { return }
        events.enqueue(event, coalescing: event.coalescingKey) { [weak self] result in
            Task { @MainActor in
                guard let self, self.interpreter === interpreter else { return }
                switch result {
                case .failure(let error):
                    self.end(.failure(error))
                case .success where interpreter.didExit:
                    self.end(.success(()))
                case .success:
                    if !self.wasShown { self.end(.success(())) }
                }
            }
        } work: { event in
            try interpreter.send(event)
        }
    }

    /// The person went back to the screen at `depth` (1 for the first).
    public func goBack(toDepth depth: Int) {
        guard depth >= 1, depth < screens.count else { return }
        screens.removeLast(screens.count - depth)
        send(.back(depth: depth))
    }

    /// Answers the current dialog.
    public func answer(_ response: LuaDialogResponse) {
        dialog = nil
        dialogContinuation?.resume(returning: response)
        dialogContinuation = nil
    }

    // MARK: Host requests (main thread)

    fileprivate func show(_ screens: [LuaWidget]) {
        self.screens = screens
    }

    fileprivate func present(_ dialog: LuaDialog) async -> LuaDialogResponse {
        answer(LuaDialogResponse(button: 1))  // never two at once
        return await withCheckedContinuation { continuation in
            self.dialog = dialog
            self.dialogContinuation = continuation
        }
    }

    fileprivate func startTimer(id: Int, interval: TimeInterval, repeats: Bool) {
        timers[id]?.cancel()
        let nanoseconds = UInt64(max(interval, 0) * 1_000_000_000)
        timers[id] = Task { [weak self] in
            repeat {
                try? await Task.sleep(nanoseconds: nanoseconds)
                guard !Task.isCancelled, let self else { return }
                self.send(.timer(id))
            } while repeats
            self?.timers[id] = nil
        }
    }

    fileprivate func cancelTimer(id: Int) {
        timers.removeValue(forKey: id)?.cancel()
    }

    fileprivate func closeRequested() {
        if !bridge.isShown { screens = [] }
        if interpreter != nil, !wasShown {
            end(.success(()))
        }
    }

    private func end(_ result: Result<Void, Error>) {
        let onEnd = self.onEnd
        self.onEnd = nil
        finish()
        interpreter = nil
        onEnd?(result)
    }

    private func finish() {
        events.stop()
        for timer in timers.values { timer.cancel() }
        timers.removeAll()
        answer(LuaDialogResponse(button: 1))
        screens = []
        bridge.reset()
        canvas.reset()
    }
}

// MARK: - Host

/// Receives the `ui` library's requests on the interpreter's thread and
/// passes them to the session on the main thread.
private final class Bridge: LuaInterfaceHost, @unchecked Sendable {
    private let lock = NSLock()
    private weak var _session: LuaInterfaceSession?
    private var shown = false

    var session: LuaInterfaceSession? {
        get { lock.withLock { _session } }
        set { lock.withLock { _session = newValue } }
    }

    var isShown: Bool { lock.withLock { shown } }

    func reset() { lock.withLock { shown = false } }

    private func onMain(_ body: @escaping @MainActor (LuaInterfaceSession) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let session = self?.session else { return }
            MainActor.assumeIsolated { body(session) }
        }
    }

    func show(_ screens: [LuaWidget]) {
        lock.withLock { shown = true }
        onMain { $0.show(screens) }
    }

    func present(_ dialog: LuaDialog) async -> LuaDialogResponse {
        guard let session else { return LuaDialogResponse(button: 1) }
        return await withTaskCancellationHandler {
            await session.present(dialog)
        } onCancel: {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if session.dialog == dialog { session.answer(LuaDialogResponse(button: 1)) }
                }
            }
        }
    }

    func startTimer(id: Int, interval: TimeInterval, repeats: Bool) {
        onMain { $0.startTimer(id: id, interval: interval, repeats: repeats) }
    }

    func cancelTimer(id: Int) {
        onMain { $0.cancelTimer(id: id) }
    }

    func close() {
        lock.withLock { shown = false }
        onMain { $0.closeRequested() }
    }
}

// MARK: - Event delivery

/// Delivers events to the interpreter one at a time, in order, off the main
/// thread. A newer event with the same coalescing key replaces one still
/// waiting.
private final class EventQueue: @unchecked Sendable {
    private struct Item {
        var event: LuaInterfaceEvent
        var key: String?
        var completion: @Sendable (Result<Void, Error>) -> Void
        var work: @Sendable (LuaInterfaceEvent) throws -> Void
    }

    private let lock = NSLock()
    private let queue = DispatchQueue(label: "LuaInterfaceSession.events", qos: .userInitiated)
    private var waiting: [Item] = []
    private var running = false
    private var generation = 0

    func start() {
        lock.withLock { running = true }
    }

    func stop() {
        lock.withLock {
            running = false
            waiting.removeAll()
            generation += 1
        }
    }

    func enqueue(_ event: LuaInterfaceEvent, coalescing key: String?,
                 completion: @escaping @Sendable (Result<Void, Error>) -> Void,
                 work: @escaping @Sendable (LuaInterfaceEvent) throws -> Void) {
        let item = Item(event: event, key: key, completion: completion, work: work)
        let schedule: Bool = lock.withLock {
            guard running else { return false }
            if let key, let index = waiting.firstIndex(where: { $0.key == key }) {
                waiting[index] = item
                return false
            }
            waiting.append(item)
            return true
        }
        guard schedule else { return }
        let generation = lock.withLock { self.generation }
        queue.async { [self] in
            let next: Item? = lock.withLock {
                guard running, generation == self.generation, !waiting.isEmpty else { return nil }
                return waiting.removeFirst()
            }
            guard let next else { return }
            next.completion(Result { try next.work(next.event) })
        }
    }
}
#endif
