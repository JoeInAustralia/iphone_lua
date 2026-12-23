import Foundation
import XCTest
import LuaRuntime

/// Two homes that remember what scripts do to them.
final class FakeHomes: LuaHomeController, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: LuaHomeValue] = [
        "lamp.on": .bool(false), "lamp.brightness": .number(80),
        "strip.1.on": .bool(false), "strip.2.on": .bool(false),
        "lock.target": .number(1), "lock.current": .number(1),
        "sensor.temperature": .number(21.5), "sensor.contact": .number(0),
        "heater.active": .number(0), "heater.mode": .number(0),
        "dead.on": .bool(true),
    ]
    private var scenesRun: [String] = []
    var isAllowed = true
    /// Answers as the app does in the background.
    var isInBackground = false
    var delay: TimeInterval = 0

    func stored(_ id: String) -> LuaHomeValue? { withLock { values[id] } }
    var ran: [String] { withLock { scenesRun } }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    func authorize() async throws -> Bool { isAllowed }

    func homes() async throws -> [LuaHome] {
        guard isAllowed else { throw LuaServiceError("this app may not use HomeKit") }
        func on(_ id: String) -> LuaHomeCharacteristic { LuaHomeCharacteristic(id: id, name: "on", format: .bool) }
        let lamp = LuaHomeAccessory(id: "lamp", name: "Desk Lamp", room: "Study", manufacturer: "Acme", model: "L1", services: [
            LuaHomeService(id: "lamp.s", name: "Desk Lamp", type: "lightbulb", characteristics: [
                on("lamp.on"),
                LuaHomeCharacteristic(id: "lamp.brightness", name: "brightness", format: .int,
                                      minimum: 0, maximum: 100, step: 1, unit: "percent"),
            ]),
        ])
        let strip = LuaHomeAccessory(id: "strip", name: "Power Strip", room: "Study", services: [
            LuaHomeService(id: "strip.1", name: "Printer", type: "outlet", characteristics: [on("strip.1.on")]),
            LuaHomeService(id: "strip.2", name: "Screen", type: "outlet", characteristics: [on("strip.2.on")]),
        ])
        let door = LuaHomeAccessory(id: "lock", name: "Front Door", room: "Hall", services: [
            LuaHomeService(id: "lock.s", name: "Front Door", type: "lock", characteristics: [
                LuaHomeCharacteristic(id: "lock.current", name: "current_lock", format: .int, isWritable: false),
                LuaHomeCharacteristic(id: "lock.target", name: "target_lock", format: .int),
            ]),
        ])
        let sensor = LuaHomeAccessory(id: "sensor", name: "Window", room: "Hall", services: [
            LuaHomeService(id: "sensor.s", name: "Window", type: "contact_sensor", characteristics: [
                LuaHomeCharacteristic(id: "sensor.temperature", name: "temperature", format: .float, isWritable: false, unit: "celsius"),
                LuaHomeCharacteristic(id: "sensor.contact", name: "contact", format: .int, isWritable: false),
            ]),
        ])
        let heater = LuaHomeAccessory(id: "heater", name: "Heater", room: "Cabin", services: [
            LuaHomeService(id: "heater.s", name: "Heater", type: "heater_cooler", characteristics: [
                LuaHomeCharacteristic(id: "heater.active", name: "active", format: .int),
                LuaHomeCharacteristic(id: "heater.mode", name: "target_heater_cooler", format: .int, validValues: [0, 1]),
            ]),
        ])
        let dead = LuaHomeAccessory(id: "dead", name: "Old Lamp", room: "Cabin", isReachable: false, services: [
            LuaHomeService(id: "dead.s", name: "Old Lamp", type: "lightbulb", characteristics: [on("dead.on")]),
        ])
        return [
            LuaHome(id: "h1", name: "Home", isPrimary: true, rooms: ["Study", "Hall"], accessories: [lamp, strip, door, sensor],
                    scenes: [LuaHomeScene(id: "night", name: "Good Night"), LuaHomeScene(id: "broken", name: "Broken")]),
            LuaHome(id: "h2", name: "Lake", rooms: ["Cabin"], accessories: [heater, dead],
                    scenes: [LuaHomeScene(id: "lake-night", name: "Good Night")]),
        ]
    }

    private func reach(_ id: String) async throws {
        if delay > 0 { try await Task.sleep(nanoseconds: UInt64(delay * 1e9)) }
        if isInBackground { throw LuaServiceError("HomeKit only works while the app is open on screen") }
        if id.hasPrefix("dead") { throw LuaHomeDeviceError("the accessory is not reachable") }
    }

    func value(ofCharacteristic id: String) async throws -> LuaHomeValue? {
        try await reach(id)
        return stored(id)
    }

    func setValue(_ value: LuaHomeValue, ofCharacteristic id: String) async throws {
        try await reach(id)
        withLock { values[id] = value }
    }

    func runScene(id: String) async throws {
        try await reach(id)
        if id == "broken" { throw LuaHomeDeviceError("the scene failed") }
        withLock { scenesRun.append(id) }
    }
}

