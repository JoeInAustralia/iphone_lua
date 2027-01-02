import Foundation
import LuaCompletion
import LuaMetadata
import Runestone
import UIKit

/// Connects the completion engine to the editor: keeps the completion bar
/// up to date, inserts completions and templates, and moves between their
/// placeholders.
@MainActor
final class CompletionController {
    /// The Lua language and standard library descriptions.
    static let catalog: Catalog = (try? Catalog.standard()) ?? Catalog(libraries: [])

    /// Asks for the catalog. `query` is the word at the caret, when the
    /// catalog should replace it.
    var onShowCatalog: ((_ query: String?) -> Void)?
    /// Asks for the documentation of a catalog entry.
    var onShowDocumentation: ((_ entryName: String) -> Void)?

    /// Code that comes before the text, whose names can be completed too.
    var earlierCode: (() -> String)?

    private weak var textView: TextView?
    private weak var accessory: KeyboardAccessoryView?
    private var engine: CompletionEngine
    private var navigator = SnippetNavigator()
    private var lastText: [UInt16] = []
    /// Set while this controller changes the text itself.
    private(set) var isApplyingEdit = false
    private var refreshScheduled = false

    private enum Mode {
        case none
        /// Completing the word in the context's replacement range.
        case completions(CompletionContext)
        /// Offering values for the selected placeholder.
        case arguments(Range<Int>)
    }
    private var mode = Mode.none
    private var items: [CompletionItem] = []

    init(textView: TextView, accessory: KeyboardAccessoryView) {
        self.textView = textView
        self.accessory = accessory
        engine = CompletionEngine(catalog: Self.catalog, modules: DocumentsModules())
        accessory.completionBar.onSelect = { [weak self] item in self?.accept(item) }
        accessory.completionBar.onShowDocumentation = { [weak self] item in
            if let name = item.entryName { self?.onShowDocumentation?(name) }
        }
        accessory.onAction = { [weak self] action in
            switch action {
            case .previousPlaceholder: self?.previousPlaceholder()
            case .nextPlaceholder: self?.nextPlaceholder()
            case .catalog: self?.showCatalog()
            }
        }
    }

    /// The folder of the open script, whose modules `require` finds first.
    func setFolder(_ folder: String) {
        engine.modules = DocumentsModules(scriptFolder: folder)
    }

    /// Call after the whole text is replaced.
    func reset() {
        navigator.cancel()
        lastText = Array((textView?.text ?? "").utf16)
        updatePlaceholderKeys()
        scheduleRefresh()
    }

    // MARK: Editor events

    func textDidChange() {
        guard let textView else { return }
        let text = Array(textView.text.utf16)
        if navigator.isActive,
           let change = LuaCompletion.TextChange.between(lastText, text, caret: textView.selectedRange.location) {
            navigator.update(replacing: change.range, length: change.length)
            updatePlaceholderKeys()
        }
        lastText = text
        scheduleRefresh()
    }

    func selectionDidChange() {
        scheduleRefresh()
    }

    /// Handles a change the user is about to make. Returns the answer for
    /// the text view's delegate, or nil to leave it to others.
    func shouldChange(_ range: NSRange, replacementText text: String) -> Bool? {
        guard !isApplyingEdit, let textView else { return nil }
        if text == "\t" {
            return handleTab() ? false : nil
        }
        let edited = range.location..<(range.location + range.length)
        if let field = navigator.currentField,
           let edits = navigator.linkedEdits(replacing: edited, with: text) {
            // Typing in a placeholder that appears more than once: make the
            // same change in each copy.
            let primary = field.ranges[0]
            let offset = range.location - primary.lowerBound
            isApplyingEdit = true
            for edit in edits {
                textView.replaceWithoutScrolling(NSRange(location: edit.range.lowerBound, length: edit.range.count), withText: edit.text)
            }
            isApplyingEdit = false
            if let updated = navigator.currentField?.ranges.first {
                let caret = updated.lowerBound + offset + text.utf16.count
                textView.selectedRange = NSRange(location: caret, length: 0)
            }
            return false
        }
        return nil
    }

