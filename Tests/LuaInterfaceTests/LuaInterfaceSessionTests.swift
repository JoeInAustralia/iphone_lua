#if canImport(SwiftUI)
import LuaInterface
import LuaRuntime
import XCTest

@MainActor
final class LuaInterfaceSessionTests: XCTestCase {
    private func waitUntil(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        let deadline = Date().addingTimeInterval(5)
        while !condition() {
            if Date() > deadline {
                XCTFail("timed out", file: file, line: line)
                return
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    private func find(_ type: String, in widgets: [LuaWidget]) -> LuaWidget? {
        for widget in widgets {
            if widget.type == type { return widget }
            if let found = find(type, in: widget.children) { return found }
        }
        return nil
    }

    func testEventsRunCallbacksAndUpdateTheScreens() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        try await lua.execute("""
            local n = 0
            local label = ui.label{text = "0"}
            ui.show(ui.screen{
              label,
              ui.button{title = "Add", on_tap = function() n = n + 1; label.text = n end},
              ui.button{title = "Quit", on_tap = function() ui.close() end},
            })
            """)
        XCTAssertTrue(session.wasShown)
        var ended: Result<Void, Error>?
        session.start(lua) { ended = $0 }
        try await waitUntil { !session.screens.isEmpty }
        let buttons = try XCTUnwrap(session.screens.first?.children.filter { $0.type == "button" })
        session.send(.tap(buttons[0].id))
        session.send(.tap(buttons[0].id))
        try await waitUntil { self.find("label", in: session.screens)?.string("text") == "2" }
        session.send(.tap(buttons[1].id))
        try await waitUntil { ended != nil }
        XCTAssertNoThrow(try ended?.get())
        XCTAssertTrue(session.screens.isEmpty)
        XCTAssertFalse(session.wasShown)
    }

    func testCallbackErrorsEndTheSession() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        try await lua.execute("ui.show(ui.screen{ui.button{title = 'x', on_tap = function() error('boom') end}})",
                              chunkName: "app.lua")
        var ended: Result<Void, Error>?
        session.start(lua) { ended = $0 }
        try await waitUntil { !session.screens.isEmpty }
        session.send(.tap(try XCTUnwrap(session.screens.first?.children.first?.id)))
        try await waitUntil { ended != nil }
        XCTAssertThrowsError(try ended?.get()) { error in
            XCTAssertEqual((error as? LuaError)?.message, "app.lua:1: boom")
        }
    }

    func testDialogsWaitForAnAnswer() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        let task = Task { try await lua.execute("return ui.prompt('Name?', nil, 'A')") }
        try await waitUntil { session.dialog != nil }
        XCTAssertEqual(session.dialog?.title, "Name?")
        XCTAssertEqual(session.dialog?.text, "A")
        session.answer(LuaDialogResponse(button: 2, text: "Ada"))
        let values = try await task.value
        XCTAssertEqual(values, [.string("Ada")])
    }

    func testStoppingEndsAWaitingDialog() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        let task = Task { try await lua.execute("ui.alert('Hi')") }
        try await waitUntil { session.dialog != nil }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("not stopped")
        } catch {
            XCTAssertEqual((error as? LuaError)?.kind, .cancelled)
        }
        try await waitUntil { session.dialog == nil }
    }

    func testSheetsOpenAndCloseOneAtATime() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        try await lua.execute("""
            closed = 0
            ui.show(ui.screen{title = "Home"})
            ui.sheet(ui.screen{title = "One"}, {on_dismiss = function() closed = closed + 1 end})
            """)
        session.start(lua) { _ in }
        try await waitUntil { session.layers.count == 2 }
        let one = session.layers[1].id

        // Replacing a sheet closes the old one before the new one opens.
        try await lua.execute("ui.dismiss(); ui.sheet(ui.screen{title = 'Two'})")
        try await waitUntil { session.layers.count == 1 }
        try await waitUntil { session.layers.count == 2 }
        XCTAssertNotEqual(session.layers[1].id, one)

        // The person swipes it away: a later update does not bring it back.
        session.dismissSheet(session.layers[1].id)
        XCTAssertEqual(session.layers.count, 1)
        session.send(.tap(9999))
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(session.layers.count, 1)
        let values = try await lua.execute("return closed, ui.dismiss() == nil")
        XCTAssertEqual(values, [.integer(1), .boolean(true)])
        session.stop()
    }

    func testADialogWaitsForASheetToClose() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        try await lua.execute("ui.show(ui.screen{}); ui.sheet(ui.screen{})")
        session.start(lua) { _ in }
        try await waitUntil { session.layers.count == 2 }
        let task = Task { try await lua.execute("ui.dismiss(); return ui.confirm('Sure?')") }
        try await waitUntil { session.dialog != nil }
        XCTAssertEqual(session.layers.count, 1)
        session.answer(LuaDialogResponse(button: 2))
        let values = try await task.value
        XCTAssertEqual(values, [.boolean(true)])
        session.stop()
    }

    func testRefreshWaitsForTheScript() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        try await lua.execute("n = 0; ui.show(ui.screen{on_refresh = function() n = n + 1 end})")
        session.start(lua) { _ in }
        try await waitUntil { !session.screens.isEmpty }
        await session.refresh(session.screens[0].id)
        let values = try await lua.execute("return n")
        XCTAssertEqual(values, [.integer(1)])
        session.stop()
        await session.refresh(1)  // returns at once
    }

    func testTimersSendEvents() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        try await lua.execute("""
            local ticks = 0
            local label = ui.label{text = "0"}
            ui.show(ui.screen{label})
            ui.every(0.02, function(t)
              ticks = ticks + 1
              label.text = ticks
              if ticks == 3 then t:cancel() end
            end)
            """)
        session.start(lua) { _ in }
        try await waitUntil { self.find("label", in: session.screens)?.string("text") == "3" }
        session.stop()
    }
}
#endif
