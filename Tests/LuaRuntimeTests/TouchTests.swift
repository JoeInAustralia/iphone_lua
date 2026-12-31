import Foundation
import XCTest
@testable import LuaRuntime

final class TouchDetectorTests: XCTestCase {
    private var detector = TouchDetector()
    private var seen: [String] = []

    private func want(_ gestures: LuaTouchGesture...) {
        detector = TouchDetector(Set(gestures))
        seen = []
    }

    private func note(_ gestures: [LuaTouchGesture]) {
        seen += gestures.map { $0.fingers == 1 ? $0.trigger.rawValue : "\($0.trigger.rawValue) \($0.fingers)" }
    }

    private func down(_ id: Int, _ time: Double, x: Double = 100, y: Double = 100) {
        note(detector.process(id, .began, x: x, y: y, time: time))
    }

    private func up(_ id: Int, _ time: Double, x: Double = 100, y: Double = 100) {
        note(detector.process(id, .ended, x: x, y: y, time: time))
    }

    private func tap(_ id: Int, at time: Double, x: Double = 100) {
        down(id, time, x: x)
        up(id, time + 0.08, x: x)
    }

    func testATapAloneCountsAtOnce() {
        want(LuaTouchGesture(.tap))
        tap(1, at: 1)
        XCTAssertEqual(seen, ["tap"])
        XCTAssertNil(detector.deadline)
        tap(2, at: 1.2)
        XCTAssertEqual(seen, ["tap", "tap"])
        // However long, as nothing else is meant by it.
        down(3, 2)
        up(3, 5)
        XCTAssertEqual(seen.count, 3)
    }

    func testATapWaitsForASecondOnlyIfThatMeansSomethingElse() throws {
        want(LuaTouchGesture(.tap), LuaTouchGesture(.doubleTap))
        tap(1, at: 1)
        XCTAssertEqual(seen, [])
        XCTAssertEqual(try XCTUnwrap(detector.deadline), 1.38, accuracy: 0.001)
        note(detector.advance(to: 1.37))
        XCTAssertEqual(seen, [])
        note(detector.advance(to: 1.39))
        XCTAssertEqual(seen, ["tap"])
        tap(2, at: 2)
        tap(3, at: 2.2)
        XCTAssertEqual(seen, ["tap", "double_tap"])
        // The third of three starts afresh.
        tap(4, at: 2.4)
        note(detector.advance(to: 3))
        XCTAssertEqual(seen, ["tap", "double_tap", "tap"])
    }

    func testTapsApartInTimeOrPlaceAreTwo() {
        want(LuaTouchGesture(.tap), LuaTouchGesture(.doubleTap))
        tap(1, at: 1)
        tap(2, at: 1.5)
        tap(3, at: 1.7, x: 300)
        note(detector.advance(to: 3))
        XCTAssertEqual(seen, ["tap", "tap", "tap"])
        want(LuaTouchGesture(.doubleTap))
        tap(1, at: 1)
        tap(2, at: 1.5)
        XCTAssertEqual(seen, [])
    }

    func testDraggingIsNoTap() {
        want(LuaTouchGesture(.tap), LuaTouchGesture(.longPress))
        down(1, 1)
        note(detector.process(1, .moved, x: 100, y: 140, time: 1.1))
        XCTAssertNil(detector.deadline)
        up(1, 1.2)  // back where it began
        down(2, 2)
        note(detector.process(2, .cancelled, x: 100, y: 100, time: 2.1))
        XCTAssertEqual(seen, [])
        // A tap that waits is not lost when a drag follows.
        want(LuaTouchGesture(.tap), LuaTouchGesture(.doubleTap))
        tap(1, at: 1)
        down(2, 1.2)
        up(2, 1.3, y: 200)
        XCTAssertEqual(seen, ["tap"])
    }

    func testLongPress() {
        want(LuaTouchGesture(.tap), LuaTouchGesture(.longPress))
        down(1, 1)
        note(detector.process(1, .moved, x: 103, y: 98, time: 1.2))
        XCTAssertEqual(detector.deadline, 1.5)
        note(detector.advance(to: 1.5))
        XCTAssertEqual(seen, ["long_press"])
        XCTAssertNil(detector.deadline)
        up(1, 2)
        XCTAssertEqual(seen, ["long_press"], "it is not a tap as well")
        // Without a timer, too.
        down(2, 3)
        up(2, 4)
        XCTAssertEqual(seen, ["long_press", "long_press"])
    }

    func testFingersAreCounted() {
        want(LuaTouchGesture(.tap), LuaTouchGesture(.tap, fingers: 2), LuaTouchGesture(.doubleTap, fingers: 2),
             LuaTouchGesture(.longPress, fingers: 3))
        tap(1, at: 1)
        XCTAssertEqual(seen, ["tap"])
        down(2, 2)
        down(3, 2.02, x: 200)
        up(2, 2.1)
        up(3, 2.12, x: 200)
        XCTAssertEqual(seen, ["tap"])
        down(4, 2.2)
        down(5, 2.21, x: 200)
        up(5, 2.3, x: 200)
        up(4, 2.31)
        XCTAssertEqual(seen, ["tap", "double_tap 2"])
        for id in 6...8 { down(id, 3 + Double(id) / 100, x: Double(id) * 50) }
        note(detector.advance(to: 3.6))
        XCTAssertEqual(seen, ["tap", "double_tap 2", "long_press 3"])
    }
}

