import LuaMetadata

/// Finds out what values in a document are, from what the catalogue says that
/// functions return and call their callbacks with.
///
/// It reads the code of an expression when it is asked about one, and follows
/// the names in it to where they get their values. It never runs anything and
/// needs no complete code; what it cannot tell is `nil`.
struct TypeInference {
    /// A call of a function that the catalogue describes.
    struct Call {
        var entry: Entry
        /// Where the arguments begin: `(`, `{` or a string.
        var arguments: Int
        /// What a method was called on.
        var receiver: Value?
    }

    /// A value: any of the types, which all give it fields.
    final class Value {
        let types: [TypeExpression]
        /// The call that gave it, or gave it to a callback.
        let call: Call?

        init(_ types: [TypeExpression], from call: Call? = nil) {
            self.types = types
            self.call = call
        }

        var typeNames: [String] {
            types.compactMap { if case .named(let name) = $0 { return name } else { return nil } }
        }
    }

    /// What part of an expression stands for.
    private enum Meaning {
        case library(String)
        case function(Entry, receiver: Value?)
        case value(Value)
        /// A table of the document, by the path that `DocumentIndex` knows.
        case table(String)
    }

    let code: [LuaToken]
    let index: DocumentIndex
    let catalog: Catalog
    /// How often one name may lead to another.
    private let deepest = 12

    init(tokens: [LuaToken], index: DocumentIndex, catalog: Catalog) {
        code = tokens.filter { $0.kind != .comment }
        self.index = index
        self.catalog = catalog
    }

    // MARK: Questions

    /// The value whose `.` or `:` comes last before `offset`.
    func receiver(before offset: Int) -> Value? {
        guard let mark = code.lastIndex(where: { $0.range.upperBound <= offset }), mark > 0,
              let start = chainStart(endingAt: mark - 1),
              case .value(let value)? = meaning(from: start, to: mark, depth: 0) else { return nil }
        return value
    }

    /// The function that a call at the caret is of.
    func function(calledBy call: CallArguments) -> Call? {
        function(calledBy: call, depth: 0)
    }

    /// The fields that a value can have, with those of the call's arguments
    /// that it keeps.
    func fields(of value: Value) -> [Field] {
        let subject = value.call.flatMap(subject)
        return value.typeNames.flatMap { name -> [Field] in
            let own = catalog.fields(ofType: name).filter { applies($0.when, to: subject) }
            guard let type = catalog.types[name], type.fieldsFromArguments else { return own }
            var parameters: [Parameter] = []
            if let entry = maker(of: name, value), let signature = entry.signatures.first {
                parameters = catalog.parameters(of: signature, in: entry)
            } else if let library = catalog.libraries.first(where: { $0.types.contains(type) }) {
                // Those that all of them have.
                parameters = library.shared.sorted { $0.key < $1.key }.flatMap(\.value)
            }
            return parameters.filter { !$0.variadic }.map {
                Field(name: $0.name, type: $0.type, description: $0.description, optional: $0.optional)
            } + own
        }
    }

    // MARK: Calls

    private func function(calledBy call: CallArguments, depth: Int) -> Call? {
        guard let start = chainStart(endingAt: call.bracket - 1) else { return nil }
        if case .function(let entry, let receiver)? = meaning(from: start, to: call.bracket, depth: depth) {
            return Call(entry: entry, arguments: call.bracket, receiver: receiver)
        }
        guard call.isMethod else { return nil }
        // A value that nothing is known about: the name of the method says
        // enough when only one type has it.
        let methods = catalog.entries.filter { $0.kind == .method && $0.shortName == call.name }
        return methods.count == 1 ? Call(entry: methods[0], arguments: call.bracket, receiver: nil) : nil
    }

    /// The function whose arguments a value of the type still has as fields.
    private func maker(of type: String, _ value: Value) -> Entry? {
        var call = value.call
        while let current = call {
            if current.entry.kind == .function, let signature = current.entry.signatures.first,
               signature.arguments == .fields, signature.returns.contains(where: { $0.type == type }) {
                return current.entry
            }
            // `widget:add` gives the widget itself back.
            call = current.receiver.flatMap { $0.typeNames.contains(type) ? $0.call : nil }
        }
        return nil
    }

