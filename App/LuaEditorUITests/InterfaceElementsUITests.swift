import XCTest

/// Charts, canvases, maps, web pages, videos, sharing and choosing.
final class InterfaceElementsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func run(_ script: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = script
        app.launch()
        app.buttons["Run"].tap()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func text(_ app: XCUIApplication, startingWith start: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    func testElementsExample() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/elements.lua")
        let app = run(try String(contentsOf: file, encoding: .utf8))
        XCTAssertTrue(app.staticTexts["Steps this week (thousands)"].waitForExistence(timeout: 10))
        sleep(1)
        attachScreenshot("elements-charts")

        app.tabBars.buttons["Drawing"].tap()
        let pad = element(app, "canvasWidget")
        XCTAssertTrue(pad.waitForExistence(timeout: 5))
        sleep(1)
        pad.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.2))
            .press(forDuration: 0.05, thenDragTo: pad.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.7)))
        sleep(1)
        attachScreenshot("elements-drawing")

        app.tabBars.buttons["Map"].tap()
        XCTAssertTrue(element(app, "map").waitForExistence(timeout: 5))
        sleep(5)
        attachScreenshot("elements-map")

        app.tabBars.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Web page"].waitForExistence(timeout: 5))
        attachScreenshot("elements-more")
        app.buttons["Web page"].tap()
        XCTAssertTrue(app.webViews.staticTexts["2 eggs"].waitForExistence(timeout: 20))
        attachScreenshot("elements-webview")
        // Its button sends the script a message.
        app.webViews.buttons["They are ready"].tap()
        XCTAssertTrue(app.alerts["Enjoy your pancakes!"].waitForExistence(timeout: 10))
    }

    /// The canvas draws at the size it has, touches use the same points, and
    /// a chart, a picture and a color take part in the script.
    func testCanvasAndPictureCallbacks() {
        let app = run("""
            local size = ui.label({text = "Size: none"})
            local touched = ui.label({text = "Touched: none"})
            local frames = ui.label({text = "Frames: few"})
            local n = 0
            ui.show(ui.screen({title = "Canvas", size, touched, frames,
              ui.canvas({width = 200, height = 100, background = "yellow", on_draw = function()
                graphics.circle({center = {100, 50}, radius = 40, color = "red"})
                size.text = ("Size: %d x %d"):format(graphics.width(), graphics.height())
              end, on_touch = function(touch)
                if touch.phase == "began" then touched.text = ("Touched: %d"):format(touch.x // 50) end
              end}),
              ui.canvas({width = 40, height = 40, frame_rate = 20, on_draw = function()
                n = n + 1
                if n == 10 then frames.text = "Frames: many" end
              end}),
              ui.image({symbol = "star.fill", width = 60, height = 60, on_tap = function()
                touched.text = "Touched: star"
              end}),
            }))
            """)
        XCTAssertTrue(app.staticTexts["Size: 200 x 100"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Frames: many"].waitForExistence(timeout: 10))
        element(app, "canvasWidget").coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["Touched: 3"].waitForExistence(timeout: 5), text(app, startingWith: "Touched").label)
        attachScreenshot("canvas-widget")
        app.buttons["Picture"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Touched: star"].waitForExistence(timeout: 5))
    }

    /// Waits for part of a system panel. If it does not come, the message says
    /// what there is instead, on the one line that the log keeps.
    /// Panels are other processes: one has come just after 30 seconds.
    private func wait(for element: XCUIElement, in app: XCUIApplication, _ name: String, line: UInt = #line) {
        let found = element.waitForExistence(timeout: 90)
        sleep(1)
        attachScreenshot(name)
        XCTAssertTrue(found, app.debugDescription.replacingOccurrences(of: "\n", with: " | "), line: line)
    }

    /// The script waits for the panels, and goes on when they are closed.
    private static let panels = """
        local result = ui.label({text = "Result: none"})
        local function show(value) result.text = "Result: " .. tostring(value) end
        ui.show(ui.screen({title = "Panels", result,
          ui.button({title = "Share it", on_tap = function() show(ui.share("Hello from Lua")) end}),
          ui.button({title = "File", on_tap = function() show(ui.file_picker({types = {"txt"}})) end}),
          ui.button({title = "Photo", on_tap = function()
            local path = ui.photo_picker()
            show(path and path:match("^Picked/") and files.info(path).size > 0)
          end}),
        }))
        """

    func testChoosingAPhoto() {
        let app = run(Self.panels)
        XCTAssertTrue(app.buttons["Photo"].waitForExistence(timeout: 10))
        sleep(1)
        app.buttons["Photo"].tap()
        let photo = app.images.matching(NSPredicate(
            format: "identifier == 'PXGGridLayout-Info' OR label BEGINSWITH 'Photo,'")).firstMatch
        wait(for: photo, in: app, "photo-picker")
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        wait(for: app.staticTexts["Result: true"], in: app, "photo-chosen")
    }

    func testClosingTheFilePicker() {
        let app = run(Self.panels)
        XCTAssertTrue(app.buttons["File"].waitForExistence(timeout: 10))
        sleep(1)
        app.buttons["File"].tap()
        let cancel = app.buttons["Cancel"].firstMatch
        wait(for: cancel, in: app, "file-picker")
        cancel.tap()
        wait(for: app.staticTexts["Result: nil"], in: app, "file-cancelled")
    }

    func testClosingTheShareSheet() {
        let app = run(Self.panels)
        XCTAssertTrue(app.buttons["Share it"].waitForExistence(timeout: 10))
        sleep(1)
        app.buttons["Share it"].tap()
        wait(for: element(app, "ActivityListView"), in: app, "share-sheet")
        // Not the button that closes the script's interface, behind the sheet.
        let close = app.buttons.matching(NSPredicate(
            format: "identifier == 'header.closeButton' OR (label == 'Close' AND identifier != 'closeInterface')"
        )).firstMatch
        wait(for: close, in: app, "share-sheet-close")
        close.tap()
        wait(for: app.staticTexts["Result: nil"], in: app, "share-closed")
    }

    /// A video that is not there says so, beside a color well.
    func testMissingVideo() {
        let app = run("""
            ui.show(ui.screen({title = "Video",
              ui.video({file = "missing.mov"}),
              ui.color_picker({title = "Paint", value = "red"}),
            }))
            """)
        XCTAssertTrue(app.staticTexts["No Video"].waitForExistence(timeout: 10))
        attachScreenshot("video-missing")
    }
}
