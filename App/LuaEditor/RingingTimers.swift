#if canImport(AlarmKit)
import AlarmKit
import LuaRuntime
import UIKit

/// Asks what to do about a timer that rings while the app is open. iOS goes
/// on ringing when its own alert is tapped, which opens the app, and then
/// shows no more buttons, so without this there would be no way to stop it.
@available(iOS 26.0, *)
@MainActor
final class RingingTimers {
    static let shared = RingingTimers()

    private var watching: Task<Void, Never>?
    /// Shows the question above everything, a script's interface included.
    private var window: UIWindow?
    private var shown: UUID?

    /// Starts watching, and looks at once. Call it when the app comes to the
    /// front.
    func watch() {
        refresh()
        guard watching == nil else { return }
        watching = Task { [weak self] in
            for await _ in AlarmManager.shared.alarmUpdates { self?.refresh() }
        }
    }

    private func refresh() {
        let ringing = ((try? AlarmManager.shared.alarms) ?? []).filter { $0.state == .alerting }.map(\.id)
        if let shown, ringing.contains(shown) { return }
        close()
        guard let id = ringing.first,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                  .first(where: { $0.activationState == .foregroundActive }) else { return }
        ask(about: id, in: scene)
    }

    private func close() {
        window?.isHidden = true
        window = nil
        shown = nil
    }

    private func ask(about id: UUID, in scene: UIWindowScene) {
        let record = TimerRecord.all[id.uuidString]
        let alert = UIAlertController(title: record?.title ?? "Timer", message: nil, preferredStyle: .alert)
        if let button = record?.button, let script = record?.script, let timer = record?.id {
            alert.addAction(UIAlertAction(title: button.title, style: .default) { [weak self] _ in
                self?.close()
                Task {
                    await TimerRecord.respond(timer: timer, button: button.id, script: script, opensApp: button.opensApp)
                }
            })
        } else if record?.snoozes == true {
            alert.addAction(UIAlertAction(title: "Snooze", style: .default) { [weak self] _ in
                try? AlarmManager.shared.countdown(id: id)
                self?.close()
            })
        }
        alert.addAction(UIAlertAction(title: "Stop", style: .cancel) { [weak self] _ in
            try? AlarmManager.shared.stop(id: id)
            self?.close()
        })
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        window.rootViewController?.present(alert, animated: true)
        self.window = window
        shown = id
    }
}
#endif