    /// The first argument of a call when it is a string in the code:
    /// `tilt` in `sensors.read("tilt")`.
    private func subject(of call: Call) -> String? {
        var i = call.arguments
        if isSymbol(i, "(") { i += 1 }
        if isSymbol(i, "{") {
            i += 1
            if let name = call.entry.signatures.first?.parameters.first?.name, !isString(i) {
                var depth = 0
                while i < code.count {
                    if code[i].kind == .symbol {
                        if "([{".contains(code[i].text) { depth += 1 }
                        if ")]}".contains(code[i].text) { depth -= 1 }
                        if depth < 0 { return nil }
                    }
                    if depth == 0, isName(i, name), isSymbol(i + 1, "=") { break }
                    i += 1
                }
                i += 2
            }
        }
        // `"tilt" .. x` is another string.
        guard isString(i), i + 1 >= code.count || !isSymbol(i + 1, "..") else { return nil }
        return code[i].stringContents
    }

    private func applies(_ when: [String], to subject: String?) -> Bool {
        guard let subject, !when.isEmpty else { return true }
        return when.contains(subject)
    }

    /// The value that comes from a call. Only a value that is always there
    /// can be the receiver itself.
    private func value(_ type: String, from call: Call) -> Value? {
        guard let expression = try? TypeExpression(parsing: type) else { return nil }
        var call = call
        if case .named = expression {} else { call.receiver = nil }
        return Value(expression.alternatives, from: call)
    }

    // MARK: Callbacks

    /// What a function gets for its parameter at `index`, from where the
    /// function is written or its name is used.
    private func parameter(_ index: Int, ofFunctionAt token: Int, depth: Int) -> Value? {
        guard index == 0 else { return nil }
        if isSymbol(token + 1, "(") { return callbackValue(at: token, depth: depth) }
        // `function draw(event)`, and elsewhere `on_draw = draw`.
        guard token + 2 < code.count, code[token + 1].kind == .name, isSymbol(token + 2, "(") else { return nil }
        let name = code[token + 1].text
        for i in code.indices where i > 0 && i != token + 1 && isName(i, name) {
            guard code[i - 1].kind == .symbol, ["=", "(", "{", ","].contains(code[i - 1].text) else { continue }
            if i + 1 < code.count, code[i + 1].kind == .symbol, [".", ":", "(", "[", "="].contains(code[i + 1].text) { continue }
            if let value = callbackValue(at: i, depth: depth) { return value }
        }
        return nil
    }

    /// What the function is called with whose code or name is at `token`.
    private func callbackValue(at token: Int, depth: Int) -> Value? {
        if let arguments = CallArguments.around(token - 1, in: code) {
            guard let call = function(calledBy: arguments, depth: depth + 1),
                  let signature = call.entry.signatures.first, signature.arguments != nil else { return nil }
            let parameters = catalog.parameters(of: signature, in: call.entry)
            if let name = arguments.valueOf {
                return value(givenTo: parameters.first { $0.name == name }, by: call)
            }
            // The one argument that needs no name, first or alone.
            guard arguments.index == 0, isSymbol(token - 1, "(") || isSymbol(token - 1, "{"),
                  let first = parameters.first, first.subject else { return nil }
            return value(givenTo: first, by: call)
        }
        // `list.on_select = function(event)`
        guard token >= 4, isSymbol(token - 1, "="), code[token - 2].kind == .name, isSymbol(token - 3, "."),
              let start = chainStart(endingAt: token - 4),
              case .value(let owner)? = meaning(from: start, to: token - 3, depth: depth + 1) else { return nil }
        for name in owner.typeNames where catalog.types[name]?.fieldsFromArguments == true {
            if let entry = maker(of: name, owner), let signature = entry.signatures.first, let call = owner.call {
                let parameters = catalog.parameters(of: signature, in: entry)
                return value(givenTo: parameters.first { $0.name == code[token - 2].text }, by: call)
            }
        }
        return nil
    }

    private func value(givenTo parameter: Parameter?, by call: Call) -> Value? {
        guard let parameter, !parameter.calledWith.isEmpty else { return nil }
        let subject = subject(of: call)
        let types = parameter.calledWith.filter { applies($0.when, to: subject) }
            .compactMap { try? TypeExpression(parsing: $0.type) }
        return Value(types.flatMap(\.alternatives), from: call)
    }

    // MARK: Expressions

