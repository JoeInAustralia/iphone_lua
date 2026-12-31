import AppIntents
import Foundation
import LuaHomeWidget
import LuaRuntime
import Observation

// The app's actions in the Shortcuts app and for Siri. Those that
// open the app say so.

/// A Lua script in the app's Documents folder.
struct LuaScriptEntity: AppEntity {
    /// Siri takes this for a script's name too, so it leaves out the app's.
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Script"
    static var defaultQuery = LuaScriptQuery()

    /// The script's name in the Documents folder, such as `tools/sunset.lua`,
    /// when it was chosen: a shortcut keeps it when the script is renamed.
    var id: String

    var displayRepresentation: DisplayRepresentation {
        let name = ScriptLibrary.current(id)
        // Siri listens for the title and synonyms, so they are things to say.
        // They must not be interpolated, as in "\(name)": Siri would learn
        // the format, "%@", in place of the name.
        let spoken = ScriptLibrary.spokenNames(name)
        return DisplayRepresentation(title: LocalizedStringResource(stringLiteral: spoken[0]),
                                     subtitle: LocalizedStringResource(stringLiteral: name),
                                     image: nil,
                                     synonyms: spoken.dropFirst().map(LocalizedStringResource.init(stringLiteral:)))
    }
}

struct LuaScriptQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [LuaScriptEntity] {
        identifiers.filter { ScriptLibrary.exists(ScriptLibrary.current($0)) }.map(LuaScriptEntity.init)
    }

    func suggestedEntities() async throws -> [LuaScriptEntity] {
        ScriptLibrary.scripts().map(LuaScriptEntity.init)
    }

    func entities(matching string: String) async throws -> [LuaScriptEntity] {
        ScriptLibrary.scripts()
            .filter {
                $0.localizedCaseInsensitiveContains(string)
                    || ScriptLibrary.spokenNames($0).contains { $0.localizedCaseInsensitiveContains(string) }
            }
            .map(LuaScriptEntity.init)
    }
}

struct RunLuaScriptIntent: AppIntent {
    static var title: LocalizedStringResource = "Run Lua Script"
    static var description = IntentDescription(
        """
        Runs one of your Lua scripts. The script gets the input from shortcuts.input() \
        (dictionaries and lists as JSON, which shortcuts.input_json() decodes). \
        What it returns is the result: tables as JSON, which Get Dictionary from Input reads. \
        A script that returns nothing gives what it printed. Scripts have 25 seconds.
        """,
        categoryName: "Scripts")
    static var openAppWhenRun = false

    @Parameter(title: "Script")
    var script: LuaScriptEntity

    @Parameter(title: "Input", inputOptions: String.IntentInputOptions(multiline: true))
    var input: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Run \(\.$script) with \(\.$input)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let script = ScriptLibrary.current(script.id)
        let code: String
        do {
            code = try ScriptLibrary.source(of: script)
        } catch {
            throw ShortcutActionError(error.localizedDescription)
        }
        let name = (script as NSString).lastPathComponent
        return .result(value: try await ShortcutScriptRun.run(code, chunkName: name, input: input, script: script))
    }
}

/// Its type has the name that the action first had, because shortcuts made
/// with it know it by that.
struct OpenLuaScriptIntent: AppIntent {
    static var title: LocalizedStringResource = "Run Lua Script on Screen"
    static var description = IntentDescription(
        """
        Opens the app and runs one of your Lua scripts on screen, where it can show an interface \
        or a canvas, control your home and use the sensors, for as long as it likes. \
        The script gets the input from shortcuts.input(). The shortcut does not wait for it, \
        and gets no result: use Run Lua Script for that.
        """,
        categoryName: "Scripts")
    static var openAppWhenRun = true

    @Parameter(title: "Script")
    var script: LuaScriptEntity

