import Foundation

/// Line-based automatic indentation for Lua.
///
/// The rules are deliberately simple so that they also work on code that is
/// half typed (and so does not parse yet):
/// - A new line keeps the indentation of the line it was split from, plus one
///   level when that line opens more blocks than it closes (`then`, `do`,
///   `repeat`, `function`, `else`, `{`, `(`, `[`).
/// - A line that starts with `end`, `else`, `elseif`, `until` or a closing
///   bracket is moved one level left of the block it closes when the return
///   key is pressed on it.
/// - Return between a pair of brackets, as in `{|}`, puts the closing bracket
///   on its own line.
enum LuaIndenter {
    static let indentWidth = 2

    /// A replacement to make in place of inserting a line break.
    struct Edit: Equatable {
        /// The range to replace, in UTF-16 units.
        var range: NSRange
        var text: String
        /// Where the caret goes afterwards, in UTF-16 units.
        var caretLocation: Int
    }

    /// The edit for the return key, with `selection` the current selection
    /// in `text`.
    static func lineBreak(in text: String, selection: NSRange) -> Edit {
        let string = text as NSString
        let location = min(max(0, selection.location), string.length)
        let selection = NSRange(location: location, length: min(selection.length, string.length - location))
        let lineStart = startOfLine(at: selection.location, in: string)
        let before = string.substring(with: NSRange(location: lineStart, length: selection.location - lineStart))

        let currentIndent = indentation(of: before)
        let tokens = tokenize(before)
        var lineIndent = currentIndent
        if let first = tokens.first, leadingClosers.contains(first) {
            let target = max(0, expectedIndentation(after: previousLine(before: lineStart, in: string)) - indentWidth)
            lineIndent = min(currentIndent, target)
        }
        let newIndent = lineIndent + (netOpenings(tokens) > 0 ? indentWidth : 0)

        let lineChanged = lineIndent != currentIndent
        let prefix = lineChanged ? spaces(lineIndent) + before.drop(while: isIndentation) : ""
        var replacement = prefix + "\n" + spaces(newIndent)
        let caretOffset = (replacement as NSString).length

        let lastCharacter = before.last(where: { !$0.isWhitespace })
        if selection.upperBound < string.length, let open = lastCharacter, let close = brackets[open],
           string.substring(with: NSRange(location: selection.upperBound, length: 1)) == String(close) {
            replacement += "\n" + spaces(lineIndent)
        }

        let start = lineChanged ? lineStart : selection.location
        return Edit(range: NSRange(location: start, length: selection.upperBound - start),
                    text: replacement,
                    caretLocation: start + caretOffset)
    }

    // MARK: - Implementation

    private static let openers: Set<String> = ["then", "do", "repeat", "function", "else", "{", "(", "["]
    private static let closers: Set<String> = ["end", "until", "}", ")", "]"]
    private static let leadingClosers: Set<String> = ["end", "else", "elseif", "until", "}", ")", "]"]
    private static let brackets: [Character: Character] = ["{": "}", "(": ")", "[": "]"]

    private static func isIndentation(_ c: Character) -> Bool { c == " " || c == "\t" }

    private static func spaces(_ count: Int) -> String { String(repeating: " ", count: count) }

    /// Width of the line's leading whitespace, counting a tab as one level.
    static func indentation(of line: String) -> Int {
        line.prefix(while: isIndentation).reduce(0) { $0 + ($1 == "\t" ? indentWidth : 1) }
    }

    /// Blocks opened minus blocks closed on a line. A closer at the start of
    /// the line is not counted: it already moved the line itself left.
    static func netOpenings(_ tokens: [String]) -> Int {
        var net = 0
        for (index, token) in tokens.enumerated() {
            if openers.contains(token) {
                net += 1
            } else if closers.contains(token), index > 0 {
                net -= 1
            }
        }
        return net
    }

    private static func expectedIndentation(after line: String?) -> Int {
        guard let line else { return 0 }
        return indentation(of: line) + (netOpenings(tokenize(line)) > 0 ? indentWidth : 0)
    }

    /// The nearest line above `location` that is not blank.
    private static func previousLine(before location: Int, in string: NSString) -> String? {
        var end = location
        while end > 0 {
            let start = startOfLine(at: end - 1, in: string)
            let line = string.substring(with: NSRange(location: start, length: end - 1 - start))
            if !line.allSatisfy(\.isWhitespace) {
                return line
            }
            end = start
        }
        return nil
    }

    /// The location just after the line break before `location`.
    private static func startOfLine(at location: Int, in string: NSString) -> Int {
        let found = string.range(of: "\n", options: .backwards,
                                 range: NSRange(location: 0, length: location))
        return found.location == NSNotFound ? 0 : found.upperBound
    }

    /// Keywords and brackets on a line, leaving out strings and comments.
    static func tokenize(_ line: String) -> [String] {
        var tokens: [String] = []
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "-", i + 1 < chars.count, chars[i + 1] == "-" {
                break  // comment
            } else if c == "\"" || c == "'" {
                i += 1
                while i < chars.count, chars[i] != c {
                    if chars[i] == "\\" { i += 1 }
                    i += 1
                }
                i += 1
            } else if c == "[", i + 1 < chars.count, chars[i + 1] == "[" || chars[i + 1] == "=" {
                break  // long string; the rest of the line is its text
            } else if c.isLetter || c == "_" {
                var word = ""
                while i < chars.count, chars[i].isLetter || chars[i].isNumber || chars[i] == "_" {
                    word.append(chars[i])
                    i += 1
                }
                tokens.append(word)
            } else {
                if "{}()[]".contains(c) {
                    tokens.append(String(c))
                }
                i += 1
            }
        }
        return tokens
    }
}
