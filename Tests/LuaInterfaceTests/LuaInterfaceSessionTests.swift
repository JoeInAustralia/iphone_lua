#if canImport(SwiftUI)
@testable import LuaInterface
import LuaRuntime
import XCTest

/// Says only once how full the battery is.
private struct TestBattery: LuaSurroundingsSource {
    func isAvailable(_ sensor: LuaSurroundingsSensor) -> Bool { true }
    func authorize(_ sensor: LuaSurroundingsSensor) async throws {}
    func start(_ sensor: LuaSurroundingsSensor, handler: @escaping @Sendable (LuaSurroundingsReading) -> Void) throws {
        handler(.battery(level: 80, state: .full, isLowPower: false))
    }
    func stop(_ sensor: LuaSurroundingsSensor) {}
}

/// Sends a sample every 20 ms.
private final class TestMotion: LuaMotionSource, @unchecked Sendable {
    private let lock = NSLock()
    private var timer: DispatchSourceTimer?

    var isOn: Bool { lock.withLock { timer != nil } }

    func isAvailable(_ sensor: LuaSensor) -> Bool { true }

    func start(rate: Double, handler: @escaping @Sendable (LuaMotionSample) -> Void) throws {
        stop()
        let timer = DispatchSource.makeTimerSource()
        timer.schedule(deadline: .now(), repeating: .milliseconds(20))
        timer.setEventHandler {
            handler(LuaMotionSample(time: ProcessInfo.processInfo.systemUptime, gravity: LuaVector(0, 0, -9.81)))
        }
        timer.resume()
        lock.withLock { self.timer = timer }
    }

