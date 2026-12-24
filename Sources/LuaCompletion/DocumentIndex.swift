import LuaMetadata

/// A name declared in a Lua document: a local, a parameter, a loop
/// variable or a global that the document assigns.
public struct DocumentSymbol: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case local
        case parameter
        case loopVariable
        case global
    }

    public var name: String
    public var kind: Kind
    /// Where the name is declared (UTF-16 offset of the name).
    public var declaration: Int
    /// The part of the document where the name can be used. Globals are
    /// visible everywhere.
    public var visibility: Range<Int>
    public var value: ValueInfo

    public var isLocal: Bool { kind != .global }
}

/// A field that the document gives a table: `t.x = 1`, `function t:m() end`
/// or `local t = { x = 1 }`.
public struct DocumentField: Hashable, Sendable {
    /// The table, as a dotted path of names: `t`, `Player.position`.
    public var owner: String
    public var name: String
    /// Declared with `:`, so `self` is implicit.
    public var isMethod: Bool
    public var declaration: Int
    public var value: ValueInfo
}

/// What the scanner could tell about a value from the code that makes it.
public struct ValueInfo: Hashable, Sendable {
    /// For a function: its parameters.
    public var signature: Signature?
    /// A type name, when it is obvious: `string`, `number`, `table`.
    public var type: String?
    /// For `local s = string` or `local insert = table.insert`: the path
    /// the name stands for.
    public var alias: String?
    /// For `local json = require("json")`: the module name.
    public var module: String?
    /// For `local f = io.open(...)`: the function called, whose return
    /// type is the value's type.
    public var call: String?

    public init(signature: Signature? = nil, type: String? = nil, alias: String? = nil,
                module: String? = nil, call: String? = nil) {
        self.signature = signature
        self.type = type
        self.alias = alias
        self.module = module
        self.call = call
    }
}

/// The declarations of a Lua document, found without a full parse so that
/// unfinished code still gives results.
public struct DocumentIndex: Sendable {
    public private(set) var symbols: [DocumentSymbol] = []
    private var fieldsByOwner: [String: [DocumentField]] = [:]
    /// The name a top-level `return name` at the end of the document gives
    /// back: what a module exports.
    public private(set) var returnedName: String?

    public init(text: String) {
        let source = Array(text.utf16)
        self.init(tokens: LuaLexer.tokens(in: source), source: source)
    }

    public init(tokens: [LuaToken], source: [UInt16]) {
        var scanner = Scanner(tokens: tokens.filter { $0.kind != .comment }, source: source)
        scanner.run()
        symbols = scanner.symbols
        fieldsByOwner = scanner.fields
        returnedName = scanner.returnedName
    }

    /// The symbols that can be used at `offset`: for each name, the
    /// innermost declaration.
    public func visibleSymbols(at offset: Int) -> [DocumentSymbol] {
        var byName: [String: DocumentSymbol] = [:]
        var order: [String] = []
        for symbol in symbols where symbol.visibility.lowerBound < offset && offset <= symbol.visibility.upperBound
            || symbol.kind == .global {
            if let existing = byName[symbol.name] {
                // A later local declaration shadows an earlier one; locals
                // shadow globals.
                if existing.kind == .global || symbol.kind != .global && symbol.declaration > existing.declaration {
                    byName[symbol.name] = symbol
                }
            } else {
                byName[symbol.name] = symbol
                order.append(symbol.name)
            }
        }
        return order.compactMap { byName[$0] }
    }

    /// The names of the locals still in scope at the end of `text`: those
    /// declared outside any block.
    public static func topLevelLocals(in text: String) -> [String] {
        // One more character, so that blocks closed by the last word end
        // before the place asked about. The line break ends a comment.
        let text = text + "\n "
        let index = DocumentIndex(text: text)
        return index.visibleSymbols(at: text.utf16.count).filter { $0.kind == .local }.map(\.name)
    }

