import Foundation
import LuaMetadata

/// One choice in a completion list.
public struct CompletionItem: Hashable, Sendable, Identifiable {
    public enum Kind: String, Hashable, Sendable {
        case keyword, template, function, method, value, library, variable, parameter, field, module, suggestion
    }

    public var id: String { kind.rawValue + ":" + label + ":" + (entryName ?? "") }
    /// What the list shows: `find`, `print`, `for`.
    public var label: String
    public var kind: Kind
    /// A signature, type or template outline: `string.find(s, pattern [, init [, plain]]) → integer?, integer?`.
    public var detail: String?
    /// One short sentence.
    public var summary: String?
    /// What is inserted in place of the context's replacement range, as an LSP snippet.
    public var snippet: String
    /// The catalogue entry it comes from, for documentation.
    public var entryName: String?
    /// The parameter each of the snippet's placeholders stands for, by tabstop number.
    public var parameters: [Int: Parameter]
    /// Higher comes first.
    public var score: Int

    public init(label: String, kind: Kind, detail: String? = nil, summary: String? = nil, snippet: String,
                entryName: String? = nil, parameters: [Int: Parameter] = [:], score: Int = 0) {
        self.label = label
        self.kind = kind
        self.detail = detail
        self.summary = summary
        self.snippet = snippet
        self.entryName = entryName
        self.parameters = parameters
        self.score = score
    }
}

public struct CompletionResult: Sendable {
    public var context: CompletionContext
    public var items: [CompletionItem]
}

/// Lua modules that `require` can find, other than the bundled libraries:
/// the user's own files.
public protocol ModuleSource: Sendable {
    var moduleNames: [String] { get }
    func source(ofModule name: String) -> String?
}

/// Builds completion lists from the catalogue and the document. Knows
/// nothing about any user interface.
public struct CompletionEngine: Sendable {
    public let catalog: Catalog
    public var modules: ModuleSource?
    /// The most items a list holds.
    public var limit = 60

    private let globals: [Entry]
    private let libraryNames: [String: LibraryDescription]

    public init(catalog: Catalog, modules: ModuleSource? = nil) {
        self.catalog = catalog
        self.modules = modules
        globals = catalog.entries.filter {
            $0.unavailable == nil && $0.owner == nil && ($0.kind == .function || $0.kind == .value)
        }
        var libraries: [String: LibraryDescription] = [:]
        for library in catalog.libraries where library.origin != .language && library.name != "_G" {
            libraries[library.name] = library
        }
        libraryNames = libraries
    }

    /// The completions at `cursor`, a UTF-16 offset in `text`.
    ///
    /// - Parameter explicit: The user asked for completions; with an empty
    ///   prefix every candidate is listed. Otherwise an empty prefix gives
    ///   items only after `.` or `:` and in `require` strings.
    public func complete(text: String, cursor: Int, explicit: Bool = false) -> CompletionResult {
        complete(text: text, cursor: cursor, explicit: explicit, after: "")
    }

    /// Completes text that follows `earlier` code, as a console entry does.
    /// Names that `earlier` declares are offered too. Offsets in the result
    /// count from the start of `text`.
    public func complete(text: String, cursor: Int, explicit: Bool = false, after earlier: String) -> CompletionResult {
        guard !earlier.isEmpty else { return completeDocument(text: text, cursor: cursor, explicit: explicit) }
        let prefix = earlier + "\n"
        let offset = prefix.utf16.count
        let cursor = min(max(0, cursor), text.utf16.count)
        var result = completeDocument(text: prefix + text, cursor: offset + cursor, explicit: explicit)
        let range = result.context.replacement
        // Never reaches back before the text, even when `earlier` ends in
        // an unfinished string.
        result.context.replacement = max(0, range.lowerBound - offset)..<max(0, range.upperBound - offset)
        return result
    }

