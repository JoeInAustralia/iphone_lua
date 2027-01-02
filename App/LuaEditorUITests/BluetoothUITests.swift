import XCTest

/// Scripts that use the `bluetooth` library. The Simulator has no Bluetooth:
/// the app makes up a heart rate strap there.
final class BluetoothUITests: XCTestCase {
    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Examples/bluetooth-explorer.lua lists the devices, and shows what the
    /// chosen one has.
    func testExplorer() throws {
        continueAfterFailure = false
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/bluetooth-explorer.lua")
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = try String(contentsOf: file, encoding: .utf8)
        app.launch()
        app.buttons["Run"].tap()

        func element(_ text: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }
        let device = element("Simulated Heart Strap")
        XCTAssertTrue(device.waitForExistence(timeout: 20))
        attachScreenshot("bluetooth-devices")
        device.tap()
        XCTAssertTrue(element("battery_level").waitForExistence(timeout: 20))
        XCTAssertTrue(element("82").waitForExistence(timeout: 10))
        sleep(2)
        attachScreenshot("bluetooth-values")
    }

    /// Examples/bluetooth-remote.lua offers values; the made-up visitor
    /// subscribes and says hello.
    func testRemote() throws {
        continueAfterFailure = false
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/bluetooth-remote.lua")
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = try String(contentsOf: file, encoding: .utf8)
        app.launch()
        app.buttons["Run"].tap()
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'hello'")).firstMatch
            .waitForExistence(timeout: 10))
        app.buttons["Forward"].tap()
        attachScreenshot("bluetooth-remote")
    }
}
