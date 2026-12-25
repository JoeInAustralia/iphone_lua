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

    func testBlockMarkers() {
        let source = """
            local function grade(score)
              if score >= 90 then
                return "A"
              elseif score >= 70 then
                return "B"
              else
                for i = 1, 3 do
                  print(i)
                end
              end
            end
            """
        let app = launch(source: source)
        let toggle = app.buttons["blockMarkersToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        // Start from markers shown.
        if (toggle.value as? String) != "1" { toggle.tap() }
        // Tapping below the text puts the caret after the last line's `end`,
        // which highlights `local function` and its marker.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).tap()
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
        sleep(1)
        attachScreenshot("block-markers")

        app.buttons["moreMenu"].tap()
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(app.switches["showMarkersToggle"].waitForExistence(timeout: 5))
        sleep(1)
        attachScreenshot("block-settings")
        // Arms into the code, then back to the shared margin.
        let arms = app.switches["armsReachCodeToggle"]
        if !arms.isHittable { app.swipeUp() }
        // Tapping the middle of a toggle's row can land on its label, which
        // doesn't switch it: tap the switch itself, at the trailing end.
        arms.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(arms.value as? String, "1")
        app.buttons["Done"].tap()
        sleep(1)
        attachScreenshot("block-markers-arms")
        app.buttons["moreMenu"].tap()
        app.buttons["settingsButton"].tap()
        // The sheet opens at the top again; the toggle is further down.
        XCTAssertTrue(app.switches["showMarkersToggle"].waitForExistence(timeout: 5))
        if !arms.exists || !arms.isHittable { app.swipeUp() }
        XCTAssertTrue(arms.waitForExistence(timeout: 5))
        arms.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(arms.value as? String, "0")
        app.buttons["Done"].tap()

        toggle.tap()
        sleep(1)
        attachScreenshot("block-markers-off")
        toggle.tap()
    }

    func testFixIndentation() {
        let source = """
            local function grade(score)
            if score >= 90 then
            return "A"
              else
                for i = 1, 3 do
                  print(i)
               end
            end
            end
            """
        let app = launch(source: source)
        let toggle = app.buttons["blockMarkersToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if (toggle.value as? String) != "1" { toggle.tap() }
        sleep(1)
        attachScreenshot("indentation-before")
        app.buttons["moreMenu"].tap()
        app.buttons["fixIndentationButton"].tap()
        sleep(1)
        attachScreenshot("indentation-after")
    }
}
