import CLua
import Foundation

/// Writes a table's contents as text, for people to read. Runs no Lua code
/// and allocates nothing in the Lua state, so it cannot raise Lua errors.
struct TableDescriber {
    private let L: OpaquePointer?
    /// The tables being written, to notice one inside itself.
    private var open: Set<UnsafeRawPointer> = []
    /// How many more items to write, in all.
    private var remaining = 200
    private static let maximumDepth = 4
    private static let lineLength = 44

    init(_ L: OpaquePointer?) {
        self.L = L
    }

    /// The table at `index` on the stack.
    mutating func describe(_ index: Int32) -> String {
        let index = lua_absindex(L, index)
        guard let identity = lua_topointer(L, index), !open.contains(identity),
              open.count < Self.maximumDepth, lua_checkstack(L, 4) != 0 else { return "{…}" }
        open.insert(identity)
        defer { open.remove(identity) }
        let top = lua_gettop(L)
        defer { lua_settop(L, top) }

        var items: [String] = []
        var isTruncated = false
        // The list part, in order.
        var count: lua_Integer = 0
        while true {
            if lua_rawgeti(L, index, count + 1) == LUA_TNIL { break }
            guard remaining > 0 else {
                isTruncated = true
                break
            }
            remaining -= 1
            count += 1
            items.append(value(-1))
            lua_settop(L, top)
        }
        lua_settop(L, top)

        // Everything else, by key.
        var fields: [(key: String, value: String)] = []
        if !isTruncated {
            lua_pushnil(L)
            while lua_next(L, index) != 0 {
                if !isListKey(-2, count: count) {
                    guard remaining > 0 else {
                        isTruncated = true
                        break
                    }
                    remaining -= 1
                    fields.append((key(-2), value(-1)))
                }
                lua_settop(L, top + 1)  // keeps the key
            }
            lua_settop(L, top)
        }
        fields.sort { $0.key < $1.key }
        items += fields.map { "\($0.key) = \($0.value)" }
        if isTruncated { items.append("…") }

        let line = "{" + items.joined(separator: ", ") + "}"
        let isMultiline = items.contains { $0.contains("\n") }
        guard isMultiline || !fields.isEmpty && line.count > Self.lineLength else { return line }
        let lines = items.map { "  " + $0.replacingOccurrences(of: "\n", with: "\n  ") }
        return "{\n" + lines.joined(separator: ",\n") + "\n}"
    }

    private func isListKey(_ index: Int32, count: lua_Integer) -> Bool {
        guard lua_isinteger(L, index) != 0 else { return false }
        let key = lua_tointegerx(L, index, nil)
        return key >= 1 && key <= count
    }

    private func key(_ index: Int32) -> String {
        if lua_type(L, index) == LUA_TSTRING {
            let text = string(index)
            if Self.isName(text) { return text }
        }
        return "[" + scalar(index) + "]"
    }

    private mutating func value(_ index: Int32) -> String {
        lua_type(L, index) == LUA_TTABLE ? describe(index) : scalar(index)
    }

    private func scalar(_ index: Int32) -> String {
        let type = lua_type(L, index)
        switch type {
        case LUA_TBOOLEAN:
            return lua_toboolean(L, index) != 0 ? "true" : "false"
        case LUA_TNUMBER:
            // Not lua_tolstring: it would turn a key into a string.
            return lua_isinteger(L, index) != 0
                ? String(lua_tointegerx(L, index, nil))
                : LuaValue.format(lua_tonumberx(L, index, nil))
        case LUA_TSTRING:
            return Self.quoted(string(index))
        default:
            return String(cString: lua_typename(L, type))
        }
    }

    /// The string at `index`, which must be one.
    private func string(_ index: Int32) -> String {
        var length = 0
        guard let pointer = lua_tolstring(L, index, &length) else { return "" }
        return String(decoding: UnsafeRawBufferPointer(start: pointer, count: length), as: UTF8.self)
    }

    private static func quoted(_ text: String) -> String {
        var result = "\""
        for character in text.unicodeScalars {
            switch character {
            case "\"": result += "\\\""
            case "\\": result += "\\\\"
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            default: result.unicodeScalars.append(character)
            }
        }
        return result + "\""
    }

    private static let keywords: Set<String> = [
        "and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto", "if", "in",
        "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while",
    ]

    private static func isName(_ text: String) -> Bool {
        guard let first = text.utf8.first, !(48...57).contains(first), !keywords.contains(text) else { return false }
        return text.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 95
        }
    }
}
