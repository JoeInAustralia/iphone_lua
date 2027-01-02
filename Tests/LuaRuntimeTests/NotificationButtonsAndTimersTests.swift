import Foundation
import XCTest
@testable import LuaRuntime
#if canImport(UserNotifications)
import UserNotifications
#endif
#if canImport(ImageIO)
import ImageIO
#endif

/// Records the timers that scripts start.
final class FakeTimers: LuaTimerScheduler, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [LuaTimer] = []
    var allowed = true

    var timers: [LuaTimer] { lock.withLock { stored } }

    func requestAuthorization() async throws -> Bool { allowed }
    func start(_ timer: LuaTimer) async throws {
        guard allowed else { throw LuaServiceError("not allowed", .permissionDenied) }
        lock.withLock {
            stored.removeAll { $0.id == timer.id }
            stored.append(timer)
        }
    }
    func cancel(id: String) async throws { lock.withLock { stored.removeAll { $0.id == id } } }
    func pending() async throws -> [LuaPendingTimer] {
        timers.map { LuaPendingTimer(id: $0.id, title: $0.title, state: .counting, date: Date(timeIntervalSince1970: 5)) }
    }
}

private func message(_ lua: LuaInterpreter, _ code: String) -> String {
    do {
        return try outcome(lua, code)
    } catch {
        return (error as? LuaError)?.message ?? "\(error)"
    }
}

final class NotificationButtonsTests: XCTestCase {
    private var folder: URL!
    private var scheduler: FakeNotifications!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        scheduler = FakeNotifications()
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func make(script: String? = "main.lua") throws -> LuaInterpreter {
        try LuaInterpreter(configuration: LuaConfiguration(
            fileAccess: [LuaFileAccess(folder)], notifications: scheduler,
            execution: LuaExecution(script: script)))
    }

    func testButtons() throws {
        try make().execute("""
            notifications.schedule({title = "Tea", run = true, buttons = {
              "Done",
              {title = "Later", id = "later", open = true},
              {title = "Answer", reply = true, placeholder = "Your answer"},
              {title = "Delete", destructive = true, reply = false},
            }})
            """)
        let notification = try XCTUnwrap(scheduler.pendingList.first)
        XCTAssertEqual(notification.buttons, [
            LuaNotificationButton(id: "Done", title: "Done"),
            LuaNotificationButton(id: "later", title: "Later", opensApp: true),
            LuaNotificationButton(id: "Answer", title: "Answer", reply: "Your answer"),
            LuaNotificationButton(id: "Delete", title: "Delete", isDestructive: true),
        ])
        XCTAssertTrue(notification.runsScript)
        XCTAssertEqual(notification.script, "main.lua")
    }

    func testWithoutButtons() throws {
        try make(script: nil).execute("notifications.schedule({title = 'Tea', buttons = {}, run = false})")
        XCTAssertEqual(scheduler.pendingList.first?.buttons, [])
        XCTAssertEqual(scheduler.pendingList.first?.runsScript, false)
    }

    func testMistakes() throws {
        let lua = try make()
        for (options, expected) in [
            "buttons = 'Done'": "notifications.schedule: 'buttons' must be a table, not a string",
            "buttons = {title = 'Done'}": "'buttons' must be a list: put the button in braces",
            "buttons = {5}": "a button must be a title or a table, not number",
            "buttons = {{}}": "a button needs a title",
            "buttons = {''}": "a button needs a title",
            "buttons = {{title = 'A', color = 'red'}}": "a button has no 'color'",
            "buttons = {{title = 'A', open = 1}}": "'open' of a button must be a boolean, not number",
            "buttons = {{title = 'A', placeholder = 'x'}}": "'placeholder' of a button needs 'reply = true'",
            "buttons = {'A', 'B', 'A'}": "two buttons have the id 'A'",
            "buttons = {'A', 'B', 'C', 'D', 'E'}": "a notification has at most 4 buttons, not 5",
            "run = 'yes'": "notifications.schedule: 'run' must be true or false, not a string",
            "image = true": "notifications.schedule: 'image' must be a string, not true",
        ] {
            XCTAssertEqual(message(lua, "notifications.schedule({title = 'x', \(options)})"), located("main:1: ", expected), options)
        }
        XCTAssertTrue(scheduler.pendingList.isEmpty)
        // Nothing could be run by the button.
        XCTAssertEqual(try make(script: nil).execute("return notifications.schedule({title = 'x', buttons = {'A'}})"),
                       [nil, "only a script with a name can be run by a tap, not code typed into a shortcut", "unavailable"])
    }

