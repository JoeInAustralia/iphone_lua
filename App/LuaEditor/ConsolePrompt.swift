import LuaRuntime
import Observation
import SwiftUI

/// The console's input line: a small code editor, with the same keys and
/// completions as the script's, whose return key runs what was typed.
@MainActor
@Observable
final class ConsolePrompt {
    enum Direction {
        case previous, next
    }

    /// Has no file, so what is typed here is never saved.
    @ObservationIgnored let editor = EditorController()
    @ObservationIgnored private let runner: RunController
    @ObservationIgnored private let scriptName: String

    private(set) var isEmpty = true
    private(set) var isFocused = false
    /// The height that shows the whole entry, up to a limit.
    private(set) var height = ConsolePrompt.heights.lowerBound
    private static let heights: ClosedRange<CGFloat> = 36...120

    /// The entries so far, oldest first.
    private(set) var history: [String] = []
    private static let maximumHistory = 200
    /// The entry of the history that is shown, or its count for a new one.
    private var position = 0
    /// The new entry, while an earlier one is shown.
    @ObservationIgnored private var draft = ""

    init(runner: RunController, scriptName: String) {
        self.runner = runner
        self.scriptName = scriptName
        let textView = editor.textView
        textView.prompt = self
        textView.showLineNumbers = false
        textView.lineSelectionDisplayType = .disabled
        textView.alwaysBounceVertical = false
        textView.keyboardDismissMode = .none
        textView.contentInsetAdjustmentBehavior = .never
        textView.isFindInteractionEnabled = false
        textView.returnKeyType = .go
        textView.backgroundColor = .clear
        textView.accessibilityIdentifier = "consolePrompt"
        var display = BlockDisplay()
        display.showsMarkers = false
        editor.blockDisplay = display
        editor.completion.setFolder((scriptName as NSString).deletingLastPathComponent)
        editor.completion.earlierCode = { [weak runner] in runner?.environmentSource ?? "" }
        editor.onReturn = { [weak self] in self?.returnPressed() ?? false }
        editor.onTextChange = { [weak self] in self?.textDidChange() }
        editor.onBeginEditing = { [weak self] in self?.isFocused = true }
        editor.onEndEditing = { [weak self] in self?.isFocused = false }
    }

    // MARK: Entering

    /// Runs what was typed.
    func submit() {
        let entry = editor.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !runner.isRunning, !entry.isEmpty else { return }
        if history.last != entry { history.append(entry) }
        if history.count > Self.maximumHistory { history.removeFirst() }
        position = history.count
        draft = ""
        editor.replaceAll(with: "")
        runner.enter(entry, chunkName: scriptName)
    }

    /// The return key runs a complete entry. Returns false to start a new
    /// line instead: in an entry that needs more, such as `for i = 1, 3 do`,
    /// and between the lines of a longer one. Return on an empty last line
    /// runs the entry anyway, to show what is wrong with it.
    private func returnPressed() -> Bool {
        let text = editor.text as NSString
        let selection = editor.textView.selectedRange
        let rest = text.substring(from: min(selection.upperBound, text.length))
        let isBlank = { (part: String) in !part.contains { !$0.isWhitespace } }
        if text.contains("\n") {
            guard isBlank(rest) else { return false }
            if let last = (text as String).components(separatedBy: "\n").last, isBlank(last) {
                submit()
                return true
            }
        }
        guard !LuaInterpreter.isIncomplete(entry: text as String) else { return false }
        submit()
        return true
    }

    private func textDidChange() {
        let isEmpty = editor.text.isEmpty
        if isEmpty != self.isEmpty { self.isEmpty = isEmpty }
    }

    /// Called by the text view when it is laid out, which is no time to
    /// change the layout around it.
    func contentHeightDidChange(_ contentHeight: CGFloat) {
        let height = min(max(contentHeight, Self.heights.lowerBound), Self.heights.upperBound)
        guard abs(height - self.height) > 0.5 else { return }
        DispatchQueue.main.async { [weak self] in self?.height = height }
    }

    // MARK: History

    /// Whether the up or down arrow goes to another entry: from the first
    /// line up, and from the last line down.
    func canRecall(_ direction: Direction) -> Bool {
        let text = editor.text as NSString
        let selection = editor.textView.selectedRange
        switch direction {
        case .previous:
            return hasPrevious && !text.substring(to: min(selection.location, text.length)).contains("\n")
        case .next:
            return position < history.count
                && !text.substring(from: min(selection.upperBound, text.length)).contains("\n")
        }
    }

    var hasPrevious: Bool { position > 0 }

    /// Shows the entry before or after the one shown.
    func recall(_ direction: Direction) {
        if position == history.count { draft = editor.text }
        switch direction {
        case .previous:
            guard position > 0 else { return }
            position -= 1
        case .next:
            guard position < history.count else { return }
            position += 1
        }
        editor.replaceAll(with: position == history.count ? draft : history[position])
    }
}

/// The prompt, with buttons for the previous entry and to run this one.
struct ConsolePromptView: View {
    let prompt: ConsolePrompt

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            Text(">")
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(height: 36)
                .accessibilityHidden(true)
            CodeEditorView(controller: prompt.editor)
                .frame(height: prompt.height)
                .overlay(alignment: .leading) {
                    if prompt.isEmpty {
                        Text("Lua, such as 1 + 1")
                            .font(.system(size: 14, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.leading, 6)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            Button {
                prompt.recall(.previous)
            } label: {
                Label("Previous entry", systemImage: "arrow.up")
                    .frame(width: 36, height: 36)
            }
            .disabled(!prompt.hasPrevious)
            .accessibilityIdentifier("previousEntry")
            Button(action: prompt.submit) {
                Label("Run entry", systemImage: "arrow.right.circle.fill")
                    .font(.title3)
                    .frame(width: 36, height: 36)
            }
            .disabled(prompt.isEmpty)
            .accessibilityIdentifier("runEntry")
        }
        .labelStyle(.iconOnly)
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .background(Color(uiColor: .systemBackground))
    }
}
