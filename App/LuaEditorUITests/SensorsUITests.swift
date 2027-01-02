import XCTest

/// Scripts that use the `sensors` and `sound` libraries. The Simulator has
/// no motion sensors: the app makes up readings there.
final class SensorsUITests: XCTestCase {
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
        app.resetAuthorizationStatus(for: .microphone)
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = script
        app.launch()
        app.buttons["Run"].tap()
        return app
    }

    private func output(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func allowMicrophone() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20), "no question about access")
        // "Don't Allow" and "Allow", in that order.
        alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
    }

    func testAListeningScriptRunsUntilStopped() {
        let app = launch("""
            local n = 0
            sensors.watch({"tilt", on_event = function()
              n = n + 1
              if n == 5 then print("five readings") end
            end})
            print("last line")
            """)
        XCTAssertTrue(output(app, containing: "five readings").waitForExistence(timeout: 10))
        XCTAssertTrue(output(app, containing: "Listening").exists)
        attachScreenshot("sensors-listening")
        app.buttons["Stop"].firstMatch.tap()
        XCTAssertTrue(output(app, containing: "Stopped after").waitForExistence(timeout: 5))
    }

    func testGraph() {
        let app = launch("sensors.graph('acceleration')")
        XCTAssertTrue(app.descendants(matching: .any)["canvas"].firstMatch.waitForExistence(timeout: 10))
        sleep(8)
        attachScreenshot("sensors-graph")
        app.buttons["closeCanvas"].tap()
        XCTAssertTrue(app.buttons["Run"].waitForExistence(timeout: 10))
    }

    func testGameExample() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/dont-wake-the-dragon.lua")
        let app = launch(try String(contentsOf: url, encoding: .utf8))
        allowMicrophone()
        XCTAssertTrue(app.descendants(matching: .any)["canvas"].firstMatch.waitForExistence(timeout: 20))
        sleep(2)
        attachScreenshot("sensors-game")
    }

    /// Shows the compass, the battery and the rest.
    func testExplorerExample() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/explorer.lua")
        let app = launch(try String(contentsOf: url, encoding: .utf8))
        XCTAssertTrue(app.descendants(matching: .any)["canvas"].firstMatch.waitForExistence(timeout: 20))
        sleep(9)
        attachScreenshot("sensors-explorer")
    }

    /// The Simulator may hear nothing; then the needle rests.
    func testTunerExample() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/tuner.lua")
        // One reading to draw, as if somebody played.
        let app = launch(try String(contentsOf: url, encoding: .utf8)
            + "\ntone = {pitch = 443.2, note = \"A4\", cents = 12.6, elapsed = app.elapsed() + 60}")
        allowMicrophone()
        XCTAssertTrue(app.descendants(matching: .any)["canvas"].firstMatch.waitForExistence(timeout: 20))
        sleep(2)
        attachScreenshot("sound-tuner")
    }

    /// Machines that run tests may have no microphone; the script then
    /// hears why, and the app must not crash.
    func testMicrophone() {
        let app = launch("""
            print("access", sound.authorize())
            print("level", sound.level())
            print("recorded", sound.record({"test.m4a", seconds = 1, overwrite = true}))
            print("played", sound.play("test.m4a"))
            print("done")
            """)
        allowMicrophone()
        let done = output(app, containing: "done")
        let finished = done.waitForExistence(timeout: 40)
        attachScreenshot("sound")
        XCTAssertTrue(finished)
        XCTAssertTrue(done.label.contains("access\ttrue"), done.label)
        print("SOUND", done.label)
    }
}
