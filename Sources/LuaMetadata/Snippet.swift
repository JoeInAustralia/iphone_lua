/// A template in the LSP snippet syntax: `string.find(${1:s}, ${2:pattern})`.
///
/// Supported: tabstops (`$1`, `${1}`), placeholders (`${1:text}`, nested),
/// choices (`${1|a,b|}`), the final position `$0`, and variables (`$NAME`,
/// `${NAME:default}`). Variable transforms are not supported. `\` escapes
/// `$`, `}` and `\`, and inside a choice also `,` and `|`.
public struct Snippet: Hashable, Sendable {
    public indirect enum Element: Hashable, Sendable {
        case text(String)
        case tabstop(Int)
        case placeholder(Int, [Element])
        case choice(Int, [String])
        case variable(String, default: [Element]?)
    }

    public let elements: [Element]

    public struct ParseError: Error, Equatable, CustomStringConvertible {
        public let snippet: String
        public let offset: Int
        public let reason: String
        public var description: String { "invalid snippet at character \(offset): \(reason)" }
    }

    public init(elements: [Element]) {
        self.elements = elements
    }

    public init(parsing text: String) throws {
        var parser = Parser(source: text)
        elements = try parser.parseSequence(inside: false)
    }

    /// `text` with the characters that the snippet syntax treats specially
    /// escaped, so that it is inserted literally.
    public static func escape(_ text: String) -> String {
        var result = ""
        for character in text {
            if character == "\\" || character == "$" || character == "}" { result.append("\\") }
            result.append(character)
        }
        return result
    }

    /// One position the user can move to after insertion.
    public struct Stop: Hashable, Sendable {
        /// The tabstop number. Stops are visited in increasing order, and
        /// `0`, the final position, last.
        public let index: Int
        /// Where the stop's text is, as UTF-16 offsets in the expanded text
        /// (the unit `NSRange` uses). Several ranges are linked copies: an
        /// edit to one is made to all of them.
        public let ranges: [Range<Int>]
        /// For a choice: the options. The first one is inserted.
        public let choices: [String]?

        public init(index: Int, ranges: [Range<Int>], choices: [String]? = nil) {
            self.index = index
            self.ranges = ranges
            self.choices = choices
        }
    }

    public struct Expansion: Hashable, Sendable {
        /// The text to insert.
        public let text: String
        /// Positions to visit, in order. The last is always index 0; it is
        /// added at the end of the text when the snippet has no `$0`.
        public let stops: [Stop]

        public init(text: String, stops: [Stop]) {
            self.text = text
            self.stops = stops
        }
    }

    /// The text to insert and its placeholder positions.
    ///
    /// - Parameter variable: Returns the value of a variable such as
    ///   `TM_SELECTED_TEXT`, or `nil` to use its default.
    public func expand(variable: (String) -> String? = { _ in nil }) -> Expansion {
        var defaults: [Int: [Element]] = [:]
        var choices: [Int: [String]] = [:]
        collectDefaults(elements, into: &defaults, choices: &choices)

        var text = ""
        var length = 0
        var ranges: [Int: [Range<Int>]] = [:]

        func render(_ elements: [Element], depth: Int) {
            for element in elements {
                switch element {
                case .text(let string):
                    text += string
                    length += string.utf16.count
                case .tabstop(let index), .placeholder(let index, _), .choice(let index, _):
                    let start = length
                    if depth < 32 {
                        if let choice = choices[index] {
                            let first = choice.first ?? ""
                            text += first
                            length += first.utf16.count
                        } else if let content = defaults[index] {
                            render(content, depth: depth + 1)
                        }
                    }
                    ranges[index, default: []].append(start..<length)
                case .variable(let name, let fallback):
                    if let value = variable(name) {
                        text += value
                        length += value.utf16.count
                    } else if let fallback {
                        render(fallback, depth: depth + 1)
                    }
                }
            }
        }
        render(elements, depth: 0)

        var stops = ranges.keys.filter { $0 != 0 }.sorted().map {
            Stop(index: $0, ranges: ranges[$0]!, choices: choices[$0])
        }
        stops.append(Stop(index: 0, ranges: ranges[0] ?? [length..<length], choices: choices[0]))
        return Expansion(text: text, stops: stops)
    }

    /// The text with every placeholder at its default and no stops.
    public var plainText: String { expand().text }

