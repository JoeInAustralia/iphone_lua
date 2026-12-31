import XCTest

/// The `homekit` library against the Simulator's own HomeKit, which has no
/// accessories: asking for access, and reading the list of homes.
final class HomeKitUITests: XCTestCase {
    func testAsksForAccessAndListsHomes() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .homeKit)
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            print("access:", homekit.authorize())
            print("homes:", type(homekit.homes()), "found:", homekit.find("No Such Lamp"))
            """
        app.launch()
        app.buttons["Run"].tap()

        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        let asked = alert.waitForExistence(timeout: 20)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "homekit-access"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        XCTAssertTrue(asked, "no question about access")
        // "Don't Allow" and "Allow" (or "OK"), in that order.
        alert.buttons.element(boundBy: alert.buttons.count - 1).tap()

        let output = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'homes:'")).firstMatch
        let finished = output.waitForExistence(timeout: 30)
        let result = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        result.name = "homekit-homes"
        result.lifetime = .keepAlways
        add(result)
        XCTAssertTrue(finished)
        XCTAssertTrue(output.label.contains("access:\ttrue"), output.label)
        XCTAssertTrue(output.label.contains("homes:\ttable\tfound:\tnil"), output.label)
    }
}
