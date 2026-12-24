import Foundation

/// The sizes of Home Screen widget that scripts can fill.
public enum LuaHomeWidgetSize: String, Sendable, CaseIterable {
    case small, medium, large
}

/// What a Home Screen widget shows from a certain time on.
public struct LuaHomeWidgetEntry: Sendable, Equatable, Codable {
    /// When it starts to show, in seconds since 1970; `nil` for at once.
    public var at: Double?
    /// What tapping the widget opens: a script to run or a web address.
    public var tap: String?
    /// The background's colour.
    public var background: String?
    /// The contents, for sizes without their own.
    public var view: LuaWidget?
    public var small: LuaWidget?
    public var medium: LuaWidget?
    public var large: LuaWidget?

    public init(at: Double? = nil, tap: String? = nil, background: String? = nil, view: LuaWidget? = nil,
                small: LuaWidget? = nil, medium: LuaWidget? = nil, large: LuaWidget? = nil) {
        self.at = at
        self.tap = tap
        self.background = background
        self.view = view
        self.small = small
        self.medium = medium
        self.large = large
    }

    /// The contents for `size`, or the closest there are.
    public func contents(for size: LuaHomeWidgetSize) -> LuaWidget? {
        switch size {
        case .small: return small ?? view ?? medium ?? large
        case .medium: return medium ?? view ?? small ?? large
        case .large: return large ?? view ?? medium ?? small
        }
    }
}

/// Everything a script hands over with `widgets.show` or `widgets.timeline`.
public struct LuaHomeWidgetUpdate: Sendable, Equatable, Codable {
    /// The script whose widgets show this; `nil` for the one running.
    public var script: String?
    /// Seconds until the script should run again to bring it up to date.
    public var refresh: Double?
    public var entries: [LuaHomeWidgetEntry]

    public init(script: String? = nil, refresh: Double? = nil, entries: [LuaHomeWidgetEntry]) {
        self.script = script
        self.refresh = refresh
        self.entries = entries
    }
}

/// The app's side of the `widgets` library. Called on the interpreter's
/// thread, during an execution.
public protocol LuaHomeWidgetHost: Sendable {
    /// The `action` of the widget's button that was tapped to run the
    /// script, for `widgets.action`.
    var action: String? { get }
    /// Keeps what the script's widgets show. Errors are raised in the script.
    func update(_ update: LuaHomeWidgetUpdate) throws
}
