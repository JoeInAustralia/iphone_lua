/// Re-indents a whole Lua document from its block structure.
///
/// Each line is indented one level deeper than the line that opened the
/// innermost block it is in. A line that starts by closing a block (`end`,
/// `until`, `else`, `elseif` or a closing bracket) lines up with the line
/// that opened it. Several blocks opened on one line, as in `f({`, add a
/// single level. Lines inside a multi-line string or comment are left as
/// they are, and blank lines lose their spaces.
public enum LuaReindenter {
    public static func reindent(_ text: String, indentWidth: Int = 2) -> String {
        let source = Array(text.utf16)
        let tokens = LuaLexer.tokens(in: source)
        let newline: UInt16 = 10

        // Line ranges, without their line breaks.
        var lines: [Range<Int>] = []
        var start = 0
        for (index, unit) in source.enumerated() where unit == newline {
            lines.append(start..<index)
            start = index + 1
        }
        lines.append(start..<source.count)

        struct Opener { var token: String; var lineIndent: Int }
        var stack: [Opener] = []
        var output: [UInt16] = []
        output.reserveCapacity(source.count)
        var tokenIndex = 0
        let space = UInt16(UInt8(ascii: " "))
        let tab = UInt16(UInt8(ascii: "\t"))
        let leadingClosers: Set<String> = ["end", "until", "else", "elseif", "}", ")", "]"]

        /// Updates the stack with the tokens that start before `end`.
        /// `lineIndent` is the new indentation of their line, or nil to use
        /// the indentation of the enclosing block's line.
        func processTokens(onLineEndingAt end: Int, lineIndent: Int?) {
            let indent = lineIndent ?? (stack.last.map { $0.lineIndent + indentWidth } ?? 0)
            while tokenIndex < tokens.count, tokens[tokenIndex].range.lowerBound < end {
                let token = tokens[tokenIndex]
                // A token running onto the next line is handled there.
                if token.range.upperBound > end { break }
                tokenIndex += 1
                guard token.kind == .keyword || token.kind == .symbol else { continue }
                switch token.text {
                case "function", "then", "do", "repeat", "{", "(", "[":
                    stack.append(Opener(token: token.text, lineIndent: indent))
                case "else":
                    if !stack.isEmpty { stack.removeLast() }
                    stack.append(Opener(token: token.text, lineIndent: indent))
                case "elseif", "end", "until", "}", ")", "]":
                    if !stack.isEmpty { stack.removeLast() }
                default:
                    break
                }
            }
        }

        for (lineNumber, line) in lines.enumerated() {
            if lineNumber > 0 { output.append(newline) }
            // A line that starts inside a long string or comment keeps its text.
            if tokenIndex < tokens.count,
               tokens[tokenIndex].range.lowerBound < line.lowerBound,
               tokens[tokenIndex].range.upperBound > line.lowerBound {
                output.append(contentsOf: source[line])
                if tokens[tokenIndex].range.upperBound <= line.upperBound { tokenIndex += 1 }
                // Tokens after the long one on this line still count.
                processTokens(onLineEndingAt: line.upperBound, lineIndent: nil)
                continue
            }
            var contentStart = line.lowerBound
            while contentStart < line.upperBound, source[contentStart] == space || source[contentStart] == tab {
                contentStart += 1
            }
            if contentStart == line.upperBound {
                continue  // blank
            }
            let firstToken = tokenIndex < tokens.count && tokens[tokenIndex].range.lowerBound < line.upperBound
                ? tokens[tokenIndex] : nil
            let indent: Int
            if let firstToken, firstToken.kind == .keyword || firstToken.kind == .symbol,
               leadingClosers.contains(firstToken.text), let top = stack.last {
                indent = top.lineIndent
            } else {
                indent = stack.last.map { $0.lineIndent + indentWidth } ?? 0
            }
            output.append(contentsOf: Array(repeating: space, count: indent))
            output.append(contentsOf: source[contentStart..<line.upperBound])
            processTokens(onLineEndingAt: line.upperBound, lineIndent: indent)
        }
        return String(decoding: output, as: UTF16.self)

    }
}
