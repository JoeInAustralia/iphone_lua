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

extension Parameter {
    /// The value as an LSP snippet, with placeholders numbered from `first`,
    /// and how many there are. A point gives `{${1:x}, ${2:y}}`.
    public func valueSnippet(from first: Int = 1) -> (text: String, count: Int) {
        func list(_ names: [String], named: Bool = false) -> (String, Int) {
            let fields = names.enumerated().map { (named ? "\($1) = " : "") + "${\(first + $0):\($1)}" }
            return ("{" + fields.joined(separator: ", ") + "}", names.count)
        }
        switch type {
        case "point": return list(["x", "y"])
        case "size": return list(["width", "height"])
        case "rectangle": return list(["x", "y", "width", "height"], named: true)
        default: return ("${\(first):\(Snippet.escape(name))}", 1)
        }
    }
}

extension Signature {
    /// The snippet of a call that names its arguments, and the parameter
    /// that each of its placeholders stands for. Optional ones are left out,
    /// since completion offers them, unless there is nothing else to give.
    private func namedTemplate(_ style: ArgumentStyle, all: Bool) -> (text: String, stops: [Int: Int]) {
        var next = 1
        var stops: [Int: Int] = [:]
        func value(_ index: Int) -> String {
            let (text, count) = parameters[index].valueSnippet(from: next)
            for stop in next..<(next + count) { stops[stop] = index }
            next += count
            return text
        }
        func field(_ index: Int) -> String {
            let parameter = parameters[index]
            return parameter.subject || parameter.variadic ? value(index) : parameter.name + " = " + value(index)
        }
        let wholes = Set(parameters.compactMap(\.partOf))
        let chosen = parameters.indices.filter {
            let parameter = parameters[$0]
            return all ? !wholes.contains(parameter.name) : !parameter.optional
        }
        switch style {
        case .fields:
            if all && !chosen.isEmpty { return ("{" + chosen.map(field).joined(separator: ", ") + "}", stops) }
            return ("{$0}", [:])
        case .list:
            let shown = chosen.isEmpty ? Array(parameters.indices.prefix(1)) : chosen
            return ("{" + shown.map(value).joined(separator: ", ") + "}", stops)
        case .value:
            guard !parameters.isEmpty else { return ("", [:]) }
            let first = value(0)
            let others = chosen.filter { $0 != 0 }.map(field)
            return (first + (others.isEmpty ? "" : ", {" + others.joined(separator: ", ") + "}"), stops)
        case .named:
            if chosen.isEmpty {
                return parameters.first?.subject == true ? (value(0), stops) : ("", [:])
            }
            if chosen == [0], parameters[0].subject { return (value(0), stops) }
            return ("{" + chosen.map(field).joined(separator: ", ") + "}", stops)
        }
    }

    /// The argument list as an LSP snippet, numbering placeholders from 1.
    public func argumentSnippet(optionalArguments: OptionalArguments = .nested) -> String {
        if let arguments { return namedTemplate(arguments, all: optionalArguments == .all).text }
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
        if let arguments { return namedTemplate(arguments, all: optionalArguments == .all).stops }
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

    /// The parameters as the Lua manual writes them: `s, pattern [, init [, plain]]`,
    /// or as a call that names them: `{path, data = …}`.
    public var parameterLabel: String {
        if let arguments { return namedLabel(arguments) }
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

    private func namedLabel(_ style: ArgumentStyle) -> String {
        guard !parameters.isEmpty else { return style == .fields ? "{…}" : "" }
        func field(_ parameter: Parameter) -> String {
            parameter.subject || parameter.variadic || style == .list ? parameter.name : parameter.name + " = …"
        }
        /// Required ones, then the others in brackets.
        func fields(_ parameters: ArraySlice<Parameter>) -> String {
            let required = parameters.filter { !$0.optional }.map(field).joined(separator: ", ")
            let optional = parameters.filter(\.optional).map(field).joined(separator: ", ")
            if optional.isEmpty { return "{" + required + "}" }
            return "{" + required + (required.isEmpty ? "[" : " [, ") + optional + "]}"
        }
        switch style {
        case .fields:
            return "{" + parameters.map(field).joined(separator: ", ") + "}"
        case .value:
            let rest = parameters.dropFirst()
            let first = parameters[0].name
            if rest.isEmpty { return parameters[0].optional ? "[" + first + "]" : first }
            return rest.contains { !$0.optional } ? first + ", " + fields(rest) : first + " [, " + fields(rest).replacingBraces() + "]"
        case .named where parameters.count == 1 && parameters[0].subject:
            return parameters[0].optional ? "[" + parameters[0].name + "]" : parameters[0].name
        case .named, .list:
            return fields(parameters[...])
        }
    }

    /// The return values as one line: `integer?, integer?`.
    public var returnLabel: String {
        returns.map { ($0.name.map { "\($0): " } ?? "") + $0.type + ($0.variadic ? "..." : "") }
            .joined(separator: ", ")
    }
}

private extension String {
    /// `{[a = …]}` as `{a = …}`, inside brackets of its own.
    func replacingBraces() -> String {
        hasPrefix("{[") && hasSuffix("]}") ? "{" + dropFirst(2).dropLast(2) + "}" : self
    }

    /// For a method snippet written with its type name, puts the receiver
    /// in place of the type name at the start.
    func replacingReceiver(of entry: Entry, with receiver: String?) -> String {
        guard entry.kind == .method, let receiver, let owner = entry.owner,
              hasPrefix(owner + ":") else { return self }
        return Snippet.escape(receiver) + dropFirst(owner.count)
    }
}
