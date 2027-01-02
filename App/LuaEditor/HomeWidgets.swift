import Foundation
import LuaHomeWidget
import LuaRuntime
import WidgetKit

/// The app's side of its Home Screen widgets, which the LuaWidgets extension
/// draws.
enum HomeWidgets {
    private static let queue = DispatchQueue(label: "HomeWidgets", qos: .utility)

    /// Takes what `script` shows with the `widgets` library. `nil` is for
    /// code that is not one of the scripts.
    static func host(for script: String?) -> HomeWidgetHost {
        HomeWidgetHost(script: script, store: SharedFolder.widgets,
                       scriptsDirectory: ScriptLibrary.directory) { _ in
            // The extension needs the script to refresh the widget later.
            queue.sync { copyScripts() }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Copies the scripts to where the extension can run them, soon.
    static func shareScripts() {
        queue.async { copyScripts() }
    }

    /// Keeps the widgets of renamed and moved scripts as they are.
    static func scriptsMoved(_ moves: [(from: String, to: String)]) {
        queue.async {
            for move in moves { SharedFolder.widgets.move(move.from, to: move.to) }
            copyScripts()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private static func copyScripts() {
        // The extension writes to the shared storage once it has scripts to
        // run, so the values kept before then must be there first.
        _ = SharedFolder.storage
        let scripts = ScriptLibrary.scripts()
        SharedFolder.storage.refresh(scripts, in: ScriptLibrary.directory)
        // The Files app can delete scripts too. None at all may mean that the
        // folder could not be read.
        if !scripts.isEmpty {
            TappedScripts.cancelAll(of: SharedFolder.storage.identifiers(ofScriptsNotIn: scripts))
        }
        _ = try? ScriptMirror.sync(from: ScriptLibrary.directory, to: SharedFolder.scripts)
        SharedFolder.widgets.removeRecords(ofScriptsMissingFrom: ScriptLibrary.directory)
    }

    /// Runs `script` for a button in its widget.
    static func runAction(_ action: String, of script: String) async {
        let tapped = Date()
        // The widget may have been drawn before the script was renamed.
        let script = ScriptLibrary.current(script)
        do {
            let code = try ScriptLibrary.source(of: script)
            _ = try await ShortcutScriptRun.run(code, chunkName: (script as NSString).lastPathComponent,
                                                input: nil, script: script,
                                                execution: LuaExecution(.button(action), isOnScreen: false, date: tapped))
        } catch {
            SharedFolder.widgets.recordProblem(error.localizedDescription, for: script, shown: true)
        }
    }
}
