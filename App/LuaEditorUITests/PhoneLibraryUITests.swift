import CoreLocation
import XCTest

/// Scripts that use the `secrets`, `location` and `music` libraries.
final class PhoneLibraryUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launch(_ script: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = script
        app.launch()
        app.buttons["Run"].tap()
        return app
    }

    private func output(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func allowLocation() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20), "no question about access")
        attachScreenshot("location-question")
        alert.buttons["Allow While Using App"].tap()
    }

    func testAskingForASecret() {
        let app = launch("""
            secrets.remove("weather key")
            local key = secrets.ask({"weather key", message = "It is on your account page."})
            print("length", #key, secrets.ask("weather key") == key)
            secrets.remove("weather key")
            """)
        let field = app.alerts["weather key"].secureTextFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.typeText("abc123")
        attachScreenshot("secret-question")
        app.alerts["weather key"].buttons["Save"].tap()
        XCTAssertTrue(output(app, containing: "length\t6\ttrue").waitForExistence(timeout: 10))
    }

    /// Another script has to ask, but only once. The settings list the secret.
    func testUsingASecretOfAnotherScript() {
        let owner = "owner-\(Int.random(in: 1000...9999)).lua"
        var app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_IMPORT"] = "secrets.set({'test key', value = 'abc'}) print('saved')"
        app.launchEnvironment["LUA_EDITOR_IMPORT_NAME"] = owner
        app.launch()
        XCTAssertTrue(app.navigationBars[owner].waitForExistence(timeout: 15))
        app.buttons["Run"].tap()
        XCTAssertTrue(output(app, containing: "saved").waitForExistence(timeout: 10))
        app.terminate()

        app = launch("print(pcall(secrets.get, 'test key'))")
        let question = app.alerts.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        XCTAssertTrue(question.label.contains("test key"), question.label)
        attachScreenshot("secret-permission")
        question.buttons["Don’t Allow"].tap()
        XCTAssertTrue(output(app, containing: "you did not allow").waitForExistence(timeout: 10))
        app.buttons["Run"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        question.buttons["Allow"].tap()
        XCTAssertTrue(output(app, containing: "true\tabc").waitForExistence(timeout: 10))
        app.buttons["Run"].tap()
        XCTAssertTrue(output(app, containing: "true\tabc").waitForExistence(timeout: 10))
        XCTAssertFalse(question.waitForExistence(timeout: 2), "asked again")

        app.buttons["moreMenu"].firstMatch.tap()
        app.buttons["settingsButton"].firstMatch.tap()
        let row = app.staticTexts["test key"].firstMatch
        XCTAssertTrue(app.switches["showMarkersToggle"].waitForExistence(timeout: 5))
        for _ in 0..<4 where !(row.exists && row.isHittable) { app.swipeUp() }
        XCTAssertTrue(row.exists)
        attachScreenshot("secret-settings")
        row.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    /// iOS asks for the passcode, where there is one.
    func testSecretThatNeedsConfirmation() {
        let app = launch("""
            print(pcall(secrets.set, {"locked key", value = "abc", confirm = true}))
            print("read", pcall(secrets.get, "locked key"))
            """)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let isAsked = springboard.secureTextFields.firstMatch.waitForExistence(timeout: 10)
        attachScreenshot("secret-confirmation")
        print("PHONE asked \(isAsked) \(springboard.debugDescription.prefix(3000).replacingOccurrences(of: "\n", with: " | "))")
        if isAsked {
            springboard.secureTextFields.firstMatch.typeText("1\n")
            XCTAssertTrue(output(app, containing: "read\ttrue\tabc").waitForExistence(timeout: 10))
        } else {
            XCTAssertTrue(output(app, containing: "work only on a phone with a passcode").exists)
        }
        attachScreenshot("secret-confirmed")
    }

    func testLocation() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: -33.8568, longitude: 151.2153))
        let app = launch("""
            local here = location.current({timeout = 60})
            print(("at %.3f %.3f"):format(here.latitude, here.longitude))
            print("address", pcall(location.address))
            """)
        allowLocation()
        XCTAssertTrue(output(app, containing: "at -33.857 151.215").waitForExistence(timeout: 70))
        XCTAssertTrue(output(app, containing: "address").waitForExistence(timeout: 40))
        attachScreenshot("location")
    }

    func testTreasureHuntExample() throws {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: -33.8568, longitude: 151.2153))
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/treasure-hunt.lua")
        let app = launch(try String(contentsOf: url, encoding: .utf8))
        allowLocation()
        XCTAssertTrue(output(app, containing: "m to go").waitForExistence(timeout: 40))
        sleep(4)
        attachScreenshot("treasure-hunt")
    }

    /// The squares of the example can be tapped while it plays. Machines
    /// without a loudspeaker cannot play, so there it is silent.
    func testMusicMakerExample() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/music-maker.lua")
        let app = launch("""
            local play = music.play
            music.play = function(...) print("plays", pcall(play, ...)) end
            """ + "\n" + (try String(contentsOf: url, encoding: .utf8)))
        let canvas = app.descendants(matching: .any)["canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(2)
        attachScreenshot("music-maker")
        app.buttons["closeCanvas"].tap()
        XCTAssertTrue(output(app, containing: "plays").waitForExistence(timeout: 5))
    }
}
