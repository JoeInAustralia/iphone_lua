import XCTest

/// Lets a script's timer ring. AlarmKit is new in iOS 26 and Xcode 26.
final class TimerUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func output(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Allows timers if iOS asks, until `element` shows that the timer has
    /// started. It may ring soon after, so this wastes no time on a question
    /// that iOS asked an earlier test.
    private func allowTimers(until element: XCUIElement) -> Bool {
        let allow = springboard.alerts.buttons["Allow"]
        let end = Date(timeIntervalSinceNow: 25)
        while Date() < end {
            if element.exists { return true }
            if allow.exists {
                attachScreenshot("timer-question")
                allow.tap()
            }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return false
    }

    /// Waits for iOS's alert on the Home Screen.
    private func assertRings(_ app: XCUIApplication) {
        if springboard.buttons["Pour it"].firstMatch.waitForExistence(timeout: 30) { return }
        // Tells a timer that iOS did not show from one that did not ring.
        attachScreenshot("timer-not-shown")
        app.activate()
        let asks = app.alerts["Tea is ready"].waitForExistence(timeout: 5)
        attachScreenshot("timer-not-shown-app")
        XCTFail("no alert on the Home Screen; the app says that the timer \(asks ? "is ringing" : "is not ringing")")
    }

    func testTimerRuns() throws {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            local event = app.event()
            if event.source == "timer" then
              local start = os.time()
              while #timers.pending() > 0 and os.time() - start < 5 do end
              print("tapped", event.id, event.button, event.source, #timers.pending())
            else
              timers.cancel_all()
              print("started", timers.start({seconds = 15, id = "tea", title = "Tea is ready", button = "Pour it"}))
              local list = timers.pending()
              print("pending", #list, list[1] and list[1].id, list[1] and list[1].state)
            end
            """
        app.launch()
        app.buttons["Run"].tap()
        #if canImport(AlarmKit)
        XCTAssertTrue(allowTimers(until: output(app, containing: "started\ttea")), app.debugDescription)
        XCTAssertTrue(output(app, containing: "pending\t1\ttea\tcounting").waitForExistence(timeout: 5), app.debugDescription)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        attachScreenshot("timer-counting")
        assertRings(app)
        attachScreenshot("timer-ringing")
        springboard.buttons["Pour it"].firstMatch.tap()
        XCTAssertTrue(output(app, containing: "tapped\ttea\tPour it\ttimer\t0").waitForExistence(timeout: 20))
        attachScreenshot("timer-opened")
        #else
        XCTAssertTrue(output(app, containing: "timers need").waitForExistence(timeout: 15))
        #endif
    }

    #if canImport(AlarmKit)
    /// Opening the app does not end the sound, so the app asks. The canvas
    /// of a script must not hide the question.
    func testStoppingInTheApp() throws {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            if app.event().source == "timer" then
              local start = os.time()
              while #timers.pending() > 0 and os.time() - start < 5 do end
              print("tapped", #timers.pending())
            elseif storage.get("ui test rang") then
              storage.remove("ui test rang")
              print("left", #timers.pending())
              timers.start({seconds = 8, id = "tea", title = "Tea again", button = "Pour it"})
            else
              storage.set({"ui test rang", value = true})
              print("started", timers.start({seconds = 12, id = "tea", title = "Tea is ready", button = "Pour it"}))
              graphics.show({on_draw = function() graphics.clear("orange") end})
            end
            """
        app.launch()
        app.buttons["Run"].tap()
        XCTAssertTrue(allowTimers(until: app.buttons["closeCanvas"].firstMatch), app.debugDescription)

        // It rings on the Home Screen, and the app is opened.
        XCUIDevice.shared.press(.home)
        assertRings(app)
        app.activate()
        let question = app.alerts["Tea is ready"]
        XCTAssertTrue(question.waitForExistence(timeout: 10), app.debugDescription)
        attachScreenshot("timer-in-app")
        question.buttons["Stop"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))

        // Now it rings while the app is open.
        app.buttons["closeCanvas"].firstMatch.tap()
        app.buttons["Run"].tap()
        XCTAssertTrue(output(app, containing: "left\t0").waitForExistence(timeout: 10), app.debugDescription)
        let second = app.alerts["Tea again"]
        XCTAssertTrue(second.waitForExistence(timeout: 30), app.debugDescription)
        second.buttons["Pour it"].tap()
        XCTAssertTrue(output(app, containing: "tapped\t0").waitForExistence(timeout: 20), app.debugDescription)
    }
    #endif
}
