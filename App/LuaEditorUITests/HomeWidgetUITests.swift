import XCTest

/// Puts the widget on the simulated iPhone's Home Screen and uses it.
final class HomeWidgetUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Taps the first of these that appears; otherwise says what there is.
    private func tap(_ elements: XCUIElement..., timeout: TimeInterval = 10) {
        let end = Date(timeIntervalSinceNow: timeout)
        repeat {
            if let element = elements.first(where: { $0.exists && $0.isHittable }) { return element.tap() }
            Thread.sleep(forTimeInterval: 0.3)
        } while Date() < end
        attachScreenshot("widget-stuck")
        print(springboard.debugDescription)
        XCTFail("nothing to tap: \(elements)")
    }

    /// Finds the app in the widget gallery. iOS can take a while to list an app
    /// that was just installed, so this opens the gallery again until it does.
    private func openWidgetsOfTheApp() {
        let results = [springboard.collectionViews.cells["Lua"], springboard.cells["Lua"], springboard.staticTexts["Lua"]]
        for _ in 1...8 {
            // Leaves the app, or closes the gallery. Only once: twice goes to
            // the first page, which has no empty place to press.
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 1.5)
            // After the gallery, the Home Screen may still be being arranged.
            if !springboard.buttons["Edit"].exists {
                springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2.5)
            }
            tap(springboard.buttons["Edit"], springboard.buttons["Add Widget"])
            tap(springboard.buttons["Add Widget"], springboard.collectionViews.buttons["Add Widget"], timeout: 3)
            let search = springboard.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10))
            search.tap()
            search.typeText("Lua")
            let end = Date(timeIntervalSinceNow: 10)
            repeat {
                if let result = results.first(where: { $0.exists && $0.isHittable }) { return result.tap() }
                Thread.sleep(forTimeInterval: 0.3)
            } while Date() < end
        }
        attachScreenshot("widget-stuck")
        XCTFail("the widget gallery does not list the app")
    }

    func testWidgetOnTheHomeScreen() {
        let app = XCUIApplication()
        app.launchEnvironment["LUA_EDITOR_SOURCE"] = """
            local count = storage.get({"ui test count", default = 0})
            local event = app.event()
            if event.button == "add" then count = count + 1 end
            print("started by", event.source, event.action)
            storage.set({"ui test count", value = count})
            widgets.show({
              ui.vstack({
                ui.label({text = "Count " .. count, style = "title2", bold = true}),
                ui.button({title = "Add one", action = "add"}),
              }),
              tap = "main.lua",
            })
            """
        app.launch()
        app.buttons["Run"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Updated the Home Screen widget'"))
            .firstMatch.waitForExistence(timeout: 15))
        // Saves the script, which the widget runs again.
        app.navigationBars.buttons.element(boundBy: 0).tap()

        openWidgetsOfTheApp()
        Thread.sleep(forTimeInterval: 1.5)
        attachScreenshot("widget-gallery")
        tap(springboard.buttons[" Add Widget"], springboard.buttons["Add Widget"])
        Thread.sleep(forTimeInterval: 1.5)
        // Leaves the mode for arranging the Home Screen.
        XCUIDevice.shared.press(.home)

        let label = springboard.staticTexts["Count 0"]
        XCTAssertTrue(label.waitForExistence(timeout: 30), springboard.debugDescription)
        attachScreenshot("widget")
        springboard.buttons["Add one"].tap()
        XCTAssertTrue(springboard.staticTexts["Count 1"].waitForExistence(timeout: 30), springboard.debugDescription)
        attachScreenshot("widget-after-button")

        springboard.staticTexts["Count 1"].tap()
        XCTAssertTrue(app.navigationBars["main.lua"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Finished'")).firstMatch
            .waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'started by\twidget\ttap'"))
            .firstMatch.exists, app.debugDescription)
        attachScreenshot("widget-tapped")
    }
}
