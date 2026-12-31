import LuaMetadata

extension CompletionEngine {
    /// Values to offer for a selected placeholder: its choices, the
    /// parameter's own suggestions, values that suit its type, and the
    /// variables in scope.
    public func argumentSuggestions(for field: SnippetSession.Field, text: String, cursor: Int) -> [CompletionItem] {
        var items: [CompletionItem] = []
        var seen = Set<String>()
        func add(_ item: CompletionItem) {
            if seen.insert(item.snippet).inserted { items.append(item) }
        }
        for choice in field.choices ?? [] {
            add(CompletionItem(label: choice, kind: .suggestion, snippet: Snippet.escape(choice)))
        }
        if let parameter = field.parameter {
            for item in values(for: parameter) { add(item) }
        }
        let index = DocumentIndex(text: text)
        let symbols = index.visibleSymbols(at: cursor).filter { $0.isLocal }.reversed()
        for symbol in symbols {
            add(symbolItem(symbol))
        }
        return items
    }

    /// The parameter's own suggestions, and values that suit its type.
    func values(for parameter: Parameter) -> [CompletionItem] {
        var items: [CompletionItem] = []
        for suggestion in parameter.suggestions {
            items.append(CompletionItem(label: suggestion.label ?? Self.outline(of: suggestion.insert), kind: .suggestion,
                               summary: suggestion.description, snippet: suggestion.insert))
        }
        let names = (try? TypeExpression(parsing: parameter.type))?.names ?? []
        if names.contains("boolean") {
            items.append(CompletionItem(label: "true", kind: .keyword, snippet: "true"))
            items.append(CompletionItem(label: "false", kind: .keyword, snippet: "false"))
        }
        if names.contains("function"), let template = catalog.entry(named: "anonymous-function") {
            items.append(CompletionItem(label: "function() … end", kind: .template, summary: template.summary,
                               snippet: template.snippet(), entryName: template.name))
        }
        if !names.isDisjoint(with: ["point", "size", "rectangle"]) {
            let shape = Parameter(name: parameter.name, type: names.intersection(["point", "size", "rectangle"]).sorted()[0]).valueSnippet().text
            items.append(CompletionItem(label: Self.outline(of: shape), kind: .suggestion, snippet: shape))
        }
        if names.contains("table") {
            items.append(CompletionItem(label: "{}", kind: .value, summary: "An empty table", snippet: "{$1}"))
        }
        if let value = parameter.default {
            items.append(CompletionItem(label: value, kind: .suggestion, summary: "Default", snippet: Snippet.escape(value)))
        }
        return items
    }

    /// A line describing a parameter: `pattern: string (optional, default 1) — The pattern.`
    public static func hint(for parameter: Parameter) -> String {
        var hint = parameter.name + ": " + parameter.type
        var notes: [String] = []
        if parameter.optional { notes.append("optional") }
        if let value = parameter.default { notes.append("default " + value) }
        if !notes.isEmpty { hint += " (" + notes.joined(separator: ", ") + ")" }
        if let description = parameter.description { hint += " — " + description }
        return hint
    }
}
