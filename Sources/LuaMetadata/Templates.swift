/// How a function template treats optional parameters.
public enum OptionalArguments: Sendable {
    /// Leave them out.
    case omit
    /// Include them inside one placeholder that also holds the comma, so a
    /// single delete removes them: `f(${1:a}${2:, ${3:b}})`.
    case nested
    /// Include them as ordinary placeholders.
    case all
}

extension Entry {
    /// The LSP snippet inserted when the entry is chosen.
    ///
    /// Functions and methods give a call with a placeholder for each
    /// argument, built from `signature` (the first one by default) unless
    /// the entry has its own `snippet`. Templates and keywords give their
    /// `snippet`; anything else gives its name.
    ///
    /// - Parameters:
    ///   - receiver: For a method, the expression it is called on. Defaults
    ///     to the type name, so `file:read` gives `file:read(...)`.
    public func snippet(signature index: Int = 0, receiver: String? = nil,
                        optionalArguments: OptionalArguments = .nested) -> String {
        switch kind {
        case .function, .method:
            if let snippet, index == 0 { return snippet.replacingReceiver(of: self, with: receiver) }
            guard signatures.indices.contains(index) else { return Snippet.escape(callName(receiver: receiver)) + "($0)" }
            return Snippet.escape(callName(receiver: receiver))
                + "(" + signatures[index].argumentSnippet(optionalArguments: optionalArguments) + ")"
        case .template, .keyword:
            return snippet ?? Snippet.escape(name)
        case .value:
            return Snippet.escape(name)
        }
    }

    /// The call as the Lua manual writes it: `string.find (s, pattern [, init [, plain]])`,
    /// without the space.
    public func callLabel(signature index: Int = 0, receiver: String? = nil) -> String {
        guard signatures.indices.contains(index) else { return callName(receiver: receiver) }
        return callName(receiver: receiver) + "(" + signatures[index].parameterLabel + ")"
    }
}

extension Signature {
    /// The argument list as an LSP snippet, numbering placeholders from 1.
    public func argumentSnippet(optionalArguments: OptionalArguments = .nested) -> String {
        var next = 1
        func take() -> Int { defer { next += 1 }; return next }
        let required = parameters.prefix { !$0.optional && !$0.variadic }
        let rest = parameters.dropFirst(required.count)
        var result = required.map { "${\(take()):\(Snippet.escape($0.name))}" }.joined(separator: ", ")

        switch optionalArguments {
        case .omit:
            break
        case .all:
            for parameter in rest {
                if !result.isEmpty { result += ", " }
                result += "${\(take()):\(Snippet.escape(parameter.name))}"
            }
        case .nested:
            // Each piece leaves its outer placeholder open, so that the next
            // optional argument sits inside it: `${2:, ${3:b}${4:, ${5:c}}}`.
            var pieces: [String] = []
            for (offset, parameter) in rest.enumerated() {
                let name = Snippet.escape(parameter.name)
                if required.isEmpty && offset == 0 {
                    pieces.append("${\(take()):\(name)")
                } else {
                    let outer = take()
                    pieces.append("${\(outer):, ${\(take()):\(name)}")
                }
            }
            result += pieces.joined() + String(repeating: "}", count: pieces.count)
        }
        return result
    }

    /// Which parameter each placeholder of `argumentSnippet(optionalArguments:)`
    /// stands for: tabstop number to index in `parameters`. With `.nested`,
    /// the placeholder that wraps an optional argument and its comma maps to
    /// that argument too.
    public func parameterStops(optionalArguments: OptionalArguments = .nested) -> [Int: Int] {
        var next = 1
        func take() -> Int { defer { next += 1 }; return next }
        let requiredCount = parameters.prefix { !$0.optional && !$0.variadic }.count
        var stops: [Int: Int] = [:]
        for index in 0..<requiredCount { stops[take()] = index }
        switch optionalArguments {
        case .omit:
            break
        case .all:
            for index in requiredCount..<parameters.count { stops[take()] = index }
        case .nested:
            for index in requiredCount..<parameters.count {
                if requiredCount == 0 && index == 0 {
                    stops[take()] = index
                } else {
                    stops[take()] = index
                    stops[take()] = index
                }
            }
        }
        return stops
    }

    /// The parameters as the Lua manual writes them: `s, pattern [, init [, plain]]`.
    public var parameterLabel: String {
        var result = ""
        var open = 0
        for (offset, parameter) in parameters.enumerated() {
            let comma = offset == 0 ? "" : ", "
            if parameter.optional {
                result += (offset == 0 ? "[" : " [") + comma + parameter.name
                open += 1
            } else {
                result += comma + parameter.name
            }
        }
        return result + String(repeating: "]", count: open)
    }

    /// The return values as one line: `integer?, integer?`.
    public var returnLabel: String {
        returns.map { ($0.name.map { "\($0): " } ?? "") + $0.type + ($0.variadic ? "..." : "") }
            .joined(separator: ", ")
    }
}

private extension String {
    /// For a method snippet written with its type name, puts the receiver
    /// in place of the type name at the start.
    func replacingReceiver(of entry: Entry, with receiver: String?) -> String {
        guard entry.kind == .method, let receiver, let owner = entry.owner,
              hasPrefix(owner + ":") else { return self }
        return Snippet.escape(receiver) + dropFirst(owner.count)
    }
}
