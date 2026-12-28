import CoreLocation
import XCTest

/// Scripts that use the `secrets` and `location` libraries.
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
            local key = secrets.ask("weather key", "It is on your account page.")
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

    func testLocation() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: -33.8568, longitude: 151.2153))
        let app = launch("""
            local here = location.current(60)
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
}