    private func completeDocument(text: String, cursor: Int, explicit: Bool) -> CompletionResult {
        let source = Array(text.utf16)
        let cursor = min(max(0, cursor), source.count)
        let tokens = LuaLexer.tokens(in: source)
        let context = CompletionContext.at(cursor, tokens: tokens, source: source)
        var result = CompletionResult(context: context, items: [])

        let candidates: [CompletionItem]
        switch context.position {
        case .none:
            return result
        case .declaration(let after):
            guard after == "local" else { return result }
            candidates = catalog.entries.filter { $0.kind == .keyword && $0.name == "function" }.map(keywordItem)
        case .moduleName:
            candidates = (modules?.moduleNames ?? []).map {
                CompletionItem(label: $0, kind: .module, summary: "Module", snippet: Snippet.escape($0))
            }
        case .identifier:
            guard explicit || !context.prefix.isEmpty else { return result }
            let index = DocumentIndex(tokens: tokens, source: source)
            let inference = TypeInference(tokens: tokens, index: index, catalog: catalog)
            let arguments = context.call.map { argumentCandidates(for: $0, inference: inference) } ?? []
            candidates = arguments + identifierCandidates(context: context, index: index, cursor: cursor)
        case .member(let receiver, let colon):
            let index = DocumentIndex(tokens: tokens, source: source)
            let inference = TypeInference(tokens: tokens, index: index, catalog: catalog)
            candidates = memberCandidates(receiver: receiver, colon: colon, index: index, cursor: cursor)
                + valueCandidates(inference.receiver(before: context.replacement.lowerBound), colon: colon, inference: inference)
        }
        result.items = rank(candidates, prefix: context.prefix)
        return result
    }

    // MARK: Candidates

    private func identifierCandidates(context: CompletionContext, index: DocumentIndex, cursor: Int) -> [CompletionItem] {
        var items: [CompletionItem] = []
        for entry in catalog.entries where entry.unavailable == nil {
            switch entry.kind {
            case .keyword:
                var item = keywordItem(entry)
                item.score += context.atLineStart ? 15 : 5
                items.append(item)
            case .template:
                var item = templateItem(entry)
                // Statements belong at the start of a line; an anonymous
                // function or a table belongs in an expression.
                let isExpression = entry.trigger == "{" || entry.name == "anonymous-function"
                item.score += context.atLineStart != isExpression ? 25 : -5
                items.append(item)
            default:
                break
            }
        }
        items += globals.map { catalogItem($0, label: $0.name, score: 10) }
        items += libraryNames.values.map {
            CompletionItem(label: $0.name, kind: .library, detail: "library", summary: $0.summary,
                           snippet: Snippet.escape($0.name), score: 10)
        }
        for symbol in index.visibleSymbols(at: cursor) where symbol.declaration != context.replacement.lowerBound {
            items.append(symbolItem(symbol))
        }
        return items
    }

    private func memberCandidates(receiver: CompletionContext.Receiver, colon: Bool,
                                  index: DocumentIndex, cursor: Int) -> [CompletionItem] {
        switch receiver {
        case .unknown, .string:
            return []
        case .path(let path):
            let targets = resolve(path, index: index, cursor: cursor, depth: 0)
            var items: [CompletionItem] = []
            var seen = Set<String>()
            for target in targets {
                for item in memberItems(of: target, colon: colon) where seen.insert(item.label).inserted {
                    items.append(item)
                }
            }
            return items
        }
    }

    /// The fields or the methods of a value whose type is known.
    private func valueCandidates(_ value: TypeInference.Value?, colon: Bool, inference: TypeInference) -> [CompletionItem] {
        guard let value else { return [] }
        if colon {
            return value.typeNames.flatMap { name in
                name == "string" ? stringMethodItems()
                    : catalog.members(of: name).filter { $0.kind == .method && $0.unavailable == nil }.map {
                        catalogItem($0, label: $0.shortName, score: 10)
                    }
            }
        }
        var seen = Set<String>()
        let fields = inference.fields(of: value).filter { seen.insert($0.name).inserted }
        return fields.enumerated().map { n, field in
            CompletionItem(label: field.name, kind: .field,
                           detail: field.name + ": " + field.type + (field.optional ? " (can be missing)" : ""),
                           summary: field.description, snippet: Snippet.escape(field.name),
                           // In the order they are described.
                           score: max(29 - n, 5))
        }
    }

