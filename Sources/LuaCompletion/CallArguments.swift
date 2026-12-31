import LuaMetadata

/// The call whose arguments are being written at the caret:
/// `files.write({"a.txt", |})`.
public struct CallArguments: Hashable, Sendable {
    /// What is called: `files.write`, or `write` of a method.
    public var receiver: CompletionContext.Receiver?
    public var name: String
    public var isMethod: Bool
    /// Which argument of the call the caret is in, from 0.
    public var index: Int
    /// Whether the caret is in a table that is that argument, rather than
    /// directly between the brackets.
    public var inTable: Bool
    /// The caret is where a new field, or a new argument, begins.
    public var atFieldStart: Bool
    /// For a caret after `name =`: that name.
    public var valueOf: String?
    /// The names that the table already has.
    public var names: Set<String>

    /// Finds the call around the token before the caret.
    static func around(_ previous: Int, in code: [LuaToken]) -> CallArguments? {
        guard previous >= 0, let open = opening(before: previous, in: code) else { return nil }
        var table: Int?
        var bracket = open.index
        var argument = open.commas
        if code[open.index].text == "{" {
            table = open.index
            argument = 0
            guard open.index > 0 else { return nil }
            let before = code[open.index - 1]
            if before.kind == .name {
                // `ui.label{...}`
                bracket = open.index
            } else if before.kind == .symbol && (before.text == "(" || before.text == ",") {
                guard let outer = opening(before: open.index - 1, in: code), code[outer.index].text == "(" else { return nil }
                bracket = outer.index
                argument = outer.commas
            } else {
                return nil
            }
        }
        guard bracket >= 1, code[bracket - 1].kind == .name else { return nil }
        // `function f(` declares; it does not call.
        var start = bracket - 1
        while start >= 2, code[start - 1].kind == .symbol, [".", ":"].contains(code[start - 1].text) { start -= 2 }
        if start >= 1, code[start - 1].kind == .keyword, code[start - 1].text == "function" { return nil }

        var call = CallArguments(receiver: nil, name: code[bracket - 1].text, isMethod: false, index: argument,
                                 inTable: table != nil, atFieldStart: false, valueOf: nil, names: [])
        if bracket >= 3, code[bracket - 2].kind == .symbol, [".", ":"].contains(code[bracket - 2].text) {
            call.receiver = CompletionContext.receiver(endingAt: bracket - 3, in: code)
            call.isMethod = code[bracket - 2].text == ":"
        }
        let last = code[previous]
        call.atFieldStart = last.kind == .symbol && ["{", "(", ",", ";"].contains(last.text)
        if let table {
            call.names = fieldNames(from: table, in: code)
            if last.kind == .symbol, last.text == "=", previous >= 2, code[previous - 1].kind == .name,
               code[previous - 2].kind == .symbol, ["{", ",", ";"].contains(code[previous - 2].text) {
                call.valueOf = code[previous - 1].text
            }
        }
        return call
    }

    /// The bracket or brace that is open at `index`, and the commas between.
    /// `nil` when a function or another block begins in between, whose
    /// statements are not arguments.
    private static func opening(before index: Int, in code: [LuaToken]) -> (index: Int, commas: Int)? {
        var depth = 0
        var blocks = 0
        var commas = 0
        var i = index
        while i >= 0 {
            let token = code[i]
            switch (token.kind, token.text) {
            case (.keyword, "end"), (.keyword, "until"):
                blocks += 1
            case (.keyword, "function"), (.keyword, "if"), (.keyword, "do"), (.keyword, "repeat"):
                if blocks == 0 { return nil }
                blocks -= 1
            case (.symbol, ")"), (.symbol, "}"), (.symbol, "]"):
                depth += 1
            case (.symbol, "("), (.symbol, "{"), (.symbol, "["):
                if depth == 0 { return blocks == 0 && token.text != "[" ? (i, commas) : nil }
                depth -= 1
            case (.symbol, ","), (.symbol, ";"):
                if depth == 0 && blocks == 0 { commas += 1 }
            default:
                break
            }
            i -= 1
        }
        return nil
    }