    /// The value of the whole expression that starts at `token`.
    private func value(at token: Int, result: Int = 0, depth: Int) -> Meaning? {
        guard depth < deepest else { return nil }
        var end = token
        let found = meaning(from: token, to: nil, result: result, depth: depth, end: &end)
        guard end < code.count else { return found }
        let next = code[end]
        if next.kind == .keyword, next.text == "and" { return value(at: end + 1, depth: depth + 1) }
        if next.kind == .keyword, next.text == "or" {
            // `cached or http.get(url)`: whichever is known.
            if let found, case .table = found { return value(at: end + 1, depth: depth + 1) ?? found }
            return found ?? value(at: end + 1, depth: depth + 1)
        }
        if next.kind == .symbol, next.text == ".." { return .value(Value([.named("string")])) }
        // A sum, a comparison and so on.
        if next.kind == .symbol, ![",", ";", ")", "}", "]", "(", "{", "=", "::"].contains(next.text) { return nil }
        return found
    }

    private func meaning(from start: Int, to limit: Int, depth: Int) -> Meaning? {
        var end = start
        let found = meaning(from: start, to: limit, result: 0, depth: depth, end: &end)
        return end == limit ? found : nil
    }

    /// Reads names, calls and so on from `start` until something else comes,
    /// or `limit`, and sets `end` to the place after them.
    private func meaning(from start: Int, to limit: Int?, result: Int, depth: Int, end: inout Int) -> Meaning? {
        guard depth < deepest, start < code.count else { return nil }
        let limit = limit ?? code.count
        var i = start + 1
        var found: Meaning?
        switch code[start].kind {
        case .string:
            found = .value(Value([.named("string")]))
        case .name:
            found = name(at: start, depth: depth)
        case .symbol where code[start].text == "(":
            found = value(at: start + 1, depth: depth + 1)
            i = closing(start) + 1
        default:
            return nil
        }
        while i < limit {
            let token = code[i]
            // A string or a table after a name is its argument.
            let isCall = isSymbol(i, "(") || (isSymbol(i, "{") || token.kind == .string) && canBeCalled(i - 1)
            if isCall {
                let after = token.kind == .string ? i + 1 : closing(i) + 1
                let isLast = after >= limit || !continues(after)
                found = self.result(isLast ? result : 0, of: found, calledAt: i, name: code[i - 1], depth: depth)
                i = after
            } else if isSymbol(i, ".") || isSymbol(i, ":"), i + 1 < limit, code[i + 1].kind == .name {
                found = found.flatMap { member(code[i + 1].text, of: $0, isMethod: token.text == ":", depth: depth) }
                i += 2
            } else if isSymbol(i, "[") {
                if case .value(let list)? = found {
                    found = element(of: list)
                } else {
                    found = nil
                }
                i = closing(i) + 1
            } else {
                break
            }
        }
        end = min(i, limit)
        return found
    }

    private func name(at token: Int, depth: Int) -> Meaning? {
        let name = code[token].text
        if let symbol = index.symbol(named: name, at: code[token].range.lowerBound) {
            if let origin = symbol.origin, let found = self.meaning(of: origin, depth: depth + 1) { return found }
            if symbol.isLocal || symbol.origin != nil { return .table(name) }
        }
        if let library = catalog.library(named: name), library.origin != .language, name != "_G" { return .library(name) }
        if let entry = catalog.entry(named: name), entry.kind == .function { return .function(entry, receiver: nil) }
        return .table(name)
    }

    private func meaning(of origin: ValueOrigin, depth: Int) -> Meaning? {
        switch origin {
        case .expression(let token, let result):
            return value(at: token, result: result, depth: depth)
        case .parameter(let token, let index):
            return parameter(index, ofFunctionAt: token, depth: depth).map { .value($0) }
        case .loop(let token, let variable):
            // `for i, face in ipairs(faces) do`
            guard variable == 1, isName(token, "ipairs") || isName(token, "pairs"), isSymbol(token + 1, "("),
                  case .value(let list)? = value(at: token + 2, depth: depth + 1) else { return nil }
            return element(of: list)
        }
    }

    private func member(_ name: String, of meaning: Meaning, isMethod: Bool, depth: Int) -> Meaning? {
        switch meaning {
        case .library(let library):
            guard !isMethod, let entry = catalog.entry(named: library + "." + name) else { return nil }
            if let type = entry.type, entry.kind == .value, let expression = try? TypeExpression(parsing: type) {
                return .value(Value(expression.alternatives))
            }
            return .function(entry, receiver: nil)
        case .table(let path):
            guard !isMethod else { return nil }
            if let field = index.fields(of: path).first(where: { $0.name == name }), let origin = field.origin,
               let found = self.meaning(of: origin, depth: depth + 1) { return found }
            return .table(path + "." + name)
        case .value(let value) where isMethod:
            for type in value.typeNames {
                let entry = type == "string" ? catalog.stringMethods.first { $0.shortName == name }
                    : catalog.entry(named: type + ":" + name)
                if let entry { return .function(entry, receiver: value) }
            }
            return nil
        case .value(let value):
            guard let field = fields(of: value).first(where: { $0.name == name }),
                  let expression = try? TypeExpression(parsing: field.type) else { return nil }
            return .value(Value(expression.alternatives, from: value.call))
        case .function:
            return nil
        }
    }