    /// What a dotted path can stand for.
    enum Target {
        case library(String)
        case fields(DocumentIndex, String)
    }

    func resolve(_ path: [String], index: DocumentIndex, cursor: Int, depth: Int) -> [Target] {
        guard let first = path.first, depth < 8 else { return [] }
        var targets: [Target] = [.fields(index, path.joined(separator: "."))]
        if let symbol = index.symbol(named: first, at: cursor) {
            let rest = Array(path.dropFirst())
            let value = symbol.value
            if let alias = value.alias, alias != first {
                targets += resolve(alias.split(separator: ".").map(String.init) + rest, index: index,
                                   cursor: cursor, depth: depth + 1)
            }
            if let module = value.module {
                if libraryNames[module] != nil && rest.isEmpty {
                    targets.append(.library(module))
                } else if let source = modules?.source(ofModule: module) {
                    let moduleIndex = DocumentIndex(text: source)
                    if let exported = moduleIndex.returnedName {
                        targets.append(.fields(moduleIndex, ([exported] + rest).joined(separator: ".")))
                    }
                }
            }
            if symbol.isLocal { return targets }
        }
        if path.count == 1 && libraryNames[first] != nil {
            targets.append(.library(first))
        }
        return targets
    }

    private func memberItems(of target: Target, colon: Bool) -> [CompletionItem] {
        switch target {
        case .library(let name):
            guard !colon else { return [] }
            return catalog.members(of: name).filter { $0.unavailable == nil }.map {
                catalogItem($0, label: $0.shortName, score: 10)
            }
        case .fields(let index, let owner):
            return index.fields(of: owner).map { fieldItem($0, colon: colon) }
        }
    }

    private func stringMethodItems() -> [CompletionItem] {
        catalog.stringMethods.filter { $0.unavailable == nil }.map {
            catalogItem($0, label: $0.shortName, dropFirstParameter: true, score: 10)
        }
    }

    // MARK: Items

    func keywordItem(_ entry: Entry) -> CompletionItem {
        CompletionItem(label: entry.name, kind: .keyword, detail: "keyword", summary: entry.summary,
                       snippet: entry.snippet(), entryName: entry.name)
    }

    func templateItem(_ entry: Entry) -> CompletionItem {
        let snippet = entry.snippet()
        return CompletionItem(label: entry.trigger ?? entry.name, kind: .template,
                              detail: Self.outline(of: snippet), summary: entry.summary,
                              snippet: snippet, entryName: entry.name)
    }

    /// A catalogue function, method or value. `label` is what is typed:
    /// the full name for a global, the short name after `.` or `:`.
    func catalogItem(_ entry: Entry, label: String, dropFirstParameter: Bool = false, score: Int = 0) -> CompletionItem {
        switch entry.kind {
        case .function, .method:
            guard var signature = entry.signatures.first else {
                return CompletionItem(label: label, kind: .function, summary: entry.summary,
                                      snippet: Snippet.escape(label) + "($0)", entryName: entry.name, score: score)
            }
            if dropFirstParameter { signature.parameters = Array(signature.parameters.dropFirst()) }
            let snippet: String
            if let own = entry.snippet, entry.name.hasSuffix(label), own.hasPrefix(entry.name) {
                // Without `ui.` when that is there already.
                snippet = String(own.dropFirst(entry.name.count - label.count))
            } else {
                snippet = Snippet.escape(label) + "(" + signature.argumentSnippet() + ")"
            }
            let stops = entry.snippet != nil ? [:] : signature.parameterStops()
            var detail = label + "(" + signature.parameterLabel + ")"
            if !signature.returns.isEmpty { detail += " → " + signature.returnLabel }
            return CompletionItem(label: label, kind: entry.kind == .method || dropFirstParameter ? .method : .function,
                                  detail: detail, summary: entry.summary, snippet: snippet, entryName: entry.name,
                                  parameters: stops.mapValues { signature.parameters[$0] }, score: score)
        default:
            return CompletionItem(label: label, kind: .value, detail: entry.type, summary: entry.summary,
                                  snippet: Snippet.escape(label), entryName: entry.name, score: score)
        }
    }

