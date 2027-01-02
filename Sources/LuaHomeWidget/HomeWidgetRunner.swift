import Foundation
import LuaRuntime

/// Runs scripts in the widget extension, when iOS asks what to show and the
/// script is due. The extension cannot reach the app's Documents folder, so
/// scripts run from a read-only copy (see `ScriptMirror`).
public actor HomeWidgetRunner {
    private let store: HomeWidgetStore
    private let scriptsDirectory: URL
    private let storage: ScriptStorage
    private let http: (any LuaHTTPClient)?
    private let secrets: (any LuaSecretStore)?
    private let smartHomes: LuaSmartHomes?
    /// Widgets that show the same script share one run.
    private var running: [String: Task<Void, Never>] = [:]

    /// The extension may use about 30 MB in all.
    static let memoryLimit = 12 * 1024 * 1024
    static let timeLimit: TimeInterval = 20

    public init(store: HomeWidgetStore, scriptsDirectory: URL, storage: ScriptStorage,
                http: (any LuaHTTPClient)? = LuaURLSessionClient.shared,
                secrets: (any LuaSecretStore)? = nil,
                smartHomes: LuaSmartHomes? = nil) {
        self.store = store
        self.scriptsDirectory = scriptsDirectory
        self.storage = storage
        self.http = http
        self.secrets = secrets
        self.smartHomes = smartHomes
    }

    /// The script's record, after running the script if it is due.
    public func record(for script: String) async -> HomeWidgetRecord? {
        if let record = store.record(for: script), record.nextRefresh > Date() { return record }
        if let task = running[script] {
            await task.value
        } else {
            let task = Task { await run(script) }
            running[script] = task
            await task.value
            running[script] = nil
        }
        return store.record(for: script)
    }

    private func run(_ script: String) async {
        guard let url = HomeWidgetHost.file(script, in: scriptsDirectory),
              let code = try? String(contentsOf: url, encoding: .utf8) else {
            store.recordProblem("\(script) is not there any more.", for: script, shown: true)
            return
        }
        let host = HomeWidgetHost(script: script, store: store, scriptsDirectory: scriptsDirectory)
        var configuration = LuaConfiguration(
            memoryLimit: Self.memoryLimit,
            timeLimit: Self.timeLimit,
            moduleDirectories: [scriptsDirectory],
            fileAccess: [LuaFileAccess(scriptsDirectory, writable: false)],
            protectsScripts: true,
            sharedStorageURL: storage.shared,
            http: http,
            clipboard: nil,
            notifications: nil,
            widgets: host,
            execution: LuaExecution(.refresh, isOnScreen: false, date: Date()),
            secrets: secrets.map { LuaSecrets(script: script, store: $0) })
        configuration.separate(script, by: storage, in: nil)
        configuration.startInFolder(ofScript: script, in: scriptsDirectory)
        let networking = LuaNetworking()
        configuration.networking = networking
        defer { networking.stop() }
        configuration.smartHomes = smartHomes
        do {
            let lua = try LuaInterpreter(configuration: configuration)
            try await lua.execute(code, chunkName: (script as NSString).lastPathComponent)
            if !host.didUpdate {
                store.recordProblem("\(script) did not call widgets.show.", for: script)
            }
        } catch {
            // What it showed before the error stays.
            store.recordProblem((error as? LuaError)?.message ?? error.localizedDescription, for: script)
        }
    }
}
