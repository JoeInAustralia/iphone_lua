import AppIntents
import CryptoKit
import Foundation
import LuaRuntime
#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
import SwiftUI
#endif

/// Timers and alarms for the `timers` library, with AlarmKit: iOS rings them
/// even when the phone is silent and the app is closed.
struct AppTimers: LuaTimerScheduler {
    static let shared: any LuaTimerScheduler = {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { return AlarmTimers() }
        #endif
        return AppTimers()
    }()

    private var problem: LuaServiceError {
        #if canImport(AlarmKit)
        LuaServiceError("timers need iOS 26 or later; notifications.schedule works here")
        #else
        LuaServiceError("timers need an app built with Xcode 26 or later; notifications.schedule works here")
        #endif
    }

    func requestAuthorization() async throws -> Bool { false }
    func start(_ timer: LuaTimer) async throws { throw problem }
    func cancel(id: String) async throws {}
    func cancelAll() async throws {}
    func pending() async throws -> [LuaPendingTimer] { [] }

    /// AlarmKit knows alarms by UUIDs, so each name stands for one.
    static func identifier(for id: String) -> UUID {
        if let uuid = UUID(uuidString: id) { return uuid }
        let bytes = Array(SHA256.hash(data: Data(id.utf8)))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
private struct AlarmTimers: LuaTimerScheduler {
    /// What AlarmKit does not tell about an alarm.
    private struct Record: Codable {
        var id: String
        var title: String
        /// When a timer rings, unless it was paused.
        var date: Date?
    }

    private static let key = "timers"

    private var records: [String: Record] {
        let data = UserDefaults.standard.data(forKey: Self.key) ?? Data()
        return (try? JSONDecoder().decode([String: Record].self, from: data)) ?? [:]
    }

    private func save(_ records: [String: Record]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(records), forKey: Self.key)
    }

    func requestAuthorization() async throws -> Bool {
        let manager = AlarmManager.shared
        guard manager.authorizationState == .notDetermined else { return manager.authorizationState == .authorized }
        return try await manager.requestAuthorization() == .authorized
    }

    func start(_ timer: LuaTimer) async throws {
        guard try await requestAuthorization() else {
            throw LuaServiceError("this app may not set timers; allow it in Settings, under Apps > Lua > Alarms & Timers")
        }
        let manager = AlarmManager.shared
        let uuid = AppTimers.identifier(for: timer.id)
        try? manager.cancel(id: uuid)

        var schedule: Alarm.Schedule?
        var countdown: TimeInterval?
        var date: Date?
        switch timer.time {
        case .after(let seconds):
            countdown = seconds
            date = Date(timeIntervalSinceNow: seconds)
        case .at(let time):
            guard time > Date() else { throw LuaServiceError("the time of the alarm has passed") }
            schedule = .fixed(time)
            date = time
        case .daily(let hour, let minute, let weekdays):
            let days = weekdays.compactMap(Self.weekday)
            schedule = .relative(.init(time: .init(hour: hour, minute: minute),
                                       repeats: days.isEmpty ? .never : .weekly(days)))
        }

        let configuration = AlarmManager.AlarmConfiguration(
            countdownDuration: countdown == nil && timer.snooze == nil ? nil
                : Alarm.CountdownDuration(preAlert: countdown, postAlert: timer.snooze),
            schedule: schedule,
            attributes: AlarmAttributes(presentation: presentation(of: timer), metadata: ScriptTimerMetadata(),
                                        tintColor: .blue),
            stopIntent: nil,
            secondaryIntent: intent(for: timer),
            sound: .default)
        _ = try await manager.schedule(id: uuid, configuration: configuration)

        let known = Set(((try? manager.alarms) ?? []).map(\.id.uuidString))
        var records = records.filter { known.contains($0.key) }
        records[uuid.uuidString] = Record(id: timer.id, title: timer.title, date: date)
        save(records)
    }

    private func presentation(of timer: LuaTimer) -> AlarmPresentation {
        let title = LocalizedStringResource(stringLiteral: timer.title)
        var button: AlarmButton?
        var behaviour: AlarmPresentation.Alert.SecondaryButtonBehavior?
        if let given = timer.button {
            button = AlarmButton(text: LocalizedStringResource(stringLiteral: given.title), textColor: .white,
                                 systemImageName: given.opensApp ? "arrow.up.forward.app" : "play.fill")
            behaviour = .custom
        } else if timer.snooze != nil {
            button = AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz")
            behaviour = .countdown
        }
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = .init(title: title, secondaryButton: button, secondaryButtonBehavior: behaviour)
        } else {
            let stop = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle")
            alert = .init(title: title, stopButton: stop, secondaryButton: button, secondaryButtonBehavior: behaviour)
        }
        return AlarmPresentation(alert: alert, countdown: .init(title: title))
    }

