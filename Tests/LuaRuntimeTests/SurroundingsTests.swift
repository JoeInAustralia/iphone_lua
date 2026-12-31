import Foundation
import XCTest
@testable import LuaRuntime

/// Sensors that say what tests tell them to.
final class FakeSurroundings: LuaSurroundingsSource, @unchecked Sendable {
    private let lock = NSLock()
    private var handlers: [LuaSurroundingsSensor: @Sendable (LuaSurroundingsReading) -> Void] = [:]
    private var _log: [String] = []
    /// Sent as soon as the sensor is switched on.
    var first: [LuaSurroundingsSensor: LuaSurroundingsReading] = [:]
    var missing: Set<LuaSurroundingsSensor> = []
    var refusal: String?
    var failure: String?

    var log: [String] { lock.withLock { _log } }
    func isOn(_ sensor: LuaSurroundingsSensor) -> Bool { lock.withLock { handlers[sensor] != nil } }

    func isAvailable(_ sensor: LuaSurroundingsSensor) -> Bool { !missing.contains(sensor) }
    func authorize(_ sensor: LuaSurroundingsSensor) async throws {
        if let refusal { throw LuaServiceError(refusal, .permissionDenied) }
    }
    func start(_ sensor: LuaSurroundingsSensor, handler: @escaping @Sendable (LuaSurroundingsReading) -> Void) throws {
        if let failure { throw LuaServiceError(failure, .failed) }
        lock.withLock {
            handlers[sensor] = handler
            _log.append("+\(sensor.rawValue)")
        }
        if let reading = first[sensor] { DispatchQueue.global().async { handler(reading) } }
    }
    func stop(_ sensor: LuaSurroundingsSensor) {
        lock.withLock {
            handlers[sensor] = nil
            _log.append("-\(sensor.rawValue)")
        }
    }
    func send(_ reading: LuaSurroundingsReading) { lock.withLock { handlers[reading.sensor] }?(reading) }
}

private struct UnseenCanvas: LuaCanvasHost {
    func openCanvas(_ options: LuaCanvasOptions) async -> LuaCanvasSize { LuaCanvasSize(width: 390, height: 760, scale: 2) }
    func presentFrame(_ frame: LuaCanvasFrame) {}
    func closeCanvas() {}
}

final class HeadGestureTests: XCTestCase {
    /// 25 samples a second, as AirPods send.
    private func found(_ seconds: Double, pitch: (Double) -> Double = { _ in 0 },
                       yaw: (Double) -> Double = { _ in 0 }) -> [SurroundingsTrigger] {
        var detector = HeadGestureDetector()
        return stride(from: 0, to: seconds, by: 0.04).compactMap {
            detector.process(pitch: pitch($0), yaw: remainder(yaw($0), 360), at: 100 + $0)
        }
    }

    /// Swings `count` times there and back between 1 and 1 + count * period.
    private func swing(_ degrees: Double, _ count: Double, period: Double) -> (Double) -> Double {
        { t in t < 1 || t > 1 + count * period ? 0 : degrees * (1 - cos(2 * .pi * (t - 1) / period)) / 2 }
    }

    func testNodding() {
        XCTAssertEqual(found(4, pitch: swing(-18, 2, period: 0.6)), [.nod])
        XCTAssertEqual(found(4, pitch: swing(12, 3, period: 0.5)), [.nod])
        // With the head turning a little meanwhile.
        XCTAssertEqual(found(4, pitch: swing(-18, 2, period: 0.6), yaw: swing(5, 2, period: 0.7)), [.nod])
    }

    func testShaking() {
        XCTAssertEqual(found(4, yaw: swing(30, 2, period: 0.6)), [.headShake])
        XCTAssertEqual(found(4, pitch: swing(8, 2, period: 0.6), yaw: swing(30, 2, period: 0.6)), [.headShake])
        // Across the angle where the numbers jump.
        XCTAssertEqual(found(4, yaw: { t in 170 + self.swing(30, 2, period: 0.6)(t) }), [.headShake])
    }

