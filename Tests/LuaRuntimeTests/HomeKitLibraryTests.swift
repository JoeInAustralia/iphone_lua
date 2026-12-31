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
    private var watchers: [UUID: (id: String, handler: @Sendable (LuaHomeValue) -> Void)] = [:]
    /// Called while a watch starts, once its first value is known.
    var whileStarting: (@Sendable () -> Void)?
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
        guard isAllowed else { throw LuaServiceError("this app may not use HomeKit", .permissionDenied) }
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
        let remote = LuaHomeAccessory(id: "remote", name: "Remote", room: "Cabin", services: (1...2).map { i in
            LuaHomeService(id: "remote.\(i)", name: "Button \(i)", type: "button", characteristics: [
                LuaHomeCharacteristic(id: "remote.\(i).press", name: "button_press", format: .int, isWritable: false,
                                      validValues: [0, 1, 2]),
                LuaHomeCharacteristic(id: "remote.\(i).label", name: "label_index", format: .int, isWritable: false,
                                      isWatchable: false),
            ])
        })
        return [
            LuaHome(id: "h1", name: "Home", isPrimary: true, rooms: ["Study", "Hall"], accessories: [lamp, strip, door, sensor],
                    scenes: [LuaHomeScene(id: "night", name: "Good Night"), LuaHomeScene(id: "broken", name: "Broken")]),
            LuaHome(id: "h2", name: "Lake", rooms: ["Cabin"], accessories: [heater, dead, remote],
                    scenes: [LuaHomeScene(id: "lake-night", name: "Good Night")]),
        ]
    }

    private func reach(_ id: String) async throws {
        if delay > 0 { try await Task.sleep(nanoseconds: UInt64(delay * 1e9)) }
        if isInBackground { throw LuaServiceError("HomeKit only works while the app is open on screen", .unavailable) }
        if id.hasPrefix("dead") { throw LuaServiceError("the accessory is not reachable", .failed) }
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
        if id == "broken" { throw LuaServiceError("the scene failed", .failed) }
        withLock { scenesRun.append(id) }
    }

    var watched: [String] { withLock { watchers.values.map(\.id).sorted() } }

    func watch(characteristic id: String,
               handler: @escaping @Sendable (LuaHomeValue) -> Void) async throws -> LuaHomeWatch {
        if isInBackground { throw LuaServiceError("HomeKit only works while the app is open on screen", .unavailable) }
        if delay > 0 { try await Task.sleep(nanoseconds: UInt64(delay * 1e9)) }
        let token = UUID()
        let value = withLock {
            watchers[token] = (id, handler)
            return id.hasPrefix("dead") || id.hasPrefix("remote") ? nil : values[id]
        }
        whileStarting?()
        return LuaHomeWatch(value: value) { [weak self] in
            self?.withLock { _ = self?.watchers.removeValue(forKey: token) }
        }
    }

    /// Something in the home changes a value, or reports it again.
    func report(_ id: String, _ value: LuaHomeValue) {
        let handlers = withLock {
            values[id] = value
            return watchers.values.filter { $0.id == id }.map(\.handler)
        }
        handlers.forEach { $0(value) }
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
            """), [7, "Desk Lamp", "Study", "Home", "lightbulb", true, "Acme", "L1", 1, false])
        XCTAssertEqual(try lua.execute("""
            return #homekit.accessories({room = "study"}), #homekit.accessories({type = "lightbulb"}),
                   #homekit.accessories({home = "Lake", type = "lightbulb"}), #homekit.accessories({room = "Attic"})
            """), [2, 2, 1, 0])
        assertError("homekit.accessories({rom = 'Study'})", contains: "unknown argument 'rom'")
        assertError("homekit.accessories({room = {}})", contains: "'room' must be a string")
        assertError("homekit.accessories('Study')", contains: "takes its values by name")
    }

    func testAccessoriesEncodeAsJSON() throws {
        XCTAssertEqual(try lua.execute("return json.decode(json.encode(homekit.find('Power Strip'))).services[2].name"),
                       ["Screen"])
    }

    func testReadAndWrite() throws {
        XCTAssertEqual(try lua.execute("""
            local lamp = homekit.find("desk lamp")
            local before = lamp:get("on")
            local ok = lamp:set({on = true})
            lamp:set({brightness = 40})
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
            door:set({target_lock = "unlocked"})
            return was, door:get("target_lock"), homekit.find("Window"):get("contact")
            """), ["locked", "unlocked", true])
        XCTAssertEqual(homes.stored("lock.target"), .number(0))
        assertError("homekit.find('Front Door'):set({target_lock = 'open'})",
                    contains: "must be one of 'unlocked', 'locked', not 'open'")
        assertError("homekit.find('Front Door'):set({target_lock = 1})", contains: "must be one of")
        // Only what the accessory supports.
        assertError("homekit.find('Heater'):set({target_heater_cooler = 'cool'})",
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
        assertError("homekit.find('Desk Lamp'):set({brightness = 150})", contains: "must be from 0 to 100, not 150")
        assertError("homekit.find('Desk Lamp'):set({brightness = '50'})", contains: "must be a number, not '50'")
        assertError("homekit.find('Desk Lamp'):set({on = 1})", contains: "must be a boolean, not number")
        assertError("homekit.find('Desk Lamp'):set('on')", contains: "accessory:set({on = ...})")
        assertError("homekit.find('Window'):set({temperature = 20})", contains: "cannot be changed")
        assertError("homekit.find('Desk Lamp').turn_on()", contains: "call it with a colon")
        assertError("homekit.find()", contains: "'name' is missing")
    }

    func testNotFound() throws {
        XCTAssertEqual(try lua.execute("return homekit.find('Nothing')"), [nil])
        XCTAssertEqual(try lua.execute("return homekit.find({'Desk Lamp', room = 'Hall'})"), [nil])
        XCTAssertEqual(try lua.execute("return homekit.run_scene('Nothing')"), [nil, "no scene named 'Nothing'", "not_found"])
    }

    func testUnreachableAccessoryDoesNotStopTheScript() throws {
        let failure: [LuaValue] = [nil, "the accessory is not reachable", "failed"]
        for call in ["get('on')", "set({on = true})", "turn_on()", "turn_off()", "toggle()"] {
            XCTAssertEqual(try lua.execute("return homekit.find('Old Lamp'):\(call)"), failure, call)
        }
    }

    func testScenes() throws {
        XCTAssertEqual(try lua.execute("return #homekit.scenes(), #homekit.scenes({home = 'Lake'}), homekit.scenes()[1].home"), [3, 1, "Home"])
        XCTAssertEqual(try lua.execute("return homekit.run_scene('good night')"), [true])
        XCTAssertEqual(try lua.execute("return homekit.run_scene({'Good Night', home = 'Lake'})"), [true])
        XCTAssertEqual(homes.ran, ["night", "lake-night"])
        XCTAssertEqual(try lua.execute("return homekit.run_scene('Broken')"), [nil, "the scene failed", "failed"])
    }

    func testNoAccess() throws {
        homes.isInBackground = true
        for call in ["get('on')", "set({on = true})", "turn_on()", "turn_off()", "toggle()"] {
            assertFailure(lua, "homekit.find('Desk Lamp'):\(call)", .unavailable, contains: "only works while the app is open")
        }
        assertFailure(lua, "homekit.run_scene('Good Night')", .unavailable, contains: "only works while the app is open")
        homes.isAllowed = false
        XCTAssertEqual(try lua.execute("return homekit.authorize()"), [false])
        for call in ["homes()", "accessories()", "find('x')", "scenes()", "run_scene('x')"] {
            assertFailure(lua, "homekit.\(call)", .permissionDenied, contains: "may not use HomeKit")
        }
        lua = try LuaInterpreter()
        assertFailure(lua, "homekit.homes()", .unavailable, contains: "HomeKit is not available here")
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

/// Changes of accessories, for `accessory:on_change` and the trigger "homekit".
final class HomeKitChangeTests: XCTestCase {
    /// Keeps events until the test passes them on, as the app does.
    private final class Events: @unchecked Sendable {
        private let lock = NSLock()
        private var waiting: [LuaInterfaceEvent] = []

        func add(_ event: LuaInterfaceEvent) { lock.withLock { waiting.append(event) } }

        func take() -> [LuaInterfaceEvent] {
            lock.withLock {
                defer { waiting = [] }
                return waiting
            }
        }
    }

    private var homes: FakeHomes!
    private var sensing: LuaSensing!
    private var events: Events!
    private var lua: LuaInterpreter!

    override func setUpWithError() throws { try make() }

    private func make(libraries: LuaLibraries = .all, timeLimit: TimeInterval = 20) throws {
        homes = FakeHomes()
        sensing = LuaSensing(motion: nil, microphone: nil)
        let events = Events()
        self.events = events
        sensing.onEvent = { events.add($0) }
        lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: libraries, timeLimit: timeLimit,
                                                                 homes: homes, sensing: sensing))
    }

    /// What the script noted in `seen` since the last time.
    private func seen() throws -> LuaValue? {
        for event in events.take() { try lua.send(event) }
        return try lua.execute("local s = table.concat(seen, ' ') seen = {} return s").first
    }

    private let note = """
        seen = {}
        function note(e) seen[#seen + 1] = tostring(e.previous) .. ">" .. tostring(e.value) end

        """

    private func message(_ code: String) -> String {
        do {
            return try outcome(lua, code)
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    func testTellsWhatChanged() throws {
        try lua.execute("""
            homekit.find("Window"):on_change({"contact", on_event = function(e) event = e end})
            """)
        XCTAssertTrue(sensing.isListening)
        homes.report("sensor.contact", .number(1))
        for event in events.take() { try lua.send(event) }
        XCTAssertEqual(try lua.execute("""
            return event.accessory.name, event.accessory.room, event.name, event.value, event.previous, event.elapsed >= 0
            """), ["Window", "Hall", "contact", false, true, true])
    }

    func testKindsOfValues() throws {
        try lua.execute(note + """
            homekit.find("Desk Lamp"):on_change({"on", on_event = note})
            homekit.find("Desk Lamp"):on_change({"brightness", on_event = note})
            homekit.find("Window"):on_change({"temperature", on_event = note})
            homekit.find("Front Door"):on_change({"current_lock", on_event = note})
            """)
        homes.report("lamp.on", .bool(true))
        homes.report("lamp.brightness", .number(30))
        homes.report("sensor.temperature", .number(22.5))
        homes.report("lock.current", .number(2))
        XCTAssertEqual(try seen(), "false>true 80>30 21.5>22.5 locked>jammed")
    }

    func testTheSameValueAgainIsNoChange() throws {
        try lua.execute(note + "listener = homekit.find('Desk Lamp'):on_change({'on', on_event = note})")
        homes.report("lamp.on", .bool(false))
        homes.report("lamp.on", .bool(true))
        homes.report("lamp.on", .bool(true))
        XCTAssertEqual(try seen(), "false>true")
        try lua.execute("listener:stop() listener:stop()")
        XCTAssertEqual(homes.watched, [])
        XCTAssertFalse(sensing.isListening)
    }

    /// The script's own changes are not reported, but what follows is
    /// compared with them.
    func testOwnChanges() throws {
        try lua.execute(note + """
            lamp = homekit.find("Desk Lamp")
            lamp:on_change({"on", on_event = note})
            homekit.find("Window"):on_change({"contact", on_event = note})
            lamp:turn_on()
            """)
        homes.report("lamp.on", .bool(true))
        XCTAssertEqual(try seen(), "")
        homes.report("lamp.on", .bool(false))
        XCTAssertEqual(try seen(), "true>false")
        // A scene may have turned it on without a word.
        try lua.execute("homekit.run_scene('Good Night')")
        homes.report("lamp.on", .bool(false))
        homes.report("sensor.contact", .number(0))
        XCTAssertEqual(try seen(), "nil>false")
    }

    func testAFailedChangeLeavesTheValueUnknown() throws {
        try lua.execute(note + "old = homekit.find('Old Lamp') old:on_change({'on', on_event = note}) old:set({on = false})")
        homes.report("dead.on", .bool(false))
        XCTAssertEqual(try seen(), "nil>false")
    }

    func testEveryPressOfAButtonCounts() throws {
        try lua.execute(note + """
            for i, button in ipairs(homekit.find("Remote").services) do
              button:on_change({"button_press", on_event = function(e) seen[#seen + 1] = i .. e.value .. tostring(e.previous) end})
            end
            """)
        homes.report("remote.1.press", .number(0))
        homes.report("remote.1.press", .number(0))
        homes.report("remote.2.press", .number(2))
        XCTAssertEqual(try seen(), "1singlenil 1singlenil 2longnil")
    }

    func testOnlyTheValueAskedFor() throws {
        try lua.execute(note + """
            homekit.find("Window"):on_change({"contact", on_event = note, value = false})
            homekit.find("Front Door"):on_change({"current_lock", on_event = note, value = "unlocked"})
            """)
        homes.report("sensor.contact", .number(1))
        homes.report("sensor.contact", .number(0))
        homes.report("lock.current", .number(0))
        homes.report("lock.current", .number(1))
        XCTAssertEqual(try seen(), "true>false locked>unlocked")
    }

    /// A change that comes while the watch starts is not lost.
    func testChangeWhileStarting() throws {
        let homes = homes!
        homes.whileStarting = { homes.report("lamp.on", .bool(true)) }
        try lua.execute(note + "homekit.find('Desk Lamp'):on_change({'on', on_event = note})")
        XCTAssertEqual(try seen(), "false>true")
    }

    func testEndingTheScriptEndsTheWatches() throws {
        try lua.execute("""
            homekit.find("Desk Lamp"):on_change({"on", on_event = print})
            homekit.find("Window"):on_change({"contact", on_event = print})
            """)
        XCTAssertEqual(homes.watched, ["lamp.on", "sensor.contact"])
        sensing.stop()
        XCTAssertEqual(homes.watched, [])
        XCTAssertFalse(sensing.isListening)
    }

    func testStoppingWhileAWatchStarts() throws {
        try make(timeLimit: 0.3)
        homes.delay = 30
        XCTAssertThrowsError(try lua.execute("homekit.find('Desk Lamp'):on_change({'on', on_event = print})")) { error in
            XCTAssertEqual((error as? LuaError)?.kind, .timeLimit)
        }
        XCTAssertFalse(sensing.isListening)
    }

    func testAsATrigger() throws {
        try lua.execute(note + """
            trigger.on(function(e) seen[#seen + 1] = e.source .. ":" .. e.accessory.name .. ":" .. tostring(e.value) end)
            door = trigger.use({"homekit", accessory = "window", room = "Hall", name = "contact", value = false})
            trigger.use({"homekit", accessory = homekit.find("Remote").services[2], name = "button_press"})
            """)
        homes.report("sensor.contact", .number(1))
        homes.report("sensor.contact", .number(0))
        homes.report("remote.2.press", .number(1))
        XCTAssertEqual(try seen(), "homekit:Window:false homekit:Button 2:double")
        try lua.execute("door:stop()")
        XCTAssertEqual(homes.watched, ["remote.2.press"])
    }

    func testMistakesNameTheLineOfTheScript() throws {
        for (code, expected) in [
            "homekit.find('Desk Lamp').on_change('on', print)":
                "accessory:on_change: call it on an accessory and with a colon, as in accessory:on_change(...)",
            "homekit.find('Desk Lamp'):on_change('on')":
                "accessory:on_change: 'on_event' is missing",
            "homekit.find('Desk Lamp'):on_change({'hue', on_event = print})":
                "'Desk Lamp' has no 'hue' (it has: on, brightness)",
            "homekit.find('Button 1'):on_change({'label_index', on_event = print})":
                "'label_index' of 'Button 1' does not report its changes",
            "homekit.find('Desk Lamp'):on_change({'on', on_event = print, to = true})":
                "accessory:on_change: unknown argument 'to' (it takes name, on_event and value)",
            "homekit.find('Front Door'):on_change({'current_lock', on_event = print, value = 'open'})":
                "'value' must be one of 'unlocked', 'locked', 'jammed', 'unknown', not 'open'",
            "trigger.use('homekit')": "the trigger 'homekit' needs an 'accessory', by its name or from homekit.find",
            "trigger.use({'homekit', accessory = 'Window'})":
                "the trigger 'homekit' needs the 'name' of a value, such as \"motion\" or \"on\"",
            "trigger.use({'homekit', accessory = 'Window', name = 'contact', to = 1})":
                "trigger.use: unknown argument 'to' (it takes source, level, sensitivity, area, gap, text, languages, fast, name, confidence, count, side, fingers, every, activity, accessory, room, device, value and format)",
            "trigger.use({'homekit', accessory = 'Attic', name = 'contact'})": "there is no accessory named 'Attic' [not_found]",
            "trigger.use({'homekit', accessory = 'Window', name = 'on'})":
                "'Window' has no 'on' (it has: temperature, contact)",
        ] {
            XCTAssertEqual(message("\n" + code), located("main:2: ", expected), code)
        }
        homes.isInBackground = true
        XCTAssertEqual(message("homekit.find('Desk Lamp'):on_change({'on', on_event = print})"),
                       "HomeKit only works while the app is open on screen [unavailable]")
        XCTAssertFalse(sensing.isListening)
        sensing.onEvent = nil
        XCTAssertEqual(message("homekit.find('Desk Lamp'):on_change({'on', on_event = print})"),
                       "accessory:on_change only works in a script on screen [unavailable]")
        lua = try LuaInterpreter(configuration: LuaConfiguration(homes: homes))
        XCTAssertEqual(message("homekit.find('Desk Lamp'):on_change({'on', on_event = print})"),
                       "accessory:on_change only works in a script on screen [unavailable]")
        try make(libraries: [.trigger])
        XCTAssertEqual(message("trigger.use({'homekit', accessory = 'Window', name = 'contact'})"),
                       "main:1: the trigger 'homekit' needs the 'homekit' library")
    }

    /// Examples/home-dashboard.lua follows the home.
    func testDashboardExample() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/home-dashboard.lua")
        guard let source = try? String(contentsOf: file, encoding: .utf8) else {
            throw XCTSkip("the sources are not on this device")
        }
        let host = DashboardHost()
        lua = try LuaInterpreter(configuration: LuaConfiguration(interface: host, homes: homes, sensing: sensing))
        try lua.execute(source, chunkName: "home-dashboard.lua")
        func widget(_ title: String) -> LuaWidget? { host.all.first { $0.string("title") == title } }
        XCTAssertEqual(host.all.filter { $0.type == "section" }.compactMap { $0.string("title") },
                       ["Cabin", "Hall", "Study"])
        XCTAssertEqual(widget("Desk Lamp")?.properties["value"], .boolean(false))
        XCTAssertEqual(widget("Front Door")?.string("detail"), "Locked")
        homes.report("lamp.on", .bool(true))
        homes.report("lock.current", .number(0))
        homes.report("sensor.temperature", .number(18.25))
        for event in events.take() { try lua.send(event) }
        XCTAssertEqual(widget("Desk Lamp")?.properties["value"], .boolean(true))
        XCTAssertEqual(widget("Front Door")?.string("detail"), "Unlocked")
        // The switch turns the lamp off, and goes back when nothing answers.
        try lua.send(.change(try XCTUnwrap(widget("Desk Lamp")).id, .boolean(false)))
        XCTAssertEqual(homes.stored("lamp.on"), .bool(false))
        try lua.send(.change(try XCTUnwrap(widget("Old Lamp")).id, .boolean(true)))
        XCTAssertEqual(widget("Old Lamp")?.properties["value"], .boolean(false))
    }
}

/// Keeps what the dashboard shows.
private final class DashboardHost: LuaInterfaceHost, @unchecked Sendable {
    private let lock = NSLock()
    private var layers: [LuaInterfaceLayer] = []

    /// Every widget on the screen.
    var all: [LuaWidget] {
        func inside(_ widget: LuaWidget) -> [LuaWidget] { [widget] + widget.children.flatMap(inside) }
        return lock.withLock { layers.last?.currentStack ?? [] }.flatMap(inside)
    }

    func show(_ layers: [LuaInterfaceLayer]) { lock.withLock { self.layers = layers } }
    func present(_ dialog: LuaDialog) async -> LuaDialogResponse { LuaDialogResponse(button: 1) }
    func startTimer(id: Int, interval: TimeInterval, repeats: Bool) {}
    func cancelTimer(id: Int) {}
    func close() {}
}
