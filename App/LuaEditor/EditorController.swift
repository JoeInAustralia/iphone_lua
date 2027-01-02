import LuaCompletion
import LuaMetadata
import Runestone
import SwiftUI
import TreeSitterLuaRunestone
import UIKit

/// Owns the code editor for one open script and keeps the script saved in
/// the app's Documents folder, which the Files app can see. Every script
/// opened gets a new controller; once closed, a controller never writes.
@MainActor
final class EditorController: NSObject {
    let textView = LuaTextView()
    /// The open script's name in the Documents folder (see `ScriptLibrary`),
    /// or `nil` when no script is open: then nothing is saved.
    private(set) var fileName: String?
    private(set) lazy var accessory = KeyboardAccessoryView(textView: textView)
    private(set) lazy var completion = CompletionController(textView: textView, accessory: accessory)
    private(set) lazy var blockMarkers = BlockMarkersController(textView: textView)

    /// How block starts and ends are shown.
    var blockDisplay: BlockDisplay {
        get { blockMarkers.display }
        set { blockMarkers.display = newValue }
    }

    /// Called when the user starts editing.
    var onBeginEditing: (() -> Void)?
    /// Called when the user stops editing.
    var onEndEditing: (() -> Void)?
    /// Called after each change to the text.
    var onTextChange: (() -> Void)?
    /// Called for the return key, before a line break goes in. Returning
    /// true means that it was handled, and nothing is inserted.
    var onReturn: (() -> Bool)?

    /// The text the open script's file holds, as far as this controller knows.
    private var savedText: String?
    private var pendingSave: DispatchWorkItem?
    /// Set while this controller changes the text itself.
    private var isApplyingEdit = false

    /// An empty editor, with no script open.
    override init() {
        super.init()
        configureTextView()
        scrollAfterUndo()
        textView.completion = completion
        textView.onFixIndentation = { [weak self] in self?.fixIndentation() }
        setText("")
    }

    /// Opens the script `name`.
    convenience init(opening name: String) throws {
        let text = try ScriptLibrary.source(of: name)
        self.init()
        fileName = name
        completion.setFolder((name as NSString).deletingLastPathComponent)
        savedText = text
        setText(text)
    }

    /// Opens the script `name` with `text` in place of what its file holds.
    convenience init(opening name: String, text: String) {
        self.init()
        fileName = name
        completion.setFolder((name as NSString).deletingLastPathComponent)
        setText(text)
    }

    var text: String { textView.text }

    /// Puts `text` in place of all the text, with the caret after it, as an
    /// edit that can be undone. For use while editing.
    func replaceAll(with text: String) {
        completion.cancel()
        isApplyingEdit = true
        textView.replaceWithoutScrolling(NSRange(location: 0, length: (textView.text as NSString).length), withText: text)
        isApplyingEdit = false
        textView.selectedRange = NSRange(location: text.utf16.count, length: 0)
        textView.scrollToCaret()
    }

    private func setText(_ text: String) {
        textView.setState(TextViewState(text: text, theme: LuaTheme(), language: .luaEditor))
        completion.reset()
        blockMarkers.textDidChange()
    }

