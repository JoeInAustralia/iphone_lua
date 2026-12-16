/// A Lua token. Positions are UTF-16 offsets, the unit `NSRange` uses.
public struct LuaToken: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case name
        case keyword
        case number
        case string
        case comment
        /// Punctuation and operators: `.`, `..`, `:`, `(`, `==`, ...
        case symbol
    }

    public var kind: Kind
    public var text: String
    public var range: Range<Int>
    /// For strings and comments: whether the closing delimiter is there.
    /// Code being typed is often unfinished.
    public var isTerminated: Bool

    public init(kind: Kind, text: String, range: Range<Int>, isTerminated: Bool = true) {
        self.kind = kind
        self.text = text
        self.range = range
        self.isTerminated = isTerminated
    }

    /// For a string token: its contents without quotes or brackets, escapes
    /// left as written.
    public var stringContents: String {
        guard kind == .string else { return text }
        let utf16 = Array(text.utf16)
        if let first = utf16.first, first == u("\"") || first == u("'") {
            let end = isTerminated && utf16.count >= 2 ? utf16.count - 1 : utf16.count
            return String(decoding: utf16[1..<max(1, end)], as: UTF16.self)
        }
        // Long string: [==[ ... ]==]
        var level = 0
        var i = 1
        while i < utf16.count && utf16[i] == u("=") { level += 1; i += 1 }
        let start = min(utf16.count, i + 1)
        let end = isTerminated ? max(start, utf16.count - level - 2) : utf16.count
        return String(decoding: utf16[start..<end], as: UTF16.self)
    }
}

/// Splits Lua source into tokens. Tolerates unfinished code: an unclosed
/// string or comment runs to the end of its line (or of the text, for long
/// brackets) and is marked unterminated. Whitespace is skipped.
public enum LuaLexer {
    public static let keywords: Set<String> = [
        "and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto", "if",
        "in", "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while",
    ]

    private static let threeCharacterSymbols: Set<String> = ["..."]
    private static let twoCharacterSymbols: Set<String> = ["..", "==", "~=", "<=", ">=", "//", "::", "<<", ">>"]

    public static func tokens(in text: String) -> [LuaToken] {
        tokens(in: Array(text.utf16))
    }

    public static func tokens(in source: [UInt16]) -> [LuaToken] {
        var tokens: [LuaToken] = []
        var i = 0
        let n = source.count

        func string(_ range: Range<Int>) -> String {
            String(decoding: source[range], as: UTF16.self)
        }
        func at(_ index: Int) -> UInt16 { index < n ? source[index] : 0 }

        /// The level of a long bracket opening at `index` (`[[` is 0,
        /// `[==[` is 2), or nil.
        func longBracketLevel(at index: Int) -> Int? {
            guard at(index) == u("[") else { return nil }
            var j = index + 1
            var level = 0
            while at(j) == u("=") { level += 1; j += 1 }
            return at(j) == u("[") ? level : nil
        }

        /// Finds the end of a long bracket body starting at `index`.
        func closeLongBracket(from index: Int, level: Int) -> (end: Int, terminated: Bool) {
            var j = index
            while j < n {
                if source[j] == u("]") {
                    var k = j + 1
                    var count = 0
                    while at(k) == u("=") { count += 1; k += 1 }
                    if count == level && at(k) == u("]") { return (k + 1, true) }
                }
                j += 1
            }
            return (n, false)
        }

        while i < n {
            let c = source[i]
            if isSpace(c) { i += 1; continue }
            let start = i

            // Comments.
            if c == u("-") && at(i + 1) == u("-") {
                i += 2
                if let level = longBracketLevel(at: i) {
                    let close = closeLongBracket(from: i + level + 2, level: level)
                    i = close.end
                    tokens.append(LuaToken(kind: .comment, text: string(start..<i), range: start..<i,
                                           isTerminated: close.terminated))
                } else {
                    while i < n && !isNewline(source[i]) { i += 1 }
                    tokens.append(LuaToken(kind: .comment, text: string(start..<i), range: start..<i))
                }
                continue
            }

            // Names and keywords.
            if isNameStart(c) {
                i += 1
                while i < n && isNameContinue(source[i]) { i += 1 }
                let word = string(start..<i)
                tokens.append(LuaToken(kind: keywords.contains(word) ? .keyword : .name, text: word, range: start..<i))
                continue
            }

            // Numbers, including `.5` and hexadecimal with exponents.
            if isDigit(c) || (c == u(".") && isDigit(at(i + 1))) {
                let hex = c == u("0") && (at(i + 1) == u("x") || at(i + 1) == u("X"))
                if hex { i += 2 }
                while i < n {
                    let d = source[i]
                    if isNameContinue(d) || d == u(".") {
                        i += 1
                    } else if (d == u("+") || d == u("-")),
                              let previous = i > start ? source[i - 1] : nil,
                              hex ? (previous == u("p") || previous == u("P")) : (previous == u("e") || previous == u("E")) {
                        i += 1
                    } else {
                        break
                    }
                }
                tokens.append(LuaToken(kind: .number, text: string(start..<i), range: start..<i))
                continue
            }

            // Quoted strings.
            if c == u("\"") || c == u("'") {
                i += 1
                var terminated = false
                while i < n {
                    let d = source[i]
                    if d == u("\\") {
                        // `\z` skips following whitespace, including newlines.
                        if at(i + 1) == u("z") {
                            i += 2
                            while i < n && isSpace(source[i]) { i += 1 }
                        } else {
                            i += 2
                        }
                        continue
                    }
                    if isNewline(d) { break }
                    i += 1
                    if d == c { terminated = true; break }
                }
                i = min(i, n)
                tokens.append(LuaToken(kind: .string, text: string(start..<i), range: start..<i, isTerminated: terminated))
                continue
            }

            // Long strings.
            if let level = longBracketLevel(at: i) {
                let close = closeLongBracket(from: i + level + 2, level: level)
                i = close.end
                tokens.append(LuaToken(kind: .string, text: string(start..<i), range: start..<i,
                                       isTerminated: close.terminated))
                continue
            }

            // Symbols.
            var length = 1
            if i + 3 <= n, threeCharacterSymbols.contains(string(i..<i + 3)) {
                length = 3
            } else if i + 2 <= n, twoCharacterSymbols.contains(string(i..<i + 2)) {
                length = 2
            } else if UTF16.isLeadSurrogate(c) && i + 1 < n {
                length = 2
            }
            i += length
            tokens.append(LuaToken(kind: .symbol, text: string(start..<i), range: start..<i))
        }
        return tokens
    }

    static func isSpace(_ c: UInt16) -> Bool {
        c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x0B || c == 0x0C
    }

    static func isNewline(_ c: UInt16) -> Bool { c == 0x0A || c == 0x0D }

    static func isDigit(_ c: UInt16) -> Bool { c >= 0x30 && c <= 0x39 }

    static func isNameStart(_ c: UInt16) -> Bool {
        (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F
    }

    static func isNameContinue(_ c: UInt16) -> Bool { isNameStart(c) || isDigit(c) }
}

@inline(__always) func u(_ scalar: Unicode.Scalar) -> UInt16 { UInt16(scalar.value) }
