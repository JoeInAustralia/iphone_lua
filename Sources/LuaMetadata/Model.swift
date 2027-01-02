import Foundation

/// The metadata of one library: one JSON file. See `Docs/function-metadata.md`
/// for the format.
public struct LibraryDescription: Codable, Hashable, Sendable {
    /// The format version the file is written in.
    public var format: Int
    /// The library's name, as Lua code sees it (`string`, `graphics`). The
    /// base library is `_G` and the language itself is `lua`.
    public var name: String
    /// Where the library comes from.
    public var origin: Origin
    /// One sentence on what the library is for.
    public var summary: String
    public var description: String?
    /// Types the library defines for use in type expressions, such as `file`.
    public var types: [TypeDescription]
    /// Lists of arguments that several functions take besides their own, such
    /// as those of every `ui` widget. A signature names one with `shared`.
    public var shared: [String: [Parameter]]
    /// The capabilities (names for `app.capability`) that its functions use,
    /// apart from those that say so themselves.
    public var capabilities: [String]
    public var entries: [Entry]

    public enum Origin: String, Codable, Hashable, Sendable {
        /// Lua keywords and structural templates.
        case language
        /// The Lua standard library.
        case standard
        /// A library bundled with the app.
        case bundled
        /// A library written by the user, or found in their project.
        case user
    }

    public static let currentFormat = 1

    public init(format: Int = LibraryDescription.currentFormat, name: String, origin: Origin,
                summary: String, description: String? = nil,
                types: [TypeDescription] = [], shared: [String: [Parameter]] = [:],
                capabilities: [String] = [], entries: [Entry] = []) {
        self.format = format
        self.name = name
        self.origin = origin
        self.summary = summary
        self.description = description
        self.types = types
        self.shared = shared
        self.capabilities = capabilities
        self.entries = entries
    }

    private enum CodingKeys: String, CodingKey {
        case format, name, origin, summary, description, types, shared, capabilities, entries
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(Int.self, forKey: .format)
        guard format <= LibraryDescription.currentFormat else {
            throw DecodingError.dataCorruptedError(
                forKey: .format, in: c,
                debugDescription: "format \(format) is newer than \(LibraryDescription.currentFormat)")
        }
        name = try c.decode(String.self, forKey: .name)
        origin = try c.decode(Origin.self, forKey: .origin)
        summary = try c.decode(String.self, forKey: .summary)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        types = try c.decodeIfPresent([TypeDescription].self, forKey: .types) ?? []
        shared = try c.decodeIfPresent([String: [Parameter]].self, forKey: .shared) ?? [:]
        capabilities = try c.decodeIfPresent([String].self, forKey: .capabilities) ?? []
        entries = try c.decodeIfPresent([Entry].self, forKey: .entries) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(format, forKey: .format)
        try c.encode(name, forKey: .name)
        try c.encode(origin, forKey: .origin)
        try c.encode(summary, forKey: .summary)
        try c.encodeIfPresent(description, forKey: .description)
        if !types.isEmpty { try c.encode(types, forKey: .types) }
        if !shared.isEmpty { try c.encode(shared, forKey: .shared) }
        if !capabilities.isEmpty { try c.encode(capabilities, forKey: .capabilities) }
        try c.encode(entries, forKey: .entries)
    }
}

/// A named type that a library defines, such as the `file` handles of `io`,
/// or the table that a function returns or gives to a callback.
public struct TypeDescription: Codable, Hashable, Sendable {
    public var name: String
    /// The Lua type its values have: `table` or `userdata`.
    public var luaType: String
    public var summary: String
    /// What can be read from its values with a `.`.
    public var fields: [Field]
    /// Whether the arguments of the function that made a value are fields of
    /// it too, as those of `ui.label` are of the label.
    public var fieldsFromArguments: Bool

    public init(name: String, luaType: String, summary: String, fields: [Field] = [],
                fieldsFromArguments: Bool = false) {
        self.name = name
        self.luaType = luaType
        self.summary = summary
        self.fields = fields
        self.fieldsFromArguments = fieldsFromArguments
    }

    private enum CodingKeys: String, CodingKey { case name, luaType, summary, fields, fieldsFromArguments }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        luaType = try c.decode(String.self, forKey: .luaType)
        summary = try c.decode(String.self, forKey: .summary)
        fields = try c.decodeIfPresent([Field].self, forKey: .fields) ?? []
        fieldsFromArguments = try c.decodeIfPresent(Bool.self, forKey: .fieldsFromArguments) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(luaType, forKey: .luaType)
        try c.encode(summary, forKey: .summary)
        if !fields.isEmpty { try c.encode(fields, forKey: .fields) }
        if fieldsFromArguments { try c.encode(true, forKey: .fieldsFromArguments) }
    }
}