    /// The names in the table that opens at `index`, before and after the caret.
    private static func fieldNames(from index: Int, in code: [LuaToken]) -> Set<String> {
        var names: Set<String> = []
        var depth = 0
        var blocks = 0
        var i = index + 1
        while i < code.count {
            let token = code[i]
            switch (token.kind, token.text) {
            case (.keyword, "function"), (.keyword, "if"), (.keyword, "do"), (.keyword, "repeat"):
                blocks += 1
            case (.keyword, "end"), (.keyword, "until"):
                // More than were opened: the table is unfinished, and this
                // belongs to the code around it.
                if blocks == 0 { return names }
                blocks -= 1
            case (.symbol, "("), (.symbol, "{"), (.symbol, "["):
                depth += 1
            case (.symbol, ")"), (.symbol, "}"), (.symbol, "]"):
                if depth == 0 { return names }
                depth -= 1
            case (.symbol, "="):
                if depth == 0, blocks == 0, code[i - 1].kind == .name,
                   code[i - 2].kind == .symbol, ["{", ",", ";"].contains(code[i - 2].text) {
                    names.insert(code[i - 1].text)
                }
            default:
                break
            }
            i += 1
        }
        return names
    }
}

extension CompletionEngine {
    /// The function that is called, when the catalogue describes it.
    func entry(of call: CallArguments, index: DocumentIndex, cursor: Int) -> Entry? {
        guard let receiver = call.receiver else {
            return index.symbol(named: call.name, at: cursor) == nil ? catalog.entry(named: call.name) : nil
        }
        if case .path(let path) = receiver {
            for target in resolve(path, index: index, cursor: cursor, depth: 0) {
                switch target {
                case .library(let name) where !call.isMethod:
                    if let entry = catalog.entry(named: name + "." + call.name) { return entry }
                case .type(let name) where call.isMethod:
                    if let entry = catalog.entry(named: name + ":" + call.name) { return entry }
                default:
                    break
                }
            }
        }
        guard call.isMethod else { return nil }
        // A value of a type the scanner does not know: the name of the
        // method says enough when only one type has it.
        let methods = catalog.entries.filter { $0.kind == .method && $0.shortName == call.name }
        return methods.count == 1 ? methods[0] : nil
    }

    /// What a call at the caret can still be given by name, and the values
    /// that suit the argument whose `=` comes before the caret.
    func argumentCandidates(for call: CallArguments, index: DocumentIndex, cursor: Int) -> [CompletionItem] {
        guard let entry = entry(of: call, index: index, cursor: cursor),
              let signature = entry.signatures.first, let style = signature.arguments, style != .list,
              call.index == (style == .value ? 1 : 0) else { return [] }
        let parameters = catalog.parameters(of: signature, in: entry)
        if let name = call.valueOf {
            guard let parameter = parameters.first(where: { $0.name == name }) else { return [] }
            return values(for: parameter).map {
                var item = $0
                item.score = 60
                return item
            }
        }
        guard call.atFieldStart else { return [] }
        let named = Set(parameters.filter { call.names.contains($0.name) }.flatMap { [$0.name, $0.partOf ?? $0.name] })
        let shared = Set(catalog.sharedParameters(of: signature, in: entry).map(\.name))
        var score = 60 + parameters.count
        return parameters.compactMap { parameter in
            score -= 1
            guard !parameter.variadic, !(style == .value && parameter == parameters[0]),
                  !named.contains(parameter.name),
                  !(parameter.partOf.map(call.names.contains) ?? false) else { return nil }
            // The subject comes first and does without its name.
            if parameter.subject && style == .named { return nil }
            let (value, count) = parameter.valueSnippet()
            let field = parameter.name + " = " + value
            return CompletionItem(
                label: parameter.name, kind: .parameter,
                detail: parameter.name + ": " + parameter.type + (parameter.optional ? "" : " (needed)"),
                summary: parameter.description,
                snippet: call.inTable ? field : "{" + field + "}", entryName: entry.name,
                parameters: Dictionary(uniqueKeysWithValues: (1...count).map { ($0, parameter) }),
                score: score + (parameter.optional ? 0 : 20) - (shared.contains(parameter.name) ? 20 : 0))
        }
    }
}