final class TouchLibraryTests: XCTestCase {
    func testGesturesAreTriggers() throws {
        let sensing = LuaSensing(motion: nil, microphone: nil, started: 0)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(sensing: sensing))
        sensing.onEvent = { event in try? lua.send(event) }
        let changes = Counter()
        sensing.onTouchGesturesChange = { changes.add() }
        try lua.execute("""
            seen = {}
            trigger.on(function(event) seen[#seen + 1] = event.source .. " " .. event.fingers end)
            double = trigger.use("double_tap")
            trigger.use({"tap", fingers = 2})
            """)
        XCTAssertEqual(sensing.touchGestures, [LuaTouchGesture(.doubleTap), LuaTouchGesture(.tap, fingers: 2)])
        XCTAssertEqual(changes.count, 2)
        XCTAssertFalse(sensing.isListening, "there is nothing to touch")
        sensing.touched(LuaTouchGesture(.doubleTap))
        sensing.touched(LuaTouchGesture(.tap))
        sensing.touched(LuaTouchGesture(.tap, fingers: 2))
        try lua.execute("double:stop()")
        XCTAssertEqual(changes.count, 3)
        sensing.touched(LuaTouchGesture(.doubleTap))
        XCTAssertEqual(try lua.execute("return table.concat(seen, ', ')"), [.string("double_tap 1, tap 2")])
        sensing.stop()
        XCTAssertEqual(sensing.touchGestures, [])
        for (code, expected) in [
            "trigger.use({'tap', finger = 2})": "trigger.use: unknown argument 'finger'. Did you mean 'fingers'?",
            "trigger.use({'tap', fingers = 6})": "'fingers' must be from 1 to 5, not 6",
            "trigger.use({'tap', fingers = 1.5})": "trigger.use: 'fingers' must be a whole number, not 1.5",
        ] {
            XCTAssertThrowsError(try lua.execute(code, chunkName: "main")) {
                XCTAssertEqual(($0 as? LuaError)?.message, located("main:1: ", expected))
            }
        }
    }

    func testPicturesTellWhereTheyWereTouched() throws {
        let host = SilentHost()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: host))
        let result = try lua.execute("""
            seen = {}
            local function note(t)
              local w = t.widget
              seen[#seen + 1] = table.concat({w.type, t.id, t.phase, t.x, t.y, t.dx, t.dy, tostring(t.picture_x),
                                              tostring(t.picture_y), t.taps, t.elapsed, t.radius}, " ")
            end
            local live, still = ui.camera({on_touch = note}), ui.image({symbol = "star", on_touch = note})
            ui.show(ui.screen({live, still}))
            return live.id, still.id
            """)
        guard case .integer(let live) = result[0], case .integer(let still) = result[1] else { return XCTFail() }
        XCTAssertEqual(host.layers.first?.stacks.first?.first?.children.first?.has("on_touch"), true)
        let start = LuaTouch(id: 1, phase: .began, x: 30, y: 40, taps: 2, time: 1.5, radius: 20)
        try lua.send(.touch(start, on: Int(live), pictureX: 0.25, pictureY: 0.5))
        try lua.send(.touch(start, on: Int(still), pictureX: 0, pictureY: 1))
        try lua.send(.touch(LuaTouch(id: 1, phase: .moved, x: 35, y: 38), on: Int(live)))
        try lua.send(.touch(LuaTouch(id: 1, phase: .cancelled, x: 35, y: 38), on: Int(live)))
        try lua.send(.touch(start, on: 9999))
        XCTAssertEqual(try lua.execute("return table.concat(seen, '\\n')"), [.string("""
            camera 1 began 30 40 0 0 0.25 0.5 2 1.5 20
            image 1 began 30 40 0 0 0 1 2 1.5 20
            camera 1 moved 35 38 5 -2 nil nil 1 0.0 0
            camera 1 cancelled 35 38 0 0 nil nil 1 0.0 0
            """)])
    }

    /// Only the moves of one finger on one thing may replace each other.
    func testCoalescing() {
        func moved(_ id: Int, _ phase: LuaTouch.Phase = .moved) -> LuaTouch { LuaTouch(id: id, phase: phase, x: 0, y: 0) }
        let keys = [LuaInterfaceEvent.touch(moved(1)), .touch(moved(2)), .touch(moved(1), on: 1),
                    .touch(moved(2), on: 1), .touch(moved(1), on: 2)].map(\.coalescingKey)
        XCTAssertEqual(Set(keys.compactMap { $0 }).count, 5)
        XCTAssertNil(LuaInterfaceEvent.touch(moved(1, .ended), on: 1).coalescingKey)
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    var count: Int { lock.withLock { value } }
    func add() { lock.withLock { value += 1 } }
}

private final class SilentHost: LuaInterfaceHost, @unchecked Sendable {
    var layers: [LuaInterfaceLayer] = []
    func show(_ layers: [LuaInterfaceLayer]) { self.layers = layers }
    func present(_ dialog: LuaDialog) async -> LuaDialogResponse { LuaDialogResponse(button: 1) }
    func startTimer(id: Int, interval: TimeInterval, repeats: Bool) {}
    func cancelTimer(id: Int) {}
    func close() {}
}