/// A field of the values of a type.
public struct Field: Codable, Hashable, Sendable {
    public var name: String
    /// A type expression.
    public var type: String
    public var description: String?
    /// It can be missing.
    public var optional: Bool
    /// The field is only there when the call that gave the value had one of
    /// these as its first argument: `pitch` is for `sensors.read("tilt")`.
    /// Always there when empty.
    public var when: [String]

    public init(name: String, type: String, description: String? = nil, optional: Bool = false, when: [String] = []) {
        self.name = name
        self.type = type
        self.description = description
        self.optional = optional
        self.when = when
    }

    private enum CodingKeys: String, CodingKey { case name, type, description, optional, when }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        type = try c.decode(String.self, forKey: .type)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        optional = try c.decodeIfPresent(Bool.self, forKey: .optional) ?? false
        when = try c.decodeIfPresent([String].self, forKey: .when) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(type, forKey: .type)
        try c.encodeIfPresent(description, forKey: .description)
        if optional { try c.encode(true, forKey: .optional) }
        if !when.isEmpty { try c.encode(when, forKey: .when) }
    }
}

/// What a callback is called with.
public struct CallbackValue: Codable, Hashable, Sendable {
    /// A type expression.
    public var type: String
    /// Only when the call that takes the callback had one of these as its
    /// first argument. Always when empty.
    public var when: [String]

    public init(type: String, when: [String] = []) {
        self.type = type
        self.when = when
    }

    private enum CodingKeys: String, CodingKey { case type, when }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(String.self, forKey: .type)
        when = try c.decodeIfPresent([String].self, forKey: .when) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(type, forKey: .type)
        if !when.isEmpty { try c.encode(when, forKey: .when) }
    }
}

/// One item of the catalog: a function, method, value, keyword or
/// structural template.
public struct Entry: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable {
        /// A function, called as `name(...)`: `print`, `string.find`.
        case function
        /// A method of a type, named `type:method` and called on a value of
        /// that type: `file:read`.
        case method
        /// A field that is not a function: `math.pi`, `package.path`.
        case value
        /// A reserved word of the language.
        case keyword
        /// A structural template, such as an `if` statement.
        case template
    }

    /// The full name. Functions and values are written as Lua code would
    /// reach them (`print`, `string.find`, `math.pi`); methods as
    /// `type:method`. Keywords are the word itself. Templates have a
    /// descriptive name such as `for-numeric`. Unique in a catalog.
    public var name: String
    public var kind: Kind
    /// The heading the entry is listed under in the catalog.
    public var category: String?
    /// One short sentence, shown beside completions.
    public var summary: String
    /// Longer documentation, in Markdown.
    public var description: String?
    /// For functions and methods: the ways to call it, most common first.
    public var signatures: [Signature]
    /// For values: a type expression.
    public var type: String?
    /// For functions whose first parameter has the type `string`: whether
    /// they can also be called as methods of a string (`s:upper()`).
    public var stringMethod: Bool
    /// For templates: the word that offers the template in completions.
    public var trigger: String?
    /// For templates and keywords: what is inserted, as an LSP snippet.
    /// Functions have their snippets built from their signatures.
    public var snippet: String?
    public var examples: [Example]
    /// Set when the entry exists but cannot be used in the app: the reason.
    public var unavailable: String?
    /// The capabilities (names for `app.capability`) that it always uses.
    /// `nil` for those of the library.
    public var capabilities: [String]?
    /// Capabilities of which it uses one, depending on the arguments or the
    /// object.
    public var capabilityChoices: [String]
    /// Names of related entries.
    public var seeAlso: [String]

    public init(name: String, kind: Kind, category: String? = nil, summary: String,
                description: String? = nil, signatures: [Signature] = [], type: String? = nil,
                stringMethod: Bool = false, trigger: String? = nil, snippet: String? = nil,
                examples: [Example] = [], unavailable: String? = nil,
                capabilities: [String]? = nil, capabilityChoices: [String] = [], seeAlso: [String] = []) {
        self.name = name
        self.kind = kind
        self.category = category
        self.summary = summary
        self.description = description
        self.signatures = signatures
        self.type = type
        self.stringMethod = stringMethod
        self.trigger = trigger
        self.snippet = snippet
        self.examples = examples
        self.unavailable = unavailable
        self.capabilities = capabilities
        self.capabilityChoices = capabilityChoices
        self.seeAlso = seeAlso
    }

    private enum CodingKeys: String, CodingKey {
        case name, kind, category, summary, description, signatures, type, stringMethod,
             trigger, snippet, examples, unavailable, capabilities, capabilityChoices, seeAlso
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decode(Kind.self, forKey: .kind)
        category = try c.decodeIfPresent(String.self, forKey: .category)
        summary = try c.decode(String.self, forKey: .summary)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        signatures = try c.decodeIfPresent([Signature].self, forKey: .signatures) ?? []
        type = try c.decodeIfPresent(String.self, forKey: .type)
        stringMethod = try c.decodeIfPresent(Bool.self, forKey: .stringMethod) ?? false
        trigger = try c.decodeIfPresent(String.self, forKey: .trigger)
        snippet = try c.decodeIfPresent(String.self, forKey: .snippet)
        examples = try c.decodeIfPresent([Example].self, forKey: .examples) ?? []
        unavailable = try c.decodeIfPresent(String.self, forKey: .unavailable)
        capabilities = try c.decodeIfPresent([String].self, forKey: .capabilities)
        capabilityChoices = try c.decodeIfPresent([String].self, forKey: .capabilityChoices) ?? []
        seeAlso = try c.decodeIfPresent([String].self, forKey: .seeAlso) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(kind, forKey: .kind)
        try c.encodeIfPresent(category, forKey: .category)
        try c.encode(summary, forKey: .summary)
        try c.encodeIfPresent(description, forKey: .description)
        if !signatures.isEmpty { try c.encode(signatures, forKey: .signatures) }
        try c.encodeIfPresent(type, forKey: .type)
        if stringMethod { try c.encode(true, forKey: .stringMethod) }
        try c.encodeIfPresent(trigger, forKey: .trigger)
        try c.encodeIfPresent(snippet, forKey: .snippet)
        if !examples.isEmpty { try c.encode(examples, forKey: .examples) }
        try c.encodeIfPresent(unavailable, forKey: .unavailable)
        try c.encodeIfPresent(capabilities, forKey: .capabilities)
        if !capabilityChoices.isEmpty { try c.encode(capabilityChoices, forKey: .capabilityChoices) }
        if !seeAlso.isEmpty { try c.encode(seeAlso, forKey: .seeAlso) }
    }

    /// The text before the argument list in a call: the name, with a
    /// method's type replaced by `receiver` (`f:read` for `file:read`).
    public func callName(receiver: String? = nil) -> String {
        guard kind == .method, let colon = name.firstIndex(of: ":") else { return name }
        return (receiver ?? String(name[..<colon])) + name[colon...]
    }

    /// The last component of the name: `find` for `string.find`, `read` for
    /// `file:read`. Completions after a `.` or `:` match against this.
    public var shortName: String {
        guard let separator = name.lastIndex(where: { $0 == "." || $0 == ":" }) else { return name }
        return String(name[name.index(after: separator)...])
    }

    /// The table or type the entry belongs to: `string` for `string.find`,
    /// `file` for `file:read`, `nil` for a global.
    public var owner: String? {
        guard kind != .template && kind != .keyword,
              let separator = name.lastIndex(where: { $0 == "." || $0 == ":" }) else { return nil }
        return String(name[..<separator])
    }
}