    /// Writes the open script to its file, if its text has changed.
    func save() {
        pendingSave?.cancel()
        pendingSave = nil
        let text = textView.text
        guard let fileName, text != savedText, let url = ScriptLibrary.url(for: fileName) else { return }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            savedText = text
            HomeWidgets.shareScripts()
        } catch {
            // The next save tries again.
        }
    }

    /// Saves the script and closes it. Nothing is written after this, so the
    /// script can be renamed or deleted without autosave bringing it back.
    func close() {
        endEditing()
        save()
        fileName = nil
        // The editor's view sets these, and they hold on to this controller.
        onBeginEditing = nil
        onEndEditing = nil
        completion.onShowCatalog = nil
        completion.onShowDocumentation = nil
    }

    /// Selects a line, counted from 1.
    func showLine(_ line: Int) {
        guard let range = Self.range(ofLine: line, in: textView.text) else { return }
        textView.becomeFirstResponder()
        // Runestone's goToLine(_:select:) moves the selection without telling
        // UIKit, so the caret stays drawn where it was. Setting the selection
        // through the public property updates it, once the text view has
        // finished becoming first responder.
        DispatchQueue.main.async { [textView] in
            textView.selectedRange = range
            textView.scrollRangeToVisible(range)
        }
    }

    /// The range of a line, counted from 1, without its line break.
    nonisolated static func range(ofLine line: Int, in text: String) -> NSRange? {
        let string = text as NSString
        var start = 0
        for _ in 1..<max(line, 1) {
            let found = string.range(of: "\n", range: NSRange(location: start, length: string.length - start))
            guard found.location != NSNotFound else { return nil }
            start = found.upperBound
        }
        let rest = NSRange(location: start, length: string.length - start)
        let end = string.range(of: "\n", range: rest).location
        return NSRange(location: start, length: (end == NSNotFound ? string.length : end) - start)
    }

    /// Inserts a catalog entry at the caret, or in place of the word
    /// there, and selects its first placeholder.
    func insert(_ entry: Entry, signatureIndex: Int = 0, replacingWord: Bool) {
        textView.becomeFirstResponder()
        DispatchQueue.main.async { [completion] in
            completion.insert(entry: entry, signatureIndex: signatureIndex, replacingWord: replacingWord)
        }
    }

    /// Inserts a help example as code without executing it.
    func insertExample(_ code: String, replacingWord: Bool) {
        textView.becomeFirstResponder()
        DispatchQueue.main.async { [completion] in
            completion.insertExample(code, replacingWord: replacingWord)
        }
    }

    /// Re-indents the whole file from its block structure, as one step that
    /// can be undone. The caret stays on its line, beside the same text.
    func fixIndentation() {
        let old = textView.text
        let new = LuaReindenter.reindent(old, indentWidth: LuaIndenter.indentWidth)
        guard new != old else { return }
        let oldString = old as NSString
        let newString = new as NSString
        let caret = min(textView.selectedRange.location, oldString.length)
        let line = oldString.substring(to: caret).components(separatedBy: "\n").count
        var newCaret: Int?
        if let oldLine = Self.range(ofLine: line, in: old), let newLine = Self.range(ofLine: line, in: new) {
            let oldIndent = Self.indentLength(of: oldString.substring(with: oldLine))
            let newIndent = Self.indentLength(of: newString.substring(with: newLine))
            let column = max(0, caret - oldLine.location - oldIndent) + newIndent
            newCaret = newLine.location + min(column, newLine.length)
        }
        let whole = NSRange(location: 0, length: oldString.length)
        textView.replaceText(in: BatchReplaceSet(replacements: [.init(range: whole, text: new)]))
        if let newCaret {
            textView.selectedRange = NSRange(location: newCaret, length: 0)
        }
    }

    private nonisolated static func indentLength(of line: String) -> Int {
        (line as NSString).length - line.drop(while: { $0 == " " || $0 == "\t" }).utf16.count
    }

    func endEditing() {
        textView.resignFirstResponder()
    }

    private func configureTextView() {
        textView.backgroundColor = .systemBackground
        textView.editorDelegate = self
        textView.showLineNumbers = true
        textView.lineSelectionDisplayType = .line
        textView.isLineWrappingEnabled = true
        textView.indentStrategy = .space(length: LuaIndenter.indentWidth)
        textView.characterPairs = [
            BracketPair(leading: "(", trailing: ")"),
            BracketPair(leading: "[", trailing: "]"),
            BracketPair(leading: "{", trailing: "}"),
            BracketPair(leading: "\"", trailing: "\""),
            BracketPair(leading: "'", trailing: "'"),
        ]
        textView.autocorrectionType = .no
        textView.autocapitalizationType = .none
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.spellCheckingType = .no
        textView.keyboardType = .asciiCapable
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.contentInsetAdjustmentBehavior = .always
        textView.textContainerInset = UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 8)
        textView.gutterLeadingPadding = 6
        textView.gutterTrailingPadding = 6
        textView.isFindInteractionEnabled = true
        textView.inputAccessoryView = accessory
    }

    /// Whether inserting `text`, as by pasting, can put the caret on a line
    /// that is not laid out as far as the caret. Runestone's automatic scroll
    /// must not measure it then (see `replaceWithoutScrolling`).
    private nonisolated static func needsLayoutBeforeScrolling(_ text: String) -> Bool {
        text.utf16.count > 40 || text.contains(where: \.isNewline)
    }

    /// Undo and redo can also put back long text, without asking the
    /// delegate first: scroll after them instead of during them.
    private func scrollAfterUndo() {
        let center = NotificationCenter.default
        for name in [Notification.Name.NSUndoManagerWillUndoChange, .NSUndoManagerWillRedoChange] {
            center.addObserver(self, selector: #selector(willUndo), name: name, object: nil)
        }
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            center.addObserver(self, selector: #selector(didUndo), name: name, object: nil)
        }
    }

    @objc private func willUndo(_ notification: Notification) {
        guard notification.object as? UndoManager === textView.undoManager else { return }
        textView.isAutomaticScrollEnabled = false
    }

    @objc private func didUndo(_ notification: Notification) {
        guard notification.object as? UndoManager === textView.undoManager else { return }
        textView.isAutomaticScrollEnabled = true
        textView.scrollToCaret()
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        guard fileName != nil else { return }
        let work = DispatchWorkItem { [weak self] in self?.save() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    nonisolated static let sampleProgram = """
    -- Welcome! Tap Run to run this program.

    local function fibonacci(n)
      if n < 2 then
        return n
      end
      return fibonacci(n - 1) + fibonacci(n - 2)
    end

    for i = 1, 10 do
      print(i, fibonacci(i))
    end

    local fruit = { "apple", "banana", "cherry" }
    print(table.concat(fruit, ", "))

    """
}

private struct BracketPair: CharacterPair {
    let leading: String
    let trailing: String
}

// Runestone calls its delegate on the main thread.
extension EditorController: TextViewDelegate {
    nonisolated func textViewDidChange(_ textView: TextView) {
        MainActor.assumeIsolated {
            completion.textDidChange()
            blockMarkers.textDidChange()
            // The keyboard measures the caret as soon as the change is over,
            // which needs its line laid out just as scrolling does.
            if !textView.isAutomaticScrollEnabled { textView.scrollToCaret() }
            scheduleSave()
            onTextChange?()
        }
    }

    nonisolated func textViewDidChangeSelection(_ textView: TextView) {
        MainActor.assumeIsolated {
            let selection = textView.selectedRange
            if selection.length > 0, selection.length == (textView.text as NSString).length {
                // Select All: the keyboard asks about the end of the text,
                // so lay the lines out that far without moving the view.
                textView.layOutLines(to: selection.upperBound)
            }
            completion.selectionDidChange()
            blockMarkers.selectionDidChange()
        }
    }

    nonisolated func textViewDidBeginEditing(_ textView: TextView) {
        MainActor.assumeIsolated { onBeginEditing?() }
    }

    nonisolated func textViewDidEndEditing(_ textView: TextView) {
        MainActor.assumeIsolated { onEndEditing?() }
    }

    nonisolated func textView(_ textView: TextView, shouldChangeTextIn range: NSRange,
                              replacementText text: String) -> Bool {
        MainActor.assumeIsolated {
            if let answer = completion.shouldChange(range, replacementText: text) { return answer }
            guard !isApplyingEdit else { return true }
            guard text == "\n" else {
                guard Self.needsLayoutBeforeScrolling(text) else { return true }
                isApplyingEdit = true
                textView.replaceWithoutScrolling(range, withText: text)
                isApplyingEdit = false
                textView.selectedRange = NSRange(location: range.location + text.utf16.count, length: 0)
                textView.scrollToCaret()
                return false
            }
            if onReturn?() == true { return false }
            let edit = LuaIndenter.lineBreak(in: textView.text, selection: range)
            isApplyingEdit = true
            textView.replaceWithoutScrolling(edit.range, withText: edit.text)
            isApplyingEdit = false
            textView.selectedRange = NSRange(location: edit.caretLocation, length: 0)
            textView.scrollRangeToVisible(textView.selectedRange)
            return false
        }
    }
}

/// Shows an `EditorController`'s text view in SwiftUI.
struct CodeEditorView: UIViewRepresentable {
    let controller: EditorController

    func makeUIView(context: Context) -> TextView {
        controller.textView
    }

    func updateUIView(_ uiView: TextView, context: Context) {}
}