    /// Tab: the next placeholder, else the highlighted completion. Returns
    /// false when Tab should insert itself.
    @discardableResult
    func handleTab() -> Bool {
        if navigator.isActive {
            nextPlaceholder()
            return true
        }
        if case .completions(let context) = mode, !context.prefix.isEmpty, let first = items.first {
            accept(first)
            return true
        }
        return false
    }

    /// Escape: stop navigating placeholders.
    func cancel() {
        navigator.cancel()
        updatePlaceholderKeys()
        scheduleRefresh()
    }

    // MARK: Placeholders

    func nextPlaceholder() {
        guard let range = navigator.next() else { return }
        select(range)
        updatePlaceholderKeys()
        scheduleRefresh()
    }

    func previousPlaceholder() {
        guard let range = navigator.previous() else { return }
        select(range)
        updatePlaceholderKeys()
        scheduleRefresh()
    }

    private func select(_ range: Range<Int>) {
        guard let textView else { return }
        let selection = NSRange(location: range.lowerBound, length: range.count)
        textView.selectedRange = selection
        textView.scrollRangeToVisible(selection)
    }

    private func updatePlaceholderKeys() {
        accessory?.setPlaceholderNavigation(previous: navigator.hasPrevious, next: navigator.isActive)
        updatePlaceholderHighlights()
    }

    /// Whether the text view's highlighted ranges are this controller's,
    /// so that find and replace keeps its own.
    private var isHighlightingPlaceholders = false

    /// Tints the placeholders still to be filled in.
    private func updatePlaceholderHighlights() {
        guard let textView else { return }
        guard navigator.isActive else {
            if isHighlightingPlaceholders {
                textView.highlightedRanges = []
                isHighlightingPlaceholders = false
            }
            return
        }
        let color = UIColor.tintColor.withAlphaComponent(0.16)
        textView.highlightedRanges = navigator.sessions.flatMap { session in
            session.fields.filter { $0.index != 0 && !$0.isRemoved }.flatMap(\.ranges)
        }
        .filter { !$0.isEmpty }
        .map { HighlightedRange(range: NSRange(location: $0.lowerBound, length: $0.count), color: color, cornerRadius: 3) }
        isHighlightingPlaceholders = true
    }

    // MARK: Inserting

    /// Inserts a completion from the bar.
    func accept(_ item: CompletionItem) {
        guard let textView else { return }
        let range: Range<Int>
        switch mode {
        case .arguments(let field):
            range = field
        case .completions(let context):
            range = context.replacement
        case .none:
            let selection = textView.selectedRange
            range = selection.location..<(selection.location + selection.length)
        }
        insert(snippet: item.snippet, parameters: item.parameters, over: range)
    }

    /// Inserts a catalog entry at the caret, or in place of the word at
    /// the caret when `replacingWord` is set.
    func insert(entry: Entry, signatureIndex: Int = 0, replacingWord: Bool) {
        guard let range = insertionRange(replacingWord: replacingWord) else { return }
        var parameters: [Int: Parameter] = [:]
        if (entry.snippet == nil || signatureIndex != 0), entry.signatures.indices.contains(signatureIndex) {
            let signature = entry.signatures[signatureIndex]
            parameters = signature.parameterStops().mapValues { signature.parameters[$0] }
        }
        insert(snippet: entry.snippet(signature: signatureIndex), parameters: parameters, over: range)
    }

    /// An example is literal Lua, not an LSP snippet. Keep dollar signs,
    /// backslashes and even the whitespace inside multiline strings intact.
    func insertExample(_ code: String, replacingWord: Bool) {
        guard let range = insertionRange(replacingWord: replacingWord) else { return }
        insert(snippet: Snippet.escape(code), parameters: [:], over: range, indent: false)
    }

    private func insertionRange(replacingWord: Bool) -> Range<Int>? {
        guard let textView else { return nil }
        let selection = textView.selectedRange
        if replacingWord, selection.length == 0 {
            let context = engine.complete(text: textView.text, cursor: selection.location).context
            if case .identifier = context.position { return context.replacement }
        }
        return selection.location..<(selection.location + selection.length)
    }