final class HomeKitLibraryTests: XCTestCase {
    private var homes: FakeHomes!
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        homes = FakeHomes()
        lua = try LuaInterpreter(configuration: LuaConfiguration(homes: homes))
    }

    private func assertError(_ code: String, contains text: String, line: UInt = #line) {
        XCTAssertThrowsError(try lua.execute(code, chunkName: "script"), line: line) { error in
            let message = (error as? LuaError)?.message ?? "\(error)"
            XCTAssertTrue(message.contains(text), message, line: line)
            XCTAssertTrue(message.hasPrefix("script:1:"), message, line: line)
        }
    }

    func testHomes() throws {
        XCTAssertEqual(try lua.execute("""
            local h = homekit.homes()
            return #h, h[1].name, h[1].primary, h[2].primary, table.concat(h[1].rooms, ","), table.concat(h[1].scenes, ","), homekit.authorize()
            """), [2, "Home", true, false, "Study,Hall", "Good Night,Broken", true])
    }

    func testAccessories() throws {
        XCTAssertEqual(try lua.execute("""
            local all = homekit.accessories()
            local a = all[1]
            return #all, a.name, a.room, a.home, a.type, a.reachable, a.manufacturer, a.model, #a.services, all[6].reachable
            """), [6, "Desk Lamp", "Study", "Home", "lightbulb", true, "Acme", "L1", 1, false])
        XCTAssertEqual(try lua.execute("""
            return #homekit.accessories{room = "study"}, #homekit.accessories{type = "lightbulb"},
                   #homekit.accessories{home = "Lake", type = "lightbulb"}, #homekit.accessories{room = "Attic"}
            """), [2, 2, 1, 0])
        assertError("homekit.accessories{rom = 'Study'}", contains: "no option 'rom'")
        assertError("homekit.accessories{room = 1}", contains: "option 'room' must be a string")
        assertError("homekit.accessories('Study')", contains: "table expected")
    }

    func testAccessoriesEncodeAsJSON() throws {
        XCTAssertEqual(try lua.execute("return json.decode(json.encode(homekit.find('Power Strip'))).services[2].name"),
                       ["Screen"])
    }

    func testReadAndWrite() throws {
        XCTAssertEqual(try lua.execute("""
            local lamp = homekit.find("desk lamp")
            local before = lamp:get("on")
            local ok = lamp:set("on", true)
            lamp:set("brightness", 40)
            return before, ok, lamp:get("on"), lamp:get("brightness"), math.type(lamp:get("brightness"))
            """), [false, true, true, 40, "integer"])
        XCTAssertEqual(homes.stored("lamp.on"), .bool(true))
        XCTAssertEqual(homes.stored("lamp.brightness"), .number(40))
        XCTAssertEqual(try lua.execute("return homekit.find('Window'):get('temperature')"), [21.5])
    }

    func testStates() throws {
        XCTAssertEqual(try lua.execute("""
            local door = homekit.find("Front Door")
            local was = door:get("current_lock")
            door:set("target_lock", "unlocked")
            return was, door:get("target_lock"), homekit.find("Window"):get("contact")
            """), ["locked", "unlocked", true])
        XCTAssertEqual(homes.stored("lock.target"), .number(0))
        assertError("homekit.find('Front Door'):set('target_lock', 'open')",
                    contains: "must be one of 'unlocked', 'locked', not 'open'")
        assertError("homekit.find('Front Door'):set('target_lock', 1)", contains: "must be one of")
        // Only what the accessory supports.
        assertError("homekit.find('Heater'):set('target_heater_cooler', 'cool')",
                    contains: "must be one of 'auto', 'heat', not 'cool'")
    }

    func testTurningOnAndOff() throws {
        XCTAssertEqual(try lua.execute("""
            local lamp, heater = homekit.find("Desk Lamp"), homekit.find("Heater")
            return lamp:turn_on(), lamp:toggle(), lamp:toggle(), heater:turn_on(), heater:get("active")
            """), [true, false, true, true, true])
        XCTAssertEqual(homes.stored("heater.active"), .number(1))
        XCTAssertEqual(try lua.execute("return homekit.find('Heater'):turn_off()"), [true])
        XCTAssertEqual(homes.stored("heater.active"), .number(0))
        assertError("homekit.find('Window'):turn_on()", contains: "'Window' cannot be turned on and off")
    }

    func testServices() throws {
        XCTAssertEqual(try lua.execute("""
            local screen = homekit.find("Screen")
            screen:turn_on()
            local strip = homekit.find("Power Strip")
            return screen.accessory, screen.type, screen.room, strip.services[1]:get("on"), strip.services[2]:get("on"), strip:get("on")
            """), ["Power Strip", "outlet", "Study", false, true, false])
        XCTAssertEqual(homes.stored("strip.1.on"), .bool(false))
    }

    func testCharacteristics() throws {
        XCTAssertEqual(try lua.execute("""
            local lamp = homekit.find("Desk Lamp")
            local c = lamp:characteristics()[2]
            local modes = homekit.find("Heater"):characteristics()[2].values
            return lamp:has("brightness"), lamp:has("hue"), c.name, c.min, c.max, c.step, c.unit, c.writable, table.concat(modes, ",")
            """), [true, false, "brightness", 0, 100, 1, "percent", true, "auto,heat"])
    }

    func testMistakesAreErrors() {
        assertError("homekit.find('Desk Lamp'):get('hue')", contains: "'Desk Lamp' has no 'hue' (it has: on, brightness)")
        assertError("homekit.find('Desk Lamp'):set('brightness', 150)", contains: "must be from 0 to 100, not 150")
        assertError("homekit.find('Desk Lamp'):set('brightness', '50')", contains: "must be a number, not '50'")
        assertError("homekit.find('Desk Lamp'):set('on', 1)", contains: "must be a boolean, not number")
        assertError("homekit.find('Desk Lamp'):set('on')", contains: "must be a boolean, not nil")
        assertError("homekit.find('Window'):set('temperature', 20)", contains: "cannot be changed")
        assertError("homekit.find('Desk Lamp').turn_on()", contains: "call it with a colon")
        assertError("homekit.find()", contains: "string expected, got no value")
    }

    func testNotFound() throws {
        XCTAssertEqual(try lua.execute("return homekit.find('Nothing')"), [nil, "no accessory named 'Nothing'"])
        XCTAssertEqual(try lua.execute("return homekit.find('Desk Lamp', 'Hall')"), [nil, "no accessory named 'Desk Lamp' in 'Hall'"])
        XCTAssertEqual(try lua.execute("return homekit.run_scene('Nothing')"), [nil, "no scene named 'Nothing'"])
    }

    func testUnreachableAccessoryDoesNotStopTheScript() throws {
        let failure: [LuaValue] = [nil, "the accessory is not reachable"]
        for call in ["get('on')", "set('on', true)", "turn_on()", "turn_off()", "toggle()"] {
            XCTAssertEqual(try lua.execute("return homekit.find('Old Lamp'):\(call)"), failure, call)
        }
    }

    func testScenes() throws {
        XCTAssertEqual(try lua.execute("return #homekit.scenes(), #homekit.scenes('Lake'), homekit.scenes()[1].home"), [3, 1, "Home"])
        XCTAssertEqual(try lua.execute("return homekit.run_scene('good night')"), [true])
        XCTAssertEqual(try lua.execute("return homekit.run_scene('Good Night', 'Lake')"), [true])
        XCTAssertEqual(homes.ran, ["night", "lake-night"])
        XCTAssertEqual(try lua.execute("return homekit.run_scene('Broken')"), [nil, "the scene failed"])
    }

    func testNoAccessStopsTheScript() throws {
        homes.isInBackground = true
        for call in ["get('on')", "set('on', true)", "turn_on()", "turn_off()", "toggle()"] {
            assertError("homekit.find('Desk Lamp'):\(call)", contains: "only works while the app is open")
        }
        assertError("homekit.run_scene('Good Night')", contains: "only works while the app is open")
        homes.isAllowed = false
        XCTAssertEqual(try lua.execute("return homekit.authorize()"), [false])
        for call in ["homes()", "accessories()", "find('x')", "scenes()", "run_scene('x')"] {
            assertError("homekit.\(call)", contains: "may not use HomeKit")
        }
        lua = try LuaInterpreter()
        assertError("homekit.homes()", contains: "HomeKit is not available here")
    }

    func testWorksWithoutOtherLibraries() throws {
        lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: [.homekit], homes: homes))
        XCTAssertEqual(try lua.execute("return homekit.find('Desk Lamp'):turn_on()"), [true])
    }

    func testTimeLimitEndsTheWait() throws {
        homes.delay = 30
        lua = try LuaInterpreter(configuration: LuaConfiguration(timeLimit: 0.3, homes: homes))
        let start = Date()
        XCTAssertThrowsError(try lua.execute("pcall(function() homekit.find('Desk Lamp'):get('on') end)")) { error in
            XCTAssertEqual((error as? LuaError)?.kind, .timeLimit)
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }
}