    private func collectDefaults(_ elements: [Element], into defaults: inout [Int: [Element]],
                                 choices: inout [Int: [String]]) {
        for element in elements {
            switch element {
            case .placeholder(let index, let content):
                if defaults[index] == nil && choices[index] == nil { defaults[index] = content }
                collectDefaults(content, into: &defaults, choices: &choices)
            case .choice(let index, let options):
                if defaults[index] == nil && choices[index] == nil { choices[index] = options }
            case .variable(_, let fallback?):
                collectDefaults(fallback, into: &defaults, choices: &choices)
            case .text, .tabstop, .variable:
                break
            }
        }
    }

    private struct Parser {
        let source: String
        let characters: [Character]
        var position = 0

        init(source: String) {
            self.source = source
            self.characters = Array(source)
        }

        mutating func parseSequence(inside: Bool) throws -> [Element] {
            var elements: [Element] = []
            var text = ""
            func flush() {
                if !text.isEmpty { elements.append(.text(text)); text = "" }
            }
            while position < characters.count {
                let character = characters[position]
                if character == "\\", position + 1 < characters.count,
                   "$}\\".contains(characters[position + 1]) {
                    text.append(characters[position + 1])
                    position += 2
                } else if character == "}" && inside {
                    break
                } else if character == "$", let element = try parseDollar() {
                    flush()
                    elements.append(element)
                } else {
                    text.append(character)
                    position += 1
                }
            }
            flush()
            return elements
        }

        /// Parses what starts at a `$`, or returns `nil` (leaving the `$` as
        /// text) when it starts nothing.
        mutating func parseDollar() throws -> Element? {
            let start = position
            position += 1
            if let number = integer() {
                return .tabstop(number)
            }
            if let name = variableName() {
                return .variable(name, default: nil)
            }
            guard peek() == "{" else {
                position = start
                return nil
            }
            position += 1
            if let number = integer() {
                switch peek() {
                case "}":
                    position += 1
                    return .tabstop(number)
                case ":":
                    position += 1
                    let content = try parseSequence(inside: true)
                    try expect("}", openedAt: start)
                    return .placeholder(number, content)
                case "|":
                    position += 1
                    let options = try parseChoiceOptions()
                    guard !options.isEmpty else { throw fail("a choice needs options", at: start) }
                    return .choice(number, options)
                default:
                    throw fail("expected \"}\", \":\" or \"|\" after the tabstop number", at: position)
                }
            }
            if let name = variableName() {
                switch peek() {
                case "}":
                    position += 1
                    return .variable(name, default: nil)
                case ":":
                    position += 1
                    let content = try parseSequence(inside: true)
                    try expect("}", openedAt: start)
                    return .variable(name, default: content)
                case "/":
                    throw fail("variable transforms are not supported", at: position)
                default:
                    throw fail("expected \"}\" or \":\" after the variable name", at: position)
                }
            }
            throw fail("expected a tabstop number or variable name after \"${\"", at: position)
        }

        mutating func parseChoiceOptions() throws -> [String] {
            var options: [String] = []
            var current = ""
            while position < characters.count {
                let character = characters[position]
                if character == "\\", position + 1 < characters.count,
                   "$}\\,|".contains(characters[position + 1]) {
                    current.append(characters[position + 1])
                    position += 2
                } else if character == "," {
                    options.append(current)
                    current = ""
                    position += 1
                } else if character == "|" {
                    options.append(current)
                    position += 1
                    try expect("}", openedAt: position - 1)
                    return options
                } else {
                    current.append(character)
                    position += 1
                }
            }
            throw fail("unterminated choice", at: position)
        }

        mutating func integer() -> Int? {
            let start = position
            while let character = peek(), character.isASCII, character.isNumber { position += 1 }
            guard position > start else { return nil }
            return Int(String(characters[start..<position]))
        }

        mutating func variableName() -> String? {
            guard let first = peek(), first == "_" || (first.isASCII && first.isLetter) else { return nil }
            let start = position
            while let character = peek(), character == "_" || (character.isASCII && (character.isLetter || character.isNumber)) {
                position += 1
            }
            return String(characters[start..<position])
        }

        mutating func expect(_ character: Character, openedAt start: Int) throws {
            guard peek() == character else { throw fail("unterminated \"${\"", at: start) }
            position += 1
        }

        func peek() -> Character? { position < characters.count ? characters[position] : nil }

        func fail(_ reason: String, at offset: Int) -> ParseError {
            ParseError(snippet: source, offset: offset, reason: reason)
        }
    }
}
