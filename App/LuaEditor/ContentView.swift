import LuaHomeWidget
import SwiftUI

/// The app's screens: the list of scripts, which it opens on, and the editor
/// of the script tapped there. Going back closes the script.
struct ContentView: View {
    /// The open script, if any.
    @State private var path = ContentView.initialPath()
    @State private var scripts: [String] = []
    @State private var settings = EditorSettings()
    @State private var openProblem: String?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack(path: $path) {
            ScriptsView(scripts: scripts, onOpen: open, onChange: reload)
                .navigationDestination(for: OpenScript.self) { script in
                    EditorView(script: script, settings: settings)
                        // A widget can replace the open script with another.
                        .id(ObjectIdentifier(script))
                }
        }
        .onChange(of: path) { old, new in
            for script in old where !new.contains(script) { script.close() }
            reload()
        }
        // The Files app and shortcuts can change the folder meanwhile.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { reload() }
        }
        .onAppear {
            ScriptLibrary.createSampleOnFirstLaunch()
            reload()
        }
        .onOpenURL { url in
            if ShortcutLauncher.shared.handle(url) { return }
            if let link = HomeWidgetLink(url, scheme: ShortcutLauncher.scheme, key: SharedFolder.linkKey) {
                follow(link)
            }
        }
        .alert("Could Not Open the Script", isPresented: Binding {
            openProblem != nil
        } set: { if !$0 { openProblem = nil } }) {
            Button("OK") {}
        } message: {
            Text(openProblem ?? "")
        }
    }

    /// UI tests start in the editor, with a known program.
    private static func initialPath() -> [OpenScript] {
        guard let source = ProcessInfo.processInfo.environment["LUA_EDITOR_SOURCE"] else { return [] }
        return [OpenScript("main.lua", text: source)]
    }

    private func reload() {
        scripts = ScriptLibrary.scripts()
        HomeWidgets.shareScripts()
    }

    private func open(_ name: String) {
        guard path.isEmpty else { return }
        do {
            path = [try OpenScript(name)]
        } catch {
            openProblem = error.localizedDescription
            reload()
        }
    }

    /// Does what tapping a widget asks for.
    private func follow(_ link: HomeWidgetLink) {
        switch link {
        case .visit(let address):
            openURL(address)
        case .open(let name):
            show(name)
        case .run(let name):
            let wasOpen = path.first?.name == name
            guard let script = show(name) else { return }
            Task {
                // Its interface cannot slide up while the editor slides in.
                if !wasOpen { try? await Task.sleep(for: .seconds(0.7)) }
                if path.first === script { script.run() }
            }
        }
    }

    /// Opens the script `name` in place of any other, unless it is open.
    @discardableResult
    private func show(_ name: String) -> OpenScript? {
        if let script = path.first, script.name == name { return script }
        do {
            let script = try OpenScript(name)
            path = [script]
            return script
        } catch {
            openProblem = error.localizedDescription
            return nil
        }
    }
}

#Preview {
    ContentView()
}
