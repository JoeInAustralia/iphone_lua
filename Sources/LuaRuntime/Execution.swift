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
    }

    public var context: Context
    /// Whether the script runs in the open app, where it can show things,
    /// and not out of sight.
    public var isOnScreen: Bool

    public init(_ context: Context = .editor, isOnScreen: Bool = true) {
        self.context = context
        self.isOnScreen = isOnScreen
    }

    func handle(_ call: String) -> Answer {
        switch call {
        case "context": return Answer(value: context.rawValue)
        case "on_screen": return Answer(value: isOnScreen)
        default: return .failure("unknown app call '\(call)'")
        }
    }
}
