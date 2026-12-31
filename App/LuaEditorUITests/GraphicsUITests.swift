import XCTest

/// Scripts that draw with the `graphics` library.
final class GraphicsUITests: XCTestCase {
    /// A picture with most kinds of drawing, and a ball that a finger moves.
    static let demo = """
        local ball = {x = 0, y = 0}
        local badge = graphics.new_image({size = {64, 64}, scale = 3})
        badge:draw(function()
          graphics.circle({center = {32, 32}, radius = 32, colour = "indigo"})
          graphics.set_text_align({horizontal = "center", vertical = "middle"})
          graphics.set_font({"system", size = 34, style = "bold"})
          graphics.text({"Lua", at = {32, 32}, colour = "white"})
        end)

        local function draw(dt)
          local w, h = graphics.width(), graphics.height()
          graphics.clear()
          for i = 0, 11 do
            graphics.push()
            graphics.translate({w / 2, 130})
            graphics.rotate(math.rad(i * 30))
            graphics.rounded_rect({x = 40, y = -9, width = 60, height = 18, corner_radius = 9, colour = graphics.hsb({i * 30, 0.8, 1})})
            graphics.pop()
          end
          graphics.draw_image({badge, at = {w / 2 - 32, 98}})

          local wave = {}
          for x = 0, w, 4 do wave[#wave + 1] = {x, 300 + 30 * math.sin(x / 25)} end
          graphics.polyline({points = wave, colour = "blue", line_width = 4})
          graphics.sector({center = {80, 420}, radius = 50, start_angle = math.rad(-90), end_angle = math.rad(150), colour = "orange"})
          graphics.circle({center = {80, 420}, radius = 50, colour = "black", line_width = 2})
          graphics.set_dash({8, 5})
          graphics.rect({x = 160, y = 370, width = 90, height = 100, colour = "green", line_width = 3})
          graphics.set_dash()
          graphics.polygon({points = {{w - 50, 370}, {w - 10, 470}, {w - 90, 470}}, colour = "pink"})

          graphics.set_text_align({horizontal = "center", vertical = "bottom"})
          graphics.set_font({"Georgia", size = 20, style = "italic"})
          graphics.text({"Drag the ball", at = {w / 2, h - 10}, colour = "gray"})
          graphics.circle({center = {ball.x, ball.y}, radius = 24, colour = "red"})
        end

        graphics.show({
          title = "Drawing",
          on_draw = draw,
          on_touch = function(touch)
            ball.x, ball.y = touch.x, touch.y
            if touch.phase == "ended" then print("ball at", touch.x // 1, touch.y // 1) end
          end,
        })
        ball.x, ball.y = graphics.width() / 2, 540
        """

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

    private func canvas(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["canvas"].firstMatch
    }

    func testCanvas() {
        let app = run(Self.demo)
        let canvas = canvas(app)
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        sleep(1)
        attachScreenshot("graphics")
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.85))
        start.press(forDuration: 0.1, thenDragTo: end)
        sleep(1)
        attachScreenshot("graphics-dragged")
        app.buttons["closeCanvas"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'ball at'"))
            .firstMatch.waitForExistence(timeout: 5))
    }

    /// A touch on the Close button is the app's, not the script's.
    func testTouchTriggersLeaveTheCloseButtonAlone() {
        let app = run("""
            local taps, phases = 0, {}
            trigger.on(function(event)
              taps = taps + 1
              print("trigger", taps, event.source)
            end)
            trigger.use("tap")
            trigger.use("double_tap")
            graphics.show({fullscreen = true, on_touch = function(touch)
              if touch.phase ~= "moved" then print("touch", touch.phase, touch.taps, touch.radius >= 0) end
            end})
            """)
        let canvas = canvas(app)
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        sleep(1)
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(1)
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        sleep(1)
        app.buttons["closeCanvas"].tap()
        let console = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'trigger'")).firstMatch
        XCTAssertTrue(console.waitForExistence(timeout: 5))
        let lines = console.label.split(separator: "\n").map(String.init).filter {
            $0.hasPrefix("touch") || $0.hasPrefix("trigger")
        }
        XCTAssertEqual(lines.filter { $0.hasPrefix("trigger") }, ["trigger\t1\ttap", "trigger\t2\tdouble_tap"])
        XCTAssertEqual(lines.filter { $0.hasPrefix("touch") }, [
            "touch\tbegan\t1\ttrue", "touch\tended\t1\ttrue",
            "touch\tbegan\t1\ttrue", "touch\tended\t1\ttrue",
            "touch\tbegan\t2\ttrue", "touch\tcancelled\t2\ttrue",
        ])
    }

    func testFullScreenAndRotation() {
        let app = run("""
            local function draw(w, h)
              graphics.clear("black")
              graphics.rect({x = 4, y = 4, width = w - 8, height = h - 8, colour = "yellow", line_width = 4})
              graphics.set_text_align({horizontal = "center", vertical = "middle"})
              graphics.set_font({size = 40})
              graphics.text({("%d x %d"):format(w, h), at = {w / 2, h / 2}, colour = "white"})
            end
            graphics.show({background = "black", fullscreen = true, on_resize = function(size)
              print("resized", size.width > size.height)
              draw(size.width, size.height)
            end})
            draw(graphics.width(), graphics.height())
            """)
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 10))
        sleep(1)
        attachScreenshot("graphics-fullscreen")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(2)
        attachScreenshot("graphics-landscape")
        app.buttons["closeCanvas"].tap()
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'resized\\ttrue'"))
            .firstMatch.waitForExistence(timeout: 5))
    }
}
