import LuaHomeWidget
import LuaInterface
import SwiftUI

/// A script that is open in the editor, with its own console.
@MainActor
final class OpenScript: Hashable {
    let name: String
    let editor: EditorController
    let runner = RunController()

    init(_ name: String) throws {
        self.name = name
        editor = try EditorController(opening: name)
        runner.configuration.findModules(besideScript: name, in: ScriptLibrary.directory)
    }

    /// Opens the script `name` with other text than its file holds.
    init(_ name: String, text: String) {
        self.name = name
        editor = EditorController(opening: name, text: text)
    }

    /// Saves the script and runs it, unless it is running. `input` is what
    /// it gets from `shortcuts.input` this time.
    func run(input: String? = nil) {
        editor.endEditing()
        editor.save()
        runner.configuration.shortcutInput = input
        runner.run(editor.text, chunkName: name)
        runner.configuration.shortcutInput = nil
    }

    /// Stops the script if it is running, saves it and closes it.
    func close() {
        runner.stop()
        editor.close()
    }

    nonisolated static func == (a: OpenScript, b: OpenScript) -> Bool { a === b }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// The editor and console of an open script.
struct EditorView: View {
    let script: OpenScript
    @Bindable var settings: EditorSettings
    @State private var isConsoleExpanded = true
    @State private var catalogueRequest: CatalogueRequest?
    @State private var isShowingSettings = false

    private var editor: EditorController { script.editor }
    private var runner: RunController { script.runner }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                CodeEditorView(controller: editor)
                ConsoleView(runner: runner,
                            isExpanded: $isConsoleExpanded,
                            height: max(120, geometry.size.height * 0.4),
                            onSelectLine: { editor.showLine($0) })
            }
        }
        .navigationTitle(script.name)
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
            ToolbarItem(placement: .topBarTrailing) {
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
        .onAppear {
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
        withAnimation(.snappy) { isConsoleExpanded = true }
        script.run()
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
