import LuaRuntime
import SwiftUI
import UserNotifications

@main
struct LuaEditorApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

/// Shows notifications from scripts while the app is open, too, and runs
/// scripts for what is tapped in them.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Task.detached(priority: .utility) { await LuaRecordings.shared.recover() }
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        guard let tap = LuaNotificationTap(response) else {
            completionHandler()
            return
        }
        Task { @MainActor in
            await TappedScripts.respond(to: tap.action, script: tap.script, opensApp: tap.opensApp)
            completionHandler()
        }
    }
}
