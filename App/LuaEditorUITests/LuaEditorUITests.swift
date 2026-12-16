import XCTest

final class LuaEditorUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(source: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = source
        app.launch()
        return app
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTappingErrorShowsItsLine() {
        var lines = (1...30).map { "print(\($0))" }
        lines[4] = "print(x.y)"
        let app = launch(source: lines.joined(separator: "\n"))
        app.buttons["Run"].tap()
        let error = app.buttons["consoleError"]
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        attachScreenshot("error-before-tap")
        error.tap()
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
        sleep(2)
        attachScreenshot("error-after-tap")
    }

    func testKeyboardBar() {
        let app = launch(source: "local x = 1\nprint(x)\n")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.15)).tap()
        // The first time the keyboard opens, iOS may explain swipe typing.
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
        let indent = app.buttons["Indent"]
        XCTAssertTrue(indent.waitForExistence(timeout: 5))
        for label in ["Outdent", "Left", "Up", "Down", "Right", "Undo", "Redo", "Hide keyboard"] {
            XCTAssertTrue(app.buttons[label].exists, label)
        }
        sleep(1)
        attachScreenshot("keyboard-bar")
    }
}