    func stop() {
        lock.withLock {
            timer?.cancel()
            timer = nil
        }
    }
}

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
            local label = ui.label({text = "0"})
            ui.show(ui.screen({
              label,
              ui.button({title = "Add", on_tap = function() n = n + 1; label.text = n end}),
              ui.button({title = "Quit", on_tap = function() ui.close() end}),
            }))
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
        try await lua.execute("ui.show(ui.screen({ui.button({title = 'x', on_tap = function() error('boom') end})}))",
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
        let task = Task { try await lua.execute("return ui.prompt({'Name?', text = 'A'})") }
        try await waitUntil { session.dialog != nil }
        XCTAssertEqual(session.dialog?.title, "Name?")
        XCTAssertEqual(session.dialog?.text, "A")
        session.answer(LuaDialogResponse(button: 2, text: "Ada"))
        let values = try await task.value
        XCTAssertEqual(values, [.string("Ada")])
    }

    func testDialogsTakeTurns() async throws {
        let session = LuaInterfaceSession()
        let first = LuaDialog(kind: .alert, title: "First"), second = LuaDialog(kind: .alert, title: "Second")
        let one = Task { await session.host.present(first) }
        try await waitUntil { session.dialog == first }
        let two = Task { await session.host.present(second) }
        let given = Task { await session.host.present(LuaDialog(kind: .alert, title: "Given up")) }
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(session.dialog, first)
        given.cancel()
        session.answer(LuaDialogResponse(button: 2))
        let answer = await one.value
        XCTAssertEqual(answer.button, 2)
        try await waitUntil { session.dialog == second }
        session.answer(LuaDialogResponse(button: 3))
        let last = await two.value
        XCTAssertEqual(last.button, 3)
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
            ui.show(ui.screen({title = "Home"}))
            ui.sheet({ui.screen({title = "One"}), on_dismiss = function() closed = closed + 1 end})
            """)
        session.start(lua) { _ in }
        try await waitUntil { session.layers.count == 2 }
        let one = session.layers[1].id

        // Replacing a sheet closes the old one before the new one opens.
        try await lua.execute("ui.dismiss(); ui.sheet(ui.screen({title = 'Two'}))")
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
        try await lua.execute("ui.show(ui.screen()); ui.sheet(ui.screen())")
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
        try await lua.execute("n = 0; ui.show(ui.screen({on_refresh = function() n = n + 1 end}))")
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
            local label = ui.label({text = "0"})
            ui.show(ui.screen({label}))
            ui.every({interval = 0.02, call = function(t)
              ticks = ticks + 1
              label.text = ticks
              if ticks == 3 then t:cancel() end
            end})
            """)
        session.start(lua) { _ in }
        try await waitUntil { self.find("label", in: session.screens)?.string("text") == "3" }
        session.stop()
    }

    // MARK: Canvas

    func testACameraScreenIsShown() async throws {
        let session = LuaInterfaceSession()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host))
        try await lua.execute("camera.show('Aim'):add(ui.label({text = 'Hold still'}))")
        session.start(lua) { _ in }
        try await waitUntil { session.screens.first?.children.count == 2 }
        XCTAssertEqual(session.screens.first?.string("title"), "Aim")
        XCTAssertEqual(session.screens.first?.children.first?.type, "camera")
        session.stop()
    }

    func testSensorsKeepAScriptGoingWithoutAScreen() async throws {
        let motion = TestMotion()
        let session = LuaInterfaceSession(sensing: LuaSensing(motion: motion, microphone: nil))
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host, sensing: session.sensing))
        try await lua.execute("""
            local n = 0
            local listener
            listener = sensors.watch({"tilt", on_event = function(r)
              n = n + 1
              if n == 3 then listener:stop() end
            end})
            """)
        XCTAssertFalse(session.wasShown)
        XCTAssertTrue(session.isActive)
        var ended: Result<Void, Error>?
        session.start(lua) { ended = $0 }
        try await waitUntil { ended != nil }
        XCTAssertNoThrow(try ended?.get())
        XCTAssertFalse(motion.isOn)
    }

    /// The battery says how full it is before the script can take events.
    func testTheFirstReadingIsNotLost() async throws {
        let session = LuaInterfaceSession(sensing: LuaSensing(motion: nil, microphone: nil, surroundings: TestBattery()))
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host, sensing: session.sensing))
        try await lua.execute("""
            local listener
            listener = sensors.watch({"battery", on_event = function(r)
              level = r.level
              listener:stop()
            end})
            """)
        try await Task.sleep(nanoseconds: 100_000_000)
        var ended: Result<Void, Error>?
        session.start(lua) { ended = $0 }
        try await waitUntil { ended != nil }
        let level = try await lua.execute("return level")
        XCTAssertEqual(level, [.integer(80)])
    }

    func testASignalReachesAScriptThatWaitsForIt() async throws {
        let session = LuaInterfaceSession(sensing: LuaSensing(motion: nil, microphone: nil))
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host, sensing: session.sensing))
        try await lua.execute("""
            local siri = trigger.use("siri")
            trigger.on(function(event)
              source = event.source
              siri:stop()
            end)
            """)
        XCTAssertTrue(session.isActive)
        var ended: Result<Void, Error>?
        session.start(lua) { ended = $0 }
        session.sensing?.signal(.siri)
        try await waitUntil { ended != nil }
        XCTAssertNoThrow(try ended?.get())
        let source = try await lua.execute("return source")
        XCTAssertEqual(source, [.string("siri")])
    }

    private func makeLua(_ session: LuaInterfaceSession) throws -> LuaInterpreter {
        try LuaInterpreter(configuration: LuaConfiguration(interface: session.host, canvas: session.canvasHost))
    }

    func testCanvasShowsPicturesAndTakesEvents() async throws {
        let session = LuaInterfaceSession()
        session.canvas.patience = 0.05  // no view tells the size
        let lua = try makeLua(session)
        try await lua.execute("""
            frames, touched = 0, nil
            graphics.show({
              title = "Game",
              on_draw = function()
                frames = frames + 1
                graphics.clear("blue")
              end,
              on_touch = function(touch)
                touched = touch.x
                if touch.phase == "ended" then graphics.close() end
              end,
            })
            size = graphics.width() .. "x" .. graphics.height()
            """)
        let size = try await lua.execute("return size")
        XCTAssertEqual(size, [.string("390x700")])
        XCTAssertTrue(session.wasShown)
        XCTAssertEqual(session.canvas.options?.title, "Game")
        var ended: Result<Void, Error>?
        session.start(lua) { ended = $0 }
        try await waitUntil { session.canvas.latest?.image != nil }
        XCTAssertEqual(session.canvas.latest?.image?.width, 780)
        session.canvas.frameTick(at: 1)
        try await waitUntil { (try? lua.execute("return frames")) == [.integer(1)] }
        session.canvas.touch(1, .began, x: 5, y: 6)
        session.canvas.touch(1, .ended, x: 5, y: 6)
        try await waitUntil { ended != nil }
        XCTAssertNoThrow(try ended?.get())
        XCTAssertNil(session.canvas.options)
        XCTAssertFalse(session.wasShown)
    }

    func testTouchTriggersAreWatchedWhileInUse() async throws {
        let session = LuaInterfaceSession(sensing: LuaSensing(motion: nil, microphone: nil))
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: session.host,
                                                                     sensing: session.sensing))
        try await lua.execute("""
            trigger.on(function(event) source = event.source; listener:stop() end)
            listener = trigger.use("double_tap")
            """)
        try await waitUntil { session.touches.isWatching }
        XCTAssertFalse(session.isActive, "there is nothing to touch")
        try await lua.execute("ui.show(ui.screen({close_button = false}))")
        session.start(lua) { _ in }
        session.sensing?.touched(LuaTouchGesture(.doubleTap))
        try await waitUntil { (try? lua.execute("return source")) == [.string("double_tap")] }
        try await waitUntil { !session.touches.isWatching }
        session.stop()
    }

    func testCanvasSizeSettlesAndChanges() async throws {
        let session = LuaInterfaceSession()
        let lua = try makeLua(session)
        async let ran: [LuaValue] = lua.execute("""
            graphics.show({on_resize = function(size) resized = size.width .. "x" .. size.height end})
            return graphics.width()
            """)
        try await waitUntil { session.canvas.options != nil }
        session.canvas.laidOut(LuaCanvasSize(width: 100, height: 200, scale: 1))
        session.canvas.laidOut(LuaCanvasSize(width: 120, height: 180, scale: 1))
        let values = try await ran
        XCTAssertEqual(values, [.integer(120)])
        // A change before events are delivered is not lost.
        session.canvas.laidOut(LuaCanvasSize(width: 130, height: 170, scale: 1))
        session.start(lua) { _ in }
        try await waitUntil { (try? lua.execute("return resized")) == [.string("130x170")] }
        session.canvas.laidOut(LuaCanvasSize(width: 170, height: 130, scale: 1))
        try await waitUntil { (try? lua.execute("return resized")) == [.string("170x130")] }
        session.stop()
        XCTAssertFalse(session.wasShown)
    }

    func testClosingTheCanvasGoesBackToTheScreen() async throws {
        let session = LuaInterfaceSession()
        session.canvas.patience = 0.05
        let lua = try makeLua(session)
        try await lua.execute("""
            ui.show(ui.screen({ui.label({text = "Menu"})}))
            graphics.show({on_touch = function() graphics.close() end})
            """)
        var ended = false
        session.start(lua) { _ in ended = true }
        try await waitUntil { session.canvas.options != nil && !session.screens.isEmpty }
        session.canvas.touch(1, .began, x: 0, y: 0)
        try await waitUntil { session.canvas.options == nil }
        XCTAssertFalse(ended)
        XCTAssertTrue(session.wasShown)
        XCTAssertFalse(session.screens.isEmpty)
        session.stop()
    }

    func testSheetsMakeWayForTheCanvas() async throws {
        let session = LuaInterfaceSession()
        session.canvas.patience = 0.05
        let lua = try makeLua(session)
        try await lua.execute("""
            ui.show(ui.screen({ui.label({text = "Menu"})}))
            ui.sheet(ui.screen({ui.label({text = "Settings"})}))
            """)
        session.start(lua) { _ in }
        try await waitUntil { session.layers.count == 2 }
        try await lua.execute("graphics.show({on_touch = function() graphics.close() end})")
        try await waitUntil { session.canvas.options != nil && session.layers.count == 1 }
        session.canvas.touch(1, .began, x: 0, y: 0)
        try await waitUntil { session.canvas.options == nil && session.layers.count == 2 }
        session.stop()
    }

    func testStoppingWhileTheCanvasAppears() async throws {
        let session = LuaInterfaceSession()
        session.canvas.patience = 60
        let lua = try makeLua(session)
        let run = Task { try await lua.execute("graphics.show()") }
        try await waitUntil { session.canvas.options != nil }
        run.cancel()
        session.stop()
        let result = await run.result
        XCTAssertThrowsError(try result.get())
        XCTAssertNil(session.canvas.options)
    }
}
#endif