    @Parameter(title: "Input", inputOptions: String.IntentInputOptions(multiline: true))
    var input: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Run \(\.$script) on screen with \(\.$input)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try ScriptRequests.shared.request(script, input: input)
        return .result()
    }
}

struct ShowLuaScriptIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Lua Script"
    static var description = IntentDescription(
        "Opens the app with one of your Lua scripts in the editor, without running it.",
        categoryName: "Scripts")
    static var openAppWhenRun = true

    @Parameter(title: "Script")
    var script: LuaScriptEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$script)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try ScriptRequests.shared.request(script, runs: false)
        return .result()
    }
}

struct RunShownLuaScriptIntent: AppIntent {
    static var title: LocalizedStringResource = "Run Open Lua Script"
    static var description = IntentDescription(
        "Opens the app and runs the script that is open in the editor. When none is, asks which to run.",
        categoryName: "Scripts")
    static var openAppWhenRun = true

    /// Only for when no script is open.
    @Parameter(title: "Script if None Is Open")
    var script: LuaScriptEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Run the open script, or else \(\.$script)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let open = ScriptRequests.shared.openScript {
            ScriptRequests.shared.pending = ScriptRequest(script: open)
        } else if let script {
            try ScriptRequests.shared.request(script)
        } else {
            throw $script.needsValueError("Which script?")
        }
        return .result()
    }
}

struct OpenLuaAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Lua"
    static var description = IntentDescription("Opens the app as you left it.", categoryName: "Scripts")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult { .result() }
}

/// Sets off the trigger "siri" of the running script.
struct TriggerLuaScriptIntent: AppIntent {
    static var title: LocalizedStringResource = "Trigger Lua Script"
    static var description = IntentDescription(
        """
        Signals the script that is running in the app. Scripts choose to respond to this \
        with trigger.use("siri"), and trigger.on says what they do then.
        """,
        categoryName: "Scripts")
    /// iOS lets scripts use the camera and the microphone only on screen.
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        guard ScriptRequests.shared.runner?.isListening(for: .siri) == true else {
            throw ShortcutActionError("No running script is waiting for a trigger from Siri.")
        }
        ScriptRequests.shared.signal = .siri
        return .result()
    }
}

/// A script that Siri, a shortcut, a notification or a timer wants on screen.
struct ScriptRequest: Equatable {
    var script: String
    var input: String?
    /// Whether to run it, too.
    var runs = true
    /// What was tapped in a notification or a timer. A running script that
    /// waits for it gets it as a trigger.
    var action: LuaAction?
}

/// Hands requests to the app's screen (`ContentView`), which may not be there
/// yet when the action runs.
@MainActor
@Observable
final class ScriptRequests {
    static let shared = ScriptRequests()
    var pending: ScriptRequest?
    /// The script open in the editor, if any.
    var openScript: String?
    /// Runs that script.
    weak var runner: RunController?
    /// A signal for the running script.
    var signal: LuaSignal?

    func request(_ script: LuaScriptEntity, input: String? = nil, runs: Bool = true) throws {
        let name = ScriptLibrary.current(script.id)
        guard ScriptLibrary.exists(name) else {
            throw ShortcutActionError("There is no script named \(name).")
        }
        pending = ScriptRequest(script: name, input: input, runs: runs)
    }
}

struct RunLuaCodeIntent: AppIntent {
    static var title: LocalizedStringResource = "Run Lua Code"
    static var description = IntentDescription(
        """
        Runs Lua code typed into the action. It gets the input from shortcuts.input() \
        and gives back what it returns, or else what it prints, as Run Lua Script does.
        """,
        categoryName: "Scripts")
    static var openAppWhenRun = false

    @Parameter(title: "Code", inputOptions: String.IntentInputOptions(capitalizationType: .none,
                                                                       multiline: true,
                                                                       autocorrect: false,
                                                                       smartQuotes: false,
                                                                       smartDashes: false))
    var code: String

