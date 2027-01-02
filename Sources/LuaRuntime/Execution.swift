import Foundation

/// How a script was started and where it runs, for the `app` library.
public struct LuaExecution: Sendable, Equatable {
    /// What started the script.
    public enum Source: String, Sendable, CaseIterable {
        /// The Run button, or the console.
        case editor
        /// A shortcut, an automation or Siri.
        case shortcut
        /// A Home Screen widget: it was tapped, one of its buttons was, or
        /// iOS wants to know what to show in it.
        case widget
        /// The user tapped a notification of the script, or a button of one.
        case notification
        /// The user tapped the button of one of the script's timers.
        case timer
    }

    /// What about a widget started the script.
    public enum WidgetAction: Sendable, Equatable {
        /// iOS wants to know what to show.
        case refresh
        /// The widget itself was tapped.
        case tap
        /// The button with this `action` was tapped.
        case button(String)
    }

    public let source: Source
    /// Whether the script runs in the open app, where it can show things,
    /// and not out of sight.
    public var isOnScreen: Bool
    /// The script's name, for its notifications and timers: what the user
    /// taps in them runs it. `nil` for code that is not a script.
    public var script: String?
    /// What tells its notifications and timers from those of other scripts:
    /// something that stays when the script gets another name. Without it the
    /// name does.
    public var identifier: String?
    /// What the user tapped in a notification or a timer to start the script.
    public private(set) var action: LuaAction?
    /// For a script started by a widget.
    public private(set) var widgetAction: WidgetAction?
    /// When it was started, if that is known.
    public var date: Date?

    public init(_ source: Source = .editor, isOnScreen: Bool = true, script: String? = nil,
                date: Date? = nil) {
        self.source = source
        self.isOnScreen = isOnScreen
        self.script = script
        self.date = date
    }

    /// For a script started by `action`.
    public init(_ action: LuaAction, isOnScreen: Bool, script: String? = nil, date: Date? = nil) {
        self.init(action.kind == .notification ? .notification : .timer, isOnScreen: isOnScreen,
                  script: script, date: date)
        self.action = action
    }

    /// For a script started by a widget.
    public init(_ widgetAction: WidgetAction, isOnScreen: Bool, script: String? = nil, date: Date? = nil) {
        self.init(.widget, isOnScreen: isOnScreen, script: script, date: date)
        self.widgetAction = widgetAction
    }

    /// What `app.event` returns. What is not known is left out.
    func event(input: String?) -> [String: Any] {
        var event: [String: Any] = action?.fields ?? [:]
        switch widgetAction {
        case .refresh?: event["action"] = "refresh"
        case .tap?: event["action"] = "tap"
        case .button(let button)?:
            event["action"] = "button"
            event["button"] = button
        case nil: break
        }
        event["source"] = source.rawValue
        event["timestamp"] = date?.timeIntervalSince1970
        event["input"] = input
        return event
    }

    /// `input` is that of the shortcut.
    func handle(_ call: String, input: String?) -> Answer {
        switch call {
        case "event": return Answer(value: event(input: input))
        case "on_screen": return Answer(value: isOnScreen)
        default: return .failure("unknown app call '\(call)'")
        }
    }
}

/// What the user tapped in a notification or a timer of a script.
public struct LuaAction: Sendable, Equatable {
    public enum Kind: String, Sendable {
        case notification, timer
    }

    public var kind: Kind
    /// The id of the notification or timer.
    public var id: String
    /// Whether it is one that all scripts share.
    public var isShared = false
    /// The module that made it, if that has a name of its own.
    public var module: String?
    /// The id of the button, or `nil` for the notification itself.
    public var button: String?
    /// What the user typed, for a button that asks for text.
    public var text: String?

    /// `id` is the one that the scheduler has, the text of a `LuaScopedID`.
    public init(_ kind: Kind, id: String, button: String? = nil, text: String? = nil) {
        let known = LuaScopedID(text: id)
        self.kind = kind
        self.id = known.id
        isShared = known.scope == .shared
        if case .script(_, let module) = known.scope { self.module = module }
        self.button = button
        self.text = text
    }

    /// The trigger it is for a running script.
    public var signal: LuaSignal { kind == .notification ? .notification : .timer }

    /// What the script gets to know, from `app.event` or as a trigger.
    public var fields: [String: String] {
        var fields = ["action": button == nil ? "tap" : "button", "id": id]
        fields["button"] = button
        fields["text"] = text
        fields["module"] = module
        if isShared { fields["scope"] = "shared" }
        return fields
    }
}
