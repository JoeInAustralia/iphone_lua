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

/// The numbers of a `chart` that belong together.
public struct LuaChartSeries: Sendable, Equatable {
    public struct Point: Sendable, Equatable {
        /// The place across: a number, a name, or `nil` for the point's
        /// position in the list.
        public enum X: Sendable, Equatable {
            case number(Double)
            case name(String)
        }
        public var x: X?
        public var y: Double

        public init(x: X? = nil, y: Double) {
            self.x = x
            self.y = y
        }
    }

    public var title: String?
    public var color: String?
    /// `line`, `bar` or `scatter`.
    public var style: String
    public var points: [Point]

    public init(title: String? = nil, color: String? = nil, style: String = "line", points: [Point] = []) {
        self.title = title
        self.color = color
        self.style = style
        self.points = points
    }
}

/// A marker of a `map`.
public struct LuaMapMarker: Sendable, Equatable {
    public var latitude: Double
    public var longitude: Double
    public var title: String?
    /// An SF Symbol name.
    public var icon: String?
    public var color: String?

    public init(latitude: Double, longitude: Double, title: String? = nil, icon: String? = nil,
                color: String? = nil) {
        self.latitude = latitude
        self.longitude = longitude
        self.title = title
        self.icon = icon
        self.color = color
    }
}

/// A line of a `map`.
public struct LuaMapLine: Sendable, Equatable {
    public struct Point: Sendable, Equatable {
        public var latitude: Double
        public var longitude: Double

        public init(latitude: Double, longitude: Double) {
            self.latitude = latitude
            self.longitude = longitude
        }
    }

    public var points: [Point]
    public var color: String?
    /// In points on the screen.
    public var width: Double?

    public init(points: [Point], color: String? = nil, width: Double? = nil) {
        self.points = points
        self.color = color
        self.width = width
    }
}

/// One row of a `list` or one choice of a `picker`.
public struct LuaWidgetItem: Sendable, Equatable {
    public var title: String
    public var subtitle: String?
    public var detail: String?
    /// An SF Symbol name.
    public var icon: String?
    public var color: String?
    /// The heading of the group the row is in. Neighboring rows with the
    /// same one share it.
    public var section: String?