    func testImage() throws {
        try Data([1]).write(to: folder.appendingPathComponent("cat.png"))
        let lua = try make()
        try lua.execute("assert(notifications.schedule({title = 'Cat', image = 'cat.png'}))")
        XCTAssertEqual(scheduler.pendingList.first?.image?.lastPathComponent, "cat.png")
        XCTAssertEqual(try lua.execute("return notifications.schedule({title = 'Dog', image = 'dog.png'})"),
                       [nil, "dog.png: No such file or directory", "not_found"])
        XCTAssertEqual(try lua.execute("return (notifications.schedule({title = 'Dog', image = '../dog.png'}))"), [nil])
        XCTAssertEqual(scheduler.pendingList.count, 1)
    }

    /// Examples/tablets.lua plans a week, and asks again after "Not yet".
    func testTabletsExample() throws {
        let code = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Examples/tablets.lua"),
                              encoding: .utf8)
        func run(_ button: String?) throws -> Int {
            let action = button.map { LuaAction(.notification, id: "tablets", button: $0) }
            let lua = try LuaInterpreter(configuration: LuaConfiguration(
                storageURL: folder.appendingPathComponent("storage.json"), notifications: scheduler,
                execution: action.map { LuaExecution($0, isOnScreen: false, script: "tablets.lua") }
                    ?? LuaExecution(script: "tablets.lua")))
            try lua.execute(code)
            guard case .integer(let taken)? = try lua.execute("return #storage.get({'tablets taken', default = {}})").first else { return -1 }
            return Int(taken)
        }
        XCTAssertEqual(try run(nil), 0)
        let planned = scheduler.pendingList.count
        XCTAssertTrue((7...8).contains(planned), "\(planned)")
        XCTAssertTrue(scheduler.pendingList.allSatisfy { $0.buttons.map(\.id) == ["Taken", "Not yet"] })
        XCTAssertEqual(try run("Not yet"), 0)
        XCTAssertEqual(scheduler.pendingList.count, planned + 1)
        XCTAssertEqual(try run("Taken"), 1)
        XCTAssertEqual(scheduler.pendingList.count, planned + 1)
    }

    func testAction() throws {
        XCTAssertEqual(try make().execute("return app.event().source, app.event().action, app.event().id"),
                       ["editor", nil, nil])
        let lua = try LuaInterpreter(configuration: LuaConfiguration(notifications: nil, execution: LuaExecution(
            LuaAction(.notification, id: "tea", button: "Answer", text: "Yes"), isOnScreen: false)))
        XCTAssertEqual(try lua.execute("""
            local event = app.event()
            return event.source, event.action, event.id, event.button, event.text, app.is_on_screen()
            """), ["notification", "button", "tea", "Answer", "Yes", false])
    }

    func testTrigger() throws {
        let sensing = LuaSensing(motion: nil, microphone: nil, started: 0)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(sensing: sensing))
        sensing.onEvent = { event in try? lua.send(event) }
        try lua.execute("""
            seen = {}
            trigger.on(function(event)
              seen[#seen + 1] = event.source .. " " .. event.action .. " " .. event.id .. " " .. tostring(event.button)
            end)
            trigger.use("notification")
            """)
        XCTAssertTrue(sensing.isListening(for: .notification))
        XCTAssertFalse(sensing.isListening(for: .timer))
        for action in [LuaAction(.notification, id: "tea", button: "Done"), LuaAction(.notification, id: "tea"),
                       LuaAction(.timer, id: "eggs", button: "Done")] {
            sensing.signal(action.signal, fields: action.fields)
        }
        XCTAssertEqual(try lua.execute("return table.concat(seen, ', ')"),
                       ["notification button tea Done, notification tap tea nil"])
    }

    #if canImport(UserNotifications) && !os(watchOS) && !os(tvOS)
    func testTaps() throws {
        let buttons = [LuaNotificationButton(id: "a", title: "A"), LuaNotificationButton(id: "b", title: "B", opensApp: true)]
        let info = LuaNotificationTap.userInfo(for: LuaNotification(id: "x", buttons: buttons, script: "main.lua"))
        XCTAssertTrue(PropertyListSerialization.propertyList(info, isValidFor: .binary))
        let first = try XCTUnwrap(LuaNotificationTap(id: "x", actionIdentifier: "a", text: "Hi", userInfo: info))
        XCTAssertEqual(first.action, LuaAction(.notification, id: "x", button: "a", text: "Hi"))
        XCTAssertEqual(first.script, "main.lua")
        XCTAssertFalse(first.opensApp)
        XCTAssertEqual(LuaNotificationTap(id: "x", actionIdentifier: "b", userInfo: info)?.opensApp, true)
        // Tapping the notification only opens the app, unless the script asks for more.
        XCTAssertNil(LuaNotificationTap(id: "x", actionIdentifier: UNNotificationDefaultActionIdentifier, userInfo: info))
        XCTAssertNil(LuaNotificationTap(id: "x", actionIdentifier: UNNotificationDismissActionIdentifier, userInfo: info))
        let runs = LuaNotificationTap.userInfo(for: LuaNotification(id: "x", runsScript: true, script: "main.lua"))
        let tap = try XCTUnwrap(LuaNotificationTap(id: "x", actionIdentifier: UNNotificationDefaultActionIdentifier, userInfo: runs))
        XCTAssertEqual(tap.action, LuaAction(.notification, id: "x"))
        XCTAssertTrue(tap.opensApp)
        XCTAssertTrue(LuaNotificationTap.userInfo(for: LuaNotification(id: "x", script: "main.lua")).isEmpty)
    }

    /// iOS takes the file it is given away, and knows only some kinds.
    func testImagesAreCopied() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 30, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let image = try XCTUnwrap(context.makeImage())
        for (name, type, kind) in [("a.png", "public.png", "png"), ("a.tiff", "public.tiff", "jpg")] {
            let file = folder.appendingPathComponent(name)
            let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(file as CFURL, type as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, nil)
            XCTAssertTrue(CGImageDestinationFinalize(destination))
            let copy = try NotificationImage.copy(of: file)
            defer { try? FileManager.default.removeItem(at: copy) }
            XCTAssertEqual(copy.pathExtension, kind)
            XCTAssertNotNil(CGImageSourceCreateWithURL(copy as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        }
        let text = folder.appendingPathComponent("a.jpg")
        try Data("hello".utf8).write(to: text)
        XCTAssertThrowsError(try NotificationImage.copy(of: text))
    }
    #endif
}

