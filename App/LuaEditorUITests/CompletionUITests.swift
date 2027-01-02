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

    /// Pastes a program longer than the screen with the edit menu.
    func testPasteWithMenu() {
        let lines = (1...80).map { "local value\($0) = \($0) -- a comment that is long enough to wrap on a phone screen" }
        UIPasteboard.general.string = (lines + ["print('pasted', value80)", "return value80"]).joined(separator: "\n")
        let app = launch(source: "")
        startEditing(app)
        let paste = app.menuItems["Paste"]
        let text = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.14))
        text.press(forDuration: 1.2)
        if !paste.waitForExistence(timeout: 3) { text.tap() }
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        // In case iOS asks before letting the app read another app's text.
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"]
        if allow.waitForExistence(timeout: 2) { allow.tap() }
        sleep(2)
        attachScreenshot("pasted")
        app.buttons["Run"].tap()
        XCTAssertTrue(waitForOutput(app, "pasted"))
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

    /// Finds a function in the catalog and inserts it.
    func testCatalog() {
        let app = launch(source: "")
        app.buttons["catalogButton"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        attachScreenshot("catalog")
        search.tap()
        search.typeText("gsub")
        let row = app.buttons["insert.string.gsub"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.staticTexts["string.gsub(s, pattern, repl [, n])"].firstMatch.tap()
        XCTAssertTrue(app.buttons["insertEntry"].waitForExistence(timeout: 5))
        attachScreenshot("catalog-entry")
        app.buttons["insertEntry"].tap()
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
        XCTAssertTrue(app.buttons["nextPlaceholder"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["nextPlaceholder"].isEnabled)
        sleep(1)
        attachScreenshot("catalog-inserted")
    }

    /// An example can be inserted without executing it. Run executes it normally.
    func testCatalogExampleInsertion() {
        let app = launch(source: "")
        app.buttons["catalogButton"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("math.abs")
        let row = app.staticTexts["math.abs(x)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let insert = app.buttons["insertExample.0"]
        for _ in 0..<4 {
            if insert.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(insert.isHittable)
        insert.tap()
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) { onboarding.tap() }
        XCTAssertTrue(app.buttons["Run"].waitForExistence(timeout: 5))
        app.buttons["Run"].tap()
        XCTAssertTrue(waitForOutput(app, "3"))
    }

    /// The overload's placeholders come from that overload, not from the first one.
    func testCatalogOverloadInsertion() {
        let app = launch(source: "")
        app.buttons["catalogButton"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("math.random")
        let row = app.staticTexts["math.random()"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let insert = app.buttons["insertSignature.1"]
        for _ in 0..<4 {
            if insert.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(insert.isHittable)
        insert.tap()
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) { onboarding.tap() }
        XCTAssertTrue(app.buttons["nextPlaceholder"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["nextPlaceholder"].isEnabled)
    }

    /// A result from a library introduction takes the user to that introduction.
    func testCatalogLibraryIntroduction() {
        let app = launch(source: "")
        app.buttons["catalogButton"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("graphics")
        let library = app.descendants(matching: .any)["library.graphics"].firstMatch
        XCTAssertTrue(library.waitForExistence(timeout: 5))
        library.tap()
        XCTAssertTrue(app.descendants(matching: .any)["libraryDescription.graphics"].firstMatch.waitForExistence(timeout: 5))
    }

    /// The ⊕ button of a catalog row inserts the entry. This crashed
    /// debug builds when the text view had not been edited yet.
    func testCatalogRowInsertButton() {
        let source = (1...40).map { "print(\($0))  -- line \($0) of a longer program" }.joined(separator: "\n")
        let app = launch(source: source)
        app.buttons["catalogButton"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("math.max")
        let insert = app.buttons["insert.math.max"]
        XCTAssertTrue(insert.waitForExistence(timeout: 5))
        insert.tap()
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
        XCTAssertTrue(app.buttons["nextPlaceholder"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["nextPlaceholder"].isEnabled)
        app.typeText("5")
        sleep(1)
        attachScreenshot("catalog-row-insert")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// The same, from a category list rather than from a search.
    func testCatalogLibraryRowInsertButton() {
        let app = launch(source: EditorSample.text)
        app.buttons["catalogButton"].tap()
        // The first section, so it is on screen in the half-height sheet.
        let templates = app.staticTexts["Templates"].firstMatch
        XCTAssertTrue(templates.waitForExistence(timeout: 5))
        templates.tap()
        let insert = app.buttons["insert.if-then"]
        XCTAssertTrue(insert.waitForExistence(timeout: 5))
        insert.tap()
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
        XCTAssertTrue(app.buttons["nextPlaceholder"].waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertEqual(app.state, .runningForeground)
    }
}

/// A program like the app's sample, which the user had open.
private enum EditorSample {
    static let text = """
    -- Welcome! Tap Run to run this program.

    local function fibonacci(n)
      if n < 2 then
        return n
      end
      return fibonacci(n - 1) + fibonacci(n - 2)
    end

    for i = 1, 10 do
      print(i, fibonacci(i))
    end

    local fruit = { "apple", "banana", "cherry" }
    print(table.concat(fruit, ", "))

    """
}
