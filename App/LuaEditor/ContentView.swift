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

    var body: some View {
        NavigationStack(path: $path) {
            ScriptsView(scripts: scripts, onOpen: open, onChange: reload)
                .navigationDestination(for: OpenScript.self) { script in
                    EditorView(script: script, settings: settings)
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
            ShortcutLauncher.shared.handle(url)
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
}

#Preview {
    ContentView()
}