final class TimersLibraryTests: XCTestCase {
    private func make(_ timers: FakeTimers?, script: String? = "main.lua") throws -> LuaInterpreter {
        try LuaInterpreter(configuration: LuaConfiguration(execution: LuaExecution(script: script), timers: timers))
    }

    func testStart() throws {
        let timers = FakeTimers()
        let lua = try make(timers)
        XCTAssertEqual(try lua.execute("""
            return timers.start({seconds = 180, id = "tea", title = "Tea", button = "Pour"})
            """), ["tea"])
        XCTAssertEqual(timers.timers, [LuaTimer(id: "lua:own/main.lua//tea", title: "Tea", time: .after(180),
                                                button: LuaNotificationButton(id: "Pour", title: "Pour", opensApp: true),
                                                script: "main.lua")])
        try lua.execute("""
            timers.start({seconds = 60, id = "tea", button = {title = "Next", id = "next", open = false}})
            timers.start({seconds = 1.5, snooze = 300})
            """)
        XCTAssertEqual(timers.timers.count, 2)
        XCTAssertEqual(timers.timers.first?.title, "Timer")
        XCTAssertEqual(timers.timers.first?.button, LuaNotificationButton(id: "next", title: "Next"))
        XCTAssertEqual(timers.timers.last?.snooze, 300)
        XCTAssertNotNil(UUID(uuidString: LuaScopedID(text: timers.timers.last?.id ?? "").id))
    }

    func testAt() throws {
        let timers = FakeTimers()
        try make(timers).execute("""
            timers.at({2000000000, title = "Later"})
            timers.at("07:30")
            timers.at({"7:05", repeats = "daily"})
            timers.at({"23:59", repeats = {"friday", "sunday", "friday"}})
            """)
        XCTAssertEqual(timers.timers.map(\.time), [
            .at(Date(timeIntervalSince1970: 2_000_000_000)), .daily(hour: 7, minute: 30, weekdays: []),
            .daily(hour: 7, minute: 5, weekdays: Array(1...7)), .daily(hour: 23, minute: 59, weekdays: [1, 6]),
        ])
        XCTAssertEqual(timers.timers[1].title, "Alarm")
    }