/// How a call passes its arguments, other than one after the other as the
/// functions of standard Lua do.
public enum ArgumentStyle: String, Codable, Hashable, Sendable {
    /// By name in one table: `files.write({"a.txt", data = "x"})`. The
    /// parameter marked as `subject` may go first without its name, and may
    /// stand alone without the table: `files.read("a.txt")`.
    case named
    /// One value of any kind, and the others by name in a second table:
    /// `json.encode(value, {indent = 2})`.
    case value
    /// Values of one kind in a list: `graphics.rgb({255, 136, 0})`.
    case list
    /// The fields of a new thing, or the properties to change:
    /// `ui.label({text = "Hello"})`.
    case fields
}

/// One way to call a function.
public struct Signature: Codable, Hashable, Sendable {
    /// How the arguments are passed; `nil` when they go one after the other.
    public var arguments: ArgumentStyle?
    /// The name of a list in the library's `shared` with more arguments.
    public var shared: String?
    public var parameters: [Parameter]
    public var returns: [ReturnValue]
    /// What this form of the call does, when it differs from the entry's
    /// summary.
    public var summary: String?

    public init(arguments: ArgumentStyle? = nil, shared: String? = nil, parameters: [Parameter] = [],
                returns: [ReturnValue] = [], summary: String? = nil) {
        self.arguments = arguments
        self.shared = shared
        self.parameters = parameters
        self.returns = returns
        self.summary = summary
    }

    private enum CodingKeys: String, CodingKey { case arguments, shared, parameters, returns, summary }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        arguments = try c.decodeIfPresent(ArgumentStyle.self, forKey: .arguments)
        shared = try c.decodeIfPresent(String.self, forKey: .shared)
        parameters = try c.decodeIfPresent([Parameter].self, forKey: .parameters) ?? []
        returns = try c.decodeIfPresent([ReturnValue].self, forKey: .returns) ?? []
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(arguments, forKey: .arguments)
        try c.encodeIfPresent(shared, forKey: .shared)
        if !parameters.isEmpty { try c.encode(parameters, forKey: .parameters) }
        if !returns.isEmpty { try c.encode(returns, forKey: .returns) }
        try c.encodeIfPresent(summary, forKey: .summary)
    }

    /// Parameters that must be given.
    public var requiredCount: Int { parameters.filter { !$0.optional && !$0.variadic }.count }
}

