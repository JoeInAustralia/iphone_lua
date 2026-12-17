import LuaRuntime
import UIKit

/// Runs shortcuts for `shortcuts.run` through the Shortcuts app's
/// x-callback-url interface, the documented way for an app to run a
/// shortcut and get its result.
///
/// The Shortcuts app comes to the front to run the shortcut, then opens
/// `luaeditor://x-callback/...`, bringing this app back with the result. So
/// it only works while this app is on screen.
@MainActor
final class ShortcutLauncher {
    static let shared = ShortcutLauncher()

    /// The URL scheme Shortcuts calls back on (Info.plist, CFBundleURLTypes).
    nonisolated static let scheme = "luaeditor"

    private var waiting: [String: CheckedContinuation<String?, Error>] = [:]

    func run(named name: String, input: String?) async throws -> String? {
        guard UIApplication.shared.applicationState == .active else {
            throw LuaServiceError("shortcuts can only be run while the app is on screen, not from a script a shortcut is running")
        }
        let id = UUID().uuidString
        let url = Self.runURL(name: name, input: input, id: id)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiting[id] = continuation
                UIApplication.shared.open(url) { [weak self] opened in
                    if !opened {
                        self?.finish(id, with: .failure(LuaServiceError("the Shortcuts app could not be opened")))
                    }
                }
            }
        } onCancel: {
            Task { @MainActor in
                ShortcutLauncher.shared.finish(id, with: .failure(CancellationError()))
            }
        }
    }

    /// Handles a callback from the Shortcuts app. Returns whether the URL
    /// was one.
    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard url.scheme == Self.scheme, url.host == "x-callback" else { return false }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 2 else { return false }
        let id = parts[1]
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func item(_ name: String) -> String? { items.first { $0.name == name }?.value }
        switch parts[0] {
        case "success":
            let result = item("result")
            finish(id, with: .success(result?.isEmpty == false ? result : nil))
        case "cancel":
            finish(id, with: .failure(LuaServiceError("the shortcut was cancelled")))
        default:
            finish(id, with: .failure(LuaServiceError(item("errorMessage") ?? "the shortcut failed")))
        }
        return true
    }

    private func finish(_ id: String, with result: Result<String?, Error>) {
        waiting.removeValue(forKey: id)?.resume(with: result)
    }

    /// shortcuts://x-callback-url/run-shortcut?name=...&input=text&text=...
    /// with x-success, x-cancel and x-error leading back here.
    nonisolated static func runURL(name: String, input: String?, id: String) -> URL {
        var query = [("name", name)]
        if let input {
            query += [("input", "text"), ("text", input)]
        }
        for outcome in ["success", "cancel", "error"] {
            query.append(("x-" + outcome, "\(scheme)://x-callback/\(outcome)/\(id)"))
        }
        let text = query.map { "\($0)=\(encode($1))" }.joined(separator: "&")
        return URL(string: "shortcuts://x-callback-url/run-shortcut?" + text)!
    }

    /// Percent-encodes everything but unreserved characters, so values may
    /// hold `&`, `=`, `?` and URLs of their own.
    private nonisolated static func encode(_ value: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

/// `shortcuts.run` for scripts run in the app.
struct AppShortcutRunner: LuaShortcutRunner {
    func runShortcut(named name: String, input: String?) async throws -> String? {
        try await ShortcutLauncher.shared.run(named: name, input: input)
    }
}
