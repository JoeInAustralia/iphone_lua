/// The blocks of a Lua document: `function ... end`, `if ... end`,
/// `repeat ... until`, and so on, plus brackets. Positions are UTF-16
/// offsets, the unit `NSRange` uses. Tolerates unfinished code: a block
/// that is never closed has no closer, and a stray `end` is reported.
public struct LuaBlockStructure: Sendable {
    public struct Block: Hashable, Sendable {
        public enum Kind: Hashable, Sendable {
            case function, `if`, `while`, `for`, `do`, `repeat`
            case parentheses, brackets, braces
        }

        public var kind: Kind
        /// The keyword or bracket that opens the block.
        public var opener: Range<Int>
        /// The `end`, `until` or closing bracket; nil while it is missing.
        public var closer: Range<Int>?
        /// Keywords that belong to the block in between: `then`, `elseif`,
        /// `else`, and the `do` of a loop.
        public var middles: [Range<Int>]
        /// Nesting among keyword blocks, from 0. Brackets have the depth of
        /// the keyword block they are in.
        public var depth: Int

        public var isKeywordBlock: Bool {
            switch kind {
            case .parentheses, .brackets, .braces: return false
            default: return true
            }
        }

        /// The opener, the middles and the closer, in order.
        public var parts: [Range<Int>] {
            [opener] + middles + (closer.map { [$0] } ?? [])
        }
    }

    /// Every block, ordered by opener.
    public let blocks: [Block]
    /// Closers with no opener, such as an extra `end`.
    public let unmatchedClosers: [Range<Int>]

    public init(text: String) {
        self.init(tokens: LuaLexer.tokens(in: text))
    }

    public init(tokens: [LuaToken]) {
        var blocks: [Block] = []
        var unmatched: [Range<Int>] = []
        // Indices into `blocks` of the blocks still open, innermost last.
        var open: [Int] = []
        // Loops waiting for their `do`.
        var loopsAwaitingDo: Set<Int> = []
        var keywordDepth = 0

        func push(_ kind: Block.Kind, _ token: LuaToken) {
            let block = Block(kind: kind, opener: token.range, closer: nil, middles: [], depth: keywordDepth)
            open.append(blocks.count)
            blocks.append(block)
            if block.isKeywordBlock { keywordDepth += 1 }
        }

        /// Closes the innermost open block if `accepts` takes its kind.
        /// Brackets left open inside a keyword block are given up on when
        /// the keyword block closes, so one missing `)` doesn't spoil the
        /// rest of the document.
        func close(_ token: LuaToken, accepts: (Block.Kind) -> Bool, keyword: Bool) {
            var index = open.count - 1
            while index >= 0 {
                let kind = blocks[open[index]].kind
                if accepts(kind) { break }
                // A keyword closer skips unclosed brackets; a bracket closer
                // does not reach past a keyword block.
                if !keyword || blocks[open[index]].isKeywordBlock { index = -1; break }
                index -= 1
            }
            guard index >= 0 else {
                unmatched.append(token.range)
                return
            }
            let blockIndex = open[index]
            blocks[blockIndex].closer = token.range
            for closed in open[index...] {
                if blocks[closed].isKeywordBlock { keywordDepth -= 1 }
                loopsAwaitingDo.remove(closed)
            }
            open.removeSubrange(index...)
        }

        for token in tokens {
            switch token.kind {
            case .keyword:
                switch token.text {
                case "function": push(.function, token)
                case "if": push(.if, token)
                case "while", "for":
                    push(token.text == "while" ? .while : .for, token)
                    loopsAwaitingDo.insert(blocks.count - 1)
                case "repeat": push(.repeat, token)
                case "do":
                    if let top = open.last, loopsAwaitingDo.contains(top) {
                        loopsAwaitingDo.remove(top)
                        blocks[top].middles.append(token.range)
                    } else {
                        push(.do, token)
                    }
                case "then", "elseif", "else":
                    if let top = open.last, blocks[top].kind == .if {
                        blocks[top].middles.append(token.range)
                    }
                case "end":
                    close(token, accepts: { [.function, .if, .while, .for, .do].contains($0) }, keyword: true)
                case "until":
                    close(token, accepts: { $0 == .repeat }, keyword: true)
                default:
                    break
                }
            case .symbol:
                switch token.text {
                case "(": push(.parentheses, token)
                case "[": push(.brackets, token)
                case "{": push(.braces, token)
                case ")": close(token, accepts: { $0 == .parentheses }, keyword: false)
                case "]": close(token, accepts: { $0 == .brackets }, keyword: false)
                case "}": close(token, accepts: { $0 == .braces }, keyword: false)
                default: break
                }
            default:
                break
            }
        }
        self.blocks = blocks
        self.unmatchedClosers = unmatched
    }

    /// The block whose opener, middle or closer the caret is on: inside the
    /// token, or just before or after it. When two tokens touch the caret,
    /// the one it is inside wins, then the one just before it.
    public func block(at location: Int) -> Block? {
        var touching: (block: Block, score: Int)?
        for block in blocks {
            if block.opener.lowerBound > location { break }
            for part in block.parts where part.lowerBound <= location && location <= part.upperBound {
                let score: Int
                if part.lowerBound < location && location < part.upperBound {
                    score = 3
                } else if part.upperBound == location {
                    score = 2
                } else {
                    score = 1
                }
                if score > (touching?.score ?? 0) { touching = (block, score) }
            }
        }
        return touching?.block
    }
}
