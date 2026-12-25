import Foundation
import LuaHomeWidget
import LuaInterface
import LuaRuntime
import Observation

/// One block of console text.
struct ConsoleEntry: Identifiable, Equatable {
    enum Kind: Equatable {
        /// Written by the script to standard output.
        case output
        /// Written by the script to standard error.
        case errorOutput
        /// A message from the app, such as "Finished".
        case info
        /// An error that stopped the script.
        case error
    }

    let id: Int
    var kind: Kind
    var text: String
    /// For errors: the line of the script to show.
    var line: Int?
}

/// Runs scripts and collects their output for the console.
///
/// Every run gets a fresh interpreter, so nothing carries over from one run
/// to the next. A script that shows a screen with the `ui` library, or a
/// canvas with `graphics`, keeps running after its last line, handling the
/// interface's events, until the interface is closed. So does one that waits
/// for sensors or sounds, until it stops listening or is stopped.
@MainActor
@Observable
final class RunController {
    private(set) var entries: [ConsoleEntry] = []
    private(set) var isRunning = false
    /// Changes whenever console text is added, to scroll to the end.
    private(set) var revision = 0

    /// The console keeps at most this many characters, dropping the oldest.
    var maximumCharacters = 200_000
    /// Scripts see the app's Documents folder (shown in the Files app) as
    /// their folder: relative paths in `files`, `io` and `os` start there,
    /// and `require` finds modules there. `storage` values are kept out of
    /// sight, where the widget extension can use them too. `shortcuts.run`
    /// runs shortcuts through the Shortcuts app, and `homekit` works while
    /// the app is on screen.
    var configuration = RunController.standardConfiguration

    /// The settings for scripts run in the editor; scripts that shortcuts
    /// run start from them too.
    nonisolated static var standardConfiguration: LuaConfiguration {
        LuaConfiguration(
            memoryLimit: 256 * 1024 * 1024,
            moduleDirectories: [URL.documentsDirectory],
            fileAccess: [LuaFileAccess(URL.documentsDirectory)],
            storageURL: SharedFolder.storage,
            shortcuts: AppShortcutRunner(),
            homes: AppHomeController()
        )
    }

    /// Read the sensors and the microphone of the `sensors` and `sound`
    /// libraries. Scripts that shortcuts run do without: iOS gives apps in
    /// the background neither.
    var motion: (any LuaMotionSource)? = AppMotionSource.shared
    var microphone: (any LuaMicrophone)? = AppMicrophone.shared

    /// The interface of the running script. It has screens once the script
    /// calls `ui.show`, or a canvas; its dialogs may appear before that.
    private(set) var session: LuaInterfaceSession?

    /// Whether the running script's interface is on screen.
    var isShowingInterface: Bool {
        session?.layers.isEmpty == false || session?.canvas.options != nil
    }

    @ObservationIgnored private var widgets: HomeWidgetHost?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var started = Date()
    @ObservationIgnored private var nextID = 0
    @ObservationIgnored private var characterCount = 0

    /// Runs `code`. Errors name the code `chunkName`, as in `main.lua:3: ...`.
    func run(_ code: String, chunkName: String = "main.lua") {
        guard !isRunning else { return }
        isRunning = true
        append(.info, "Running \(chunkName)\n")
        let buffer = OutputBuffer { [weak self] stream, text in
            self?.append(stream == .standardError ? .errorOutput : .output, text)
        }
        let session = LuaInterfaceSession(fileDirectory: configuration.fileAccess.first?.directory,
                                          sensing: LuaSensing(motion: motion, microphone: microphone))
        self.session = session
        var configuration = configuration
        configuration.interface = session.host
        configuration.canvas = session.canvasHost
        configuration.sensing = session.sensing
        let widgets = HomeWidgets.host(for: chunkName)
        configuration.widgets = widgets
        self.widgets = widgets
        started = Date()
        task = Task {
            let result: Result<[LuaValue], Error>
            var interpreter: LuaInterpreter?
            do {
                let lua = try LuaInterpreter(configuration: configuration, output: { buffer.write($0, $1) })
                interpreter = lua
                result = .success(try await lua.execute(code, chunkName: chunkName))
            } catch {
                result = .failure(error)
            }
            buffer.flush()
            guard self.session === session else { return }  // stopped meanwhile
            if case .success = result, let interpreter, session.isActive, !interpreter.didExit {
                // The interface stays open: its callbacks run until it closes.
                if !session.wasShown {
                    self.append(.info, "Listening. Tap Stop to end.\n")
                }
                session.start(interpreter) { [weak self] outcome in
                    buffer.flush()
                    self?.finish(outcome.map { [] }, chunkName: chunkName)
                }
                self.task = nil
                return
            }
            self.finish(result, chunkName: chunkName)
        }
    }

