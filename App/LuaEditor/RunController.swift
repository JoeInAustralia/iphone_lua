import Foundation
import LuaCompletion
import LuaHomeWidget
import LuaInterface
import LuaRuntime
import Observation
import SwiftUI

/// One block of console text.
struct ConsoleEntry: Identifiable, Equatable {
    enum Kind: Equatable {
        /// A line typed at the prompt.
        case input
        /// The value of a line typed at the prompt.
        case result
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
/// to the next. It is kept afterwards for the console prompt, which can then
/// use the script's globals.
///
/// A script that shows a screen with the `ui` library, or a canvas with
/// `graphics`, keeps running after its last line, handling the interface's
/// events, until the interface is closed. So does one that waits for sensors,
/// sounds, the camera or other phones, until it stops listening or is stopped.
@MainActor
@Observable
final class RunController {
    private(set) var entries: [ConsoleEntry] = []
    private(set) var isRunning = false
    /// Whether to show that something is running, with a way to stop it.
    private(set) var showsProgress = false
    /// Changes whenever console text is added, to scroll to the end.
    private(set) var revision = 0

    /// The console keeps at most this many characters, dropping the oldest.
    var maximumCharacters = 200_000
    /// Scripts can use the app's Documents folder (shown in the Files app).
    /// Relative paths start there and `require` finds modules there, unless
    /// the script is in a folder (`startInFolder(ofScript:in:)`). `storage` values are kept out of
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
            protectsScripts: true,
            sharedStorageURL: SharedFolder.storage.shared,
            shortcuts: AppShortcutRunner(),
            homes: AppHomeController(),
            smartHomes: SharedFolder.smartHomes,
            capabilities: AppCapabilities()
        )
    }

    /// Read the sensors, the microphone and the camera for the `sensors`,
    /// `sound`, `camera` and `trigger` libraries. Scripts that shortcuts run do
    /// without: iOS gives apps in the background none of them.
    var motion: (any LuaMotionSource)? = AppMotionSource.shared
    var microphone: (any LuaMicrophone)? = AppMicrophone.shared
    #if targetEnvironment(simulator)
    var camera: (any LuaCameraSource)? = SimulatedCamera.shared
    #else
    var camera: (any LuaCameraSource)? = AppCamera.shared
    #endif
    /// Count steps, know the compass, the battery and more, and find the
    /// phone, for `sensors` and `location`. Scripts
    /// that shortcuts run have these too.
    var pedometer: (any LuaPedometer)? = AppPedometer.shared
    var surroundings: (any LuaSurroundingsSource)? = AppSurroundings.shared
    var location: (any LuaLocationSource)? = AppLocationSource.shared
    /// Bluetooth devices, for `bluetooth`. Scripts that shortcuts run do
    /// without: iOS neither finds devices nor passes on their values in the
    /// background.
    #if targetEnvironment(simulator)
    var bluetooth: (any LuaBluetoothRadio)? = SimulatedBluetooth.shared
    #else
    var bluetooth: (any LuaBluetoothRadio)? = AppBluetooth()
    #endif
    /// Scripts that shortcuts run do without the taps, and the voice.
    var haptics: any LuaHapticPlayer = AppHaptics()
    var music: any LuaMusicPlayer = AppMusicPlayer.shared
    var speech: any LuaSpeaker = AppSpeaker.shared
    var timers: any LuaTimerScheduler = AppTimers.shared
    /// Finds other phones for the `nearby` library, and remembers them.
    /// Scripts that shortcuts run do without: iOS suspends apps in the
    /// background, and nobody could answer the questions.
    var nearbyNetwork: any LuaNearbyNetwork = LuaSystemNearbyNetwork.shared
    var nearbyPhones: any LuaNearbyMemory = NearbyPhones.shared
    var nearbyRanger: any LuaNearbyRanger = NearbyRanger.shared

    /// The interface of the running script. It has screens once the script
    /// calls `ui.show`, or a canvas; its dialogs may appear before that.
    private(set) var session: LuaInterfaceSession?

    /// Whether the running script's interface is on screen.
    var isShowingInterface: Bool {
        session?.layers.isEmpty == false || session?.canvas.options != nil
    }

    /// What the last run left behind, which the console prompt works in: the
    /// interpreter with the script's globals.
    private struct Environment {
        let interpreter: LuaInterpreter
        let session: LuaInterfaceSession
        let widgets: HomeWidgetHost
        let buffer: OutputBuffer
        /// The script's name.
        let chunkName: String
    }

    private enum Activity {
        case script
        /// A line typed at the console prompt.
        case entry
    }

    /// Names the console's entries in error messages, as in `console:1: ...`.
    static let entryChunkName = "console"

