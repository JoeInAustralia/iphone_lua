#if canImport(AlarmKit)
import AlarmKit
import AppIntents
import Foundation

/// Nothing more needs to go with a timer: its title is in what AlarmKit
/// shows. The type tells iOS which Live Activity draws the countdown.
@available(iOS 26.0, *)
struct ScriptTimerMetadata: AlarmMetadata {}

/// The button beside a countdown on the Lock Screen. As with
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
        if let id = UUID(uuidString: timer) { try? AlarmManager.shared.cancel(id: id) }
        #endif
        return .result()
    }
}
#endif