    func symbolItem(_ symbol: DocumentSymbol) -> CompletionItem {
        let kind: CompletionItem.Kind = symbol.kind == .parameter ? .parameter : .variable
        let bonus = symbol.isLocal ? 30 : 20
        let summary: String
        switch symbol.kind {
        case .local: summary = "Local variable"
        case .parameter: summary = "Parameter"
        case .loopVariable: summary = "Loop variable"
        case .global: summary = "Global variable"
        }
        if let signature = symbol.value.signature {
            return CompletionItem(label: symbol.name, kind: .function,
                                  detail: symbol.name + "(" + signature.parameterLabel + ")",
                                  summary: symbol.isLocal ? "Local function" : "Function",
                                  snippet: Snippet.escape(symbol.name) + "(" + signature.argumentSnippet() + ")",
                                  parameters: signature.parameterStops().mapValues { signature.parameters[$0] },
                                  score: bonus)
        }
        return CompletionItem(label: symbol.name, kind: kind, detail: symbol.value.type ?? symbol.value.alias,
                              summary: summary, snippet: Snippet.escape(symbol.name), score: bonus)
    }

    func fieldItem(_ field: DocumentField, colon: Bool) -> CompletionItem {
        guard var signature = field.value.signature else {
            return CompletionItem(label: field.name, kind: .field, detail: field.value.type,
                                  summary: "Field of \(field.owner)", snippet: Snippet.escape(field.name), score: 30)
        }
        // `t:f()` passes `t` as the first parameter of a function declared
        // with `.`; `t.m()` must pass `self` to a method declared with `:`.
        if colon && !field.isMethod { signature.parameters = Array(signature.parameters.dropFirst()) }
        if !colon && field.isMethod { signature.parameters.insert(Parameter(name: "self", type: "any"), at: 0) }
        return CompletionItem(label: field.name, kind: field.isMethod ? .method : .function,
                              detail: field.name + "(" + signature.parameterLabel + ")",
                              summary: (field.isMethod ? "Method of " : "Function in ") + field.owner,
                              snippet: Snippet.escape(field.name) + "(" + signature.argumentSnippet() + ")",
                              parameters: signature.parameterStops().mapValues { signature.parameters[$0] },
                              score: 30)
    }

    /// A one-line outline of a snippet: `for i = 1, n do … end`.
    public static func outline(of snippet: String) -> String {
        guard let parsed = try? Snippet(parsing: snippet) else { return snippet }
        let lines = parsed.plainText.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.joined(separator: " … ")
    }

    // MARK: Ranking

    func rank(_ candidates: [CompletionItem], prefix: String) -> [CompletionItem] {
        var best: [String: CompletionItem] = [:]
        for var item in candidates {
            guard let match = FuzzyMatch.score(item.label, query: prefix) else { continue }
            item.score += match
            let key = item.label + "\u{0}" + (item.kind == .template ? item.snippet : "")
            if let existing = best[key], existing.score >= item.score { continue }
            best[key] = item
        }
        return best.values.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            if $0.label.count != $1.label.count { return $0.label.count < $1.label.count }
            return ($0.label, $0.snippet) < ($1.label, $1.snippet)
        }.prefix(limit).map { $0 }
    }
}