    private func insert(snippet text: String, parameters: [Int: Parameter], over range: Range<Int>, indent: Bool = true) {
        guard let textView else { return }
        let snippet = (try? Snippet(parsing: text)) ?? Snippet(elements: [.text(text)])
        let raw = snippet.expand()
        let expansion = indent ? raw.indented(by: indentation(at: range.lowerBound), unit: "  ") : raw
        isApplyingEdit = true
        textView.replaceWithoutScrolling(NSRange(location: range.lowerBound, length: range.count), withText: expansion.text)
        isApplyingEdit = false
        // The text view has reported the change, so the snippets already
        // being navigated have moved; this one goes inside them.
        lastText = Array(textView.text.utf16)
        if let session = SnippetSession(expansion: expansion, at: range.lowerBound, parameters: parameters) {
            select(navigator.begin(session))
        } else {
            let end = range.lowerBound + (expansion.stops.last?.ranges.first?.lowerBound ?? expansion.text.utf16.count)
            select(end..<end)
        }
        updatePlaceholderKeys()
        scheduleRefresh()
    }

    /// The indentation of the line holding `offset`.
    private func indentation(at offset: Int) -> String {
        var start = min(offset, lastText.count)
        while start > 0 && lastText[start - 1] != 0x0A { start -= 1 }
        var end = start
        while end < lastText.count && (lastText[end] == 0x20 || lastText[end] == 0x09) { end += 1 }
        return String(decoding: lastText[start..<end], as: UTF16.self)
    }

    private func showCatalog() {
        if case .completions(let context) = mode, !context.prefix.isEmpty {
            onShowCatalog?(context.prefix)
        } else {
            onShowCatalog?(nil)
        }
    }

    // MARK: Completion bar

    private func scheduleRefresh() {
        guard !refreshScheduled else { return }
        refreshScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.refreshScheduled = false
            self?.refresh()
        }
    }

    private func refresh() {
        guard let textView, let bar = accessory?.completionBar else { return }
        let selection = textView.selectedRange
        var caption: String?

        if let field = navigator.currentField, let primary = field.ranges.first {
            let caretInField = selection.location >= primary.lowerBound && selection.upperBound <= primary.upperBound
            if caretInField, let parameter = field.parameter {
                caption = CompletionEngine.hint(for: parameter)
            }
            if selection.location == primary.lowerBound && selection.length == primary.count && field.index != 0 {
                mode = .arguments(primary)
                items = engine.argumentSuggestions(for: field, text: textView.text, cursor: primary.lowerBound)
                bar.show(items, caption: caption ?? "Type to fill in the placeholder. Tab moves to the next one.",
                         highlightFirst: false)
                return
            }
        }
        guard selection.length == 0 else {
            mode = .none
            items = []
            bar.show([], caption: caption, highlightFirst: false)
            return
        }
        let result = engine.complete(text: textView.text, cursor: selection.location, explicit: true,
                                     after: earlierCode?() ?? "")
        mode = .completions(result.context)
        items = result.items
        if caption == nil, let first = items.first {
            caption = [first.detail, first.summary].compactMap { $0 }.joined(separator: "  —  ")
        }
        bar.show(items, caption: caption, highlightFirst: !result.context.prefix.isEmpty)
    }
}

/// The user's other Lua files, which `require` can load.
private struct DocumentsModules: ModuleSource {
    /// The path of the open script's folder, or "" for none.
    var scriptFolder = ""

    /// Where `require` looks, in this order.
    private var folders: [URL] {
        let main = URL.documentsDirectory
        return scriptFolder.isEmpty ? [main] : [main.appending(path: scriptFolder), main]
    }

