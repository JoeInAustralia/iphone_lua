import Foundation
import LuaHomeWidget
import WidgetKit

/// The app's side of its Home Screen widgets, which the LuaWidgets extension
/// draws.
enum HomeWidgets {
    private static let queue = DispatchQueue(label: "HomeWidgets", qos: .utility)

    /// Takes what `script` shows with the `widgets` library. `nil` is for
    /// code that is not one of the scripts.
    static func host(for script: String?, action: String? = nil) -> HomeWidgetHost {
        HomeWidgetHost(script: script, action: action, store: SharedFolder.widgets,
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

    private static func copyScripts() {
        // The extension writes to the shared storage once it has scripts to
        // run, so the values kept before then must be there first.
        _ = SharedFolder.storage
        guard let scripts = try? ScriptMirror.sync(from: ScriptLibrary.directory, to: SharedFolder.scripts) else { return }
        SharedFolder.widgets.removeRecords(except: scripts)
    }

    /// Runs `script` for a button in its widget.
    static func runAction(_ action: String, of script: String) async {
        do {
            let code = try ScriptLibrary.source(of: script)
            _ = try await ShortcutScriptRun.run(code, chunkName: (script as NSString).lastPathComponent,
                                                input: nil, script: script, action: action)
        } catch {
            SharedFolder.widgets.recordProblem(error.localizedDescription, for: script, shown: true)
        }
    }
}