    @Parameter(title: "Input", inputOptions: String.IntentInputOptions(multiline: true))
    var input: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Run \(\.$code) with \(\.$input)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: try await ShortcutScriptRun.run(code, chunkName: "code", input: input))
    }
}

/// Whose values an action works with: the chosen script's, or without one
/// those that all scripts share.
private struct StoragePlace {
    var script: String?
    var scope: String { script == nil ? "shared" : "script" }

    init(_ entity: LuaScriptEntity?) throws {
        guard let entity else { return }
        let name = ScriptLibrary.current(entity.id)
        guard ScriptLibrary.exists(name) else { throw ShortcutActionError("There is no script named \(name).") }
        script = name
    }
}

struct GetLuaValueIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Lua Value"
    static var description = IntentDescription(
        """
        Gets a value that scripts keep with storage.set. Text comes back as it is; \
        numbers, booleans and tables as JSON. Nothing is stored under a name that was never set. \
        Choose a script for one of its own values; without one, this gets a value that all scripts share.
        """,
        categoryName: "Values")
    static var openAppWhenRun = false

    @Parameter(title: "Name")
    var key: String

    @Parameter(title: "Script")
    var script: LuaScriptEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Get the Lua value named \(\.$key)") {
            \.$script
        }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let place = try StoragePlace(script)
        return .result(value: try await ShortcutScriptRun.run(
            "return storage.get({shortcuts.input(), scope = '\(place.scope)'})",
            chunkName: "Get Lua Value", input: key, script: place.script))
    }
}

struct SetLuaValueIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Lua Value"
    static var description = IntentDescription(
        """
        Keeps text under a name, for scripts to read with storage.get. \
        Without a value, removes the name. Choose a script for one of its own values; \
        without one, all scripts share it and read it with scope = "shared".
        """,
        categoryName: "Values")
    static var openAppWhenRun = false

    @Parameter(title: "Name")
    var key: String

    @Parameter(title: "Value", inputOptions: String.IntentInputOptions(multiline: true))
    var value: String?

    @Parameter(title: "Script")
    var script: LuaScriptEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Set the Lua value named \(\.$key) to \(\.$value)") {
            \.$script
        }
    }

    func perform() async throws -> some IntentResult {
        let place = try StoragePlace(script)
        var arguments: [String: Any] = ["key": key, "scope": place.scope]
        if let value { arguments["value"] = value }
        let input = String(decoding: try JSONSerialization.data(withJSONObject: arguments), as: UTF8.self)
        _ = try await ShortcutScriptRun.run("""
            local arguments = shortcuts.input_json()
            if arguments.value == nil then
              assert(storage.remove({arguments.key, scope = arguments.scope}))
            else
              assert(storage.set({arguments.key, value = arguments.value, scope = arguments.scope}))
            end
            """, chunkName: "Set Lua Value", input: input, script: place.script)
        return .result()
    }
}

struct LuaShortcuts: AppShortcutsProvider {
    // Siri learns every phrase with every script's name, at most 1,000 in all.
    // `updateAppShortcutParameters` tells it when the names change.
    // The AppShortcuts.strings files repeat the phrases for each language.
    //
    // The app is also called LuaScript (Info.plist), for "Run LuaScript
    // shabbat". What to do always comes before the app's name there, so that
    // all that follows is the script's name, as in "LuaScript run home".
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenLuaScriptIntent(),
                    phrases: ["Run \(\.$script) in \(.applicationName)",
                              "Start \(\.$script) in \(.applicationName)",
                              "\(.applicationName) \(\.$script)",
                              "Run \(.applicationName) \(\.$script)",
                              "Execute \(.applicationName) \(\.$script)",
                              "Run a script in \(.applicationName)"],
                    shortTitle: "Run Lua Script",
                    systemImageName: "play.rectangle")
        AppShortcut(intent: ShowLuaScriptIntent(),
                    phrases: ["Open \(\.$script) in \(.applicationName)",
                              "Open \(.applicationName) \(\.$script)",
                              "Open a script in \(.applicationName)"],
                    shortTitle: "Open Lua Script",
                    systemImageName: "doc.text")
        AppShortcut(intent: RunShownLuaScriptIntent(),
                    phrases: ["Run \(.applicationName)",
                              "Execute \(.applicationName)"],
                    shortTitle: "Run Open Script",
                    systemImageName: "play")
        AppShortcut(intent: OpenLuaAppIntent(),
                    phrases: ["Open \(.applicationName)"],
                    shortTitle: "Open Lua",
                    systemImageName: "app")
        AppShortcut(intent: TriggerLuaScriptIntent(),
                    phrases: ["Trigger \(.applicationName)"],
                    shortTitle: "Trigger Script",
                    systemImageName: "bolt")
    }
}