    public init(title: String, subtitle: String? = nil, detail: String? = nil, icon: String? = nil,
                color: String? = nil, section: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.detail = detail
        self.icon = icon
        self.color = color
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
                                 color: fields["color"]?.string, section: fields["section"]?.string)
        }
    }

    /// The texts in a property, such as the `labels` of a chart.
    public func strings(_ name: String) -> [String] {
        guard case .array(let values)? = properties[name] else { return [] }
        return values.compactMap(\.string)
    }

    /// What a chart shows: its `values`, then its `series`. Points without a
    /// place across take their label, if there is one.
    public var chartSeries: [LuaChartSeries] {
        let labels = strings("labels")
        let style = string("style") ?? "line"
        func points(_ value: LuaWidgetValue?) -> [LuaChartSeries.Point] {
            guard case .array(let values)? = value else { return [] }
            return values.enumerated().compactMap { index, value in
                guard case .array(let pair) = value, let y = pair.last?.number else { return nil }
                if pair.count == 1 {
                    return LuaChartSeries.Point(x: labels.indices.contains(index) ? .name(labels[index]) : nil, y: y)
                }
                if let x = pair[0].number { return LuaChartSeries.Point(x: .number(x), y: y) }
                return pair[0].string.map { LuaChartSeries.Point(x: .name($0), y: y) }
            }
        }
        var all: [LuaChartSeries] = []
        if let values = properties["values"] {
            all.append(LuaChartSeries(color: string("color"), style: style, points: points(values)))
        }
        if case .array(let list)? = properties["series"] {
            for case .object(let fields) in list {
                all.append(LuaChartSeries(title: fields["title"]?.string, color: fields["color"]?.string,
                                          style: fields["style"]?.string ?? style, points: points(fields["values"])))
            }
        }
        return all
    }

    /// The `markers` of a map.
    public var markers: [LuaMapMarker] {
        guard case .array(let values)? = properties["markers"] else { return [] }
        return values.compactMap { value in
            guard case .object(let fields) = value, let latitude = fields["latitude"]?.number,
                  let longitude = fields["longitude"]?.number else { return nil }
            return LuaMapMarker(latitude: latitude, longitude: longitude, title: fields["title"]?.string,
                                icon: fields["icon"]?.string, color: fields["color"]?.string)
        }
    }

    /// The `lines` of a map.
    public var mapLines: [LuaMapLine] {
        guard case .array(let values)? = properties["lines"] else { return [] }
        return values.compactMap { value in
            guard case .object(let fields) = value else { return nil }
            // An empty Lua table comes as an object.
            var points: [LuaWidgetValue] = []
            if case .array(let given)? = fields["points"] { points = given }
            return LuaMapLine(points: points.compactMap { point in
                guard case .object(let place) = point, let latitude = place["latitude"]?.number,
                      let longitude = place["longitude"]?.number else { return nil }
                return .init(latitude: latitude, longitude: longitude)
            }, color: fields["color"]?.string, width: fields["line_width"]?.number)
        }
    }

    /// The `center` of a map.
    public var center: (latitude: Double, longitude: Double)? {
        guard case .object(let fields)? = properties["center"], let latitude = fields["latitude"]?.number,
              let longitude = fields["longitude"]?.number else { return nil }
        return (latitude, longitude)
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
    /// `touch`, `place`, `size`, `draw`, `playing`, `end`, `pop`, `dismiss` or
    /// `timer`; for the canvas, `frame`, `touch`, `key` or `resize`.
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

    /// A map was tapped: calls `on_tap` with the place.
    public static func place(_ id: Int, latitude: Double, longitude: Double) -> Self {
        widget(id, "place", ["latitude": .number(latitude), "longitude": .number(longitude)])
    }

    /// The page in a `webview` sent a message, as JSON, or `nil` for no value:
    /// calls `on_message`.
    public static func webMessage(_ id: Int, json: String?) -> Self {
        widget(id, "message", json.map { ["json": .string($0)] } ?? [:])
    }

    /// A `canvas` widget is on the screen, with this size in points: makes
    /// its picture, if the size is new, and shows it.
    public static func canvasWidgetSized(_ id: Int, _ size: LuaCanvasSize) -> Self {
        widget(id, "size", ["width": .number(size.width), "height": .number(size.height),
                            "scale": .number(size.scale)])
    }

    /// It is time for the next frame of a `canvas` widget: calls `on_draw`.
    /// `time` is in seconds from any fixed moment.
    public static func canvasWidgetFrame(_ id: Int, time: Double) -> Self {
        widget(id, "draw", ["time": .number(time)])
    }

    /// The person started or paused a video: sets its `playing`.
    public static func playing(_ id: Int, _ isPlaying: Bool) -> Self {
        widget(id, "playing", ["value": .boolean(isPlaying)])
    }

    /// A video reached its end: calls `on_end`.
    public static func videoEnded(_ id: Int) -> Self { widget(id, "end") }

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

// MARK: - Sharing and choosing

/// What a script offers to other apps with `ui.share`.
public struct LuaSharedItems: Sendable, Equatable {
    public var text: String?
    public var url: URL?
    public var files: [URL]
    /// An image file's contents.
    public var image: Data?

    public init(text: String? = nil, url: URL? = nil, files: [URL] = [], image: Data? = nil) {
        self.text = text
        self.url = url
        self.files = files
        self.image = image
    }
}

/// What a script asks the person to choose.
public enum LuaPickerRequest: Sendable, Equatable {
    public enum PhotoKind: String, Sendable {
        case photo, video, any
    }

    /// `ui.photo_picker`: from the photo library.
    case photos(PhotoKind, multiple: Bool)
    /// `ui.file_picker`: files whose names end in one of these, such as
    /// `csv`, or any when there are none.
    case files(extensions: [String], multiple: Bool)
}

/// Keeps the files that a person chose.
enum PickedFiles {
    /// Moves files to a folder, which is made when needed, and returns their
    /// names there. Nothing is replaced: a name that is taken gets a number,
    /// unless it is the same file, chosen before.
    static func keep(_ files: [URL], in folder: URL) throws -> [String] {
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        return try files.map { file in
            let given = usableName(file.lastPathComponent) as NSString
            var name = given as String
            var count = 1
            while manager.fileExists(atPath: folder.appendingPathComponent(name).path) {
                if manager.contentsEqual(atPath: file.path, andPath: folder.appendingPathComponent(name).path) {
                    try? manager.removeItem(at: file)
                    return name
                }
                count += 1
                name = given.pathExtension.isEmpty ? "\(given) \(count)"
                    : "\(given.deletingPathExtension) \(count).\(given.pathExtension)"
            }
            let destination = folder.appendingPathComponent(name)
            do {
                try manager.moveItem(at: file, to: destination)
            } catch {
                try manager.copyItem(at: file, to: destination)
            }
            return name
        }
    }

    /// Names that start with a dot are hidden, so the file would seem lost.
    private static func usableName(_ name: String) -> String {
        let name = String(name.drop { $0 == "." })
        return name.isEmpty ? "File" : name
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
    /// Offers things to other apps and waits. Returns whether the person
    /// shared them. Cancellation may end the wait with any answer, here and
    /// in `pick`.
    func share(_ items: LuaSharedItems) async throws -> Bool
    /// Lets the person choose photos or files and waits. Returns copies that
    /// the caller may move, none when cancelled.
    func pick(_ request: LuaPickerRequest) async throws -> [URL]
    /// Shows a picture in a `canvas` widget.
    func showPicture(_ frame: LuaCanvasFrame, inWidget id: Int)
}

extension LuaInterfaceHost {
    public func share(_ items: LuaSharedItems) async throws -> Bool {
        throw LuaServiceError("sharing is not available here", .unavailable)
    }

    public func pick(_ request: LuaPickerRequest) async throws -> [URL] {
        throw LuaServiceError("choosing files is not available here", .unavailable)
    }

    public func showPicture(_ frame: LuaCanvasFrame, inWidget id: Int) {}
}
