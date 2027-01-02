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
            print("moved", camera.wait_for({"movement", timeout = 15}) ~= nil)
            print("code", camera.wait_for({"barcode", timeout = 15}).text)
            print("again", camera.wait_for({"barcode", timeout = 0.5}))
            local lux = camera.brightness()
            print("light", lux > 100 and lux < 500, camera.wait_for({"bright", timeout = 5}) ~= nil)
            print("done")
            """)
        let done = output(app, containing: "done")
        let finished = done.waitForExistence(timeout: 60)
        attachScreenshot("camera-console")
        XCTAssertTrue(finished)
        for text in ["photo\t1200", "moved\ttrue", "code\tHello from the Simulator", "again\tnil", "light\ttrue\ttrue"] {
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

    func testLightMeterExample() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/light-meter.lua")
        let app = launch(try String(contentsOf: url, encoding: .utf8))
        XCTAssertTrue(app.descendants(matching: .any)["cameraPreview"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(output(app, containing: " lux").waitForExistence(timeout: 15))
        sleep(4)
        attachScreenshot("light-meter")
    }

    func testBrightnessGraph() {
        let app = launch("camera.graph_brightness()")
        XCTAssertTrue(app.buttons["Close"].firstMatch.waitForExistence(timeout: 20))
        sleep(6)
        attachScreenshot("brightness-graph")
    }

    /// What `vision` reads in the made-up scene.
    func testVision() {
        let app = launch("""
            print("read", (vision.text()))
            print("saw", vision.wait_for({"text", timeout = 15, text = "simulated"}) ~= nil)
            print("faces", #vision.faces())
            print("done")
            """)
        let done = output(app, containing: "done")
        let finished = done.waitForExistence(timeout: 90)
        attachScreenshot("vision-console")
        XCTAssertTrue(finished)
        for text in ["read\tSimulated camera", "saw\ttrue", "faces\t0"] {
            XCTAssertTrue(done.label.contains(text), done.label)
        }
    }

    func testVisionExample() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/look-around.lua")
        let app = launch(try String(contentsOf: url, encoding: .utf8))
        XCTAssertTrue(app.descendants(matching: .any)["cameraPreview"].firstMatch.waitForExistence(timeout: 20))
        let found = output(app, containing: "Simulated camera").waitForExistence(timeout: 60)
        attachScreenshot("look-around")
        XCTAssertTrue(found)
    }

    func testTouchExample() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/touch-camera.lua")
        let app = launch(try String(contentsOf: url, encoding: .utf8))
        XCTAssertTrue(app.staticTexts["Menu"].waitForExistence(timeout: 10))
        app.buttons["Camera"].firstMatch.tap()
        let live = app.descendants(matching: .any)["cameraPreview"].firstMatch
        XCTAssertTrue(live.waitForExistence(timeout: 20))
        sleep(1)
        live.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.75)).tap()
        let status = output(app, containing: "Focus at")
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        let numbers = status.label.split(whereSeparator: { !$0.isNumber }).compactMap { Double($0) }
        XCTAssertEqual(numbers.count, 2, status.label)
        XCTAssertEqual(numbers.first ?? 0, 25, accuracy: 2)
        XCTAssertEqual(numbers.last ?? 0, 75, accuracy: 2)
        attachScreenshot("touch-camera")
        // A long press takes a photo, and two taps go back.
        live.press(forDuration: 1)
        XCTAssertTrue(output(app, containing: "Photo taken").waitForExistence(timeout: 10))
        live.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        XCTAssertTrue(app.staticTexts["Menu"].waitForExistence(timeout: 5))
        XCTAssertFalse(live.exists)
        attachScreenshot("touch-camera-menu")
    }

    func testLiveView() {
        let app = launch("camera.show()")
        XCTAssertTrue(app.descendants(matching: .any)["cameraPreview"].firstMatch.waitForExistence(timeout: 20))
        sleep(2)
        attachScreenshot("camera-live")
    }
}
