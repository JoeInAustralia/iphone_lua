import XCTest

/// Scripts that use the `camera` library. The Simulator has no camera: the
/// app makes up a scene there.
final class CameraUITests: XCTestCase {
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
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = script
        app.launch()
        app.buttons["Run"].tap()
        return app
    }

    private func output(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func testPhotosAndTriggers() {
        let app = launch("""
            local photo = camera.take_photo("test.jpg")
            print("photo", graphics.load_image(photo).width)
            print("moved", camera.wait_for("movement", 15) ~= nil)
            print("code", camera.wait_for("barcode", 15).text)
            print("again", camera.wait_for("barcode", 0.5))
            print("done")
            """)
        let done = output(app, containing: "done")
        let finished = done.waitForExistence(timeout: 60)
        attachScreenshot("camera-console")
        XCTAssertTrue(finished)
        for text in ["photo\t1200", "moved\ttrue", "code\tHello from the Simulator", "again\tnil"] {
            XCTAssertTrue(done.label.contains(text), done.label)
        }
    }

    func testExample() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/camera-triggers.lua")
        let app = launch(try String(contentsOf: url, encoding: .utf8))
        XCTAssertTrue(app.descendants(matching: .any)["cameraPreview"].firstMatch.waitForExistence(timeout: 20))
        app.buttons["Take photo"].tap()
        XCTAssertTrue(output(app, containing: "Photo 1: a tap").waitForExistence(timeout: 15))
        // The switch itself, at the end of its row.
        app.switches["Movement"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertTrue(output(app, containing: "Photo 2: movement").waitForExistence(timeout: 30))
        attachScreenshot("camera-example")
    }

    func testLiveView() {
        let app = launch("camera.show()")
        XCTAssertTrue(app.descendants(matching: .any)["cameraPreview"].firstMatch.waitForExistence(timeout: 20))
        sleep(2)
        attachScreenshot("camera-live")
    }
}
