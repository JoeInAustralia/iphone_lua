import Foundation

/// The id of a notification or a timer as the schedulers know it, which says
/// whose it is. iOS keeps all of an app's together, but every script, and every
/// module with a name of its own in it, has its own ids.
public struct LuaScopedID: Sendable, Hashable {
    /// Who uses an id.
    public enum Scope: Sendable, Hashable {
        /// A script, by `LuaExecution.identifier`, or a module in it.
        case script(String, module: String?)
        /// All scripts.
        case shared
        /// From before scripts had their own ids, when all shared them.
        case old
    }

    /// The id that the script gave.
    public var id: String
    public var scope: Scope

    private static let own = "lua:own/", shared = "lua:shared/"

    public init(_ id: String, scope: Scope) {
        self.id = id
        self.scope = scope
    }

    /// Reads what `text` gives.
    public init(text: String) {
        let parts = text.dropFirst(Self.own.count).split(separator: "/", maxSplits: 2, omittingEmptySubsequences: false)
        if text.hasPrefix(Self.shared) {
            self.init(String(text.dropFirst(Self.shared.count)), scope: .shared)
        } else if text.hasPrefix(Self.own), parts.count == 3 {
            self.init(String(parts[2]), scope: .script(String(parts[0]), module: parts[1].isEmpty ? nil : String(parts[1])))
        } else {
            self.init(text, scope: .old)
        }
    }

    /// What to call it for the scheduler.
    public var text: String {
        switch scope {
        case .script(let script, let module):
            return Self.own + script.replacingOccurrences(of: "/", with: ":") + "/" + (module ?? "") + "/" + id
        case .shared: return Self.shared + id
        case .old: return id
        }
    }

    /// Cancels the notifications and timers of scripts that are gone, as
    /// nobody else could. `scripts` are their identifiers.
    public static func cancelAll(of scripts: [String], notifications: (any LuaNotificationScheduler)?,
                                 timers: (any LuaTimerScheduler)?) async {
        func isTheirs(_ text: String) -> Bool {
            guard case .script(let script, _) = LuaScopedID(text: text).scope else { return false }
            return scripts.contains(script)
        }
        guard !scripts.isEmpty else { return }
        for notification in (try? await notifications?.pending()) ?? [] where isTheirs(notification.id) {
            try? await notifications?.cancel(id: notification.id)
        }
        for timer in (try? await timers?.pending()) ?? [] where isTheirs(timer.id) {
            try? await timers?.cancel(id: timer.id)
        }
    }
}

/// The ids that a call of `notifications` or `timers` is about.
struct RequestScope {
    private let scope: LuaScopedID.Scope

    init(_ request: [String: Any], execution: LuaExecution) {
        scope = request["scope"] as? String == "shared" ? .shared
            : .script((execution.identifier ?? execution.script ?? "").replacingOccurrences(of: "/", with: ":"),
                      module: request["module"] as? String)
    }

    func text(_ id: String) -> String { LuaScopedID(id, scope: scope).text }

    /// The id that the script gave to one of those that it may see, or `nil`.
    func id(of text: String) -> String? {
        let known = LuaScopedID(text: text)
        return known.scope == scope || (scope == .shared && known.scope == .old) ? known.id : nil
    }
}