    func testOtherMovements() {
        // Looks at the phone and up again.
        XCTAssertEqual(found(6, pitch: swing(-40, 1, period: 2)), [])
        XCTAssertEqual(found(6, pitch: swing(-40, 1, period: 0.8)), [])
        // Looks left and right, slowly.
        XCTAssertEqual(found(9, yaw: swing(80, 2, period: 3)), [])
        // Walks.
        XCTAssertEqual(found(6, pitch: swing(4, 8, period: 0.55)), [])
        // Turns around.
        XCTAssertEqual(found(6, yaw: { 200 * $0 }), [])
    }

    func testTwoGestures() {
        let nod = swing(-18, 2, period: 0.6)
        XCTAssertEqual(found(8, pitch: { nod($0) + nod($0 - 3.5) }), [.nod, .nod])
    }
}

final class SurroundingsTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("surroundings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func make(_ source: FakeSurroundings?, isOnScreen: Bool = true) throws -> (LuaInterpreter, LuaSensing) {
        let sensing = LuaSensing(motion: nil, microphone: nil, surroundings: source, started: 0)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(
            timeLimit: 20, fileAccess: [LuaFileAccess(directory)], sensing: sensing))
        if isOnScreen { sensing.onEvent = { event in try? lua.send(event) } }
        return (lua, sensing)
    }

    private func message(_ lua: LuaInterpreter, _ code: String) -> String {
        do {
            return try outcome(lua, code)
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    /// Runs code until it returns true.
    private func wait(_ lua: LuaInterpreter, until code: String, line: UInt = #line) throws {
        for _ in 0..<500 {
            if try lua.execute("return " + code).first == .boolean(true) { return }
            usleep(10_000)
        }
        XCTFail("never \(code)", line: line)
    }

    func testReadsEverySensor() throws {
        let source = FakeSurroundings()
        source.first = [.compass: .compass(magnetic: 351.52, north: 3.02, accuracy: 10),
                        .pressure: .pressure(1013.2512),
                        .battery: .battery(level: 80.4, state: .charging, isLowPower: true),
                        .proximity: .proximity(isNear: true),
                        .activity: .activity(.cycling, confidence: .medium),
                        .head: .head(pitch: -5, roll: 1.234, yaw: 90)]
        let (lua, sensing) = try make(source)
        XCTAssertEqual(try lua.execute("""
            local c, p, h = sensors.read("compass"), sensors.read("pressure"), sensors.read("height")
            assert(c.heading == 3 and c.magnetic == 351.5 and c.north == "true" and c.accuracy == 10 and c.elapsed > 0)
            assert(p.pressure == 1013.251 and p.height == nil)
            assert(h.height == 0 and h.pressure == nil)
            local b, n = sensors.read("battery"), sensors.read("proximity")
            assert(b.level == 80 and b.state == "charging" and b.low_power == true)
            assert(n.near == true)
            local a, d = sensors.read("activity"), sensors.read("head")
            assert(a.activity == "cycling" and a.confidence == "medium")
            assert(d.pitch == -5 and d.roll == 1.23 and d.yaw == 0)
            return sensors.is_available("head")
            """), [.boolean(true)])
        XCTAssertFalse(sensing.isListening)
        // Asking again does not switch them off and on.
        _ = try lua.execute("for i = 1, 3 do sensors.read('proximity') sensors.read('pressure') end")
        XCTAssertEqual(source.log, ["+compass", "+pressure", "+battery", "+proximity", "+activity", "+head"])
        sensing.stop()
        XCTAssertFalse(LuaSurroundingsSensor.allCases.contains(where: source.isOn))
    }

    func testHeadingsAreFrom0Up() throws {
        let source = FakeSurroundings()
        let (lua, _) = try make(source)
        try lua.execute("seen = {} sensors.watch({'compass', on_event = function(r) seen[#seen + 1] = r.heading .. r.north end, rate = 100})")
        for angle in [359.97, -10, 720] {
            source.send(.compass(magnetic: angle, north: nil, accuracy: 180))
            usleep(20_000)
        }
        XCTAssertEqual(try lua.execute("return table.concat(seen, ' ')"),
                       [.string("0magnetic 350magnetic 0magnetic")])
    }

    func testHeight() throws {
        let source = FakeSurroundings()
        source.first = [.pressure: .pressure(1000)]
        let (lua, _) = try make(source)
        try lua.execute("""
            assert(sensors.read("height").height == 0)
            sensors.watch({"height", on_event = function(r) height = r.height end, rate = 100})
            """)
        try wait(lua, until: "height ~= nil")
        usleep(20_000)
        // About 8.4 meters a hectopascal at 1000 hPa.
        source.send(.pressure(998.8))
        guard case .number(let height)? = try lua.execute("return height").first else { return XCTFail("no height") }
        XCTAssertEqual(height, 10.1, accuracy: 0.1)
        XCTAssertEqual(SurroundingsService.height(from: 1013.25, to: 898.75), 1000, accuracy: 1)
        XCTAssertLessThan(SurroundingsService.height(from: 1000, to: 1001), -8)
    }

    func testWatchingWhatChanges() throws {
        let source = FakeSurroundings()
        source.first = [.proximity: .proximity(isNear: false)]
        let (lua, sensing) = try make(source)
        try lua.execute("""
            seen, late = "", ""
            a = sensors.watch({"proximity", on_event = function(r) seen = seen .. (r.near and "1" or "0") end})
            """)
        try wait(lua, until: "seen == '0'")
        // One who begins later is told how it is.
        try lua.execute("b = sensors.watch({'proximity', on_event = function(r) late = late .. (r.near and '1' or '0') end})")
        try wait(lua, until: "late == '0'")
        for near in [false, true, true, false] { source.send(.proximity(isNear: near)) }
        XCTAssertEqual(try lua.execute("return seen, late"), [.string("010"), .string("010")])
        XCTAssertTrue(sensing.isListening)
        try lua.execute("a:stop() b:stop() b:stop()")
        XCTAssertFalse(sensing.isListening)
        XCTAssertTrue(source.isOn(.proximity), "stays on for a moment")
        for _ in 0..<500 where source.isOn(.proximity) { usleep(10_000) }
        XCTAssertFalse(source.isOn(.proximity))
    }

    /// The app delivers nothing until the script's last line has run.
    func testTheFirstReadingIsNotLost() throws {
        let source = FakeSurroundings()
        source.first = [.battery: .battery(level: 80, state: .full, isLowPower: false)]
        let (lua, sensing) = try make(source, isOnScreen: false)
        sensing.onEvent = { _ in }
        try lua.execute("sensors.watch({'battery', on_event = function(r) level = r.level end})")
        usleep(100_000)
        sensing.onEvent = { event in try? lua.send(event) }
        source.send(.battery(level: 80, state: .full, isLowPower: false))
        XCTAssertEqual(try lua.execute("return level"), [.nil])
        sensing.eventsStarted()
        XCTAssertEqual(try lua.execute("return level"), [.integer(80)])
    }

    func testWatchingSlowerThanTheSensor() throws {
        let source = FakeSurroundings()
        let (lua, _) = try make(source)
        try lua.execute("n = 0 sensors.watch({'head', on_event = function() n = n + 1 end, rate = 5})")
        let end = Date(timeIntervalSinceNow: 1)
        while Date() < end {
            source.send(.head(pitch: 0, roll: 0, yaw: 0))
            usleep(10_000)
        }
        guard case .integer(let count)? = try lua.execute("return n").first else { return XCTFail("no count") }
        XCTAssertTrue((4...7).contains(count), "\(count)")
    }

    func testTriggers() throws {
        let source = FakeSurroundings()
        let (lua, sensing) = try make(source)
        try lua.execute("""
            seen = {}
            for _, name in ipairs{"covered", "uncovered", "plugged_in", "unplugged"} do
              sensors.on({name, on_event = function(e) assert(e.elapsed > 0) seen[#seen + 1] = name end})
            end
            sensors.on({"activity", on_event = function(e) seen[#seen + 1] = e.activity end})
            sensors.on({"activity", on_event = function(e) seen[#seen + 1] = "drive!" end, activity = "driving"})
            trigger.on(function(e) seen[#seen + 1] = e.source end)
            trigger.use("nod")
            """)
        XCTAssertTrue(sensing.isListening)
        func seen(_ readings: [LuaSurroundingsReading]) throws -> LuaValue? {
            readings.forEach(source.send)
            return try lua.execute("table.sort(seen) local s = table.concat(seen, ' ') seen = {} return s").first
        }
        // How it is at first is no news.
        XCTAssertEqual(try seen([.proximity(isNear: true), .battery(level: 50, state: .charging, isLowPower: false),
                                 .activity(.walking, confidence: .low)]), .string(""))
        XCTAssertEqual(try seen([.proximity(isNear: false)]), .string("uncovered"))
        XCTAssertEqual(try seen([.proximity(isNear: false), .proximity(isNear: true)]), .string("covered"))
        XCTAssertEqual(try seen([.battery(level: 100, state: .full, isLowPower: false)]), .string(""))
        XCTAssertEqual(try seen([.battery(level: 100, state: .unplugged, isLowPower: false)]), .string("unplugged"))
        XCTAssertEqual(try seen([.battery(level: 99, state: .charging, isLowPower: false)]), .string("plugged_in"))
        XCTAssertEqual(try seen([.activity(.walking, confidence: .high), .activity(.unknown, confidence: .high),
                                 .activity(.running, confidence: .low), .activity(.walking, confidence: .high)]), .string(""))
        XCTAssertEqual(try seen([.activity(.still, confidence: .medium)]), .string("still"))
        XCTAssertEqual(try seen([.activity(.driving, confidence: .high), .activity(.driving, confidence: .medium)]),
                       .string("drive! driving"))
        for i in 0..<60 {
            source.send(.head(pitch: 15 * sin(Double(i) / 4), roll: 0, yaw: 0))
            usleep(10_000)
        }
        XCTAssertEqual(try seen([]), .string("nod"))
        sensing.stop()
        XCTAssertFalse(sensing.isListening)
        XCTAssertFalse(source.isOn(.head))
    }

    func testWaitingForATrigger() throws {
        let source = FakeSurroundings()
        source.first = [.battery: .battery(level: nil, state: .unplugged, isLowPower: false)]
        let (lua, sensing) = try make(source)
        XCTAssertEqual(try lua.execute("return sensors.wait_for({'plugged_in', timeout = 0.2}), sensors.read('battery').level"),
                       [.nil, .nil])
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
            source.send(.battery(level: 5, state: .charging, isLowPower: true))
        }
        XCTAssertEqual(try lua.execute("return sensors.wait_for({'plugged_in', timeout = 10}).elapsed > 0"), [.boolean(true)])
        XCTAssertFalse(sensing.isListening)
    }

    func testRecording() throws {
        let source = FakeSurroundings()
        let (lua, _) = try make(source)
        let timer = DispatchSource.makeTimerSource()
        timer.schedule(deadline: .now(), repeating: .milliseconds(5))
        timer.setEventHandler { source.send(.compass(magnetic: 10, north: 21.5, accuracy: 5)) }
        timer.resume()
        defer { timer.cancel() }
        try lua.execute("""
            local list = sensors.record({"compass", seconds = 0.5, rate = 20, save = "turn.csv"})
            assert(#list >= 9 and #list <= 12, #list)
            assert(list[1].time == 0 and list[#list].time > 0.4)
            """)
        let text = try String(contentsOf: directory.appendingPathComponent("turn.csv"), encoding: .utf8)
        XCTAssertTrue(text.hasPrefix("time,heading,accuracy\n0"), text)
        XCTAssertTrue(text.contains(",21.5,5"), text)
    }

    func testScriptsOutOfSight() throws {
        let source = FakeSurroundings()
        source.first = [.battery: .battery(level: 80, state: .full, isLowPower: false), .pressure: .pressure(1000),
                        .activity: .activity(.still, confidence: .high)]
        let (lua, _) = try make(source, isOnScreen: false)
        XCTAssertEqual(try lua.execute("""
            return sensors.read("battery").level, sensors.read("pressure").pressure, sensors.read("activity").activity,
              sensors.is_available("battery"), sensors.is_available("compass")
            """), [.integer(80), .integer(1000), .string("still"), .boolean(true), .boolean(false)])
        for (code, expected) in [
            "sensors.read('compass')": "the sensor 'compass' only works in a script on screen [unavailable]",
            "sensors.watch({'battery', on_event = print})": "sensors.watch only works in a script on screen; use sensors.read here [unavailable]",
            "sensors.on({'nod', on_event = print})": "the trigger 'nod' only works in a script on screen [unavailable]",
        ] {
            XCTAssertEqual(message(lua, code), located("main:1: ", expected))
        }
    }

    func testErrors() throws {
        let source = FakeSurroundings()
        source.missing = [.proximity]
        let (lua, sensing) = try make(source)
        for (code, expected) in [
            "sensors.read('proximity')": "this device cannot measure 'proximity' [unsupported]",
            "sensors.on({'covered', on_event = print})": "this device cannot notice 'covered' [unsupported]",
            "sensors.graph('battery')": "sensors.graph cannot be used with 'battery', which only changes now and then; use sensors.watch",
            "sensors.record({'activity'})": "sensors.record cannot be used with 'activity', which only changes now and then; use sensors.watch",
            "sensors.on({'activity', on_event = print, activity = 'flying'})": "there is no activity 'flying' (use still, walking, running, cycling, driving)",
            "sensors.on({'nod', on_event = print, activity = 'still'})": "'activity' does not go with \"nod\"",
            "trigger.use({'nod', every = 5})": "'every' does not go with \"nod\"",
            "trigger.use({'activity', activity = 'flying'})": "there is no activity 'flying' (use still, walking, running, cycling, driving)",
        ] {
            XCTAssertEqual(message(lua, "\n" + code), located("main:2: ", expected), code)
        }
        XCTAssertEqual(try lua.execute("return sensors.is_available('proximity')"), [.boolean(false)])
        source.failure = "broken"
        XCTAssertEqual(message(lua, "sensors.watch({'compass', on_event = print})"), "broken [failed]")
        source.failure = nil
        source.refusal = "not allowed"
        XCTAssertEqual(message(lua, "sensors.read('pressure')"), "not allowed [permission_denied]")
        XCTAssertFalse(sensing.isListening)
        let (bare, _) = try make(nil)
        XCTAssertEqual(message(bare, "sensors.read('battery')"), "the sensors are not available here [unavailable]")
        XCTAssertEqual(try bare.execute("return sensors.is_available('battery')"), [.boolean(false)])
    }

    /// The graphs, and Examples/explorer.lua, draw without errors before and
    /// after the first readings.
    func testDrawing() throws {
        let example = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/explorer.lua")
        for code in ["sensors.graph('compass')", "sensors.graph('pressure')", "sensors.graph('height')", "sensors.graph('head')",
                     try String(contentsOf: example, encoding: .utf8)] {
            let source = FakeSurroundings()
            let sensing = LuaSensing(motion: nil, microphone: nil, surroundings: source, started: 0)
            let box = RendererBox()
            let lua = try LuaInterpreter(configuration: LuaConfiguration(
                timeLimit: 20, graphics: { box.renderer }, canvas: UnseenCanvas(), sensing: sensing))
            sensing.onEvent = { event in
                do { try lua.send(event) } catch { XCTFail("\(error)") }
            }
            try lua.execute("haptics = {is_available = function() return false end}")
            try lua.execute(code, chunkName: "main")
            XCTAssertTrue(sensing.isListening)
            try lua.send(.frame(time: 0))
            for i in 0..<3 {
                source.send(.compass(magnetic: 350 + Double(i), north: nil, accuracy: 10))
                source.send(.pressure(1013.25 - Double(i) / 10))
                source.send(.battery(level: 80, state: .charging, isLowPower: false))
                source.send(.activity(.walking, confidence: .high))
                source.send(.proximity(isNear: i == 1))
                source.send(.head(pitch: 1, roll: 2, yaw: 3))
                usleep(40_000)
                try lua.send(.frame(time: Double(i + 1) / 10))
            }
            XCTAssertGreaterThan(box.renderer.batches, 3)
            sensing.stop()
        }
    }

    func testNoAirPods() throws {
        let (lua, _) = try make(FakeSurroundings())
        XCTAssertEqual(message(lua, "sensors.read('head')"),
                       "no reading from 'head'; wear AirPods that can follow your head, connected to this device [unavailable]")
    }
}