    public func symbol(named name: String, at offset: Int) -> DocumentSymbol? {
        visibleSymbols(at: offset).first { $0.name == name }
    }

    /// The fields given to the table at `owner`, a dotted path.
    public func fields(of owner: String) -> [DocumentField] {
        fieldsByOwner[owner] ?? []
    }

    /// Every table path the document gives fields to.
    public var owners: [String] { Array(fieldsByOwner.keys) }
}

private struct Scanner {
    let tokens: [LuaToken]
    let source: [UInt16]
    var symbols: [DocumentSymbol] = []
    var fields: [String: [DocumentField]] = [:]
    var returnedName: String?

    /// Indices into `symbols` of each open scope's locals.
    private var scopes: [[Int]] = [[]]
    /// Loop variables waiting for the `do` that opens their scope.
    private var pending: [(name: String, offset: Int)] = []
    private var braceDepth = 0
    private var end: Int { source.count }

    init(tokens: [LuaToken], source: [UInt16]) {
        self.tokens = tokens
        self.source = source
    }

    func token(_ i: Int) -> LuaToken? { i >= 0 && i < tokens.count ? tokens[i] : nil }
    func text(_ i: Int) -> String? { token(i)?.text }
    func isName(_ i: Int) -> Bool { token(i)?.kind == .name }
    func isSymbol(_ i: Int, _ symbol: String) -> Bool { token(i)?.kind == .symbol && token(i)?.text == symbol }
    func isKeyword(_ i: Int, _ word: String) -> Bool { token(i)?.kind == .keyword && token(i)?.text == word }

    mutating func run() {
        var i = 0
        while i < tokens.count {
            i = step(i)
        }
        while scopes.count > 1 { popScope(at: end) }
    }

    /// Handles the token at `i` and returns the index of the next one to look at.
    mutating func step(_ i: Int) -> Int {
        let token = tokens[i]
        switch token.kind {
        case .keyword:
            switch token.text {
            case "local":
                return local(at: i)
            case "function":
                return function(at: i, localName: false)
            case "for":
                var j = i + 1
                while isName(j) {
                    pending.append((tokens[j].text, tokens[j].range.lowerBound))
                    j += 1
                    if isSymbol(j, ",") { j += 1 } else { break }
                }
                return j
            case "do":
                pushScope()
                for (name, offset) in pending {
                    declare(name, kind: .loopVariable, at: offset, visibleFrom: token.range.upperBound)
                }
                pending = []
            case "then", "repeat":
                pushScope()
            case "else":
                popScope(at: token.range.lowerBound)
                pushScope()
            case "elseif", "end", "until":
                popScope(at: token.range.lowerBound)
            case "while":
                pending = []
            case "return":
                if scopes.count == 1, isName(i + 1), self.token(i + 2) == nil || isSymbol(i + 2, ";") {
                    returnedName = tokens[i + 1].text
                }
            default:
                break
            }
        case .symbol:
            if token.text == "{" { braceDepth += 1 }
            if token.text == "}" { braceDepth = max(0, braceDepth - 1) }
        case .name:
            return assignment(at: i)
        default:
            break
        }
        return i + 1
    }

    // MARK: Statements

    mutating func local(at i: Int) -> Int {
        if isKeyword(i + 1, "function") {
            return function(at: i + 1, localName: true)
        }
        var names: [LuaToken] = []
        var j = i + 1
        while isName(j) {
            names.append(tokens[j])
            j += 1
            // Attributes: `local x <const> = 1`.
            if isSymbol(j, "<"), isName(j + 1), isSymbol(j + 2, ">") { j += 3 }
            if isSymbol(j, ",") { j += 1 } else { break }
        }
        guard !names.isEmpty else { return i + 1 }
        var visibleFrom = names.last!.range.upperBound
        var values: [ValueInfo] = []
        if isSymbol(j, "=") {
            let list = valueList(at: j + 1, owners: names.map(\.text))
            values = list.values
            visibleFrom = max(tokens[j].range.upperBound, list.end)
        }
        for (n, name) in names.enumerated() {
            declare(name.text, kind: .local, at: name.range.lowerBound, visibleFrom: visibleFrom,
                    value: n < values.count ? values[n] : ValueInfo())
        }
        return j
    }

