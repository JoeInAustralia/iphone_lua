import XCTest

/// The list of scripts that Shortcuts' Run Lua Script action offers.
final class ScriptsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testNewScriptOpensAndRuns() {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = "print('from main')\n"
        app.launch()
        let name = "test-\(Int.random(in: 1000...9999))"

        app.buttons["scriptsButton"].tap()
        XCTAssertTrue(app.buttons["script-main.lua"].waitForExistence(timeout: 5))
        app.buttons["newScriptButton"].tap()
        let field = app.alerts.textFields.firstMatch
        let appeared = field.waitForExistence(timeout: 5)
        attachScreenshot("new-script")
        XCTAssertTrue(appeared)
        field.tap()
        // The first time the keyboard opens, iOS may explain swipe typing.
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
        field.typeText(name)
        app.alerts.buttons["Create"].tap()

        // The new script is open, with its template.
        XCTAssertTrue(app.navigationBars["\(name).lua"].waitForExistence(timeout: 5))
        app.buttons["Run"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Finished'")).firstMatch
            .waitForExistence(timeout: 10))

        app.buttons["scriptsButton"].tap()
        XCTAssertTrue(app.buttons["script-\(name).lua"].waitForExistence(timeout: 5))
        attachScreenshot("scripts")

        // Back to main.lua, then delete the new script.
        app.buttons["script-main.lua"].tap()
        XCTAssertTrue(app.navigationBars["main.lua"].waitForExistence(timeout: 5))
        app.buttons["scriptsButton"].tap()
        let row = app.buttons["script-\(name).lua"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }
}
