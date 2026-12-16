import Foundation

/// A value returned from Lua code.
public enum LuaValue: Equatable, Hashable, Sendable {
    case `nil`
    case boolean(Bool)
    case integer(Int64)
    case number(Double)
    case string(String)
    /// A table, function, userdata or thread. `description` is the value as
    /// Lua's `tostring` shows it (honouring `__tostring`).
    case other(typeName: String, description: String)

    /// The Lua type name, as `type()` returns it.
    public var typeName: String {
        switch self {
        case .nil: return "nil"
        case .boolean: return "boolean"
        case .integer, .number: return "number"
        case .string: return "string"
        case .other(let typeName, _): return typeName
        }
    }
}

extension LuaValue: CustomStringConvertible {
    /// The value as Lua's `tostring` shows it.
    public var description: String {
        switch self {
        case .nil: return "nil"
        case .boolean(let b): return b ? "true" : "false"
        case .integer(let i): return String(i)
        case .number(let d): return LuaValue.format(d)
        case .string(let s): return s
        case .other(_, let description): return description
        }
    }

    /// Formats a float the way Lua 5.4 does ("%.14g", with ".0" added when
    /// the result looks like an integer).
    static func format(_ d: Double) -> String {
        if d.isNaN { return d.sign == .minus ? "-nan" : "nan" }
        if d.isInfinite { return d < 0 ? "-inf" : "inf" }
        let s = String(format: "%.14g", d)
        if s.allSatisfy({ $0 == "-" || $0.isASCII && $0.isNumber }) {
            return s + ".0"
        }
        return s
    }
}

extension LuaValue: ExpressibleByNilLiteral, ExpressibleByBooleanLiteral,
    ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral, ExpressibleByStringLiteral {
    public init(nilLiteral: ()) { self = .nil }
    public init(booleanLiteral value: Bool) { self = .boolean(value) }
    public init(integerLiteral value: Int64) { self = .integer(value) }
    public init(floatLiteral value: Double) { self = .number(value) }
    public init(stringLiteral value: String) { self = .string(value) }
}