    /// The value at the place `result` among those that a call returns.
    private func result(_ result: Int, of function: Meaning?, calledAt arguments: Int, name: LuaToken, depth: Int) -> Meaning? {
        guard case .function(let entry, let receiver)? = function else {
            // The method alone can say what it is, as for the arguments.
            guard function == nil, arguments >= 2, isSymbol(arguments - 2, ":"), name.kind == .name else { return nil }
            let methods = catalog.entries.filter { $0.kind == .method && $0.shortName == name.text }
            return methods.count == 1 ? self.result(result, of: .function(methods[0], receiver: nil),
                                                    calledAt: arguments, name: name, depth: depth) : nil
        }
        // `assert(http.get(url))` gives back what it gets.
        if entry.name == "assert" { return result == 0 ? value(at: arguments + 1, depth: depth + 1) : nil }
        guard let returns = entry.signatures.first?.returns, result < returns.count else { return nil }
        return value(returns[result].type, from: Call(entry: entry, arguments: arguments, receiver: receiver))
            .map { .value($0) }
    }

    private func element(of list: Value) -> Meaning? {
        let elements = list.types.flatMap { type -> [TypeExpression] in
            if case .array(let element) = type { return element.alternatives } else { return [] }
        }
        guard !elements.isEmpty else { return nil }
        var call = list.call
        call?.receiver = nil
        return .value(Value(elements, from: call))
    }

    // MARK: Tokens

    private func isSymbol(_ i: Int, _ text: String) -> Bool {
        code.indices.contains(i) && code[i].kind == .symbol && code[i].text == text
    }

    private func isName(_ i: Int, _ text: String) -> Bool {
        code.indices.contains(i) && code[i].kind == .name && code[i].text == text
    }

    private func isString(_ i: Int) -> Bool { code.indices.contains(i) && code[i].kind == .string }

    /// Whether what ends at `i` can have arguments after it.
    private func canBeCalled(_ i: Int) -> Bool {
        guard code.indices.contains(i) else { return false }
        return code[i].kind == .name || code[i].kind == .string || isSymbol(i, ")") || isSymbol(i, "]") || isSymbol(i, "}")
    }

    /// Whether the token at `i` goes on with the value before it.
    private func continues(_ i: Int) -> Bool {
        guard i < code.count else { return false }
        return code[i].kind == .string || code[i].kind == .symbol && [".", ":", "[", "(", "{"].contains(code[i].text)
    }

    /// The bracket that closes the one at `open`, or the last token.
    private func closing(_ open: Int) -> Int {
        var depth = 0
        for i in open..<code.count where code[i].kind == .symbol {
            if "([{".contains(code[i].text) { depth += 1 }
            if ")]}".contains(code[i].text) {
                depth -= 1
                if depth == 0 { return i }
            }
        }
        return code.count - 1
    }

    /// The start of the names, calls and so on that end at `last`.
    private func chainStart(endingAt last: Int) -> Int? {
        var i = last
        while i >= 0 {
            let token = code[i]
            if token.kind == .symbol, [")", "]", "}"].contains(token.text) {
                guard let open = opening(i) else { return nil }
                // `(value).x`, or a call or an index of what comes before.
                guard open > 0, canBeCalled(open - 1) else { return isSymbol(open, "(") ? open : nil }
                i = open - 1
            } else if token.kind == .string {
                guard i > 0, canBeCalled(i - 1) else { return i }
                i -= 1
            } else if token.kind == .name {
                guard isSymbol(i - 1, ".") || isSymbol(i - 1, ":") else { return i }
                i -= 2
            } else {
                return nil
            }
        }
        return nil
    }

    private func opening(_ close: Int) -> Int? {
        var depth = 0
        for i in stride(from: close, through: 0, by: -1) where code[i].kind == .symbol {
            if ")]}".contains(code[i].text) { depth += 1 }
            if "([{".contains(code[i].text) {
                depth -= 1
                if depth == 0 { return i }
            }
        }
        return nil
    }
}
