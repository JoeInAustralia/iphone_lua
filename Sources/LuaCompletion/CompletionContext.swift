/// Where the caret is, as far as completion is concerned.
public struct CompletionContext: Hashable, Sendable {
    public enum Position: Hashable, Sendable {
        /// Typing a name: a variable, function, keyword or template.
        case identifier
        /// After `receiver.` or `receiver:`.
        case member(receiver: Receiver, colon: Bool)
        /// Inside the string of `require "..."`.
        case moduleName
        /// Naming something new: after `local`, `for` or `function`.
        case declaration(after: String)
        /// In a comment or an ordinary string.
        case none
    }

    public enum Receiver: Hashable, Sendable {
        /// A name or dotted path: `string`, `player.position`.
        case path([String])
        /// A string literal, as in `("abc"):upper()`.
        case string
        /// Something else, such as a call result.
        case unknown
    }

    public var position: Position
    /// The text typed so far: from the start of the word to the caret.
    public var prefix: String
    /// The text a completion replaces: the whole word at the caret.
    public var replacement: Range<Int>
    /// Nothing but indentation comes before the word on its line.
    public var atLineStart: Bool
    /// The call whose arguments the caret is among.
    public var call: CallArguments?

    /// Works out the context at `cursor` (a UTF-16 offset).
    public static func at(_ cursor: Int, tokens: [LuaToken], source: [UInt16]) -> CompletionContext {
        let code = tokens.filter { $0.kind != .comment }
        var context = CompletionContext(position: .identifier, prefix: "", replacement: cursor..<cursor,
                                        atLineStart: false)

        // In a comment or string?
        for token in tokens where token.range.lowerBound < cursor {
            guard cursor <= token.range.upperBound else { continue }
            switch token.kind {
            case .comment:
                let isLong = token.text.hasPrefix("--[") && (token.text.hasPrefix("--[[") || token.text.hasPrefix("--[="))
                if !isLong || cursor < token.range.upperBound || !token.isTerminated {
                    context.position = .none
                    return context
                }
            case .string:
                if cursor < token.range.upperBound || !token.isTerminated {
                    guard let index = code.firstIndex(of: token), isRequireArgument(index, in: code),
                          token.text.first == "\"" || token.text.first == "'" else {
                        context.position = .none
                        return context
                    }
                    let start = token.range.lowerBound + 1
                    let end = token.isTerminated ? token.range.upperBound - 1 : token.range.upperBound
                    context.position = .moduleName
                    context.replacement = start..<max(start, end)
                    context.prefix = String(decoding: source[start..<min(cursor, source.count)], as: UTF16.self)
                    return context
                }
            default:
                break
            }
        }

        // The word at the caret, and the token before it.
        var previousIndex: Int
        if let index = code.lastIndex(where: { $0.range.lowerBound < cursor && cursor <= $0.range.upperBound }),
           code[index].kind == .name || code[index].kind == .keyword {
            let token = code[index]
            context.replacement = token.range
            context.prefix = String(decoding: source[token.range.lowerBound..<cursor], as: UTF16.self)
            previousIndex = index - 1
        } else if let index = code.lastIndex(where: { $0.range.lowerBound < cursor && cursor <= $0.range.upperBound }),
                  code[index].kind == .number {
            context.position = .none
            return context
        } else {
            previousIndex = (code.lastIndex { $0.range.upperBound <= cursor }) ?? -1
        }

        // Line start?
        var i = context.replacement.lowerBound - 1
        context.atLineStart = true
        while i >= 0 && !LuaLexer.isNewline(source[i]) {
            if source[i] != 0x20 && source[i] != 0x09 { context.atLineStart = false; break }
            i -= 1
        }

        guard previousIndex >= 0 else { return context }
        let previous = code[previousIndex]
        context.call = CallArguments.around(previousIndex, in: code)
        if previous.kind == .symbol && (previous.text == "." || previous.text == ":") {
            context.position = .member(receiver: receiver(endingAt: previousIndex - 1, in: code),
                                       colon: previous.text == ":")
        } else if previous.kind == .keyword && ["local", "for", "goto"].contains(previous.text) {
            context.position = .declaration(after: previous.text)
        } else if previous.kind == .keyword && previous.text == "function" {
            // `function name` declares; an anonymous function has `(` next.
            context.position = .declaration(after: "function")
        } else if previous.kind == .symbol && previous.text == "::" {
            context.position = .declaration(after: "::")
        } else if previous.kind == .symbol && previous.text == ",",
                  isInDeclarationList(previousIndex, in: code) {
            context.position = .declaration(after: ",")
        }
        return context
    }

    /// Whether the string at `index` is the module name of a `require`.
    private static func isRequireArgument(_ index: Int, in code: [LuaToken]) -> Bool {
        guard index >= 1 else { return false }
        if code[index - 1].text == "require" && code[index - 1].kind == .name { return true }
        return index >= 2 && code[index - 1].text == "(" && code[index - 2].text == "require"
    }

    /// The expression a `.` or `:` follows, ending at `index`.
    static func receiver(endingAt index: Int, in code: [LuaToken]) -> Receiver {
        guard index >= 0 else { return .unknown }
        let last = code[index]
        if last.kind == .string { return .string }
        if last.kind == .symbol && last.text == ")" {
            // `("abc"):upper()`
            if index >= 2, code[index - 1].kind == .string, code[index - 2].text == "(",
               index < 3 || code[index - 3].kind != .name {
                return .string
            }
            return .unknown
        }
        guard last.kind == .name else { return .unknown }
        var path = [last.text]
        var i = index - 1
        while i >= 1, code[i].kind == .symbol, code[i].text == ".", code[i - 1].kind == .name {
            path.insert(code[i - 1].text, at: 0)
            i -= 2
        }
        // `a:b().c` or `x[1].y`: not a plain path.
        if i >= 0, code[i].kind == .symbol, [".", ":"].contains(code[i].text) { return .unknown }
        return .path(path)
    }

    /// Whether the comma at `index` separates names after `local` or `for`.
    private static func isInDeclarationList(_ index: Int, in code: [LuaToken]) -> Bool {
        var i = index
        while i >= 1, code[i].text == ",", code[i - 1].kind == .name {
            i -= 2
            if i >= 0 && code[i].kind == .symbol && code[i].text == ">" {
                // `local x <const>, y`
                i -= 3
            }
        }
        return i >= 0 && code[i].kind == .keyword && (code[i].text == "local" || code[i].text == "for")
    }
}
