import LuaRuntime
import XCTest

/// Scripts that use the `nearby` library. This test's own process plays the
/// other phone.
final class NearbyUITests: XCTestCase {
    /// A phone that nobody has met, whose user agrees to everything.
    private final class OtherPhone: LuaNearbyMemory, @unchecked Sendable {
        private let key = LuaNearby.makeIdentity()
        private let lock = NSLock()
        private var _messages: [String] = []
        private var _output = ""

        var messages: [String] { lock.withLock { _messages } }
        var output: String { lock.withLock { _output } }

        func identity() throws -> Data { key }
        var phoneName: String? { "Sam's iPhone" }
        func setPhoneName(_ name: String) {}
        func isAllowed(_ id: String, in script: String) -> Bool { false }
        func allow(_ id: String, name: String, in script: String) {}

        func run(_ code: String) {
            Thread.detachNewThread { [self] in
                let nearby = LuaNearby(script: "main.lua", network: LuaSystemNearbyNetwork.shared, memory: self,
                                       ranger: OtherRanger())
                nearby.present = { dialog in
                    self.lock.withLock { self._messages.append(dialog.message ?? "") }
                    return LuaDialogResponse(button: 2)
                }
                do {
                    let lua = try LuaInterpreter(configuration: LuaConfiguration(nearby: nearby)) { _, text in
                        self.lock.withLock { self._output += text }
                    }
                    try lua.execute(code)
                } catch {
                    self.lock.withLock { self._output += "\(error)" }
                }
                nearby.stop()
            }
        }
    }

    /// Takes part in measuring, but never finds anything itself. The app's
    /// side makes up what it measures in the Simulator.
    private struct OtherRanger: LuaNearbyRanger {
        final class Session: LuaNearbyRangingSession {
            let token = Data("other".utf8)
            func run(with peerToken: Data, camera: Bool) {}
            func stop() {}
        }

        var isSupported: Bool { true }
        func prepare(camera: Bool) async throws {}
        func makeSession(handler: @escaping @Sendable (LuaNearbyRangingEvent) -> Void) throws -> any LuaNearbyRangingSession {
            Session()
        }
    }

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
        // Only the first time.
        let naming = app.alerts["Name This Phone"]
        if naming.waitForExistence(timeout: 5) {
            attachScreenshot("nearby-name")
            naming.textFields.firstMatch.tap()
            naming.textFields.firstMatch.typeText("Alex")
            naming.buttons["Save"].tap()
        }
        return app
    }

    private func output(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func testAskingAboutAPhone() {
        let room = "camera " + UUID().uuidString.prefix(4)
        let app = launch("""
            nearby.host({"\(room)", on_message = function(event)
              print(event.phone.name .. " says " .. event.message)
              return "cheese"
            end})
            """)
        XCTAssertTrue(output(app, containing: "Listening").waitForExistence(timeout: 30))
        let sam = OtherPhone()
        sam.run("print(assert(nearby.join('\(room)')):ask('take photo'))")

        let question = app.alerts["Allow Sam's iPhone?"]
        XCTAssertTrue(question.waitForExistence(timeout: 30), sam.output)
        attachScreenshot("nearby-allow")
        // Both show the same code.
        let code = String(sam.messages.first?.suffix(7) ?? "none")
        let shown = question.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", code)).firstMatch
        XCTAssertTrue(shown.exists, "\(code) is not in \(question.debugDescription)")
        question.buttons["Allow"].tap()
        XCTAssertTrue(output(app, containing: "Sam's iPhone says take photo").waitForExistence(timeout: 20), sam.output)
        app.buttons["Stop"].firstMatch.tap()
        XCTAssertTrue(output(app, containing: "Stopped after").waitForExistence(timeout: 5))
        XCTAssertEqual(sam.output, "cheese\n")

        openSettings(app)
        let row = app.staticTexts["Sam's iPhone"].firstMatch
        for _ in 0..<4 where !(row.exists && row.isHittable) { app.swipeUp() }
        XCTAssertTrue(row.exists)
        attachScreenshot("nearby-settings")
    }

    private func openSettings(_ app: XCUIApplication) {
        app.buttons["moreMenu"].firstMatch.tap()
        app.buttons["settingsButton"].firstMatch.tap()
        XCTAssertTrue(app.switches["showMarkersToggle"].waitForExistence(timeout: 5))
    }

    func testDiceTableExample() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/dice-table.lua")
        let app = launch(try String(contentsOf: url, encoding: .utf8))
        XCTAssertTrue(app.buttons["Host a Table"].waitForExistence(timeout: 10))
        app.buttons["Host a Table"].tap()
        let naming = app.alerts["Name This Phone"]
        if naming.waitForExistence(timeout: 3) {
            naming.textFields.firstMatch.tap()
            naming.textFields.firstMatch.typeText("Alex")
            naming.buttons["Save"].tap()
        }
        XCTAssertTrue(app.buttons["d20"].waitForExistence(timeout: 20))

        let sam = OtherPhone()
        sam.run("""
            local t = assert(nearby.join("dice table"))
            t:send(20) t:send(6) t:send("cheat")
            """)
        let question = app.alerts["Allow Sam's iPhone?"]
        XCTAssertTrue(question.waitForExistence(timeout: 30), sam.output)
        question.buttons["Allow"].tap()
        let roll = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Sam's iPhone rolled")).firstMatch
        let rolled = roll.waitForExistence(timeout: 20)
        if !rolled { attachScreenshot("nearby-dice-problem") }
        XCTAssertTrue(rolled, sam.output)
        app.buttons["d20"].tap()
        sleep(1)
        attachScreenshot("nearby-dice")
    }

    func testFindAPhoneExample() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/find-a-phone.lua")
        let sam = OtherPhone()
        // Waits for a phone that never comes, so that it goes on hosting.
        sam.run("nearby.host('find a phone') nearby.join({'nobody', timeout = 90})")
        let app = launch(try String(contentsOf: url, encoding: .utf8))
        XCTAssertTrue(app.buttons["Seek"].waitForExistence(timeout: 10))
        app.buttons["Seek"].tap()
        let naming = app.alerts["Name This Phone"]
        if naming.waitForExistence(timeout: 3) {
            naming.textFields.firstMatch.tap()
            naming.textFields.firstMatch.typeText("Alex")
            naming.buttons["Save"].tap()
        }
        let question = app.alerts["Connect to Sam's iPhone?"]
        XCTAssertTrue(question.waitForExistence(timeout: 30), sam.output)
        question.buttons["Connect"].tap()
        // The made-up phone starts to the right.
        let found = output(app, containing: "To the right").waitForExistence(timeout: 20)
        attachScreenshot("nearby-find")
        XCTAssertTrue(found, sam.output)
        app.buttons["Stop"].firstMatch.tap()
    }
}
