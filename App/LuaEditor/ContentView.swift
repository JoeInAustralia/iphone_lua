import SwiftUI

struct ContentView: View {
    @State private var editor = EditorController()
    @State private var runner = RunController()
    @State private var isConsoleExpanded = true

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
            .navigationTitle(editor.fileName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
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
        .onAppear {
            // The keyboard leaves little room on an iPhone, so the console
            // folds away while editing and opens again on Run.
            editor.onBeginEditing = {
                withAnimation(.snappy) { isConsoleExpanded = false }
            }
            // Used by CI to take a screenshot of a run.
            if ProcessInfo.processInfo.arguments.contains("-runOnLaunch") {
                run()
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

#Preview {
    ContentView()
}
