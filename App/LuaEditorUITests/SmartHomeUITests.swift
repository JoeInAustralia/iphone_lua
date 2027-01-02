import XCTest

/// Scripts that use the `smart_home` library. In the Simulator the app makes
/// up a hub with a few devices.
final class SmartHomeUITests: XCTestCase {
    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Examples/lights.lua pairs with the hub and shows its lights; Settings
    /// then lists the hub, and removes it.
    func testLights() throws {
        continueAfterFailure = false
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/lights.lua")
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = try String(contentsOf: file, encoding: .utf8)
        app.launch()
        app.buttons["Run"].tap()

        let proceed = app.buttons["Continue"]
        XCTAssertTrue(proceed.waitForExistence(timeout: 20), app.debugDescription)
        attachScreenshot("lights-pairing")
        proceed.tap()
        let lamp = app.switches["Desk lamp"]
        XCTAssertTrue(lamp.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertEqual(lamp.value as? String, "0")
        // The switch itself is at the end of its row.
        lamp.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let isOn = expectation(for: NSPredicate(format: "value == '1'"), evaluatedWith: lamp)
        wait(for: [isOn], timeout: 10)
        sleep(1)
        attachScreenshot("lights-panel")

        app.buttons["closeInterface"].tap()
        app.buttons["moreMenu"].firstMatch.tap()
        app.buttons["settingsButton"].firstMatch.tap()
        XCTAssertTrue(app.switches["showMarkersToggle"].waitForExistence(timeout: 5))
        let hub = app.staticTexts["My Hub"].firstMatch
        for _ in 0..<4 where !(hub.exists && hub.isHittable) { app.swipeUp() }
        XCTAssertTrue(hub.exists)
        attachScreenshot("lights-settings")
        hub.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(hub.waitForNonExistence(timeout: 5))
    }
}