/// Runs scripts for the actions: out of sight, with a time limit, and with
/// the result as text.
enum ShortcutScriptRun {
    /// Shortcuts gives an action about 30 seconds in the background.
    static let timeLimit: TimeInterval = 25

    /// `script` names the script, for its Home Screen widgets, its secrets
    /// and its stored values; `action` is that of the widget's button that was tapped, and
    /// `tapped` what was in a notification or a timer.
    static func run(_ code: String, chunkName: String, input: String?,
                    script: String? = nil, action: String? = nil, tapped: LuaAction? = nil,
                    timeLimit: TimeInterval = timeLimit) async throws -> String {
        var configuration = RunController.standardConfiguration
        configuration.timeLimit = timeLimit
        configuration.memoryLimit = 128 * 1024 * 1024
        configuration.shortcutInput = input
        if let script { configuration.findModules(besideScript: script, in: ScriptLibrary.directory) }
        configuration.widgets = HomeWidgets.host(for: script, action: action)
        configuration.execution = tapped.map { LuaExecution($0, isOnScreen: false, script: script) }
            ?? LuaExecution(action == nil ? .shortcut : .widget, isOnScreen: false, script: script)
        configuration.timers = AppTimers.shared
        configuration.storageURL = script.map { SharedFolder.storage.url(for: $0, in: ScriptLibrary.directory) }
            ?? SharedFolder.storage.code
        configuration.secrets = LuaSecrets(script: script ?? LuaSecrets.shortcutCode, store: SharedFolder.secrets)
        let sensing = LuaSensing(motion: nil, microphone: nil, pedometer: AppPedometer.shared,
                                 surroundings: AppSurroundings.shared,
                                 location: AppLocationSource.shared)
        configuration.sensing = sensing
        let networking = LuaNetworking()
        configuration.networking = networking
        defer {
            sensing.stop()
            networking.stop()
        }
        let printed = PrintedText()
        do {
            let lua = try LuaInterpreter(configuration: configuration) { stream, text in
                if stream == .standardOutput { printed.append(text) }
            }
            let values = try await lua.executeReturningText(code, chunkName: chunkName)
            if let first = values.first {
                return first ?? ""
            }
            var text = printed.text
            if text.hasSuffix("\n") { text.removeLast() }
            return text
        } catch let error as LuaError {
            switch error.kind {
            case .timeLimit:
                throw ShortcutActionError("\(chunkName) did not finish within \(Int(timeLimit.rounded(.up))) seconds, the time iOS allows.")
            case .memoryLimit:
                throw ShortcutActionError("\(chunkName) used more memory than it may in the background (128 MB).")
            default:
                throw ShortcutActionError(error.message)
            }
        }
    }
}

/// What a script printed.
private final class PrintedText: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = ""

    var text: String {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func append(_ chunk: String) {
        lock.lock()
        stored += chunk
        lock.unlock()
    }
}

/// An error that Shortcuts shows as it is.
struct ShortcutActionError: Error, CustomLocalizedStringResourceConvertible, LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var localizedStringResource: LocalizedStringResource { "\(message)" }
    var errorDescription: String? { message }
}