    func testPendingAndCancel() throws {
        XCTAssertEqual(try make(FakeTimers()).execute("""
            timers.start({seconds = 60, id = "a", title = "A"})
            timers.start({seconds = 60, id = "b"})
            local list = timers.pending()
            timers.cancel("a")
            timers.cancel("unknown")
            local after = #timers.pending()
            timers.cancel_all()
            return #list, list[1].id, list[1].title, list[1].state, list[1].at, after, #timers.pending(), timers.authorize()
            """), [2, "a", "A", "counting", 5, 1, 0, true])
    }

    func testScopes() throws {
        let timers = FakeTimers()
        let a = try make(timers, script: "a.lua"), b = try make(timers, script: "b.lua")
        for lua in [a, b] {
            try lua.execute("""
                timers.start({seconds = 60, id = "tea"})
                timers.at({"7:30", id = "tea", scope = "shared"})
                """)
        }
        XCTAssertEqual(timers.timers.count, 3)
        XCTAssertEqual(try a.execute("""
            timers.cancel_all()
            return #timers.pending(), timers.pending({scope = "shared"})[1].id
            """), [0, "tea"])
        XCTAssertEqual(try b.execute("""
            timers.cancel({"tea", scope = "shared"})
            return #timers.pending(), #timers.pending({scope = "shared"})
            """), [1, 0])
    }

    func testNotAllowed() throws {
        let timers = FakeTimers()
        timers.allowed = false
        XCTAssertEqual(try make(timers).execute("return timers.start({seconds = 5})"), [nil, "not allowed", "permission_denied"])
        XCTAssertEqual(try make(nil).execute("return timers.start({seconds = 5})"), [nil, "timers are not available here", "unavailable"])
        XCTAssertEqual(try make(FakeTimers(), script: nil).execute("return (timers.start({seconds = 5, button = 'Go'}))"), [nil])
    }

    func testMistakes() throws {
        let timers = FakeTimers()
        let lua = try make(timers)
        for (code, expected) in [
            "timers.start()": "timers.start: 'seconds' is missing",
            "timers.start({seconds = 0})": "'seconds' must be from 1 to 604800, not 0",
            "timers.start(5, 'Tea')": "timers.start: takes its values by name: timers.start({seconds = 5, title = ...})",
            "timers.start({seconds = 5, name = 'Tea'})": "timers.start: unknown argument 'name' (it takes seconds, title, button, snooze, id and scope)",
            "timers.start({seconds = 5, repeats = 'daily'})": "timers.start: unknown argument 'repeats' (it takes seconds, title, button, snooze, id and scope)",
            "timers.start({seconds = 5, title = {}})": "timers.start: 'title' must be a string, not a table",
            "timers.start({seconds = 5, button = true})": "timers.start: 'button' must be a string or a table, not true",
            "timers.start({seconds = 5, button = {}})": "a button needs a title",
            "timers.start({seconds = 5, button = {title = 'A', reply = true}})": "a button has no 'reply'",
            "timers.start({seconds = 5, button = 'A', snooze = 60})":
                "give 'button' or 'snooze', not both: there is room for one button beside Stop",
            "timers.at('24:00')": "'24:00' is not a time of day, such as \"07:30\"",
            "timers.at({})": "timers.at: 'time' is missing",
            "timers.at({5, repeats = 'daily'})": "'repeats' needs a time of day, such as \"07:30\"",
            "timers.at({'7:30', repeats = {}})":
                "'repeats' must be \"daily\" or a list of days, such as {\"monday\", \"friday\"}",
            "timers.at({'7:30', repeats = {'funday'}})":
                "there is no day 'funday' (use sunday, monday, tuesday, wednesday, thursday, friday, saturday)",
            "timers.cancel()": "timers.cancel: 'id' is missing",
            "timers.cancel({'a', scope = 'all'})": "'scope' must be \"script\" or \"shared\"",
            "timers.cancel_all({scope = 'all'})": "'scope' must be \"script\" or \"shared\"",
            "timers.pending({scope = 'all'})": "'scope' must be \"script\" or \"shared\"",
            "timers.start({seconds = 5, scope = 'all'})": "'scope' must be \"script\" or \"shared\"",
        ] {
            XCTAssertEqual(message(lua, "\n" + code), located("main:2: ", expected), code)
        }
        XCTAssertTrue(timers.timers.isEmpty)
    }
}