    /// The code that made the globals that the prompt sees: the last script
    /// run and the entries since. For completion.
    private(set) var environmentSource = ""

    @ObservationIgnored private var environment: Environment?
    @ObservationIgnored private var activity = Activity.script
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var tidying: Task<Void, Never>?
    @ObservationIgnored private var started = Date()
    @ObservationIgnored private var nextID = 0
    @ObservationIgnored private var characterCount = 0

    /// Runs `code`. Errors name the code `chunkName`, as in `main.lua:3: ...`.
    func run(_ code: String, chunkName: String = "main.lua") {
        guard !isRunning else { return }
        // The new run waits for this to end, and with it for the last
        // interpreter to close its files.
        tidying?.cancel()
        environment = nil
        append(.info, "Running \(chunkName)\n")
        // In a block of its own, as the prompt cannot see the script's locals.
        environmentSource = "do\n" + code + "\nend"
        begin(.script, chunkName: chunkName) { lua in
            let values = try await lua.execute(code, chunkName: chunkName)
            return values.isEmpty ? nil : (.info, "Returned " + values.map(\.description).joined(separator: ", "))
        }
    }

    /// Runs a line typed at the console prompt, and shows its value if it is
    /// an expression. It sees the globals of the script that ran last and of
    /// the entries before it, or a fresh interpreter when nothing has run.
    /// `chunkName` is the name of the open script.
    func enter(_ entry: String, chunkName: String = "main.lua") {
        guard !isRunning, entry.contains(where: { !$0.isWhitespace }) else { return }
        append(.input, "> " + entry.replacingOccurrences(of: "\n", with: "\n  ") + "\n")
        let code = Self.keepingLocals(entry)
        begin(.entry, chunkName: chunkName) { [weak self] lua in
            let values = try await lua.evaluateDescribing(code, chunkName: Self.entryChunkName)
            self?.environmentSource += "\n" + entry
            return values.isEmpty ? nil : (.result, values.joined(separator: ", "))
        }
    }

    /// Each entry is a chunk of its own, so its locals would be gone by the
    /// next one. This adds code that keeps them as globals.
    nonisolated static func keepingLocals(_ entry: String) -> String {
        let names = DocumentIndex.topLevelLocals(in: entry).filter { $0 != "_ENV" }.sorted()
        guard !names.isEmpty else { return entry }
        let code = entry + "\n;" + names.map { "_ENV.\($0)" }.joined(separator: ", ")
            + " = " + names.joined(separator: ", ")
        // An entry that ends with `return` takes no more code, and one with
        // a mistake should be reported as it was typed.
        return LuaInterpreter.syntaxError(inEntry: code) == nil ? code : entry
    }

    private func begin(_ activity: Activity, chunkName: String,
                       _ work: @escaping @MainActor (LuaInterpreter) async throws -> (ConsoleEntry.Kind, String)?) {
        self.activity = activity
        isRunning = true
        started = Date()
        showProgress()
        let environment: Environment
        do {
            environment = try self.environment ?? makeEnvironment(chunkName: chunkName)
        } catch {
            finish(.failure(error))
            return
        }
        self.environment = environment
        let session = environment.session
        self.session = session
        task = Task {
            await tidying?.value
            let result: Result<(ConsoleEntry.Kind, String)?, Error>
            do {
                result = .success(try await work(environment.interpreter))
            } catch {
                result = .failure(error)
            }
            environment.buffer.flush()
            guard self.isRunning, self.session === session else { return }  // stopped meanwhile
            if case .success(let value) = result, session.isActive, !environment.interpreter.didExit {
                // The interface stays open: its callbacks run until it closes.
                if activity == .entry, let value { self.append(value.0, value.1 + "\n") }
                if !session.wasShown {
                    self.append(.info, "Listening. Tap Stop to end.\n")
                }
                KeepAwake.set(.nearby, session.nearby?.isListening == true)
                KeepAwake.set(.networking, session.networking?.isListening == true)
                KeepAwake.set(.smartHome, session.sensing?.isListeningToSmartHome == true)
                KeepAwake.set(.signal, session.sensing?.isListening(for: .siri) == true)
                session.start(environment.interpreter) { [weak self] outcome in
                    environment.buffer.flush()
                    self?.finish(outcome.map { nil })
                }
                self.task = nil
                return
            }
            self.finish(result)
        }
    }

