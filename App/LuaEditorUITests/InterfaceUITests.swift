import XCTest

/// Scripts that build an interface with the `ui` library.
final class InterfaceUITests: XCTestCase {
    static let demo = """
        local count = 0
        local counter = ui.label({text = "0", style = "large_title", bold = true})
        local greeting = ui.label({text = "Hello, stranger!", colour = "secondary"})
        local fruit = {"Apple", "Banana", "Cherry"}

        local function show_fruit()
          ui.push(ui.screen({
            title = "Fruit",
            ui.list({
              items = fruit,
              on_select = function(event) ui.alert({event.item, message = "Row " .. event.index .. " of " .. #fruit}) end,
              on_delete = function(event)
                table.remove(fruit, event.index)
                event.widget.items = fruit
              end,
            }),
          }))
        end

        ui.show(ui.screen({
          title = "Demo",
          ui.form({
            ui.section({title = "Counter",
              counter,
              ui.hstack({spacing = 16,
                ui.button({title = "Add one", style = "prominent", on_tap = function()
                  count = count + 1
                  counter.text = count
                end}),
                ui.button({title = "Reset", on_tap = function()
                  count = 0
                  counter.text = count
                end}),
              }),
            }),
            ui.section({title = "Greeting",
              ui.textfield({placeholder = "Your name", on_change = function(w)
                greeting.text = "Hello, " .. (w.value == "" and "stranger" or w.value) .. "!"
              end}),
              greeting,
            }),
            ui.section({title = "Settings", footer = "Switches, sliders and pickers call on_change.",
              ui.switch({title = "Notifications", value = true}),
              ui.slider({title = "Volume", value = 0.6}),
              ui.picker({title = "Size", items = {"Small", "Medium", "Large"}, value = 2}),
              ui.checkbox({title = "Remember me", value = true}),
            }),
            ui.section({
              ui.button({title = "Show fruit", icon = "list.bullet", on_tap = show_fruit}),
            }),
          }),
        }))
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

    /// Touches on controls and dialogs are not triggers, touches elsewhere
    /// are, and the Close button cannot be taken away meanwhile.
    func testTouchTriggers() {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            local taps = 0
            local seen = ui.label({text = "Seen: none"})
            local dragged = ui.label({text = "Dragged: none"})
            trigger.on(function(event)
              taps = taps + 1
              seen.text = "Seen: " .. event.source .. " " .. taps
            end)
            trigger.use("tap")
            trigger.use("long_press")
            local cancelled = 0
            local square = graphics.new_image({size = {200, 200}})
            square:draw(function() graphics.clear("orange") end)
            ui.show(ui.screen({title = "Touch", close_button = false, seen, dragged,
              ui.button({title = "Ask", on_tap = function() ui.alert("Sure?") end}),
              ui.image({data = square:encode(), width = 200, height = 200, on_touch = function(touch)
                if touch.phase == "cancelled" then cancelled = cancelled + 1 end
                print(touch.phase, touch.x, touch.y, touch.picture_x, touch.picture_y)
                if touch.phase ~= "moved" then
                  dragged.text = ("Dragged: %s %.1f %d"):format(touch.phase, touch.picture_y or -1, cancelled)
                end
              end}),
              ui.button({title = "Form", on_tap = function()
                ui.push(ui.screen({title = "Form", ui.form({seen, ui.button({title = "Go"})})}))
              end}),
            }))
            """
        app.launch()
        app.buttons["Run"].tap()
        func text(_ label: String) -> XCUIElement { app.staticTexts[label] }
        XCTAssertTrue(text("Seen: none").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["closeInterface"].waitForExistence(timeout: 5))