    /// `function name.path:method(params) ... end`, or an anonymous function.
    mutating func function(at i: Int, localName: Bool) -> Int {
        var j = i + 1
        var path: [LuaToken] = []
        var isMethod = false
        if isName(j) {
            path.append(tokens[j])
            j += 1
            while (isSymbol(j, ".") || isSymbol(j, ":")) && isName(j + 1) {
                if isSymbol(j, ":") { isMethod = true }
                path.append(tokens[j + 1])
                j += 2
                if isMethod { break }
            }
        }
        guard isSymbol(j, "(") else { return j }
        let (signature, close) = parameters(at: j)
        let value = ValueInfo(signature: signature, type: "function")

        if let first = path.first {
            if localName {
                declare(first.text, kind: .local, at: first.range.lowerBound,
                        visibleFrom: first.range.upperBound, value: value)
            } else if path.count == 1 {
                assignGlobal(first, value: value)
            } else {
                let owner = path.dropLast().map(\.text).joined(separator: ".")
                addField(owner: owner, name: path.last!, isMethod: isMethod, value: value)
            }
        }

        pushScope()
        let bodyStart = close < tokens.count ? tokens[close].range.upperBound : end
        if isMethod {
            declare("self", kind: .parameter, at: tokens[i].range.lowerBound, visibleFrom: bodyStart)
        }
        var k = j + 1
        while k < close {
            if isName(k) || isSymbol(k, "...") {
                declare(tokens[k].text, kind: .parameter, at: tokens[k].range.lowerBound, visibleFrom: bodyStart)
            }
            k += 1
        }
        return close + 1
    }

    /// `name = value` or `a.b.c = value` at the start of a statement.
    mutating func assignment(at i: Int) -> Int {
        guard braceDepth == 0 else { return i + 1 }
        if let previous = token(i - 1),
           [".", ":", ",", "goto", "::", "local", "for", "function", "["].contains(previous.text) {
            return i + 1
        }
        var path = [tokens[i]]
        var j = i + 1
        while isSymbol(j, "."), isName(j + 1) {
            path.append(tokens[j + 1])
            j += 2
        }
        guard isSymbol(j, "=") else { return i + 1 }
        let value = valueList(at: j + 1, owners: [path.map(\.text).joined(separator: ".")]).values.first ?? ValueInfo()
        if path.count == 1 {
            assignGlobal(path[0], value: value)
        } else {
            let owner = path.dropLast().map(\.text).joined(separator: ".")
            addField(owner: owner, name: path.last!, isMethod: false, value: value)
        }
        return j + 1
    }

    // MARK: Values

    /// What the expressions of a list starting at `i` are, as far as can be
    /// told, and where the list ends (a UTF-16 offset). Table constructors
    /// give their fields to the matching owner.
    mutating func valueList(at i: Int, owners: [String]) -> (values: [ValueInfo], end: Int) {
        var values: [ValueInfo] = []
        var j = i
        var end = token(i - 1)?.range.upperBound ?? 0
        while j < tokens.count {
            let owner = values.count < owners.count ? owners[values.count] : nil
            values.append(value(at: j, owner: owner))
            // Find the end of this expression: a comma, or the start of the
            // next statement.
            var depth = 0
            var k = j
            var nesting = 0
            var foundComma = false
            while k < tokens.count {
                let t = tokens[k]
                if t.kind == .keyword {
                    if t.text == "function" { nesting += 1 }
                    if ["do", "then", "repeat"].contains(t.text) && nesting > 0 { nesting += 1 }
                    if t.text == "elseif" && nesting > 0 { nesting -= 1 }
                    if ["end", "until"].contains(t.text) {
                        if nesting == 0 { break }
                        nesting -= 1
                        if nesting == 0 { k += 1; end = t.range.upperBound; continue }
                    }
                }
                if nesting > 0 { k += 1; continue }
                if t.kind == .symbol {
                    if "([{".contains(t.text) { depth += 1 }
                    if ")]}".contains(t.text) {
                        if depth == 0 { break }
                        depth -= 1
                    }
                    if t.text == "," && depth == 0 { foundComma = true; break }
                    if t.text == ";" && depth == 0 { break }
                }
                if depth == 0 && k > j && startsStatement(k) { break }
                end = t.range.upperBound
                k += 1
            }
            guard foundComma, values.count < 16 else { break }
            j = k + 1
        }
        return (values, end)
    }

