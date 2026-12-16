import XCTest

final class CompletionUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(source: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = source
        app.launch()
        return app
    }

    private func startEditing(_ app: XCUIApplication) {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.15)).tap()
        // The first time the keyboard opens, iOS may explain swipe typing.
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
        XCTAssertTrue(app.buttons["nextPlaceholder"].waitForExistence(timeout: 5))
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Consecutive output lines can share one console entry.
    private func waitForOutput(_ app: XCUIApplication, _ text: String) -> Bool {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 10)
    }

    /// Completes a library function, fills in its placeholders and runs it.
    func testCompletionAndPlaceholders() {
        let app = launch(source: "")
        startEditing(app)
        app.typeText("print(math.ma")
        let max = app.buttons["completion.max"]
        XCTAssertTrue(max.waitForExistence(timeout: 5))
        attachScreenshot("completion-bar")
        max.tap()
        // `x` is selected: typing replaces it.
        app.typeText("3")
        XCTAssertTrue(app.buttons["nextPlaceholder"].isEnabled)
        attachScreenshot("placeholder")
        // The next placeholder holds the optional `, ...`; the one after
        // that, the `...` inside it.
        app.buttons["nextPlaceholder"].tap()
        app.buttons["nextPlaceholder"].tap()
        app.typeText("7")
        app.buttons["Run"].tap()
        XCTAssertTrue(waitForOutput(app, "7"))
    }

    /// Completes a local function and a structural template.
    func testUserFunctionsAndTemplates() {
        let app = launch(source: "local function double(n) return n * 2 end\n")
        startEditing(app)
        // Move to the end of the text.
        for _ in 0..<3 { app.buttons["Down"].tap() }
        app.typeText("\nprint(dou")
        let double = app.buttons["completion.double"]
        XCTAssertTrue(double.waitForExistence(timeout: 5))
        double.tap()
        app.typeText("21")
        // Leaves the call to `double`, then steps over the `)` of print.
        app.buttons["nextPlaceholder"].tap()
        app.buttons["Right"].tap()

        // The numeric for loop is the first template offered for `for`.
        app.typeText("\nfor")
        let loop = app.buttons.matching(identifier: "completion.for").firstMatch
        XCTAssertTrue(loop.waitForExistence(timeout: 5))
        loop.tap()
        attachScreenshot("template")
        app.buttons["nextPlaceholder"].tap()
        app.buttons["nextPlaceholder"].tap()
        app.typeText("3")
        // The last stop is the loop body.
        app.buttons["nextPlaceholder"].tap()
        // A typed `)` steps over the one the editor paired with `(`.
        app.typeText("print(i * 10)")
        attachScreenshot("loop")
        app.buttons["Run"].tap()
        sleep(2)
        attachScreenshot("loop-run")
        XCTAssertTrue(waitForOutput(app, "42"))
        XCTAssertTrue(waitForOutput(app, "30"))
    }

    /// Finds a function in the catalogue and inserts it.
    func testCatalogue() {
        let app = launch(source: "")
        app.buttons["catalogueButton"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        attachScreenshot("catalogue")
        search.tap()
        search.typeText("gsub")
        let row = app.buttons["insert.string.gsub"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.staticTexts["string.gsub(s, pattern, repl [, n])"].firstMatch.tap()
        XCTAssertTrue(app.buttons["insertEntry"].waitForExistence(timeout: 5))
        attachScreenshot("catalogue-entry")
        app.buttons["insertEntry"].tap()
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
        XCTAssertTrue(app.buttons["nextPlaceholder"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["nextPlaceholder"].isEnabled)
        sleep(1)
        attachScreenshot("catalogue-inserted")
    }
}
