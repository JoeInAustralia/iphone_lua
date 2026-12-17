import LuaInterface
import SwiftUI

struct ContentView: View {
    @State private var editor = EditorController()
    @State private var runner = RunController()
    @State private var isConsoleExpanded = true
    @State private var catalogueRequest: CatalogueRequest?
    @State private var settings = EditorSettings()
    @State private var isShowingSettings = false
    @State private var isShowingScripts = false
    @State private var scriptName = ""
    @State private var openProblem: String?

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    CodeEditorView(controller: editor)
                    ConsoleView(runner: runner,
                                isExpanded: $isConsoleExpanded,
                                height: max(120, geometry.size.height * 0.4),
                                onSelectLine: { editor.showLine($0) })
                }
            }
            .navigationTitle(scriptName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        catalogueRequest = CatalogueRequest()
                    } label: {
                        Label("Catalogue", systemImage: "book")
                    }
                    .accessibilityIdentifier("catalogueButton")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        editor.endEditing()
                        editor.save()
                        isShowingScripts = true
                    } label: {
                        Label("Scripts", systemImage: "folder")
                    }
                    .accessibilityIdentifier("scriptsButton")
                    .disabled(runner.isRunning)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button {
                            editor.fixIndentation()
                        } label: {
                            Label("Fix Indentation", systemImage: "text.alignleft")
                        }
                        .accessibilityIdentifier("fixIndentationButton")
                        Button {
                            isShowingSettings = true
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                        .accessibilityIdentifier("settingsButton")
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                    .accessibilityIdentifier("moreMenu")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Toggle(isOn: $settings.blockDisplay.showsMarkers) {
                        Label("Block Markers", systemImage: "curlybraces.square")
                    }
                    .toggleStyle(.button)
                    .accessibilityIdentifier("blockMarkersToggle")
                }
                ToolbarItem(placement: .primaryAction) {
                    if runner.isRunning {
                        Button(action: runner.stop) {
                            Label("Stop", systemImage: "stop.fill")
                        }
                        .tint(.red)
                    } else {
                        Button(action: run) {
                            Label("Run", systemImage: "play.fill")
                        }
                        .keyboardShortcut("r", modifiers: .command)
                    }
                }
            }
        }
        .fullScreenCover(isPresented: Binding {
            runner.isShowingInterface
        } set: { presented in
            if !presented { runner.stop() }
        }) {
            if let session = runner.session {
                LuaInterfaceView(session: session, onClose: runner.stop)
            }
        }
        .modifier(ScriptDialogs(session: runner.isShowingInterface ? nil : runner.session))
        .sheet(isPresented: $isShowingScripts) {
            ScriptsView(current: scriptName) { name in
                do {
                    try editor.open(name)
                    scriptName = editor.fileName
                } catch {
                    openProblem = error.localizedDescription
                }
            }
        }
        .alert("Could Not Open the Script", isPresented: Binding {
            openProblem != nil
        } set: { if !$0 { openProblem = nil } }) {
            Button("OK") {}
        } message: {
            Text(openProblem ?? "")
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView(settings: settings)
                .presentationDetents([.medium, .large])
        }
        .onChange(of: settings.blockDisplay, initial: true) { _, display in
            editor.blockDisplay = display
        }
        .sheet(item: $catalogueRequest) { request in
            CatalogueView(catalog: CompletionController.catalog, request: request) { entry in
                editor.insert(entry, replacingWord: request.replacesWord)
            }
            .presentationDetents([.medium, .large])
        }
        .onOpenURL { url in
            ShortcutLauncher.shared.handle(url)
        }
        .onAppear {
            scriptName = editor.fileName
            editor.completion.onShowCatalogue = { query in
                catalogueRequest = CatalogueRequest(query: query ?? "", replacesWord: query != nil)
            }
            editor.completion.onShowDocumentation = { name in
                catalogueRequest = CatalogueRequest(entryName: name)
            }
            // The keyboard leaves little room on an iPhone, so the console
            // folds away while editing and opens again on Run.
            editor.onBeginEditing = {
                withAnimation(.snappy) { isConsoleExpanded = false }
            }
        }
    }

    private func run() {
        editor.endEditing()
        editor.save()
        withAnimation(.snappy) { isConsoleExpanded = true }
        runner.run(editor.text, chunkName: editor.fileName)
    }
}

/// Questions a script asks (`ui.alert` and the rest) while it has no screen
/// of its own showing; its interface presents them otherwise.
private struct ScriptDialogs: ViewModifier {
    let session: LuaInterfaceSession?

    func body(content: Content) -> some View {
        if let session {
            content.luaDialogs(session)
        } else {
            content
        }
    }
}

#Preview {
    ContentView()
}