    /// Whether the token at `k` cannot continue the expression before it,
    /// so a new statement starts there.
    func startsStatement(_ k: Int) -> Bool {
        let t = tokens[k]
        if t.kind == .keyword {
            return !["and", "or", "not", "nil", "true", "false", "function"].contains(t.text)
        }
        guard t.kind == .name || t.kind == .number, let previous = token(k - 1) else { return false }
        switch previous.kind {
        case .name, .number, .string:
            return true
        case .keyword:
            return ["nil", "true", "false", "end"].contains(previous.text)
        case .symbol:
            return [")", "]", "}", "..."].contains(previous.text)
        case .comment:
            return false
        }
    }

    mutating func value(at i: Int, owner: String?) -> ValueInfo {
        guard let first = token(i) else { return ValueInfo() }
        switch first.kind {
        case .string:
            return ValueInfo(type: "string")
        case .number:
            return ValueInfo(type: "number")
        case .keyword:
            if first.text == "function", isSymbol(i + 1, "(") {
                return ValueInfo(signature: parameters(at: i + 1).signature, type: "function")
            }
            if first.text == "true" || first.text == "false" { return ValueInfo(type: "boolean") }
            return ValueInfo()
        case .symbol:
            if first.text == "{" {
                if let owner { tableFields(at: i, owner: owner) }
                return ValueInfo(type: "table")
            }
            return ValueInfo()
        case .name:
            if first.text == "require" {
                if token(i + 1)?.kind == .string { return ValueInfo(module: tokens[i + 1].stringContents) }
                if isSymbol(i + 1, "("), token(i + 2)?.kind == .string {
                    return ValueInfo(module: tokens[i + 2].stringContents)
                }
            }
            var path = [first.text]
            var j = i + 1
            while (isSymbol(j, ".") || isSymbol(j, ":")), isName(j + 1) {
                path.append((isSymbol(j, ":") ? ":" : "") + tokens[j + 1].text)
                j += 2
            }
            let joined = path.enumerated().map { $0.offset == 0 || $0.element.hasPrefix(":") ? $0.element : "." + $0.element }.joined()
            if isSymbol(j, "(") || token(j)?.kind == .string || isSymbol(j, "{") {
                return ValueInfo(call: joined)
            }
            if !joined.contains(":") { return ValueInfo(alias: joined) }
            return ValueInfo()
        case .comment:
            return ValueInfo()
        }
    }

