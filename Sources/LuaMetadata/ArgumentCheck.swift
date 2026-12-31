import Foundation

/// An argument value, as far as checking it against a signature needs.
public enum ArgumentValue: Hashable, Sendable {
    case `nil`
    case boolean
    case integer
    case float(Double)
    case string(String)
    case table
    case function
    case thread
    /// `typeName` is the catalogue type the value belongs to (`file`), when
    /// the host knows it.
    case userdata(typeName: String?)

    var luaTypeName: String {
        switch self {
        case .nil: return "nil"
        case .boolean: return "boolean"
        case .integer, .float: return "number"
        case .string: return "string"
        case .table: return "table"
        case .function: return "function"
        case .thread: return "thread"
        case .userdata(let name): return name ?? "userdata"
        }
    }
}

/// Why arguments do not fit a function, worded as Lua's own errors.
public struct ArgumentProblem: Hashable, Sendable, CustomStringConvertible {
    /// The 1-based argument number.
    public let position: Int
    public let expected: String
    /// What was given: a type name, or `no value`.
    public let got: String
    public let functionName: String

    public var description: String {
        "bad argument #\(position) to '\(functionName)' (\(expected) expected, got \(got))"
    }
}

extension Entry {
    /// Checks arguments against the entry's signatures.
    ///
    /// Returns `nil` when some signature accepts them, otherwise the
    /// problem found with the signature that accepted the most leading
    /// arguments. Numbers and strings convert into each other as the
    /// standard library allows (`string` accepts a number; `number` and
    /// `integer` accept a numeric string). Methods are checked without the
    /// receiver.
    public func checkArguments(_ arguments: [ArgumentValue], types: [String: TypeDescription] = [:]) -> ArgumentProblem? {
        guard !signatures.isEmpty else { return nil }
        var best: ArgumentProblem?
        for signature in signatures {
            guard let problem = signature.check(arguments, types: types, functionName: shortName) else { return nil }
            if best == nil || problem.position > best!.position { best = problem }
        }
        return best
    }
}

extension Signature {
    func check(_ arguments: [ArgumentValue], types: [String: TypeDescription],
               functionName: String) -> ArgumentProblem? {
        if let style = self.arguments {
            return check(arguments, style: style, types: types, functionName: functionName)
        }
        for (offset, parameter) in parameters.enumerated() {
            guard let expression = try? TypeExpression(parsing: parameter.type) else { continue }
            let values = parameter.variadic ? Array(arguments.dropFirst(offset)) : (offset < arguments.count ? [arguments[offset]] : [])
            if values.isEmpty {
                if parameter.optional || parameter.variadic { continue }
                return ArgumentProblem(position: offset + 1, expected: expression.description,
                                       got: "no value", functionName: functionName)
            }
            for (index, value) in values.enumerated() {
                if value == .nil && parameter.optional { continue }
                if !expression.accepts(value, types: types) {
                    return ArgumentProblem(position: offset + index + 1, expected: expression.description,
                                           got: value.luaTypeName, functionName: functionName)
                }
            }
        }
        return nil
    }
}

extension Signature {
    /// Checks a call that names its arguments, as far as the types of the
    /// values say: what is inside the table is for the interpreter to check.
    private func check(_ arguments: [ArgumentValue], style: ArgumentStyle, types: [String: TypeDescription],
                       functionName: String) -> ArgumentProblem? {
        func problem(_ position: Int, _ expected: String) -> ArgumentProblem {
            ArgumentProblem(position: position, expected: expected,
                            got: position <= arguments.count ? arguments[position - 1].luaTypeName : "no value",
                            functionName: functionName)
        }
        let most = style == .value && parameters.count > 1 ? 2 : (parameters.isEmpty && shared == nil && style != .fields ? 0 : 1)
        if arguments.count > most { return problem(most + 1, "no value") }
        let first = arguments.first ?? .nil
        if style == .value {
            guard let subject = parameters.first else { return nil }
            if arguments.isEmpty && !subject.optional { return problem(1, subject.type) }
            let expression = (try? TypeExpression(parsing: subject.type)) ?? .named("any")
            if !(first == .nil && subject.optional) && !expression.accepts(first, types: types) {
                return problem(1, expression.description)
            }
            return arguments.count < 2 || arguments[1] == .table || arguments[1] == .nil ? nil : problem(2, "table")
        }
        if first == .table { return nil }
        let subject = parameters.first { $0.subject }
        let others = parameters.contains { !$0.subject && !$0.optional && !$0.variadic }
        if first == .nil { return parameters.contains { !$0.optional && !$0.variadic } ? problem(1, "table") : nil }
        guard let subject, !others, let expression = try? TypeExpression(parsing: subject.type) else {
            return problem(1, "table")
        }
        return expression.accepts(first, types: types) ? nil : problem(1, expression.description)
    }
}

extension TypeExpression {
    /// Whether a value is one the expression allows.
    public func accepts(_ value: ArgumentValue, types: [String: TypeDescription] = [:]) -> Bool {
        switch self {
        case .optional(let wrapped):
            return value == .nil || wrapped.accepts(value, types: types)
        case .union(let members):
            return members.contains { $0.accepts(value, types: types) }
        case .array:
            return value == .table
        case .named(let name):
            switch (name, value) {
            case ("any", _), ("nil", .nil), ("boolean", .boolean), ("table", .table),
                 ("function", .function), ("thread", .thread), ("userdata", .userdata):
                return true
            case ("number", .integer), ("number", .float), ("integer", .integer):
                return true
            case ("integer", .float(let number)):
                return number.rounded() == number && number.isFinite
            case ("number", .string(let text)):
                return Self.numericValue(text) != nil
            case ("integer", .string(let text)):
                guard let number = Self.numericValue(text) else { return false }
                return number.rounded() == number
            case ("string", .string), ("string", .integer), ("string", .float), ("colour", .string):
                return true
            case (_, .table) where Self.shapeNames.contains(name):
                return true
            case (_, .userdata(let typeName)):
                if let typeName { return typeName == name }
                return types[name]?.luaType == "userdata"
            case (_, .table):
                return types[name]?.luaType == "table"
            default:
                return false
            }
        }
    }

    private static func numericValue(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if let integer = Int64(trimmed) { return Double(integer) }
        if trimmed.lowercased().hasPrefix("0x"), let integer = Int64(trimmed.dropFirst(2), radix: 16) {
            return Double(integer)
        }
        return Double(trimmed)
    }
}
