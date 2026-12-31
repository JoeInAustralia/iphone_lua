import XCTest

/// Taps the buttons of notifications that scripts show.
final class NotificationUITests: XCTestCase {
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

    /// Runs the script `main.lua`, and answers the question about permission
    /// if iOS asks, until the console shows `text`. It wastes no time on a
    /// question that iOS asked before, as the notification soon comes and goes.
    private func launch(_ script: String, until text: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = script
        app.launch()
        // A busy Simulator can take long to show the first screen.
        XCTAssertTrue(app.buttons["Run"].waitForExistence(timeout: 30), app.debugDescription)
        app.buttons["Run"].tap()
        let allow = springboard.alerts.buttons["Allow"]
        let started = output(app, containing: text)
        let end = Date(timeIntervalSinceNow: 25)
        while !started.exists, Date() < end {
            if allow.exists { allow.tap() }
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(started.exists, app.debugDescription)
        return app
    }

    /// Opens the notification, so that its buttons show. A slow Simulator can
    /// take many seconds for that, and the banner may be gone by then; the
    /// notification is still in Notification Center.
    private func button(_ title: String) -> XCUIElement {
        let button = springboard.buttons[title].firstMatch
        let banner = springboard.otherElements.descendants(matching: .any)["NotificationShortLookView"].firstMatch
        for attempt in 0..<3 where !button.exists {
            if !banner.waitForExistence(timeout: attempt == 0 ? 20 : 2) {
                springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0))
                    .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8)))
            }
            // The banner may go just as it is found, and pressing an element
            // that has gone fails the test. A place on the screen stays.
            if banner.waitForExistence(timeout: 5), let frame = try? banner.snapshot().frame {
                springboard.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).press(forDuration: 1.5)
            }
            _ = button.waitForExistence(timeout: 10)
        }
        if !button.exists { attachScreenshot("notification-not-shown") }
        XCTAssertTrue(button.exists, springboard.debugDescription)
        return button
    }

    /// A button runs the script out of sight, and one with `open` on screen.
    func testButtonsRunTheScript() {
        let app = launch("""
            local event = app.event()
            if event.source == "notification" then
              storage.set({"ui test tap", value = event.id .. " " .. event.button .. " " .. event.source})
              print("tapped", event.button, event.source, app.is_on_screen())
            else
              print("before", storage.get("ui test tap"))
              storage.remove("ui test tap")
              local picture = graphics.new_image({size = {300, 200}})
              picture:draw(function()
                graphics.clear("orange")
                graphics.circle({center = {150, 100}, radius = 60, color = "white"})
              end)
              files.write({"ui-test.png", data = picture:encode("png")})
              print("scheduled", notifications.schedule({
                id = "tea", title = "Tea", body = "It is ready", delay = 4, image = "ui-test.png",
                buttons = {"Poured", {title = "Show me", open = true}},
              }))
            end
            """, until: "scheduled\ttea")
        let poured = button("Poured")
        attachScreenshot("notification-buttons")
        poured.tap()
        Thread.sleep(forTimeInterval: 3)

        // What it stored shows that it ran; the next notification is opened.
        // A slow Simulator can take longer to run it, so this looks again.
        app.activate()
        let ran = output(app, containing: "before\ttea Poured notification")
        for _ in 0..<4 where !ran.exists {
            app.buttons["Run"].tap()
            _ = ran.waitForExistence(timeout: 8)
        }
        if !ran.exists { attachScreenshot("notification-not-run") }
        XCTAssertTrue(ran.exists, app.debugDescription)
        button("Show me").tap()
        XCTAssertTrue(output(app, containing: "tapped\tShow me\tnotification\ttrue").waitForExistence(timeout: 20))
        attachScreenshot("notification-opened")
    }

    /// The running script gets the tap, with what was typed.
    func testTriggerWithText() {
        let app = launch("""
            trigger.on(function(event) print("got", event.source, event.button, event.text) end)
            trigger.use("notification")
            notifications.schedule({title = "Question", body = "How are you?", delay = 4,
                                   buttons = {{title = "Answer", reply = true, placeholder = "Your answer"}}})
            """, until: "Listening")
        button("Answer").tap()
        let field = springboard.textFields.firstMatch
        let view = springboard.textViews.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5) || view.waitForExistence(timeout: 5), springboard.debugDescription)
        (field.exists ? field : view).typeText("Fine")
        attachScreenshot("notification-reply")
        springboard.buttons["Answer"].firstMatch.tap()
        XCTAssertTrue(output(app, containing: "got\tnotification\tAnswer\tFine").waitForExistence(timeout: 15))
        app.buttons["Stop"].firstMatch.tap()
    }
}