    /// Records the `name = value` fields of a table constructor whose `{`
    /// is at `open`.
    mutating func tableFields(at open: Int, owner: String) {
        var depth = 0
        var k = open + 1
        var expectKey = true
        while k < tokens.count {
            let t = tokens[k]
            if t.kind == .symbol {
                if t.text == "}" && depth == 0 { return }
                if "([{".contains(t.text) { depth += 1 }
                if ")]}".contains(t.text) { depth -= 1 }
                if depth == 0 && (t.text == "," || t.text == ";") { expectKey = true; k += 1; continue }
            }
            if t.kind == .keyword && t.text == "function" && !isSymbol(k + 1, "(") {
                // A named function inside a table is a syntax error; stop.
                return
            }
            if depth == 0 && expectKey && t.kind == .name && isSymbol(k + 1, "=") {
                let fieldValue = value(at: k + 2, owner: owner + "." + t.text)
                addField(owner: owner, name: t, isMethod: false, value: fieldValue)
            }
            if t.kind == .keyword && t.text == "function" {
                // Skip a function body, which can hold its own braces.
                var nesting = 0
                var m = k + 1
                while m < tokens.count {
                    let b = tokens[m]
                    if b.kind == .keyword {
                        if ["function", "do", "then", "repeat"].contains(b.text) { nesting += 1 }
                        if ["end", "until"].contains(b.text) {
                            if nesting == 0 { break }
                            nesting -= 1
                        }
                        // `elseif ... then` reopens nothing new.
                        if b.text == "elseif" { nesting -= 1 }
                    }
                    m += 1
                }
                k = m + 1
                expectKey = false
                continue
            }
            expectKey = false
            k += 1
        }
    }

    /// The parameter list whose `(` is at `open`: its signature and the
    /// index of the `)` (or the end).
    func parameters(at open: Int) -> (signature: Signature, close: Int) {
        var parameters: [Parameter] = []
        var k = open + 1
        while k < tokens.count && !isSymbol(k, ")") {
            if isName(k) {
                parameters.append(Parameter(name: tokens[k].text, type: "any"))
            } else if isSymbol(k, "...") {
                parameters.append(Parameter(name: "...", type: "any", variadic: true))
            } else if !isSymbol(k, ",") {
                break
            }
            k += 1
        }
        return (Signature(parameters: parameters), k)
    }

    // MARK: Declarations

    mutating func pushScope() {
        scopes.append([])
    }

    mutating func popScope(at offset: Int) {
        guard scopes.count > 1 else { return }
        for index in scopes.removeLast() {
            let from = symbols[index].visibility.lowerBound
            symbols[index].visibility = from..<max(from, offset)
        }
    }

    mutating func declare(_ name: String, kind: DocumentSymbol.Kind, at offset: Int, visibleFrom: Int,
                          value: ValueInfo = ValueInfo()) {
        let from = min(visibleFrom, end)
        symbols.append(DocumentSymbol(name: name, kind: kind, declaration: offset,
                                      visibility: from..<max(from, end), value: value))
        scopes[scopes.count - 1].append(symbols.count - 1)
    }

    func visibleLocal(named name: String) -> Int? {
        for scope in scopes.reversed() {
            if let index = scope.last(where: { symbols[$0].name == name }) { return index }
        }
        return nil
    }

    mutating func assignGlobal(_ name: LuaToken, value: ValueInfo) {
        if let local = visibleLocal(named: name.text) {
            // Assigning to a local: learn about its value if nothing is known.
            if symbols[local].value == ValueInfo() { symbols[local].value = value }
            return
        }
        if let existing = symbols.firstIndex(where: { $0.kind == .global && $0.name == name.text }) {
            if symbols[existing].value == ValueInfo() { symbols[existing].value = value }
            return
        }
        symbols.append(DocumentSymbol(name: name.text, kind: .global, declaration: name.range.lowerBound,
                                      visibility: 0..<end, value: value))
    }

    mutating func addField(owner: String, name: LuaToken, isMethod: Bool, value: ValueInfo) {
        var list = fields[owner] ?? []
        if let existing = list.firstIndex(where: { $0.name == name.text }) {
            if list[existing].value == ValueInfo() || list[existing].value.signature == nil && value.signature != nil {
                list[existing].value = value
                list[existing].isMethod = isMethod
            }
        } else {
            list.append(DocumentField(owner: owner, name: name.text, isMethod: isMethod,
                                      declaration: name.range.lowerBound, value: value))
        }
        fields[owner] = list
    }
}
