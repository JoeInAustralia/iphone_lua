import XCTest

/// Scripts that build an interface with the `ui` library.
final class InterfaceUITests: XCTestCase {
    static let demo = """
        local count = 0
        local counter = ui.label{text = "0", style = "large_title", bold = true}
        local greeting = ui.label{text = "Hello, stranger!", colour = "secondary"}
        local fruit = {"Apple", "Banana", "Cherry"}

        local function show_fruit()
          ui.push(ui.screen{
            title = "Fruit",
            ui.list{
              items = fruit,
              on_select = function(i, name) ui.alert(name, "Row " .. i .. " of " .. #fruit) end,
              on_delete = function(i, name, list)
                table.remove(fruit, i)
                list.items = fruit
              end,
            },
          })
        end

        ui.show(ui.screen{
          title = "Demo",
          ui.form{
            ui.section{title = "Counter",
              counter,
              ui.hstack{spacing = 16,
                ui.button{title = "Add one", style = "prominent", on_tap = function()
                  count = count + 1
                  counter.text = count
                end},
                ui.button{title = "Reset", on_tap = function()
                  count = 0
                  counter.text = count
                end},
              },
            },
            ui.section{title = "Greeting",
              ui.textfield{placeholder = "Your name", on_change = function(name)
                greeting.text = "Hello, " .. (name == "" and "stranger" or name) .. "!"
              end},
              greeting,
            },
            ui.section{title = "Settings", footer = "Switches, sliders and pickers call on_change.",
              ui.switch{title = "Notifications", value = true},
              ui.slider{title = "Volume", value = 0.6},
              ui.picker{title = "Size", items = {"Small", "Medium", "Large"}, value = 2},
              ui.checkbox{title = "Remember me", value = true},
            },
            ui.section{
              ui.button{title = "Show fruit", icon = "list.bullet", on_tap = show_fruit},
            },
          },
        })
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

    func testCallbackErrorReturnsToTheEditor() {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            ui.show(ui.screen{
              ui.button{title = "Break", on_tap = function()
                local t = nil
                print(t.field)
              end},
            })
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