    /// Stops the running script, closing its interface.
    func stop() {
        guard isRunning else { return }
        if let task {
            task.cancel()
            session?.stop()
        } else if let session {
            // Without an interface there was nothing to close.
            let message = session.wasShown ? "closed" : "stopped"
            session.stop()
            finish(.failure(LuaError(kind: .cancelled, message: message)), chunkName: "")
        }
    }

    /// Waits for the current run to end.
    func waitUntilFinished() async {
        await task?.value
    }

    func clear() {
        entries.removeAll()
        characterCount = 0
        revision += 1
    }

    private func finish(_ result: Result<[LuaValue], Error>, chunkName: String) {
        guard isRunning else { return }
        if widgets?.didUpdate == true {
            append(.info, "Updated the Home Screen widget\n")
        }
        widgets = nil
        let time = String(format: "%.2f s", Date().timeIntervalSince(started))
        switch result {
        case .success(let values):
            if !values.isEmpty {
                append(.info, "Returned " + values.map(\.description).joined(separator: ", ") + "\n")
            }
            append(.info, "Finished in \(time)\n")
        case .failure(let error as LuaError) where error.kind == .cancelled:
            append(.info, (error.message == "closed" ? "Closed after" : "Stopped after") + " \(time)\n")
        case .failure(let error as LuaError):
            var text = error.message
            if let traceback = error.traceback {
                text += "\n" + traceback
            }
            let line = error.source == chunkName ? error.line : nil
            append(.error, text + "\n", line: line)
        case .failure(let error):
            append(.error, error.localizedDescription + "\n")
        }
        isRunning = false
        task = nil
        session?.stop()
        session = nil
    }

    private func append(_ kind: ConsoleEntry.Kind, _ text: String, line: Int? = nil) {
        guard !text.isEmpty else { return }
        if kind == .output || kind == .errorOutput, let last = entries.indices.last,
           entries[last].kind == kind {
            entries[last].text += text
        } else {
            entries.append(ConsoleEntry(id: nextID, kind: kind, text: text, line: line))
            nextID += 1
        }
        characterCount += text.count
        trim()
        revision += 1
    }

    private func trim() {
        while characterCount > maximumCharacters, let first = entries.first {
            let excess = characterCount - maximumCharacters
            if first.text.count <= excess {
                entries.removeFirst()
                characterCount -= first.text.count
            } else {
                entries[0].text.removeFirst(excess)
                characterCount -= excess
            }
        }
    }
}

/// Collects output from the interpreter's thread and hands it to the main
/// thread in batches, in order.
private final class OutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var pending: [(LuaOutputStream, String)] = []
    private var isScheduled = false
    private let deliver: @MainActor (LuaOutputStream, String) -> Void

    init(deliver: @escaping @MainActor (LuaOutputStream, String) -> Void) {
        self.deliver = deliver
    }

    /// Called on the interpreter's thread.
    func write(_ stream: LuaOutputStream, _ text: String) {
        lock.lock()
        if let last = pending.last, last.0 == stream {
            pending[pending.count - 1].1 += text
        } else {
            pending.append((stream, text))
        }
        let schedule = !isScheduled
        isScheduled = true
        lock.unlock()
        if schedule {
            DispatchQueue.main.async { self.flush() }
        }
    }

    /// Delivers everything written so far. Called on the main thread.
    func flush() {
        lock.lock()
        let chunks = pending
        pending.removeAll()
        isScheduled = false
        lock.unlock()
        MainActor.assumeIsolated {
            for (stream, text) in chunks {
                deliver(stream, text)
            }
        }
    }
}
