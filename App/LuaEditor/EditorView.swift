import LuaHomeWidget
import LuaInterface
import LuaRuntime
import SwiftUI

/// A script that is open in the editor, with its own console.
@MainActor
final class OpenScript: Hashable {
    let name: String
    let editor: EditorController
    let runner = RunController()
    /// The console's input line.
    let prompt: ConsolePrompt

    init(_ name: String) throws {
        self.name = name
        editor = try EditorController(opening: name)
        prompt = ConsolePrompt(runner: runner, scriptName: name)
        runner.configuration.startInFolder(ofScript: name, in: ScriptLibrary.directory)
    }

    /// Opens the script `name` with other text than its file holds.
    init(_ name: String, text: String) {
        self.name = name
        editor = EditorController(opening: name, text: text)
        prompt = ConsolePrompt(runner: runner, scriptName: name)
    }

    /// Saves the script and runs it, unless it is running. `input` is what
    /// it gets from `shortcuts.input` this time.
    func run(input: String? = nil, execution: LuaExecution = LuaExecution()) {
        editor.endEditing()
        prompt.editor.endEditing()
        editor.save()
        runner.configuration.shortcutInput = input
        runner.configuration.execution = execution
        runner.run(editor.text, chunkName: name)
        runner.configuration.shortcutInput = nil
        runner.configuration.execution = LuaExecution()
    }

    /// Stops the script if it is running, saves it and closes it.
    func close() {
        runner.stop()
        editor.close()
        prompt.editor.close()
    }

    nonisolated static func == (a: OpenScript, b: OpenScript) -> Bool { a === b }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// The editor and console of an open script.
struct EditorView: View {
    let script: OpenScript
    @Bindable var settings: EditorSettings
    @State private var isConsoleExpanded = true
    @State private var catalogRequest: CatalogRequest?
    @State private var isShowingSettings = false

    private var editor: EditorController { script.editor }
    private var runner: RunController { script.runner }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                CodeEditorView(controller: editor)
                ConsoleView(runner: runner,
                            prompt: script.prompt,
                            isExpanded: $isConsoleExpanded,
                            height: consoleHeight(in: geometry.size.height),
                            onSelectLine: { editor.showLine($0) })
            }
        }
        .navigationTitle(script.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    catalogRequest = CatalogRequest()
                } label: {
                    Label("Catalog", systemImage: "book")
                }
                .accessibilityIdentifier("catalogButton")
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
                if runner.showsProgress {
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
        // Behind the view and not around it: adding dialogs around it for each
        // run would build it anew and put the keyboard away.
        .background {
            if let session = runner.session, !runner.isShowingInterface {
                Color.clear.luaDialogs(session)
            }
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView(settings: settings)
                .presentationDetents([.medium, .large])
        }
        .onChange(of: settings.blockDisplay, initial: true) { _, display in
            editor.blockDisplay = display
        }
        .sheet(item: $catalogRequest) { request in
            CatalogView(catalog: CompletionController.catalog, request: request) { insertion in
                let target = request.isForPrompt ? script.prompt.editor : editor
                switch insertion {
                case .entry(let entry, let index):
                    target.insert(entry, signatureIndex: index, replacingWord: request.replacesWord)
                case .example(let code):
                    target.insertExample(code, replacingWord: request.replacesWord)
                }
            }
            .presentationDetents([.medium, .large])
        }
        .onAppear {
            editor.completion.onShowCatalog = { query in
                catalogRequest = CatalogRequest(query: query ?? "", replacesWord: query != nil)
            }
            editor.completion.onShowDocumentation = { name in
                catalogRequest = CatalogRequest(entryName: name)
            }
            let promptCompletion = script.prompt.editor.completion
            promptCompletion.onShowCatalog = { query in
                catalogRequest = CatalogRequest(query: query ?? "", replacesWord: query != nil, isForPrompt: true)
            }
            promptCompletion.onShowDocumentation = { name in
                catalogRequest = CatalogRequest(entryName: name, isForPrompt: true)
            }
            // The keyboard leaves little room on an iPhone, so the console
            // folds away while editing and opens again on Run.
            editor.onBeginEditing = {
                withAnimation(.snappy) { isConsoleExpanded = false }
            }
        }
    }

    /// The height of the console's output. While its prompt is in use, the
    /// keyboard takes half the screen and the output most of the rest.
    private func consoleHeight(in height: CGFloat) -> CGFloat {
        guard script.prompt.isFocused else { return max(120, height * 0.4) }
        // The console's header and prompt take about 80 points.
        return max(40, min(height * 0.55, height - 80))
    }

    private func run() {
        withAnimation(.snappy) { isConsoleExpanded = true }
        script.run()
    }
}
