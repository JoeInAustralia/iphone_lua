#if canImport(SwiftUI)
import Foundation
import LuaRuntime
import Observation
import SwiftUI

/// The app's side of a script's interface: holds the screens that the `ui`
/// library shows, delivers the person's actions back to the script and runs
/// its timers and dialogs. `LuaInterfaceView` draws it.
///
/// Give `host` to the interpreter's configuration (`interface`), run the
/// script, then call `start` if `isActive` says the script showed a screen or
/// waits for sensors, so that events reach it.
@MainActor
@Observable
public final class LuaInterfaceSession {
    /// What is on screen: the base of the interface, then any sheets over it.
    public private(set) var layers: [LuaInterfaceLayer] = []
    /// The base's navigation stack in use, its first screen first.
    public var screens: [LuaWidget] { layers.first?.currentStack ?? [] }
    /// The dialog waiting for an answer, if any.
    public private(set) var dialog: LuaDialog?
    /// The folder that `image` widgets' files are in. Images outside it are
    /// not shown.
    public var fileDirectory: URL?
    /// Where their relative paths start, if not in `fileDirectory`: the
    /// folder that the script is in.
    public var workingDirectory: URL?
    /// Makes the live picture of `camera` widgets, which fills its space if
    /// the argument says so. The camera is on while one is shown.
    @ObservationIgnored public var cameraPreview: (@MainActor (_ fills: Bool) -> AnyView)?

    /// Give this to `LuaConfiguration.interface`.
    @ObservationIgnored public nonisolated let host: any LuaInterfaceHost
    @ObservationIgnored private let bridge: Bridge
    /// The `graphics` library's canvas, shown over any screens.
    @ObservationIgnored public nonisolated let canvas: LuaCanvasController

    /// The system's panels for sharing and choosing.
    @ObservationIgnored let panels = LuaPanels()
    /// The pictures of `canvas` widgets, and their sizes on the screen.
    @ObservationIgnored private var pictures: [Int: LuaWidgetPicture] = [:]
    @ObservationIgnored private var canvasWidgetSizes: [Int: LuaCanvasSize] = [:]

    /// Touches on pictures, and those that are triggers.
    @ObservationIgnored let touches: LuaTouchController

    /// Turns a place on a live picture of this size into one in the photo,
    /// or `nil` beside the picture. By default the picture fills the space.
    @ObservationIgnored public var cameraPicturePoint: (@MainActor (_ place: CGPoint, _ size: CGSize,
                                                                    _ fills: Bool) -> LuaPicturePoint?)?

    /// Give this to `LuaConfiguration.sensing`, if there is one.
    @ObservationIgnored public nonisolated let sensing: LuaSensing?

    /// Give this to `LuaConfiguration.nearby`, if there is one.
    @ObservationIgnored public nonisolated let nearby: LuaNearby?

    /// Give this to `LuaConfiguration.networking`, if there is one.
    @ObservationIgnored public nonisolated let networking: LuaNetworking?

    /// What web pages sent while the script still ran.
    @ObservationIgnored private var webMessages: [LuaInterfaceEvent] = []
    @ObservationIgnored private var hasStarted = false

    @ObservationIgnored private var interpreter: LuaInterpreter?
    @ObservationIgnored private var onEnd: (@MainActor (Result<Void, Error>) -> Void)?
    @ObservationIgnored private let events = EventQueue()
    @ObservationIgnored private var timers: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private var dialogContinuation: CheckedContinuation<LuaDialogResponse, Never>?
    @ObservationIgnored private var refreshes: [UUID: CheckedContinuation<Void, Never>] = [:]
    /// The screens last removed, still drawn while they slide away.
    @ObservationIgnored private var retired: [Int: LuaWidget] = [:]
    /// Sheets the person closed, which screens sent before the script heard
    /// of it still have.
    @ObservationIgnored private var dismissed: Set<Int> = []
    /// What the script wants shown, while it waits for `settled`.
    @ObservationIgnored private var pending: [LuaInterfaceLayer]?
    /// All that the script wants shown, while its canvas covers the screens.
    /// Sheets would cover the canvas, so they are away meanwhile.
    @ObservationIgnored private var behindCanvas: [LuaInterfaceLayer]?
    @ObservationIgnored private var advancing: Task<Void, Never>?
    /// When the last sheet or dialog has finished moving. iOS ignores a
    /// request to present something while something else is on its way in or
    /// out, which would leave a script waiting for a dialog nobody sees.
    @ObservationIgnored private var settled = Date.distantPast
    private static let transitionTime: TimeInterval = 0.65