    private func makeEnvironment(chunkName: String) throws -> Environment {
        let buffer = OutputBuffer { [weak self] stream, text in
            self?.append(stream == .standardError ? .errorOutput : .output, text)
        }
        let session = LuaInterfaceSession(fileDirectory: configuration.fileAccess.first?.directory,
                                          sensing: LuaSensing(motion: motion, microphone: microphone,
                                                              camera: camera, pedometer: pedometer,
                                                              surroundings: surroundings,
                                                              location: location, bluetooth: bluetooth,
                                                              recordings: .shared),
                                          nearby: LuaNearby(script: chunkName, network: nearbyNetwork,
                                                            memory: nearbyPhones, ranger: nearbyRanger),
                                          networking: LuaNetworking())
        session.workingDirectory = configuration.workingDirectory
        session.cameraPreview = { AnyView(CameraPreview(fills: $0)) }
        session.cameraPicturePoint = CameraPreview.picturePoint
        let widgets = HomeWidgets.host(for: chunkName)
        var configuration = configuration
        configuration.interface = session.host
        configuration.canvas = session.canvasHost
        configuration.sensing = session.sensing
        configuration.nearby = session.nearby
        configuration.networking = session.networking
        configuration.widgets = widgets
        configuration.secrets = LuaSecrets(script: chunkName, store: SharedFolder.secrets)
        configuration.haptics = haptics
        configuration.music = music
        configuration.speech = speech
        configuration.timers = timers
        configuration.execution.script = chunkName
        configuration.separate(chunkName, by: SharedFolder.storage, in: ScriptLibrary.directory)
        if configuration.execution.date == nil { configuration.execution.date = Date() }
        let interpreter = try LuaInterpreter(configuration: configuration, output: { buffer.write($0, $1) })
        return Environment(interpreter: interpreter, session: session, widgets: widgets, buffer: buffer,
                           chunkName: chunkName)
    }

    /// Shows a script as running at once, but an entry only when it takes a
    /// while, so that the buttons do not flicker for each one.
    private func showProgress() {
        guard activity == .entry else {
            showsProgress = true
            return
        }
        let started = started
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard let self, self.isRunning, self.started == started else { return }
            self.showsProgress = true
        }
    }

    /// Stops the running script, closing its interface.
    func stop() {
        guard isRunning else { return }
        haptics.stop()
        if let task {
            task.cancel()
            session?.stop()
            // The task may still be waiting for this.
            tidying?.cancel()
        } else if let session {
            // Without an interface there was nothing to close.
            let message = session.wasShown ? "closed" : "stopped"
            session.stop()
            finish(.failure(LuaError(kind: .cancelled, message: message)))
        }
    }

    /// Whether the running script waits for this signal.
    func isListening(for signal: LuaSignal) -> Bool {
        isRunning && session?.sensing?.isListening(for: signal) == true
    }

    /// Passes a signal on to the running script, if it waits for it.
    func signal(_ signal: LuaSignal, fields: [String: String] = [:]) {
        guard isRunning else { return }
        session?.sensing?.signal(signal, fields: fields)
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

    private func finish(_ result: Result<(ConsoleEntry.Kind, String)?, Error>) {
        guard isRunning else { return }
        if environment?.widgets.takeUpdate() == true {
            append(.info, "Updated the Home Screen widget\n")
        }
        let time = String(format: "%.2f s", Date().timeIntervalSince(started))
        let isScript = activity == .script
        switch result {
        case .success(let value):
            if let value { append(value.0, value.1 + "\n") }
            if isScript { append(.info, "Finished in \(time)\n") }
        case .failure(let error as LuaError) where error.kind == .cancelled:
            if error.message != "closed" {
                append(.info, "Stopped after \(time)\n")
            } else if isScript {
                append(.info, "Closed after \(time)\n")
            }
        case .failure(let error as LuaError):
            var text = error.message
            // The traceback of a mistake in the entry itself says nothing new.
            if let traceback = error.traceback, isScript || error.source != Self.entryChunkName {
                text += "\n" + traceback
            }
            let line = error.source == environment?.chunkName ? error.line : nil
            append(.error, text + "\n", line: line)
        case .failure(let error):
            append(.error, error.localizedDescription + "\n")
        }
        isRunning = false
        showsProgress = false
        task = nil
        session?.stop()
        session = nil
        music.stopAll()
        speech.stop()
        KeepAwake.set(.nearby, false)
        KeepAwake.set(.networking, false)
        KeepAwake.set(.smartHome, false)
        KeepAwake.set(.signal, false)
        tidy()
    }

    /// The interpreter stays for the prompt, but what the script no longer
    /// uses should not: closes its interface, as the user may have done, and
    /// the files it left open without a way to reach them, and writes out
    /// what is still waiting in the others.
    private func tidy() {
        guard let interpreter = environment?.interpreter else { return }
        tidying = Task {
            _ = try? await interpreter.execute("""
                for _, name in ipairs{"ui", "graphics"} do pcall(package.loaded[name].close) end
                collectgarbage()
                """, chunkName: "tidy")
            fflush(nil)
        }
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
