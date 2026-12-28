import Foundation

/// How a script was started and where it runs, for the `app` library.
public struct LuaExecution: Sendable, Equatable {
    /// What started the script.
    public enum Context: String, Sendable, CaseIterable {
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

    public var context: Context
    /// Whether the script runs in the open app, where it can show things,
    /// and not out of sight.
    public var isOnScreen: Bool
    /// The script's name, for its notifications and timers: what the user
    /// taps in them runs it. `nil` for code that is not a script.
    public var script: String?
    /// What the user tapped in a notification or a timer to start the script.
    public var action: LuaAction?

    public init(_ context: Context = .editor, isOnScreen: Bool = true, script: String? = nil,
                action: LuaAction? = nil) {
        self.context = context
        self.isOnScreen = isOnScreen
        self.script = script
        self.action = action
    }

    /// For a script started by `action`.
    public init(_ action: LuaAction, isOnScreen: Bool, script: String? = nil) {
        self.init(action.kind == .notification ? .notification : .timer, isOnScreen: isOnScreen,
                  script: script, action: action)
    }

    /// The answer to `notifications.action` and `timers.action`.
    func answer(_ kind: LuaAction.Kind) -> Answer {
        guard let action, action.kind == kind else { return Answer() }
        return Answer(value: action.fields)
    }

    func handle(_ call: String) -> Answer {
        switch call {
        case "context": return Answer(value: context.rawValue)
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
    /// The id of the button, or `nil` for the notification itself.
    public var button: String?
    /// What the user typed, for a button that asks for text.
    public var text: String?

    public init(_ kind: Kind, id: String, button: String? = nil, text: String? = nil) {
        self.kind = kind
        self.id = id
        self.button = button
        self.text = text
    }

    /// The trigger it is for a running script.
    public var signal: LuaSignal { kind == .notification ? .notification : .timer }

    /// What the script gets to know.
    public var fields: [String: String] {
        var fields = ["id": id]
        fields["button"] = button
        fields["text"] = text
        return fields
    }
}
