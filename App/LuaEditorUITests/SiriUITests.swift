import XCTest

/// Asks Siri on the simulated iPhone to open a script.
final class SiriUITests: XCTestCase {
    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testSiriOpensAScript() {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = "print('started by ' .. 'Siri')"
        app.launch()
        // Saves the script as main.lua.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["script-main.lua"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 5)
        XCUIDevice.shared.press(.home)
        XCUIDevice.shared.siriService.activate(voiceRecognitionText: "Open main in Lua")
        let started = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'started by Siri'")).firstMatch
        Thread.sleep(forTimeInterval: 6)
        attachScreenshot("siri-asked")
        let found = started.waitForExistence(timeout: 20)
        attachScreenshot("siri-after")
        XCTAssertTrue(found)
    }
}
