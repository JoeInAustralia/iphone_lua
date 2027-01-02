import LuaRuntime
import UIKit

/// Runs scripts for what the user taps in their notifications and timers.
@MainActor
enum TappedScripts {
    /// How long a script that is already running has for what it does.
    private static let timeToRespond: TimeInterval = 10

    /// Cancels the notifications and timers of scripts that are gone: their
    /// buttons would do nothing, and no other script could stop them.
    /// `scripts` are identifiers from `SharedFolder.storage`.
    nonisolated static func cancelAll(of scripts: [String]) {
        guard !scripts.isEmpty else { return }
        Task {
            await LuaScopedID.cancelAll(of: scripts, notifications: LuaSystemNotifications.available,
                                        timers: AppTimers.shared)
        }
    }

    /// Gives `action` to the script if it runs in the app and waits for it,
    /// and otherwise runs the script: on screen if `opensApp`, or else out of
    /// sight. Returns when iOS may suspend the app again.
    static func respond(to action: LuaAction, script: String, opensApp: Bool) async {
        let tapped = Date()
        // It may have been renamed since.
        let script = ScriptLibrary.current(script)
        guard !opensApp else {
            // The app's screen does the rest once it is in front.
            ScriptRequests.shared.pending = ScriptRequest(script: script, action: action, date: tapped)
            return
        }
        let task = UIApplication.shared.beginBackgroundTask(withName: "Tapped in \(script)")
        defer { UIApplication.shared.endBackgroundTask(task) }
        if ScriptRequests.shared.openScript == script, let runner = ScriptRequests.shared.runner,
           runner.isListening(for: action.signal) {
            runner.signal(action.signal, fields: action.fields)
            if UIApplication.shared.applicationState != .active {
                try? await Task.sleep(for: .seconds(timeToRespond))
            }
            return
        }
        do {
            let code = try ScriptLibrary.source(of: script)
            _ = try await ShortcutScriptRun.run(code, chunkName: (script as NSString).lastPathComponent,
                                                input: nil, script: script,
                                                execution: LuaExecution(action, isOnScreen: false, date: tapped))
        } catch {
            // Nobody sees a console, so this is the only way to tell.
            let problem = LuaNotification(id: "problem in \(script)", title: "\(script) stopped",
                                          body: error.localizedDescription, sound: false)
            try? await LuaSystemNotifications.available?.schedule(problem)
        }
    }
}
