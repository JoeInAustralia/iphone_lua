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

        // This app is among those that iOS offers for a Lua file. As its folder
        // is shared, iOS gives it no copy, and in the Simulator does not open
        // the script either; testOpeningFromFiles covers opening. Whatever
        // happens, no second copy appears.
        let own = app.cells.matching(NSPredicate(format: "label == 'Lua'")).firstMatch
        XCTAssertTrue(own.exists, outline(of: app))
        own.tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 20), outline(of: app))
        if app.navigationBars["\(folder)/\(script).lua"].waitForExistence(timeout: 5) { goBack(app) }
        XCTAssertFalse(app.buttons["script-\(script).lua"].exists)
        attachScreenshot("after-sharing")

        app.buttons["scriptsMenu"].tap()
        XCTAssertTrue(app.buttons["Import Scripts or Zip"].waitForExistence(timeout: 5))
        sleep(1)
        attachScreenshot("import-menu")
        app.buttons["Import Scripts or Zip"].tap()
        XCTAssertTrue(app.buttons["Browse"].waitForExistence(timeout: 20), outline(of: app))
    }

    /// Opens a script in the Files app, which is how iOS hands over files
    /// from other apps as well.
    func testOpeningFromFiles() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.navigationBars["Scripts"].waitForExistence(timeout: 10))
        // Made on the first launch.
        XCTAssertTrue(app.buttons["script-main.lua"].waitForExistence(timeout: 5))
        app.terminate()

        let files = XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp")
        files.launch()
        let browse = files.buttons["Browse"].firstMatch
        XCTAssertTrue(browse.waitForExistence(timeout: 10), outline(of: files))
        browse.tap()
        sleep(2)
        attachScreenshot("files-browse")
        // It may show the places to browse, or the last one straight away.
        let lua = item("Lua", in: files)
        if !lua.waitForExistence(timeout: 3) {
            let place = item("On My iPhone", in: files)
            XCTAssertTrue(place.waitForExistence(timeout: 5), outline(of: files))
            place.tap()
        }
        XCTAssertTrue(lua.waitForExistence(timeout: 10), outline(of: files))
        lua.tap()
        let file = item("main", in: files)
        XCTAssertTrue(file.waitForExistence(timeout: 10), outline(of: files))
        attachScreenshot("files-folder")
        file.tap()
        // Files either opens the app itself, or shows the script, with a button
        // that opens it in the app. A slow Simulator can take many seconds, and
        // now and then Files leaves the button disabled for good: then showing
        // the script afresh is worth a try.
        let open = files.buttons["QLOverlayOpenInButtonAccessibilityIdentifier"]
        let close = files.buttons["QLOverlayDoneButtonAccessibilityIdentifier"]
        let opened = app.navigationBars["main.lua"]
        let end = Date(timeIntervalSinceNow: 80)
        while app.state != .runningForeground, Date() < end {
            guard open.waitForExistence(timeout: 2) else { continue }
            if open.isEnabled, open.isHittable {
                open.tap()
                if app.wait(for: .runningForeground, timeout: 15) { break }
            } else if app.wait(for: .runningForeground, timeout: 5) {
                break
            }
            if open.exists, !open.isEnabled, close.exists, close.isHittable {
                close.tap()
                if file.waitForExistence(timeout: 5), file.isHittable { file.tap() }
            }
        }
        XCTAssertTrue(opened.waitForExistence(timeout: 20), outline(of: files))
        XCTAssertEqual(app.state, .runningForeground)
        attachScreenshot("opened-from-files")
    }

    /// A file or folder in the Files app, whose labels go on with its kind.
    private func item(_ name: String, in files: XCUIApplication) -> XCUIElement {
        files.cells.matching(NSPredicate(format: "label BEGINSWITH %@ OR identifier BEGINSWITH %@", name, name)).firstMatch
    }

    /// What is on screen, on one line so that the test log keeps it.
    private func outline(of app: XCUIApplication) -> String {
        app.debugDescription.replacingOccurrences(of: "\n", with: " | ")
    }

    /// Starts the app with a file from another app.
    private func launch(importing text: String, as name: String, whileOpen source: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_IMPORT"] = text
        app.launchEnvironment["LUA_EDITOR_IMPORT_NAME"] = name
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = source
        app.launch()
        return app
    }

    func testImportingAsksBeforeReplacing() {
        let name = "import-\(Int.random(in: 1000...9999))"
        func output(_ text: String, in app: XCUIApplication) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }

        // A new script opens, but does not run.
        var app = launch(importing: "print('version ' .. 1)", as: "\(name).lua")
        XCTAssertTrue(app.navigationBars["\(name).lua"].waitForExistence(timeout: 15), outline(of: app))
        sleep(1)
        XCTAssertFalse(output("Running", in: app).exists)
        attachScreenshot("imported")

        // Another version, while a script is open: keep both.
        app = launch(importing: "print('version ' .. 2)", as: "\(name).lua", whileOpen: "print(1)")
        var question = app.alerts["Replace \(name).lua?"]
        XCTAssertTrue(question.waitForExistence(timeout: 15), outline(of: app))
        attachScreenshot("import-question")
        question.buttons["Keep Both"].tap()
        XCTAssertTrue(app.navigationBars["\(name) 2.lua"].waitForExistence(timeout: 10), outline(of: app))
        app.buttons["Run"].tap()
        XCTAssertTrue(output("version 2", in: app).waitForExistence(timeout: 10))

        // The first is as it was: the same script again just opens.
        app = launch(importing: "print('version ' .. 1)", as: "\(name).lua")
        XCTAssertTrue(app.navigationBars["\(name).lua"].waitForExistence(timeout: 15), outline(of: app))
        XCTAssertFalse(app.alerts.firstMatch.exists)

        // Replace it.
        app = launch(importing: "print('version ' .. 3)", as: "\(name).lua")
        question = app.alerts["Replace \(name).lua?"]
        XCTAssertTrue(question.waitForExistence(timeout: 15), outline(of: app))
        question.buttons["Replace"].tap()
        XCTAssertTrue(app.navigationBars["\(name).lua"].waitForExistence(timeout: 10), outline(of: app))
        app.buttons["Run"].tap()
        XCTAssertTrue(output("version 3", in: app).waitForExistence(timeout: 10))
    }

    /// Archives of a folder "Zip Game": main.lua, words.lua and
    /// data/greeting.txt, which holds "hello" and "good evening".
    private static let game =
        "UEsDBBQAAAAAAABgn12Y2/KzOwAAADsAAAARAAAAWmlwIEdhbWUvbWFpbi5sdWFwcmludChyZXF1aXJlKCJ3b3JkcyIpIC4uIGZpbGVzLnJlYW" +
        "QoImRhdGEvZ3JlZXRpbmcudHh0IikpClBLAwQUAAAAAAAAYJ9d3koS8BQAAAAUAAAAEgAAAFppcCBHYW1lL3dvcmRzLmx1YXJldHVybiAiZ3Jl" +
        "ZXRpbmc6ICIKUEsDBBQAAAAAAABgn12GphA2BQAAAAUAAAAaAAAAWmlwIEdhbWUvZGF0YS9ncmVldGluZy50eHRoZWxsb1BLAQIUAxQAAAAAAA" +
        "Bgn12Y2/KzOwAAADsAAAARAAAAAAAAAAAAAACAAQAAAABaaXAgR2FtZS9tYWluLmx1YVBLAQIUAxQAAAAAAABgn13eShLwFAAAABQAAAASAAAA" +
        "AAAAAAAAAACAAWoAAABaaXAgR2FtZS93b3Jkcy5sdWFQSwECFAMUAAAAAAAAYJ9dhqYQNgUAAAAFAAAAGgAAAAAAAAAAAAAAgAGuAAAAWmlwIE" +
        "dhbWUvZGF0YS9ncmVldGluZy50eHRQSwUGAAAAAAMAAwDHAAAA6wAAAAAA"
    private static let laterGame =
        "UEsDBBQAAAAAAABgn12Y2/KzOwAAADsAAAARAAAAWmlwIEdhbWUvbWFpbi5sdWFwcmludChyZXF1aXJlKCJ3b3JkcyIpIC4uIGZpbGVzLnJlYW" +
        "QoImRhdGEvZ3JlZXRpbmcudHh0IikpClBLAwQUAAAAAAAAYJ9d3koS8BQAAAAUAAAAEgAAAFppcCBHYW1lL3dvcmRzLmx1YXJldHVybiAiZ3Jl" +
        "ZXRpbmc6ICIKUEsDBBQAAAAAAABgn137e1bdDAAAAAwAAAAaAAAAWmlwIEdhbWUvZGF0YS9ncmVldGluZy50eHRnb29kIGV2ZW5pbmdQSwECFA" +
        "MUAAAAAAAAYJ9dmNvyszsAAAA7AAAAEQAAAAAAAAAAAAAAgAEAAAAAWmlwIEdhbWUvbWFpbi5sdWFQSwECFAMUAAAAAAAAYJ9d3koS8BQAAAAU" +
        "AAAAEgAAAAAAAAAAAAAAgAFqAAAAWmlwIEdhbWUvd29yZHMubHVhUEsBAhQDFAAAAAAAAGCfXft7Vt0MAAAADAAAABoAAAAAAAAAAAAAAIABrg" +
        "AAAFppcCBHYW1lL2RhdGEvZ3JlZXRpbmcudHh0UEsFBgAAAAADAAMAxwAAAPIAAAAAAA=="

    func testImportingAndSharingAFolder() {
        // The archive's files show, and nothing is added yet.
        var app = launch(importing: Self.game, as: "game.zip")
        let add = app.buttons["Import"]
        XCTAssertTrue(add.waitForExistence(timeout: 15), outline(of: app))
        XCTAssertTrue(app.navigationBars["Zip Game"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'data/greeting.txt'")).firstMatch.exists,
                      outline(of: app))
        sleep(1)
        attachScreenshot("import-zip")
        add.tap()

        // The script finds its module and its file in the folder.
        var script = app.buttons["script-Zip Game/main.lua"]
        XCTAssertTrue(script.waitForExistence(timeout: 10), outline(of: app))
        sleep(1)
        attachScreenshot("imported-folder")
        script.tap()
        XCTAssertTrue(app.buttons["Run"].waitForExistence(timeout: 5))
        app.buttons["Run"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'greeting: hello'")).firstMatch
            .waitForExistence(timeout: 10), outline(of: app))
        goBack(app)

        // Share it.
        let actions = app.buttons["actions-Zip Game"]
        actions.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 5))
        app.buttons["Share"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 20), outline(of: app))
        sleep(2)
        attachScreenshot("share-folder")

        // Another version asks what to do.
        app = launch(importing: Self.laterGame, as: "game.zip")
        XCTAssertTrue(app.buttons["Replace"].waitForExistence(timeout: 15), outline(of: app))
        XCTAssertFalse(app.buttons["Import"].exists)
        sleep(1)
        attachScreenshot("import-zip-question")
        app.buttons["Keep Both"].tap()
        XCTAssertTrue(app.buttons["folder-Zip Game 2"].waitForExistence(timeout: 10), outline(of: app))

        // The first version again changes nothing.
        app = launch(importing: Self.game, as: "game.zip")
        script = app.buttons["script-Zip Game/main.lua"]
        XCTAssertTrue(script.waitForExistence(timeout: 15), outline(of: app))
        sleep(2)
        XCTAssertFalse(app.buttons["Replace"].exists)
        XCTAssertFalse(app.buttons["folder-Zip Game 3"].exists)

        // Folders come first in the list: left there, they would push the
        // scripts of other tests off the screen.
        for folder in ["Zip Game 2", "Zip Game"] {
            let actions = app.buttons["actions-\(folder)"]
            XCTAssertTrue(actions.waitForExistence(timeout: 5), outline(of: app))
            actions.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5), outline(of: app))
            app.buttons["Delete"].tap()
            XCTAssertTrue(app.alerts.buttons["Delete"].waitForExistence(timeout: 5), outline(of: app))
            app.alerts.buttons["Delete"].tap()
            XCTAssertTrue(app.buttons["folder-\(folder)"].waitForNonExistence(timeout: 5), outline(of: app))
        }
    }

    func testImportingOtherFiles() {
        let app = launch(importing: "hello", as: "notes.txt")
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 15), outline(of: app))
        XCTAssertTrue(app.alerts.staticTexts.matching(NSPredicate(format: "label CONTAINS 'notes.txt'")).firstMatch.exists)
        app.alerts.buttons["OK"].tap()
        XCTAssertTrue(app.navigationBars["Scripts"].waitForExistence(timeout: 5))
    }

    /// What a script stores can be seen and deleted, and goes with the script.
    func testStoredValues() {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            storage.clear()
            storage.set({"city", value = "Jerusalem"})
            storage.set({"scores", value = {Ada = 12, Ben = 7}})
            print("stored", #storage.keys())
            """
        app.launch()
        app.buttons["Run"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'stored\t2'")).firstMatch
            .waitForExistence(timeout: 15))
        goBack(app)

        openActions(app, of: "main.lua")
        app.buttons["Stored Values"].tap()
        let city = app.staticTexts["city"]
        XCTAssertTrue(city.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Jerusalem"].exists)
        sleep(1)
        attachScreenshot("stored-values")
        // The text itself is too narrow for a swipe that shows the button.
        app.cells.containing(.staticText, identifier: "city").firstMatch.swipeLeft()
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5), app.debugDescription)
        app.buttons["Delete"].tap()
        XCTAssertTrue(city.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["scores"].exists)
        app.buttons["Done"].tap()

        // All scripts, from the menu above the list.
        XCTAssertTrue(app.buttons["scriptsMenu"].waitForExistence(timeout: 5))
        app.buttons["scriptsMenu"].tap()
        app.buttons["Stored Values"].tap()
        XCTAssertTrue(app.staticTexts["Shared by All Scripts"].waitForExistence(timeout: 5))
        sleep(1)
        attachScreenshot("stored-values-all")
        app.buttons["Done"].tap()

        openActions(app, of: "main.lua")
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.alerts.staticTexts["The values it has stored are deleted too. You can't undo this."]
            .waitForExistence(timeout: 5))
        attachScreenshot("delete-with-values")
        app.alerts.buttons["Cancel"].tap()
    }
}