public struct Parameter: Codable, Hashable, Sendable {
    /// The placeholder text. `...` for a variadic parameter.
    public var name: String
    /// A type expression, such as `integer` or `string|number`.
    public var type: String
    /// For a function: what it is called with, always one value. When there
    /// are several types that value has the fields of all of them.
    public var calledWith: [CallbackValue]
    public var description: String?
    /// The thing the function works on, which is the one argument that can go
    /// without its name. Only the first parameter can be the subject.
    public var subject: Bool
    /// The name of another parameter that holds this one and others together:
    /// `x` is part of `box`. Give either the whole or its parts.
    public var partOf: String?
    /// May be left out. When arguments go by position, only trailing
    /// parameters can be optional.
    public var optional: Bool
    /// The value used when an optional parameter is left out, as Lua code.
    public var `default`: String?
    /// Takes any number of values. Only the last parameter can be variadic.
    public var variadic: Bool
    /// Values to offer when the placeholder is selected.
    public var suggestions: [Suggestion]

    public init(name: String, type: String, description: String? = nil, subject: Bool = false,
                partOf: String? = nil, optional: Bool = false,
                default: String? = nil, variadic: Bool = false, suggestions: [Suggestion] = [],
                calledWith: [CallbackValue] = []) {
        self.name = name
        self.type = type
        self.description = description
        self.subject = subject
        self.partOf = partOf
        self.optional = optional
        self.default = `default`
        self.variadic = variadic
        self.suggestions = suggestions
        self.calledWith = calledWith
    }

    private enum CodingKeys: String, CodingKey {
        case name, type, calledWith, description, subject, partOf, optional, `default`, variadic, suggestions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        type = try c.decode(String.self, forKey: .type)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        subject = try c.decodeIfPresent(Bool.self, forKey: .subject) ?? false
        partOf = try c.decodeIfPresent(String.self, forKey: .partOf)
        optional = try c.decodeIfPresent(Bool.self, forKey: .optional) ?? false
        `default` = try c.decodeIfPresent(String.self, forKey: .default)
        variadic = try c.decodeIfPresent(Bool.self, forKey: .variadic) ?? false
        suggestions = try c.decodeIfPresent([Suggestion].self, forKey: .suggestions) ?? []
        calledWith = try c.decodeIfPresent([CallbackValue].self, forKey: .calledWith) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(type, forKey: .type)
        try c.encodeIfPresent(description, forKey: .description)
        if !calledWith.isEmpty { try c.encode(calledWith, forKey: .calledWith) }
        if subject { try c.encode(true, forKey: .subject) }
        try c.encodeIfPresent(partOf, forKey: .partOf)
        if optional { try c.encode(true, forKey: .optional) }
        try c.encodeIfPresent(`default`, forKey: .default)
        if variadic { try c.encode(true, forKey: .variadic) }
        if !suggestions.isEmpty { try c.encode(suggestions, forKey: .suggestions) }
    }
}

/// A value offered for a parameter.
public struct Suggestion: Codable, Hashable, Sendable {
    /// What is inserted, as an LSP snippet, so a suggestion can itself be a
    /// template, such as a callback function.
    public var insert: String
    /// What the list shows, when it should differ from `insert`.
    public var label: String?
    public var description: String?

    public init(insert: String, label: String? = nil, description: String? = nil) {
        self.insert = insert
        self.label = label
        self.description = description
    }
}

public struct ReturnValue: Codable, Hashable, Sendable {
    public var name: String?
    /// A type expression.
    public var type: String
    public var description: String?
    /// Any number of values of this type.
    public var variadic: Bool

    public init(name: String? = nil, type: String, description: String? = nil, variadic: Bool = false) {
        self.name = name
        self.type = type
        self.description = description
        self.variadic = variadic
    }

    private enum CodingKeys: String, CodingKey { case name, type, description, variadic }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        type = try c.decode(String.self, forKey: .type)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        variadic = try c.decodeIfPresent(Bool.self, forKey: .variadic) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encode(type, forKey: .type)
        try c.encodeIfPresent(description, forKey: .description)
        if variadic { try c.encode(true, forKey: .variadic) }
    }
}

/// Example usage.
public struct Example: Codable, Hashable, Sendable {
    /// Lua code that runs on its own.
    public var code: String
    /// What the code prints, exactly. When present, the tests run the code
    /// and compare.
    public var output: String?
    public var description: String?

    public init(code: String, output: String? = nil, description: String? = nil) {
        self.code = code
        self.output = output
        self.description = description
    }
}