        app.buttons["Ask"].tap()
        XCTAssertTrue(app.alerts["Sure?"].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()
        sleep(1)
        XCTAssertTrue(text("Seen: none").exists)

        text("Seen: none").tap()
        XCTAssertTrue(text("Seen: tap 1").waitForExistence(timeout: 5))
        text("Seen: tap 1").press(forDuration: 1)
        XCTAssertTrue(text("Seen: long_press 2").waitForExistence(timeout: 5))

        attachScreenshot("touch-triggers")

        // Dragging on the picture goes to the script and is no tap.
        let picture = app.descendants(matching: .any)["touchPicture"].firstMatch
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
            .press(forDuration: 0.05, thenDragTo: picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)))
        XCTAssertTrue(text("Dragged: ended 0.8 0").waitForExistence(timeout: 5),
                      "\(dragged(app)), picture at \(picture.frame)")
        XCTAssertTrue(text("Seen: long_press 2").exists)
        // A long press on it is the trigger's.
        picture.press(forDuration: 1)
        XCTAssertTrue(text("Seen: long_press 3").waitForExistence(timeout: 5))
        XCTAssertTrue(text("Dragged: cancelled 0.5 1").waitForExistence(timeout: 5), dragged(app))

        // All of a form's row is the button.
        app.buttons["Form"].tap()
        XCTAssertTrue(app.buttons["Go"].waitForExistence(timeout: 5))
        sleep(1)
        app.buttons["Go"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: 100, dy: 0)).tap()
        sleep(1)
        XCTAssertTrue(text("Seen: long_press 3").exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["closeInterface"].waitForExistence(timeout: 5))
        app.buttons["closeInterface"].tap()
        XCTAssertTrue(app.buttons["Run"].waitForExistence(timeout: 5))
    }

    func testTouchingASymbol() {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            local place = ui.label({text = "Dragged: none"})
            ui.show(ui.screen({title = "Symbol", place,
              ui.image({symbol = "square.fill", width = 200, height = 200, on_touch = function(touch)
                place.text = ("Dragged: %s %.2f %.2f, %.0f %.0f"):format(
                  touch.phase, touch.picture_x or -1, touch.picture_y or -1, touch.x, touch.y)
              end}),
            }))
            """
        app.launch()
        app.buttons["Run"].tap()
        let picture = app.descendants(matching: .any)["touchPicture"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 10))
        sleep(1)
        for (x, y) in [(0.5, 0.5), (0.25, 0.75)] {
            picture.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
            sleep(1)
            let words = dragged(app).split(whereSeparator: { " ,".contains($0) }).compactMap { Double($0) }
            attachScreenshot("touch-symbol")
            XCTAssertEqual(words.first ?? 0, x, accuracy: 0.07, "\(dragged(app)), picture at \(picture.frame)")
            XCTAssertEqual(words.dropFirst().first ?? 0, y, accuracy: 0.07,
                           "\(dragged(app)), picture at \(picture.frame)")
        }
    }

    private func dragged(_ app: XCUIApplication) -> String {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Dragged'")).firstMatch.label
    }

    func testDemoInterface() {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = Self.demo
        app.launch()
        app.buttons["Run"].tap()

        XCTAssertTrue(app.staticTexts["Hello, stranger!"].waitForExistence(timeout: 10))
        attachScreenshot("interface")

        let add = app.buttons["Add one"]
        add.tap()
        add.tap()
        add.tap()
        XCTAssertTrue(app.staticTexts["3"].waitForExistence(timeout: 5))
        app.buttons["Reset"].tap()
        XCTAssertTrue(app.staticTexts["0"].waitForExistence(timeout: 5))
        add.tap()

        let name = app.textFields["Your name"]
        name.tap()
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
        name.typeText("Ada")
        XCTAssertTrue(app.staticTexts["Hello, Ada!"].waitForExistence(timeout: 5))
        attachScreenshot("interface-typed")
        name.typeText("\n")  // Return hides the keyboard

        app.swipeUp()
        app.buttons["Show fruit"].tap()
        let banana = app.buttons["Banana"]
        XCTAssertTrue(banana.waitForExistence(timeout: 5))
        attachScreenshot("interface-list")
        banana.tap()
        let alert = app.alerts["Banana"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["Row 2 of 3"].exists)
        attachScreenshot("interface-alert")
        alert.buttons["OK"].tap()

        // Back to the first screen, then close the interface.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["Hello, Ada!"].waitForExistence(timeout: 5))
        app.buttons["closeInterface"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Closed after'"))
            .firstMatch.waitForExistence(timeout: 5))
    }

    /// One day in many calendars.
    func testCalendarsExample() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/calendars.lua")
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = try String(contentsOf: file, encoding: .utf8)
        app.launch()
        app.buttons["Run"].tap()
        XCTAssertTrue(app.staticTexts["Hebrew"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["Calendars"].exists)
        attachScreenshot("calendars")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Rosh Hashanah"].waitForExistence(timeout: 5))
        attachScreenshot("calendars-coming-up")
    }

    /// The sample app: tabs, a sheet, a menu with a dialog, search.
    func testTasksExample() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/tasks.lua")
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            storage.set({"tasks", value = {
              {title = "Water the garden", notes = "Tomatoes first", done = false, due = 1798700000},
              {title = "Call Grandma", notes = "", done = false},
              {title = "Book the dentist", notes = "", done = true},
            }})
            storage.remove("task_settings")

            """ + (try String(contentsOf: file, encoding: .utf8))
        app.launch()
        app.buttons["Run"].tap()

        XCTAssertTrue(app.staticTexts["Water the garden"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["Tasks"].exists)
        attachScreenshot("tasks-list")

        // Add a task in the sheet.
        app.buttons["Add Task"].tap()
        let title = app.textFields["What needs doing?"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let add = app.navigationBars["New Task"].buttons["Add"]
        XCTAssertFalse(add.isEnabled)
        title.tap()
        let onboarding = app.buttons["Continue"]
        if onboarding.waitForExistence(timeout: 2) {
            onboarding.tap()
        }
        title.typeText("Buy milk")
        attachScreenshot("tasks-sheet")
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: add)
        waitForExpectations(timeout: 5)
        add.tap()
        XCTAssertTrue(app.staticTexts["Buy milk"].waitForExistence(timeout: 5))
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))

        // Its page, and its menu, whose Delete asks first.
        app.staticTexts["Buy milk"].tap()
        XCTAssertTrue(app.buttons["Mark as Done"].waitForExistence(timeout: 5))
        attachScreenshot("tasks-detail")
        app.navigationBars["Task"].buttons["More"].tap()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        attachScreenshot("tasks-menu")
        delete.tap()
        let alert = app.alerts["Delete this task?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Call Grandma"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Buy milk"].waitForNonExistence(timeout: 5))

        app.tabBars.buttons["Summary"].tap()
        XCTAssertTrue(app.staticTexts["1 of 3 done"].waitForExistence(timeout: 5))
        attachScreenshot("tasks-summary")
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts["Remove finished tasks"].waitForExistence(timeout: 5))
        attachScreenshot("tasks-settings")

        app.tabBars.buttons["Tasks"].tap()
        let search = app.searchFields["Search tasks"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("zebra")
        XCTAssertTrue(app.staticTexts["No Results"].waitForExistence(timeout: 5))
        attachScreenshot("tasks-search")
    }

    /// A swiped-away sheet tells the script, which can then ask something.
    func testSwipingASheetAway() {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            local state = ui.label({text = "waiting"})
            ui.show(ui.screen({title = "Home", close_button = false, state,
              ui.button({title = "Open", on_tap = function()
                ui.sheet({ui.screen({title = "Sheet", ui.label({text = "Inside"})}), on_dismiss = function()
                  state.text = ui.confirm("Keep it?") and "kept" or "dropped"
                end})
              end}),
              ui.button({title = "Quit", on_tap = function() ui.close() end}),
            }))
            """
        app.launch()
        app.buttons["Run"].tap()
        XCTAssertTrue(app.buttons["Open"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["closeInterface"].exists)
        app.buttons["Open"].tap()
        XCTAssertTrue(app.staticTexts["Inside"].waitForExistence(timeout: 5))
        attachScreenshot("sheet-open")
        // From the sheet's bar to the bottom of the screen: swipeDown() on the
        // bar moves only its own height, too little to close a sheet.
        app.navigationBars["Sheet"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        XCTAssertTrue(app.staticTexts["Inside"].waitForNonExistence(timeout: 5), "the sheet did not close")
        let alert = app.alerts["Keep it?"]
        let asked = alert.waitForExistence(timeout: 5)
        attachScreenshot("sheet-swiped")
        XCTAssertTrue(asked, "the script's question did not appear")
        alert.buttons["OK"].tap()
        XCTAssertTrue(app.staticTexts["kept"].waitForExistence(timeout: 5))
        app.buttons["Quit"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Finished in'"))
            .firstMatch.waitForExistence(timeout: 5))
    }

    func testCallbackErrorReturnsToTheEditor() {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            ui.show(ui.screen({
              ui.button({title = "Break", on_tap = function()
                local t = nil
                print(t.field)
              end}),
            }))
            """
        app.launch()
        app.buttons["Run"].tap()
        let button = app.buttons["Break"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(app.buttons["consoleError"].waitForExistence(timeout: 5))
        attachScreenshot("interface-error")
    }
}
