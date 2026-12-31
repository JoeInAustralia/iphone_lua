import Foundation
import XCTest
import LuaRuntime

/// Records what scripts schedule.
final class FakeNotifications: LuaNotificationScheduler, @unchecked Sendable {
    private let lock = NSLock()
    private var scheduled: [LuaNotification] = []
    var allowed = true

    var pendingList: [LuaNotification] {
        withLock { scheduled }
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    func requestAuthorization() async throws -> Bool { allowed }

    func schedule(_ notification: LuaNotification) async throws {
        guard allowed else { throw LuaServiceError("notifications are turned off for this app (see Settings)") }
        withLock {
            scheduled.removeAll { $0.id == notification.id }
            scheduled.append(notification)
        }
    }

    func cancel(id: String) async throws {
        withLock { scheduled.removeAll { $0.id == id } }
    }

    func cancelAll() async throws {
        withLock { scheduled.removeAll() }
    }

    func pending() async throws -> [LuaNotification] { pendingList }
}

final class ClipboardLibraryTests: XCTestCase {
    func testTextRoundTrip() throws {
        let clipboard = LuaMemoryClipboard()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(clipboard: clipboard))
        XCTAssertEqual(try lua.execute("return clipboard.get(), clipboard.has_text()"), [nil, false])
        try lua.execute("clipboard.set('héllo\\nworld')")
        XCTAssertEqual(try lua.execute("return clipboard.get(), clipboard.has_text()"), ["héllo\nworld", true])
        try lua.execute("clipboard.set(42)")
        XCTAssertEqual(try lua.execute("return clipboard.get()"), ["42"])
        try lua.execute("clipboard.clear()")
        XCTAssertEqual(try lua.execute("return clipboard.get(), clipboard.has_text()"), [nil, false])
        // Shared with whoever holds the same clipboard.
        try clipboard.setTextNow("from the app")
        XCTAssertEqual(try lua.execute("return clipboard.get()"), ["from the app"])
    }

    func testErrors() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(clipboard: LuaMemoryClipboard()))
        XCTAssertThrowsError(try lua.execute("clipboard.set('\\255')")) { error in
            XCTAssertTrue((error as? LuaError)?.message.contains("valid UTF-8") == true)
        }
        XCTAssertThrowsError(try lua.execute("clipboard.set()"))
        let none = try LuaInterpreter(configuration: LuaConfiguration(clipboard: nil))
        XCTAssertThrowsError(try none.execute("clipboard.get()")) { error in
            XCTAssertTrue((error as? LuaError)?.message.contains("the clipboard is not available") == true, "\(error)")
        }
    }
}

private extension LuaMemoryClipboard {
    func setTextNow(_ text: String) throws {
        let semaphore = DispatchSemaphore(value: 0)
        Task {
            try await self.setText(text)
            semaphore.signal()
        }
        semaphore.wait()
    }
}

final class NotificationsLibraryTests: XCTestCase {
    private var scheduler: FakeNotifications!
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        scheduler = FakeNotifications()
        lua = try LuaInterpreter(configuration: LuaConfiguration(notifications: scheduler))
    }

    func testSchedule() throws {
        let before = Date()
        XCTAssertEqual(try lua.execute("""
            return notifications.schedule({id = 'tea', title = 'Tea', body = 'It is ready', delay = 180, sound = false})
            """), ["tea"])
        let tea = try XCTUnwrap(scheduler.pendingList.first)
        XCTAssertEqual(tea.title, "Tea")
        XCTAssertEqual(tea.body, "It is ready")
        XCTAssertEqual(tea.subtitle, "")
        XCTAssertFalse(tea.sound)
        let delay = try XCTUnwrap(tea.date).timeIntervalSince(before)
        XCTAssertGreaterThan(delay, 179)
        XCTAssertLessThan(delay, 182)

        try lua.execute("notifications.schedule({id = 'later', body = 'At a time', at = 2000000000})")
        XCTAssertEqual(scheduler.pendingList.last?.date, Date(timeIntervalSince1970: 2_000_000_000))
        XCTAssertEqual(scheduler.pendingList.last?.sound, true)

        let id = try lua.execute("return notifications.notify({'Done', body = 'The script finished'})")
        guard case .string(let generated)? = id.first else { return XCTFail("no id") }
        XCTAssertEqual(generated.count, 36)
        XCTAssertNil(scheduler.pendingList.last?.date)
        XCTAssertEqual(scheduler.pendingList.last?.title, "Done")
    }

    func testPendingAndCancel() throws {
        XCTAssertEqual(try lua.execute("""
            notifications.schedule({id = 'a', title = 'A', at = 2000000000})
            notifications.schedule({id = 'b', title = 'B', subtitle = 'b', delay = 60})
            local list = notifications.pending()
            local first = list[1]
            notifications.cancel('a')
            local after = #notifications.pending()
            notifications.cancel_all()
            return #list, first.id, first.title, first.at, list[2].subtitle, after, #notifications.pending(),
                   notifications.authorize()
            """), [2, "a", "A", 2_000_000_000, "b", 1, 0, true])
    }

    func testTurnedOff() throws {
        scheduler.allowed = false
        XCTAssertEqual(try lua.execute("return notifications.authorize()"), [false])
        XCTAssertEqual(try lua.execute("return notifications.notify('x')"),
                       [nil, "notifications are turned off for this app (see Settings)"])
    }

    func testInvalidOptions() throws {
        for code in ["notifications.schedule({})", "notifications.schedule({title = 'x', at = 1, delay = 2})",
                     "notifications.schedule({title = 'x', delay = -1})", "notifications.schedule({title = {}})",
                     "notifications.notify()"] {
            XCTAssertThrowsError(try lua.execute(code), code)
        }
        XCTAssertTrue(scheduler.pendingList.isEmpty)
    }

    func testNotAvailable() throws {
        let none = try LuaInterpreter(configuration: LuaConfiguration(notifications: nil))
        XCTAssertEqual(try none.execute("return notifications.notify('x')"), [nil, "notifications are not available"])
        XCTAssertThrowsError(try none.execute("notifications.pending()"))
    }
}
