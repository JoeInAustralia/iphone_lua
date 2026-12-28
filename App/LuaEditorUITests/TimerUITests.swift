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

    func testTimerRuns() throws {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            local action = timers.action()
            if action then
              print("tapped", action.id, action.button, app.context(), app.on_screen())
            else
              timers.cancel_all()
              print("started", timers.start(12, {id = "tea", title = "Tea is ready", button = "Pour it"}))
              local list = timers.pending()
              print("pending", #list, list[1] and list[1].id, list[1] and list[1].state)
            end
            """
        app.launch()
        app.buttons["Run"].tap()
        #if canImport(AlarmKit)
        let allow = springboard.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 10) {
            attachScreenshot("timer-question")
            allow.tap()
        }
        XCTAssertTrue(output(app, containing: "started\ttea").waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(output(app, containing: "pending\t1\ttea\tcounting").waitForExistence(timeout: 5), app.debugDescription)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        attachScreenshot("timer-counting")
        let button = springboard.buttons["Pour it"].firstMatch
        let rang = button.waitForExistence(timeout: 30)
        attachScreenshot("timer-ringing")
        XCTAssertTrue(rang, springboard.debugDescription)
        button.tap()
        XCTAssertTrue(output(app, containing: "tapped\ttea\tPour it\ttimer\ttrue").waitForExistence(timeout: 20))
        attachScreenshot("timer-opened")
        #else
        XCTAssertTrue(output(app, containing: "timers need").waitForExistence(timeout: 15))
        #endif
    }
}