    /// `sensing` reads the sensors, the microphone and the camera for the
    /// `sensors`, `sound` and `camera` libraries, `nearby` connects to other phones,
    /// and `networking` is for `socket`, `websocket`, `mqtt`, `webserver` and `bonjour`; the session
    /// delivers their events and stops them.
    public init(fileDirectory: URL? = nil, sensing: LuaSensing? = nil, nearby: LuaNearby? = nil,
                networking: LuaNetworking? = nil) {
        self.fileDirectory = fileDirectory
        self.sensing = sensing
        self.nearby = nearby
        self.networking = networking
        let bridge = Bridge()
        canvas = LuaCanvasController()
        touches = LuaTouchController(sensing: sensing)
        self.bridge = bridge
        self.host = bridge
        bridge.session = self
        canvas.onEvent = { [weak self] in self?.send($0) }
        canvas.onOpen = { [weak self] in self?.canvasOpened() }
        canvas.onClose = { [weak self] in self?.closeRequested() }
        let deliver: @Sendable (LuaInterfaceEvent) -> Void = { [weak self] event in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.send(event) }
            }
        }
        sensing?.onEvent = deliver
        nearby?.onEvent = deliver
        networking?.onEvent = deliver
        nearby?.present = { await bridge.present($0) }
    }

    /// Give this to `LuaConfiguration.canvas`.
    public nonisolated var canvasHost: any LuaCanvasHost { canvas.host }

    /// Whether the script has shown a screen or a canvas and not closed it.
    /// Safe to read from any thread.
    public nonisolated var wasShown: Bool { bridge.isShown || canvas.isShown }

    /// Whether the script goes on after its last line: it shows something,
    /// or waits for sensors, sounds, other phones or the network. Safe to read from any
    /// thread.
    public nonisolated var isActive: Bool {
        wasShown || sensing?.isListening == true || nearby?.isListening == true
            || networking?.isListening == true
    }

    /// Starts delivering events to `interpreter`, which ran the script.
    /// `onEnd` is called once, when the script closes the interface or
    /// calls `os.exit` (success) or a callback fails.
    public func start(_ interpreter: LuaInterpreter,
                      onEnd: @escaping @MainActor (Result<Void, Error>) -> Void) {
        self.interpreter = interpreter
        self.onEnd = onEnd
        hasStarted = true
        events.start()
        if isActive {
            canvas.eventsStarted()
            // Canvas widgets that were on the screen while the script still ran.
            for (id, size) in canvasWidgetSizes { send(.canvasWidgetSized(id, size)) }
            for message in webMessages { send(message) }
            webMessages = []
            sensing?.eventsStarted()
            nearby?.eventsStarted()
            networking?.eventsStarted()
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
        send(event, completion: nil)
    }

    /// Sends the pull-to-refresh of a screen and waits until the script has
    /// handled it, so that the spinner shows meanwhile.
    public func refresh(_ screenID: Int) async {
        guard interpreter != nil else { return }
        let id = UUID()
        await withCheckedContinuation { continuation in
            refreshes[id] = continuation
            send(.refresh(screenID)) { [weak self] in
                self?.refreshes.removeValue(forKey: id)?.resume()
            }
        }
    }

    private func send(_ event: LuaInterfaceEvent, completion: (@MainActor @Sendable () -> Void)?) {
        guard let interpreter else { return }
        events.enqueue(event, coalescing: event.coalescingKey) { [weak self] result in
            Task { @MainActor in
                completion?()
                guard let self, self.interpreter === interpreter else { return }
                switch result {
                case .failure(let error):
                    self.end(.failure(error))
                case .success where interpreter.didExit:
                    self.end(.success(()))
                case .success:
                    if !self.isActive { self.end(.success(())) }
                }
            }
        } work: { event in
            try interpreter.send(event)
        }
    }

    /// The person went back to the screen at `depth` (1 for the first) of
    /// the navigation stack that starts with the screen `root`.
    public func goBack(toDepth depth: Int, root: Int) {
        for (i, layer) in layers.enumerated() {
            for (j, stack) in layer.stacks.enumerated() where stack.first?.id == root {
                guard depth >= 1, depth < stack.count else { return }
                var layers = layers
                layers[i].stacks[j].removeLast(stack.count - depth)
                apply(layers)
                send(.back(depth: depth, root: root))
                return
            }
        }
    }

    /// The person closed a sheet, with any over it.
    public func dismissSheet(_ id: Int) {
        guard let index = layers.firstIndex(where: { $0.id == id }), index > 0 else { return }
        dismissed.insert(id)
        apply(Array(layers.prefix(index)))
        markTransition()
        send(.dismiss(layer: id))
    }

    /// A canvas widget is on the screen, with this size.
    func canvasWidgetSized(_ id: Int, _ size: LuaCanvasSize) {
        canvasWidgetSizes[id] = size
        send(.canvasWidgetSized(id, size))
    }

    /// The page in a web view sent the script a message.
    func webMessage(_ id: Int, json: String?) {
        let message = LuaInterfaceEvent.webMessage(id, json: json)
        if hasStarted { send(message) } else { webMessages.append(message) }
    }

    func picture(of id: Int) -> LuaWidgetPicture {
        if let picture = pictures[id] { return picture }
        let picture = LuaWidgetPicture()
        pictures[id] = picture
        return picture
    }

    fileprivate func showPictures(_ frames: [Int: LuaCanvasFrame]) {
        for (id, frame) in frames { picture(of: id).image = frame.image }
    }

    /// The layer over this one, if any.
    func layer(above id: Int) -> LuaInterfaceLayer? {
        guard let index = layers.firstIndex(where: { $0.id == id }), index + 1 < layers.count else { return nil }
        return layers[index + 1]
    }

    func layer(_ id: Int) -> LuaInterfaceLayer? {
        layers.first { $0.id == id }
    }

    /// The navigation stack that starts with the screen `root`.
    func stack(startingWith root: Int) -> [LuaWidget] {
        for layer in layers {
            if let stack = layer.stacks.first(where: { $0.first?.id == root }) { return stack }
        }
        return []
    }

    /// A screen on show, or one that is sliding away.
    func screen(_ id: Int) -> LuaWidget? {
        for layer in layers {
            for stack in layer.stacks {
                if let screen = stack.first(where: { $0.id == id }) { return screen }
            }
        }
        return retired[id]
    }

    /// Answers the current dialog.
    public func answer(_ response: LuaDialogResponse) {
        if dialog != nil { markTransition() }
        dialog = nil
        dialogContinuation?.resume(returning: response)
        dialogContinuation = nil
    }

    // MARK: Host requests (main thread)

    fileprivate func show(_ layers: [LuaInterfaceLayer]) {
        let end = layers.firstIndex { dismissed.contains($0.id) } ?? layers.count
        want(Array(layers.prefix(end)))
    }

    private func want(_ layers: [LuaInterfaceLayer]) {
        if canvas.options != nil {
            behindCanvas = layers
            pending = Array(layers.prefix(1))
        } else {
            behindCanvas = nil
            pending = layers
        }
        advance()
    }

    private func canvasOpened() {
        // The first thing shown slides in, as the first screen does.
        if layers.isEmpty { markTransition() }
        want(pending ?? layers)
    }

    /// Moves towards what the script wants shown, opening or closing one
    /// thing at a time.
    private func advance() {
        guard let target = pending else { return }
        var common = 0
        while common < min(target.count, layers.count), target[common].id == layers[common].id { common += 1 }
        if common == target.count, common == layers.count {
            pending = nil
            apply(target)
            return
        }
        guard Date() >= settled else {
            guard advancing == nil else { return }
            advancing = Task { [weak self] in
                await self?.waitUntilSettled()
                guard !Task.isCancelled, let self else { return }
                self.advancing = nil
                self.advance()
            }
            return
        }
        // Close what is not wanted, or else open the next sheet.
        apply(Array(target.prefix(common < layers.count ? common : common + 1)))
        markTransition()
        advance()
    }

    private func markTransition() {
        settled = Date().addingTimeInterval(Self.transitionTime)
    }

    private func waitUntilSettled() async {
        while !Task.isCancelled {
            let wait = settled.timeIntervalSinceNow
            if wait <= 0 { return }
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000) + 1_000_000)
        }
    }

    /// Puts `new` on screen, with an animation when widgets come or go but
    /// not when only their contents change.
    private func apply(_ new: [LuaInterfaceLayer]) {
        guard new != layers else { return }
        let kept = Set(new.flatMap(\.stacks).joined().map(\.id))
        let removed = layers.flatMap(\.stacks).joined().filter { !kept.contains($0.id) }
        if !removed.isEmpty {
            retired = Dictionary(removed.map { ($0.id, $0) }) { first, _ in first }
        }
        if !layers.isEmpty, Self.structure(of: new) != Self.structure(of: layers) {
            withAnimation { layers = new }
        } else {
            layers = new
        }
        // Pictures take a lot of memory. A canvas that comes back is drawn
        // again when it says its size.
        if !pictures.isEmpty {
            let ids = Set(Self.structure(of: new)).union(retired.values.flatMap { Self.structure(of: $0) })
            pictures = pictures.filter { ids.contains($0.key) }
            canvasWidgetSizes = canvasWidgetSizes.filter { ids.contains($0.key) }
        }
    }

    /// The ids of the widgets to be seen, in order.
    private static func structure(of layers: [LuaInterfaceLayer]) -> [Int] {
        layers.flatMap(\.stacks).joined().flatMap { structure(of: $0) }
    }

    private static func structure(of widget: LuaWidget) -> [Int] {
        guard widget.boolean("hidden") != true else { return [] }
        return [widget.id] + widget.children.flatMap { structure(of: $0) }
    }

    /// Waits until a dialog or panel can be shown. Never two at once:
    /// `nearby` asks its questions while the script may be asking its own.
    private func waitForTurn() async {
        while !Task.isCancelled, dialog != nil || panels.isShowing || pending != nil || Date() < settled {
            if dialog != nil || panels.isShowing {
                try? await Task.sleep(nanoseconds: 50_000_000)
            } else {
                await waitUntilSettled()
                advance()
            }
        }
    }

    fileprivate func share(_ items: LuaSharedItems) async throws -> Bool {
        await waitForTurn()
        guard !Task.isCancelled else { return false }
        defer { markTransition() }
        return try await panels.share(items)
    }

    fileprivate func pick(_ request: LuaPickerRequest) async throws -> [URL] {
        await waitForTurn()
        guard !Task.isCancelled else { return [] }
        defer { markTransition() }
        return try await panels.pick(request)
    }

    fileprivate func present(_ dialog: LuaDialog) async -> LuaDialogResponse {
        await waitForTurn()
        // A script stopped in the meantime wants no dialog.
        guard !Task.isCancelled else { return LuaDialogResponse(button: 1) }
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
        if !bridge.isShown {
            pending = nil
            behindCanvas = nil
            layers = []
        }
        if interpreter != nil, !wasShown {
            end(.success(()))
        } else if canvas.options == nil, let behindCanvas {
            want(behindCanvas)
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
        sensing?.stop()
        nearby?.stop()
        networking?.stop()
        for timer in timers.values { timer.cancel() }
        timers.removeAll()
        answer(LuaDialogResponse(button: 1))
        panels.cancel()
        pictures = [:]
        canvasWidgetSizes = [:]
        webMessages = []
        for refresh in refreshes.values { refresh.resume() }
        refreshes.removeAll()
        advancing?.cancel()
        advancing = nil
        pending = nil
        behindCanvas = nil
        layers = []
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
    /// The newest pictures of canvas widgets on their way to the main thread.
    private var pictures: [Int: LuaCanvasFrame] = [:]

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

    func show(_ layers: [LuaInterfaceLayer]) {
        lock.withLock { shown = true }
        onMain { $0.show(layers) }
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

    /// Waits on the main thread's side for a panel, which goes when the
    /// script is stopped.
    private func panel<T: Sendable>(_ stopped: T, _ show: @MainActor @Sendable (LuaInterfaceSession) async throws -> T)
        async throws -> T {
        guard let session else { return stopped }
        return try await withTaskCancellationHandler {
            try await show(session)
        } onCancel: {
            DispatchQueue.main.async {
                MainActor.assumeIsolated { session.panels.cancel() }
            }
        }
    }

    func share(_ items: LuaSharedItems) async throws -> Bool {
        try await panel(false) { try await $0.share(items) }
    }

    func pick(_ request: LuaPickerRequest) async throws -> [URL] {
        try await panel([]) { try await $0.pick(request) }
    }

    func showPicture(_ frame: LuaCanvasFrame, inWidget id: Int) {
        let isFirst = lock.withLock {
            defer { pictures[id] = frame }
            return pictures.isEmpty
        }
        guard isFirst else { return }
        onMain { [self] session in
            let frames = lock.withLock {
                defer { pictures = [:] }
                return pictures
            }
            session.showPictures(frames)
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
