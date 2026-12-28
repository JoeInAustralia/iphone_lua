import Foundation

// MARK: - Widgets

/// A property value of a widget, as the `ui` library sends it.
public enum LuaWidgetValue: Sendable, Equatable, Codable {
    case null
    case boolean(Bool)
    case number(Double)
    case string(String)
    case array([LuaWidgetValue])
    case object([String: LuaWidgetValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .boolean(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([LuaWidgetValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: LuaWidgetValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .boolean(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let values): try container.encode(values)
        case .object(let values): try container.encode(values)
        }
    }

    public var string: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var number: Double? {
        if case .number(let value) = self { return value }
        return nil
    }

    public var boolean: Bool? {
        if case .boolean(let value) = self { return value }
        return nil
    }

    var json: Any {
        switch self {
        case .null: return NSNull()
        case .boolean(let value): return value
        case .number(let value):
            if value.rounded() == value, abs(value) < 1e15 { return Int(value) }
            return value
        case .string(let value): return value
        case .array(let values): return values.map(\.json)
        case .object(let values): return values.mapValues(\.json)
        }
    }
}

/// One row of a `list` or one choice of a `picker`.
public struct LuaWidgetItem: Sendable, Equatable {
    public var title: String
    public var subtitle: String?
    public var detail: String?
    /// An SF Symbol name.
    public var icon: String?
    public var colour: String?
    /// The heading of the group the row is in. Neighbouring rows with the
    /// same one share it.
    public var section: String?

    public init(title: String, subtitle: String? = nil, detail: String? = nil, icon: String? = nil,
                colour: String? = nil, section: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.detail = detail
        self.icon = icon
        self.colour = colour
        self.section = section
    }
}

/// A widget of the `ui` library, as the script last described it: a label,
/// a button, a stack of other widgets and so on.
public struct LuaWidget: Sendable, Equatable, Identifiable, Codable {
    /// Unique for the life of the interpreter.
    public var id: Int
    /// The kind of widget: `label`, `button`, `vstack`...
    public var type: String
    /// Goes up each time the script sets the widget's `value`. An app
    /// replaces what the person has typed with the script's value only when
    /// this changes, so that a script echoing a field's text back does not
    /// fight the typing.
    public var revision: Int
    /// Callbacks appear as `true`.
    public var properties: [String: LuaWidgetValue]
    public var children: [LuaWidget]

    public init(id: Int, type: String, revision: Int = 0,
                properties: [String: LuaWidgetValue] = [:], children: [LuaWidget] = []) {
        self.id = id
        self.type = type
        self.revision = revision
        self.properties = properties
        self.children = children
    }

    private enum CodingKeys: String, CodingKey {
        case id, type, rev, props, children
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        type = try container.decode(String.self, forKey: .type)
        revision = try container.decodeIfPresent(Int.self, forKey: .rev) ?? 0
        // Lua's empty tables arrive as [] or {}.
        properties = (try? container.decode([String: LuaWidgetValue].self, forKey: .props)) ?? [:]
        children = (try? container.decode([LuaWidget].self, forKey: .children)) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(type, forKey: .type)
        try container.encode(revision, forKey: .rev)
        try container.encode(properties, forKey: .props)
        try container.encode(children, forKey: .children)
    }

    public subscript(_ name: String) -> LuaWidgetValue? {
        properties[name]
    }

    public func string(_ name: String) -> String? { properties[name]?.string }
    public func number(_ name: String) -> Double? { properties[name]?.number }
    public func boolean(_ name: String) -> Bool? { properties[name]?.boolean }

    /// Whether the script set a callback, such as `on_tap`.
    public func has(_ callback: String) -> Bool { properties[callback] != nil }

    /// The `items` of a list or picker.
    public var items: [LuaWidgetItem] {
        guard case .array(let values)? = properties["items"] else { return [] }
        return values.compactMap { value in
            guard case .object(let fields) = value, let title = fields["title"]?.string else { return nil }
            return LuaWidgetItem(title: title, subtitle: fields["subtitle"]?.string,
                                 detail: fields["detail"]?.string, icon: fields["icon"]?.string,
                                 colour: fields["colour"]?.string, section: fields["section"]?.string)
        }
    }
}

/// Part of what a script shows: the base of its interface, or a sheet over
/// it. Each has its own navigation.
public struct LuaInterfaceLayer: Sendable, Equatable, Identifiable, Decodable {
    /// 0 for the base. Every sheet has a new one.
    public var id: Int
    /// The `tabs` widget, without its screens, when the base has tabs.
    public var tabs: LuaWidget?
    /// The navigation stacks, each with its first screen first: one, or one
    /// for each tab.
    public var stacks: [[LuaWidget]]
    /// For sheets: `medium` (half height, can be pulled up) or `large`.
    public var size: String?
    /// For sheets: whether swiping down does not close it.
    public var isLocked: Bool

    public init(id: Int, tabs: LuaWidget? = nil, stacks: [[LuaWidget]] = [], size: String? = nil,
                isLocked: Bool = false) {
        self.id = id
        self.tabs = tabs
        self.stacks = stacks
        self.size = size
        self.isLocked = isLocked
    }

    private enum CodingKeys: String, CodingKey {
        case id, tabs, stacks, size, locked
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        tabs = try container.decodeIfPresent(LuaWidget.self, forKey: .tabs)
        // Lua's empty tables arrive as [] or {}.
        stacks = (try? container.decode([[LuaWidget]].self, forKey: .stacks)) ?? []
        size = try container.decodeIfPresent(String.self, forKey: .size)
        isLocked = try container.decodeIfPresent(Bool.self, forKey: .locked) ?? false
    }

    /// The navigation stack in use: the chosen tab's, or the only one.
    public var currentStack: [LuaWidget] {
        let index = Int(tabs?.number("value") ?? 1) - 1
        return stacks.indices.contains(index) ? stacks[index] : stacks.first ?? []
    }

    /// Decodes the layers that the `ui` library sends.
    public static func layers(fromJSON data: Data) throws -> [LuaInterfaceLayer] {
        struct Message: Decodable { var layers: [LuaInterfaceLayer] }
        return try JSONDecoder().decode(Message.self, from: data).layers
    }
}

// MARK: - Events

/// Something the person did in the interface, delivered to the script with
/// `LuaInterpreter.send(_:)`, which calls the widget's callback.
public struct LuaInterfaceEvent: Sendable, Equatable {
    /// The library that takes the event: `ui`, `graphics`, `sensors`,
    /// `sound`, `camera`, `nearby` or `trigger`.
    var library = "ui"
    var fields: [String: LuaWidgetValue]

    init(_ fields: [String: LuaWidgetValue]) {
        self.fields = fields
    }

    /// `tap`, `change`, `submit`, `select`, `delete`, `search`, `refresh`,
    /// `touch`, `pop`, `dismiss` or `timer`; for the canvas, `frame`, `touch`, `key`
    /// or `resize`.
    public var name: String { fields["event"]?.string ?? "" }
    /// The widget (or timer) the event is for.
    public var widgetID: Int? { fields["id"]?.number.map { Int($0) } }
    public var isTimer: Bool { name == "timer" }
    public var isChange: Bool { name == "change" }
    public var isSearch: Bool { name == "search" }

    private static func widget(_ id: Int, _ name: String, _ extra: [String: LuaWidgetValue] = [:]) -> Self {
        Self(extra.merging(["event": .string(name), "id": .number(Double(id))]) { a, _ in a })
    }

    /// A button or row was tapped: calls `on_tap`.
    public static func tap(_ id: Int) -> Self { widget(id, "tap") }

    /// A field, slider, switch, checkbox, stepper or picker changed: sets
    /// its `value` and calls `on_change`. Pickers take the 1-based index.
    public static func change(_ id: Int, _ value: LuaWidgetValue) -> Self {
        widget(id, "change", ["value": value])
    }

    /// Return was pressed in a field: calls `on_submit`.
    public static func submit(_ id: Int, _ value: LuaWidgetValue) -> Self {
        widget(id, "submit", ["value": value])
    }

    /// A list row was tapped: calls `on_select` with its 1-based index.
    public static func select(_ id: Int, index: Int) -> Self {
        widget(id, "select", ["index": .number(Double(index))])
    }

    /// A list row was swiped away: calls `on_delete` with its 1-based index.
    public static func delete(_ id: Int, index: Int) -> Self {
        widget(id, "delete", ["index": .number(Double(index))])
    }

    /// The text in a screen's search field changed: calls `on_search`.
    public static func search(_ id: Int, _ text: String) -> Self {
        widget(id, "search", ["value": .string(text)])
    }

    /// A screen was pulled down to refresh it: calls `on_refresh`.
    public static func refresh(_ id: Int) -> Self { widget(id, "refresh") }

    /// The person went back: `depth` screens remain in the navigation stack
    /// that starts with the screen `root` (by default, the one in use).
    public static func back(depth: Int, root: Int? = nil) -> Self {
        var fields: [String: LuaWidgetValue] = ["event": .string("pop"), "depth": .number(Double(depth))]
        if let root { fields["root"] = .number(Double(root)) }
        return Self(fields)
    }

    /// The person swiped a sheet away, with any over it.
    public static func dismiss(layer id: Int) -> Self {
        Self(["event": .string("dismiss"), "layer": .number(Double(id))])
    }

    /// A timer started by `ui.after` or `ui.every` fired.
    public static func timer(_ id: Int) -> Self {
        Self(["event": .string("timer"), "id": .number(Double(id))])
    }

    var json: Data {
        let object = fields.mapValues(\.json)
        return (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8)
    }
}

// MARK: - Dialogs

/// A dialog that a script shows with `ui.alert`, `ui.confirm` or
/// `ui.prompt`. The script waits for the answer.
public struct LuaDialog: Sendable, Equatable {
    public enum Kind: String, Sendable {
        case alert, confirm, prompt
    }

    public var kind: Kind
    public var title: String
    public var message: String?
    /// The buttons, in order. `confirm` and `prompt` have Cancel first.
    public var buttons: [String]
    /// For `prompt`: the text to start with, and the field's placeholder.
    public var text: String
    public var placeholder: String
    /// For `prompt`: whether what is typed is a password, not to be seen.
    public var isSecret: Bool

    public init(kind: Kind, title: String, message: String? = nil, buttons: [String] = ["OK"],
                text: String = "", placeholder: String = "", isSecret: Bool = false) {
        self.kind = kind
        self.title = title
        self.message = message
        self.buttons = buttons
        self.text = text
        self.placeholder = placeholder
        self.isSecret = isSecret
    }
}

/// The answer to a `LuaDialog`.
public struct LuaDialogResponse: Sendable, Equatable {
    /// The button chosen, counting from 1.
    public var button: Int
    /// For `prompt`: the text entered.
    public var text: String?

    public init(button: Int, text: String? = nil) {
        self.button = button
        self.text = text
    }
}

// MARK: - Host

/// The app's side of the `ui` library: draws the screens a script shows,
/// asks its questions and runs its timers. Without one, the library's
/// widgets can be made and changed, but showing them fails.
///
/// Methods are called on the interpreter's thread, during an execution;
/// all but `present` must return promptly. Events go back to the script
/// with `LuaInterpreter.send(_:)`, never from inside these methods.
public protocol LuaInterfaceHost: Sendable {
    /// What to show: the base, then any sheets over it. Called at the end of
    /// each execution that changed something.
    func show(_ layers: [LuaInterfaceLayer])
    /// Shows a dialog and waits for the answer. Cancellation (the script
    /// stopped) may end the wait with any answer.
    func present(_ dialog: LuaDialog) async -> LuaDialogResponse
    /// Starts a timer that sends `LuaInterfaceEvent.timer(id)` after
    /// `interval` seconds (and every `interval` seconds when it repeats).
    func startTimer(id: Int, interval: TimeInterval, repeats: Bool)
    func cancelTimer(id: Int)
    /// The script called `ui.close()`: the program ends.
    func close()
}
