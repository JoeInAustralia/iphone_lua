import SwiftUI

/// Output of the last runs, under the editor, and below it a prompt for
/// running a line of Lua. Tapping an error shows its line in the editor.
struct ConsoleView: View {
    let runner: RunController
    let prompt: ConsolePrompt
    @Binding var isExpanded: Bool
    let height: CGFloat
    let onSelectLine: (Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            header
            if isExpanded {
                Divider()
                output
                    .frame(height: height)
                Divider()
                ConsolePromptView(prompt: prompt)
            }
        }
        .background(Color(uiColor: .secondarySystemBackground))
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.snappy) { isExpanded.toggle() }
            } label: {
                Label("Console", systemImage: isExpanded ? "chevron.down" : "chevron.up")
                    .font(.subheadline.weight(.semibold))
            }
            if runner.showsProgress {
                ProgressView()
                    .controlSize(.small)
            }
            Spacer()
            Button("Copy") {
                UIPasteboard.general.string = runner.entries.map(\.text).joined()
            }
            .disabled(runner.entries.isEmpty)
            Button("Clear") {
                runner.clear()
            }
            .disabled(runner.entries.isEmpty)
        }
        .font(.subheadline)
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    private var output: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(runner.entries) { entry in
                        row(for: entry)
                    }
                    Color.clear
                        .frame(height: 1)
                        .id("end")
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(uiColor: .systemBackground))
            .onChange(of: runner.revision) {
                proxy.scrollTo("end", anchor: .bottom)
            }
            .onAppear {
                proxy.scrollTo("end", anchor: .bottom)
            }
        }
    }

    @ViewBuilder
    private func row(for entry: ConsoleEntry) -> some View {
        let text = Text(entry.text.hasSuffix("\n") ? String(entry.text.dropLast()) : entry.text)
            .font(.system(.footnote, design: .monospaced))
            .foregroundStyle(color(for: entry.kind))
            .frame(maxWidth: .infinity, alignment: .leading)
        if let line = entry.line {
            Button {
                onSelectLine(line)
            } label: {
                text.multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows line \(line) in the editor")
            .accessibilityIdentifier("consoleError")
        } else {
            text
        }
    }

    private func color(for kind: ConsoleEntry.Kind) -> Color {
        switch kind {
        case .input: return .secondary
        case .result: return .blue
        case .output: return .primary
        case .errorOutput: return .orange
        case .info: return .secondary
        case .error: return .red
        }
    }
}
