import XCTest

/// The list of scripts, which the app opens on.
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

    private func dismissKeyboardOnboarding(_ app: XCUIApplication) {
        // The first time the keyboard opens, iOS may explain swipe typing.
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
    }

    private func goBack(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["newScriptButton"].waitForExistence(timeout: 5))
    }

    /// Taps the ⋯ button in a script's row. XCTest takes a menu in a list
    /// row for covered by the row, so this touches the button's place.
    private func openActions(_ app: XCUIApplication, of file: String) {
        let button = app.buttons["actions-\(file)"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Duplicate"].waitForExistence(timeout: 5), "the menu did not open")
    }

    func testScriptsFromCreatingToDeleting() {
        let app = XCUIApplication()
        app.launch()
        let name = "test-\(Int.random(in: 1000...9999))"

        // The app opens on the list.
        XCTAssertTrue(app.navigationBars["Scripts"].waitForExistence(timeout: 10))
        app.buttons["newScriptButton"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        dismissKeyboardOnboarding(app)
        field.typeText(name)
        attachScreenshot("new-script")
        app.alerts.buttons["Create"].tap()

        // The new script is open, with its template.
        XCTAssertTrue(app.navigationBars["\(name).lua"].waitForExistence(timeout: 5))
        app.buttons["Run"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Finished'")).firstMatch
            .waitForExistence(timeout: 10))
        attachScreenshot("open-script")

        // Edit it and go straight back, before autosave.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.4)).tap()
        dismissKeyboardOnboarding(app)
        XCTAssertTrue(app.buttons["nextPlaceholder"].waitForExistence(timeout: 5))
        app.typeText("print(6*7)")
        goBack(app)
        let row = app.buttons["script-\(name).lua"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        sleep(1)
        attachScreenshot("scripts")

        // Duplicate it.
        openActions(app, of: "\(name).lua")
        sleep(1)
        attachScreenshot("script-actions")
        app.buttons["Duplicate"].tap()
        let copy = app.buttons["script-\(name) copy.lua"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))

        // A name that is taken is refused.
        app.buttons["newScriptButton"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(name)
        app.alerts.buttons["Create"].tap()
        let problem = app.alerts["Could Not Do That"]
        XCTAssertTrue(problem.waitForExistence(timeout: 5))
        problem.buttons["OK"].tap()
        XCTAssertTrue(problem.waitForNonExistence(timeout: 5))

        // Rename the original, by adding to its name.
        openActions(app, of: "\(name).lua")
        app.buttons["Rename"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        field.typeText("-new")
        attachScreenshot("rename-script")
        app.alerts.buttons["Rename"].tap()
        let renamed = app.buttons["script-\(name)-new.lua"]
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
        XCTAssertFalse(row.exists)

        // The edit was saved, and is in the renamed script.
        renamed.tap()
        XCTAssertTrue(app.navigationBars["\(name)-new.lua"].waitForExistence(timeout: 5))
        app.buttons["Run"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '42'")).firstMatch
            .waitForExistence(timeout: 10))
        goBack(app)

        // Deleting asks first.
        copy.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.alerts.buttons["Cancel"].waitForExistence(timeout: 5))
        attachScreenshot("delete-script")
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        for (script, file) in [(copy, "\(name) copy.lua"), (renamed, "\(name)-new.lua")] {
            openActions(app, of: file)
            app.buttons["Delete"].tap()
            XCTAssertTrue(app.alerts.buttons["Delete"].waitForExistence(timeout: 5))
            app.alerts.buttons["Delete"].tap()
            XCTAssertTrue(script.waitForNonExistence(timeout: 5))
        }
        // Autosave does not bring back a script that was open.
        sleep(2)
        XCTAssertFalse(renamed.exists)
        XCTAssertFalse(row.exists)
    }

    private func name(_ text: String, in app: XCUIApplication, then button: String) {
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        dismissKeyboardOnboarding(app)
        field.typeText(text)
        app.alerts.buttons[button].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
    }

    func testFoldersAndSharing() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.navigationBars["Scripts"].waitForExistence(timeout: 10))
        let script = "note-\(Int.random(in: 1000...9999))"
        let folder = "Folder \(Int.random(in: 1000...9999))"

        app.buttons["newScriptButton"].tap()
        name(script, in: app, then: "Create")
        XCTAssertTrue(app.navigationBars["\(script).lua"].waitForExistence(timeout: 5))
        goBack(app)

        // Move it into a new folder, which opens to show it.
        openActions(app, of: "\(script).lua")
        app.buttons["Move To"].tap()
        XCTAssertTrue(app.buttons["New Folder"].waitForExistence(timeout: 5))
        sleep(1)
        attachScreenshot("move-script")
        app.buttons["New Folder"].tap()
        name(folder, in: app, then: "Move")
        let moved = app.buttons["script-\(folder)/\(script).lua"]
        XCTAssertTrue(moved.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["script-\(script).lua"].exists)
        sleep(1)
        attachScreenshot("folders")

        // Close and open the folder.
        let row = app.buttons["folder-\(folder)"]
        row.tap()
        XCTAssertTrue(moved.waitForNonExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(moved.waitForExistence(timeout: 5))

        // Share it.
        openActions(app, of: "\(folder)/\(script).lua")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Share'")).firstMatch.tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 20), app.debugDescription)
        sleep(2)
        attachScreenshot("share-script")
    }

    /// Opens a script in the Files app, which is how iOS hands over files
    /// from other apps as well.
    func testOpeningFromFiles() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.navigationBars["Scripts"].waitForExistence(timeout: 10))
        let script = "files-\(Int.random(in: 1000...9999))"
        app.buttons["newScriptButton"].tap()
        name(script, in: app, then: "Create")
        XCTAssertTrue(app.navigationBars["\(script).lua"].waitForExistence(timeout: 5))
        goBack(app)

        app.buttons["scriptsMenu"].tap()
        XCTAssertTrue(app.buttons["Import Scripts"].waitForExistence(timeout: 5))
        sleep(1)
        attachScreenshot("import-menu")
        app.buttons["Import Scripts"].tap()
        sleep(4)
        attachScreenshot("import-picker")
        app.terminate()

        let files = XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp")
        files.launch()
        sleep(3)
        attachScreenshot("files-app")
        let place = files.staticTexts["On My iPhone"].firstMatch
        if !place.exists, files.buttons["Browse"].firstMatch.exists { files.buttons["Browse"].firstMatch.tap() }
        if place.waitForExistence(timeout: 5) { place.tap() }
        let lua = files.staticTexts["Lua"].firstMatch
        XCTAssertTrue(lua.waitForExistence(timeout: 10), files.debugDescription)
        lua.tap()
        let file = files.cells.matching(NSPredicate(format: "label CONTAINS %@", script)).firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 10), files.debugDescription)
        attachScreenshot("files-folder")
        file.tap()
        XCTAssertTrue(app.navigationBars["\(script).lua"].waitForExistence(timeout: 20), files.debugDescription)
        XCTAssertEqual(app.state, .runningForeground)
        attachScreenshot("opened-from-files")
    }
}