    var moduleNames: [String] {
        let files = folders.flatMap {
            (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? []
        }
        return Set(files.filter { $0.pathExtension == "lua" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .filter { $0 != "main" })
            .sorted()
    }

    func source(ofModule name: String) -> String? {
        let path = name.replacingOccurrences(of: ".", with: "/") + ".lua"
        return folders.lazy.compactMap { try? String(contentsOf: $0.appending(path: path), encoding: .utf8) }.first
    }
}

extension TextView {
    /// Replaces text without Runestone's automatic scroll to the caret.
    ///
    /// That scroll measures the caret before the edited line is laid out
    /// again. When the text view has not been laid out recently, as after
    /// the catalog sheet closes, the measurement asks for a location past
    /// the line's old layout, which stops debug builds with a fatal error in
    /// `RedBlackTree.node(containingLocation:)`. The same happens when long
    /// text is pasted and the caret's line is only laid out as far as the
    /// bottom of the screen. Callers scroll afterwards with
    /// `scrollRangeToVisible(_:)`, which lays the lines out first.
    func replaceWithoutScrolling(_ range: NSRange, withText text: String) {
        let wasEnabled = isAutomaticScrollEnabled
        isAutomaticScrollEnabled = false
        defer { isAutomaticScrollEnabled = wasEnabled }
        replace(range, withText: text)
    }

    /// Lays out the lines up to `location`, leaving the view where it is.
    /// Runestone only offers this as part of scrolling.
    func layOutLines(to location: Int) {
        let offset = contentOffset
        scrollRangeToVisible(NSRange(location: location, length: 0))
        contentOffset = offset
    }

    /// Scrolls to the caret, or the end of the selection, however far away.
    func scrollToCaret() {
        let caret = NSRange(location: selectedRange.upperBound, length: 0)
        scrollRangeToVisible(caret)
        // Laying out the lines on the way can change the height of the
        // content, which limits how far the first scroll goes.
        layoutIfNeeded()
        scrollRangeToVisible(caret)
    }
}

/// The editor's text view, with keyboard shortcuts for completion.
final class LuaTextView: TextView {
    weak var completion: CompletionController?
    weak var blockMarkers: BlockMarkersController?
    /// Set when this is the console prompt's text view.
    weak var prompt: ConsolePrompt?
    var onFixIndentation: (() -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        // Scrolling lays the view out again: keep the markers over the
        // visible text.
        blockMarkers?.layoutMarkers()
        prompt?.contentHeightDidChange(contentSize.height)
    }

    override var keyCommands: [UIKeyCommand]? {
        let tab = UIKeyCommand(input: "\t", modifierFlags: [], action: #selector(tabPressed))
        tab.wantsPriorityOverSystemBehavior = true
        let shiftTab = UIKeyCommand(input: "\t", modifierFlags: .shift, action: #selector(shiftTabPressed))
        shiftTab.wantsPriorityOverSystemBehavior = true
        let escape = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(escapePressed))
        let catalog = UIKeyCommand(title: "Function Catalog", action: #selector(catalogPressed),
                                     input: " ", modifierFlags: .control)
        let reindent = UIKeyCommand(title: "Fix Indentation", action: #selector(fixIndentationPressed),
                                    input: "i", modifierFlags: .control)
        var commands = (super.keyCommands ?? []) + [tab, shiftTab, escape, catalog, reindent]
        // Only while there is an entry to go to, so that the arrows still
        // move the caret otherwise.
        if prompt?.canRecall(.previous) == true {
            let up = UIKeyCommand(input: UIKeyCommand.inputUpArrow, modifierFlags: [], action: #selector(upPressed))
            up.wantsPriorityOverSystemBehavior = true
            commands.append(up)
        }
        if prompt?.canRecall(.next) == true {
            let down = UIKeyCommand(input: UIKeyCommand.inputDownArrow, modifierFlags: [], action: #selector(downPressed))
            down.wantsPriorityOverSystemBehavior = true
            commands.append(down)
        }
        return commands
    }

    @objc private func upPressed() {
        prompt?.recall(.previous)
    }

    @objc private func downPressed() {
        prompt?.recall(.next)
    }

    @objc private func tabPressed() {
        if completion?.handleTab() != true { insertText("\t") }
    }

    @objc private func shiftTabPressed() {
        completion?.previousPlaceholder()
    }

    @objc private func escapePressed() {
        completion?.cancel()
    }

    @objc private func fixIndentationPressed() {
        onFixIndentation?()
    }

    @objc private func catalogPressed() {
        completion?.onShowCatalog?(nil)
    }
}
