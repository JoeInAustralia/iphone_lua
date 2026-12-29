#if canImport(AlarmKit)
import AlarmKit
import AppIntents
import Foundation

/// Nothing more needs to go with a timer: its title is in what AlarmKit
/// shows. The type tells iOS which Live Activity draws the countdown.
@available(iOS 26.0, *)
struct ScriptTimerMetadata: AlarmMetadata {}

/// The button beside a timer on the Lock Screen, counting down or ringing. As with
/// `WidgetActionIntent`, iOS performs it in the app's process.
@available(iOS 26.0, *)
struct CancelTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Cancel a Timer"
    static var isDiscoverable = false

    @Parameter(title: "Timer")
    var timer: String

    init() {}

    init(timer: String) { self.timer = timer }

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        if let id = UUID(uuidString: timer) {
            // Cancelling does not end the sound, and would also end one that
            // repeats every week.
            let isRinging = try? AlarmManager.shared.alarms.first { $0.id == id }?.state == .alerting
            if isRinging == true {
                try? AlarmManager.shared.stop(id: id)
            } else {
                try? AlarmManager.shared.cancel(id: id)
            }
        }
        #endif
        return .result()
    }
}
#endif