    private func intent(for timer: LuaTimer) -> (any LiveActivityIntent)? {
        guard let button = timer.button, let script = timer.script else { return nil }
        return button.opensApp ? TimerOpensScriptIntent(script: script, timer: timer.id, button: button.id)
            : TimerRunsScriptIntent(script: script, timer: timer.id, button: button.id)
    }

    private static func weekday(_ number: Int) -> Locale.Weekday? {
        let all: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        return all.indices.contains(number - 1) ? all[number - 1] : nil
    }

    func cancel(id: String) async throws {
        let uuid = AppTimers.identifier(for: id)
        // Fails when there is none, which is fine.
        try? AlarmManager.shared.cancel(id: uuid)
        var records = records
        records[uuid.uuidString] = nil
        save(records)
    }

    func cancelAll() async throws {
        for alarm in try AlarmManager.shared.alarms { try? AlarmManager.shared.cancel(id: alarm.id) }
        save([:])
    }

    func pending() async throws -> [LuaPendingTimer] {
        let records = records
        return try AlarmManager.shared.alarms.map { alarm in
            let record = records[alarm.id.uuidString]
            let state: LuaPendingTimer.State
            switch alarm.state {
            case .countdown: state = .counting
            case .paused: state = .paused
            case .alerting: state = .ringing
            default: state = .waiting
            }
            var date = state == .paused ? nil : record?.date
            if case .relative(let relative)? = alarm.schedule { date = Self.next(relative) }
            return LuaPendingTimer(id: record?.id ?? alarm.id.uuidString, title: record?.title ?? "",
                                   state: state, date: date)
        }
    }

    private static func next(_ schedule: Alarm.Schedule.Relative) -> Date? {
        var time = DateComponents(hour: schedule.time.hour, minute: schedule.time.minute)
        guard case .weekly(let days) = schedule.repeats else {
            return Calendar.current.nextDate(after: Date(), matching: time, matchingPolicy: .nextTime)
        }
        return (1...7).filter { weekday($0).map(days.contains) == true }.compactMap {
            time.weekday = $0
            return Calendar.current.nextDate(after: Date(), matching: time, matchingPolicy: .nextTime)
        }.min()
    }
}
#endif

/// What a timer's button does when the script runs out of sight.
struct TimerRunsScriptIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Run a Script for a Timer"
    static var isDiscoverable = false

    @Parameter(title: "Script")
    var script: String

    @Parameter(title: "Timer")
    var timer: String

    @Parameter(title: "Button")
    var button: String

    init() {}

    init(script: String, timer: String, button: String) {
        self.script = script
        self.timer = timer
        self.button = button
    }

    func perform() async throws -> some IntentResult {
        await TappedScripts.respond(to: LuaAction(.timer, id: timer, button: button), script: script, opensApp: false)
        return .result()
    }
}

/// What a timer's button does when it opens the app. It is a type of its own
/// because iOS asks the type whether to open the app.
struct TimerOpensScriptIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Open a Script for a Timer"
    static var isDiscoverable = false
    static var openAppWhenRun = true

    @Parameter(title: "Script")
    var script: String

    @Parameter(title: "Timer")
    var timer: String

    @Parameter(title: "Button")
    var button: String

    init() {}

    init(script: String, timer: String, button: String) {
        self.script = script
        self.timer = timer
        self.button = button
    }

    func perform() async throws -> some IntentResult {
        await TappedScripts.respond(to: LuaAction(.timer, id: timer, button: button), script: script, opensApp: true)
        return .result()
    }
}
