/// A parsed type expression.
///
/// Grammar:
///
///     union   := item ('|' item)*
///     item    := primary ('[]')* '?'?
///     primary := name | '(' union ')'
///     name    := identifier ('.' identifier)*
///
/// `T[]` is a sequence of `T`; `T?` is `T|nil`. Names are the built-in types
/// (`TypeExpression.builtinNames`) or types a library declares.
public indirect enum TypeExpression: Hashable, Sendable, CustomStringConvertible {
    case named(String)
    case array(TypeExpression)
    case optional(TypeExpression)
    case union([TypeExpression])

    /// The types every catalogue knows. `integer` is a number with an exact
    /// integer value; `any` is any value including `nil`.
    public static let builtinNames = Set([
        "nil", "boolean", "number", "integer", "string", "table", "function",
        "thread", "userdata", "any",
    ]).union(shapeNames)

    /// Types that the app's libraries share, and the interpreter checks: a
    /// `point` is `{10, 20}` or has `x` and `y`, a `size` is `{300, 200}` or
    /// has `width` and `height`, a `rectangle` has all four, a `colour` is a
    /// name, a hex colour or `{255, 136, 0}`, and a `position` has a
    /// `latitude` and `longitude`.
    public static let shapeNames: Set<String> = ["point", "size", "rectangle", "colour", "position"]

    /// The fields of the shapes, as the libraries' own values have them.
    public static let shapeFields: [String: [Field]] = {
        let x = Field(name: "x", type: "number", description: "From the left.")
        let y = Field(name: "y", type: "number", description: "From the top.")
        let width = Field(name: "width", type: "number", description: "From the left side to the right.")
        let height = Field(name: "height", type: "number", description: "From the top to the bottom.")
        return [
            "point": [x, y], "size": [width, height], "rectangle": [x, y, width, height],
            "position": [Field(name: "latitude", type: "number", description: "Degrees north of the equator."),
                         Field(name: "longitude", type: "number", description: "Degrees east of Greenwich.")],
        ]
    }()

    /// The kinds of value it allows, apart from `nil`.
    public var alternatives: [TypeExpression] {
        switch self {
        case .named(let name): return name == "nil" ? [] : [self]
        case .array: return [self]
        case .optional(let wrapped): return wrapped.alternatives
        case .union(let members): return members.flatMap(\.alternatives)
        }
    }

    public struct ParseError: Error, Equatable, CustomStringConvertible {
        public let expression: String
        public let reason: String
        public var description: String { "invalid type expression \"\(expression)\": \(reason)" }
    }

    public init(parsing text: String) throws {
        var parser = Parser(text: text)
        self = try parser.parseWhole()
    }

    public var description: String {
        switch self {
        case .named(let name): return name
        case .array(let element): return element.wrappedForSuffix + "[]"
        case .optional(let wrapped): return wrapped.wrappedForSuffix + "?"
        case .union(let members): return members.map(\.description).joined(separator: "|")
        }
    }

    private var wrappedForSuffix: String {
        if case .union = self { return "(\(description))" }
        return description
    }

    /// Every name the expression mentions.
    public var names: Set<String> {
        switch self {
        case .named(let name): return [name]
        case .array(let element): return element.names
        case .optional(let wrapped): return wrapped.names
        case .union(let members): return members.reduce(into: []) { $0.formUnion($1.names) }
        }
    }

    /// The names in the order they are written.
    var orderedNames: [String] {
        switch self {
        case .named(let name): return [name]
        case .array(let element): return element.orderedNames
        case .optional(let wrapped): return wrapped.orderedNames
        case .union(let members): return members.flatMap(\.orderedNames)
        }
    }

    /// Whether `nil` is one of the values the expression allows.
    public var allowsNil: Bool {
        switch self {
        case .named(let name): return name == "nil" || name == "any"
        case .array: return false
        case .optional: return true
        case .union(let members): return members.contains { $0.allowsNil }
        }
    }

    private struct Parser {
        let text: String
        let characters: [Character]
        var position = 0

        init(text: String) {
            self.text = text
            self.characters = Array(text)
        }

        mutating func parseWhole() throws -> TypeExpression {
            let result = try parseUnion()
            skipSpaces()
            guard position == characters.count else {
                throw fail("unexpected \"\(characters[position])\"")
            }
            return result
        }

        mutating func parseUnion() throws -> TypeExpression {
            var members = [try parseItem()]
            while consume("|") { members.append(try parseItem()) }
            return members.count == 1 ? members[0] : .union(members)
        }

        mutating func parseItem() throws -> TypeExpression {
            var result = try parsePrimary()
            while true {
                skipSpaces()
                if consume("[") {
                    guard consume("]") else { throw fail("expected \"]\"") }
                    result = .array(result)
                } else {
                    break
                }
            }
            if consume("?") { result = .optional(result) }
            return result
        }

        mutating func parsePrimary() throws -> TypeExpression {
            skipSpaces()
            if consume("(") {
                let inner = try parseUnion()
                guard consume(")") else { throw fail("expected \")\"") }
                return inner
            }
            var name = try identifier()
            while peek() == "." {
                position += 1
                name += "." + (try identifier())
            }
            return .named(name)
        }

        mutating func identifier() throws -> String {
            let start = position
            while position < characters.count,
                  characters[position] == "_" || characters[position].isLetter && characters[position].isASCII
                    || (position > start && characters[position].isNumber && characters[position].isASCII) {
                position += 1
            }
            guard position > start else {
                throw fail(position < characters.count ? "unexpected \"\(characters[position])\"" : "expected a type name")
            }
            return String(characters[start..<position])
        }

        mutating func consume(_ character: Character) -> Bool {
            skipSpaces()
            guard peek() == character else { return false }
            position += 1
            return true
        }

        func peek() -> Character? { position < characters.count ? characters[position] : nil }

        mutating func skipSpaces() {
            while position < characters.count, characters[position] == " " { position += 1 }
        }

        func fail(_ reason: String) -> ParseError { ParseError(expression: text, reason: reason) }
    }
}
