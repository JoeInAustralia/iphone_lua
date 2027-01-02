import Foundation
import XCTest
@testable import LuaRuntime

/// Answers the question to press the hub's button.
private final class ButtonPresser: LuaInterfaceHost, @unchecked Sendable {
    private let lock = NSLock()
    private var shown: [LuaDialog] = []
    let button: Int
    init(button: Int) { self.button = button }
    var dialogs: [LuaDialog] { lock.withLock { shown } }

    func show(_ layers: [LuaInterfaceLayer]) {}
    func present(_ dialog: LuaDialog) async -> LuaDialogResponse {
        lock.withLock { shown.append(dialog) }
        return LuaDialogResponse(button: button)
    }
    func startTimer(id: Int, interval: TimeInterval, repeats: Bool) {}
    func cancelTimer(id: Int) {}
    func close() {}
}

/// Events for the script, until the test passes them on.
private final class EventQueue: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [LuaInterfaceEvent] = []
    func add(_ event: LuaInterfaceEvent) { lock.withLock { events.append(event) } }
    func take() -> [LuaInterfaceEvent] {
        lock.withLock {
            defer { events = [] }
            return events
        }
    }
}

final class SmartHomeLibraryTests: XCTestCase {
    private var hub: LuaSimulatedHub!
    private var store: LuaMemorySecrets!
    private var homes: LuaSmartHomes!
    private var host: ButtonPresser!
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        hub = LuaSimulatedHub()
        hub.refusals = 0
        store = LuaMemorySecrets()
        homes = LuaSmartHomes(store: store, http: hub, network: hub)
        host = ButtonPresser(button: 2)
        lua = try LuaInterpreter(configuration: LuaConfiguration(interface: host, smartHomes: homes))
    }

    private func pair() throws { try lua.execute("home = assert(smart_home.pair({type = 'dirigera'}))") }

    private func assertError(_ code: String, contains text: String, line: UInt = #line) {
        XCTAssertThrowsError(try lua.execute(code, chunkName: "script"), line: line) { error in
            let message = (error as? LuaError)?.message ?? "\(error)"
            XCTAssertTrue(message.contains(text), message, line: line)
            XCTAssertTrue(message.hasPrefix("script:1:"), message, line: line)
        }
    }

    // MARK: Pairing

    func testPairsOnceForAllScripts() throws {
        assertFailure(lua, "smart_home.connect()", .notFound, contains: "no smart home hub is paired")
        hub.refusals = 1  // the button is pressed a little later
        XCTAssertEqual(try lua.execute("""
            local home = smart_home.pair({type = "dirigera"})
            return home.name, home.type, table.concat(home.rooms, ",")
            """), ["My Hub", "dirigera", "Hall,Study,Kitchen"])
        XCTAssertEqual(host.dialogs.map(\.buttons), [["Cancel", "Continue"]])
        // Another script, in the background, after the app has started again.
        let again = LuaSmartHomes(store: store, http: hub, network: hub)
        let other = try LuaInterpreter(configuration: LuaConfiguration(smartHomes: again))
        XCTAssertEqual(try other.execute("""
            return assert(smart_home.connect()).name, smart_home.connect({name = "my hub", type = "dirigera"}).name
            """), ["My Hub", "My Hub"])
        assertFailure(other, "smart_home.connect({name = 'Attic'})", .notFound, contains: "only 'My Hub'")
        assertFailure(other, "smart_home.pair({type = 'dirigera'})", .unavailable, contains: "run this script in the app once")
        XCTAssertEqual(again.paired.map(\.name), ["My Hub"])
        again.forget(again.paired[0])
        assertFailure(other, "smart_home.connect()", .notFound, contains: "no smart home hub is paired")
    }

    func testPairingThatFails() throws {
        assertError("smart_home.pair({type = 'hue'})", contains: "there is no smart home system 'hue' (use dirigera)")
        assertError("smart_home.pair()", contains: "'type' is missing")
        assertError("smart_home.pair({type = 'dirigera', timeout = 0})", contains: "'timeout' must be from 1 to 600")
        assertFailure(lua, "smart_home.pair({type = 'dirigera', host = '10.0.0.9'})", .connectionFailed, contains: "could not connect")
        hub.refusals = 1000
        assertFailure(lua, "smart_home.pair({type = 'dirigera', timeout = 1})", .timeout, contains: "did not allow it in time")
        let cancels = try LuaInterpreter(configuration: LuaConfiguration(interface: ButtonPresser(button: 1), smartHomes: homes))
        XCTAssertEqual(try cancels.execute("return smart_home.pair({type = 'dirigera'})"), [nil, nil, nil])
        XCTAssertEqual(homes.paired, [])
    }

    func testFollowsAHubToItsNewAddress() throws {
        try pair()
        hub.host = "192.168.1.77"
        Thread.sleep(forTimeInterval: 1.1)
        XCTAssertEqual(try lua.execute("return home:find('Desk lamp'):turn_on()"), [true])
        XCTAssertEqual(homes.paired[0].details["host"], "192.168.1.77")
        // Something else at that address never gets the key.
        hub.certificate = String(repeating: "cd", count: 32)
        Thread.sleep(forTimeInterval: 1.1)
        assertFailure(lua, "smart_home.connect()", .connectionFailed, contains: "not the hub that was paired")
    }

    func testAHubThatForgotTheApp() throws {
        try pair()
        hub.acceptsKeys = false
        Thread.sleep(forTimeInterval: 1.1)
        assertFailure(lua, "smart_home.connect()", .permissionDenied, contains: "run smart_home.pair again")
    }

    // MARK: Devices

    func testAccessories() throws {
        try pair()
        XCTAssertEqual(try lua.execute("""
            local names = {}
            for _, a in ipairs(home:accessories()) do names[#names + 1] = a.name .. "=" .. a.type end
            return table.concat(names, ",")
            """), [.string("Ceiling=lightbulb,Desk lamp=lightbulb,Bulb 1=lightbulb,Bulb 2=lightbulb,Shelf=lightbulb,Fan=outlet,Blind=blind,"
                + "Front door=contact_sensor,Air=environment_sensor,Hall sensor=occupancy_sensor,Hall sensor=light_sensor,Button=button")])
        XCTAssertEqual(try lua.execute("""
            local lamp, ceiling, bulb = home:find("desk lamp"), home:find("Ceiling"), home:find({"Bulb 1", room = "kitchen"})
            return lamp.room, lamp.reachable, lamp.manufacturer, lamp.home, lamp.group, table.concat(ceiling.members, ","),
                   bulb.group, home:find("Shelf").reachable, home:find({"Desk lamp", room = "Hall"}),
                   #home:accessories({type = "lightbulb", room = "Kitchen"})
            """), ["Study", true, "IKEA of Sweden", "My Hub", nil, "Bulb 1,Bulb 2", "Ceiling", false, nil, 3])
    }

    func testReadsValuesAsHomeKitHasThem() throws {
        try pair()
        XCTAssertEqual(try lua.execute("""
            local function get(device, name) return home:find(device):get(name) end
            return get("Desk lamp", "on"), get("Desk lamp", "brightness"), get("Desk lamp", "saturation"), get("Blind", "current_position"),
                   get("Front door", "contact"), get("Air", "temperature"), get("Hall sensor", "occupancy"), get("Ceiling", "on"),
                   home:find("Fan"):has("brightness"), math.type(get("Desk lamp", "brightness"))
            """), [false, 80, 70, 70, true, 21.4, false, true, false, "integer"])
        XCTAssertEqual(try lua.execute("""
            local about = {}
            for _, c in ipairs(home:find("Desk lamp"):characteristics()) do about[c.name] = c end
            local press = home:find("Button"):characteristics()[1]
            return about.color_temperature.min, about.color_temperature.max, about.color_temperature.unit, about.on.writable,
                   press.name, press.readable, table.concat(press.values, ",")
            """), [2202, 4000, "kelvin", true, "button_press", false, "single,double,long"])
    }

    func testChangesDevices() throws {
        try pair()
        XCTAssertEqual(try lua.execute("""
            local lamp = home:find("Desk lamp")
            assert(lamp:set({on = true, brightness = 40}))
            assert(lamp:set({hue = 120, saturation = 50}))
            assert(lamp:set({on = false, color_temperature = 2700}))
            assert(lamp:set({brightness = 0}))
            assert(home:find("Blind"):set({target_position = 100}))
            return home:find("Ceiling"):toggle(), home:find("Bulb 2"):get("on"), home:find("Ceiling"):get("on"), home:run_scene("good night")
            """), [false, false, false, true])
        XCTAssertEqual(hub.changes, [
            "desk isOn=true", "desk lightLevel=40.0",
            "desk colorHue=120.0 colorSaturation=0.7", "desk colorHue=120.0 colorSaturation=0.5",
            "desk colorTemperature=2700.0", "desk isOn=false",  // off comes last
            "desk isOn=false", "blind blindsTargetLevel=0.0", "set/ceiling isOn=false", "scenes/night/trigger",
        ])
    }

    func testMistakesAndFailures() throws {
        try pair()
        assertError("home:find('Desk lamp'):set({color_temperature = 9000})", contains: "must be from 2202 to 4000, not 9000")
        assertError("home:find('Front door'):set({contact = true})", contains: "'contact' of 'Front door' cannot be changed")
        assertError("home:find('Button'):get('button_press')", contains: "cannot be read")
        assertError("home:find('Button'):on_change({'button_press', on_event = print, value = 'triple'})",
                    contains: "must be one of 'single', 'double', 'long', not 'triple'")
        assertError("home.find('Desk lamp')", contains: "home")
        assertFailure(lua, "home:find('Shelf'):turn_on()", .unavailable, contains: "does not answer")
        assertFailure(lua, "home:run_scene('Party')", .notFound, contains: "no scene named 'Party'")
        XCTAssertEqual(hub.changes, [])
        // Its plug is back in.
        hub.setReachable("shelf", true)
        XCTAssertEqual(try lua.execute("return home:find('Shelf'):turn_on()"), [true])
        assertFailure(lua, "home:find('Desk lamp'):on_change({'on', on_event = print})", .unavailable, contains: "script on screen")
    }

    // MARK: Changes

    func testHearsOfChanges() throws {
        let sensing = LuaSensing(motion: nil, microphone: nil)
        lua = try LuaInterpreter(configuration: LuaConfiguration(interface: host, smartHomes: homes, sensing: sensing))
        let lua = lua!
        let events = EventQueue()
        sensing.onEvent = { events.add($0) }
        defer { sensing.stop() }
        try pair()
        try lua.execute("""
            heard = {}
            local function note(e)
              heard[#heard + 1] = ("%s %s %s %s"):format(e.accessory.name, e.name, e.value, e.previous)
            end
            home:find("Desk lamp"):on_change({"brightness", on_event = note})
            home:find("Ceiling"):on_change({"on", on_event = note})
            home:find("Front door"):on_change({"contact", on_event = note, value = false})
            home:find("Button"):on_change({"button_press", on_event = note})
            """)
        XCTAssertTrue(sensing.isListeningToSmartHome)
        func heard(_ expected: [String], line: UInt = #line) throws {
            let end = Date(timeIntervalSinceNow: 5)
            var text = ""
            repeat {
                for event in events.take() { try lua.send(event) }
                if case .string(let found)? = try lua.execute("return table.concat(heard, '|')").first { text = found }
                if text == expected.joined(separator: "|") { break }
                Thread.sleep(forTimeInterval: 0.05)
            } while Date() < end
            XCTAssertEqual(text, expected.joined(separator: "|"), line: line)
        }
        let end = Date(timeIntervalSinceNow: 5)
        while !hub.hasListeners, Date() < end { Thread.sleep(forTimeInterval: 0.02) }

        hub.report("desk", ["lightLevel": 20])
        try heard(["Desk lamp brightness 20 80"])
        // One bulb of two goes off: the lamp is still on.
        hub.report("bulb1", ["isOn": false])
        hub.report("bulb2", ["isOn": false])
        hub.report("door", ["isOpen": true])
        hub.report("door", ["isOpen": false])
        hub.press("button", "doublePress")
        hub.press("button", "doublePress")
        let some = ["Desk lamp brightness 20 80", "Ceiling on false true", "Front door contact false true",
                    "Button button_press double nil", "Button button_press double nil"]
        try heard(some)
        // What the script changes itself is no news.
        try lua.execute("home:find('Desk lamp'):set({brightness = 50})")
        // The connection ends, and what happens meanwhile is found out.
        hub.hangUp()
        hub.report("desk", ["lightLevel": 70])
        try heard(some + ["Desk lamp brightness 70 50"])
        sensing.stop()
        let later = Date(timeIntervalSinceNow: 5)
        while hub.hasListeners, Date() < later { Thread.sleep(forTimeInterval: 0.02) }
        XCTAssertFalse(hub.hasListeners)
    }
}

// MARK: - The example

/// Keeps what the script shows on the screen and in its widget.
private final class PanelHost: LuaInterfaceHost, LuaHomeWidgetHost, @unchecked Sendable {
    private let lock = NSLock()
    private var layers: [LuaInterfaceLayer] = []
    private var latest: LuaHomeWidgetUpdate?

    private static func inside(_ widget: LuaWidget) -> [LuaWidget] { [widget] + widget.children.flatMap(inside) }
    var panel: [LuaWidget] { lock.withLock { layers.last?.currentStack ?? [] }.flatMap(Self.inside) }
    var buttons: [String] {
        guard let medium = lock.withLock({ latest })?.entries.first?.medium else { return [] }
        return Self.inside(medium).filter { $0.type == "button" || $0.type == "label" }.map {
            ($0.string("title") ?? $0.string("text") ?? "") + ($0.string("icon") == "lightbulb.fill" ? " on" : "")
        }
    }

    func update(_ update: LuaHomeWidgetUpdate) throws { lock.withLock { latest = update } }
    func show(_ layers: [LuaInterfaceLayer]) { lock.withLock { self.layers = layers } }
    func present(_ dialog: LuaDialog) async -> LuaDialogResponse { LuaDialogResponse(button: 2) }
    func startTimer(id: Int, interval: TimeInterval, repeats: Bool) { lock.withLock { timers.append(id) } }
    func cancelTimer(id: Int) {}
    func close() {}
    private var timers: [Int] = []
    var startedTimers: [Int] { lock.withLock { timers } }
}

final class LightsExampleTests: XCTestCase {
    func testPanelAndWidget() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/lights.lua")
        guard let source = try? String(contentsOf: file, encoding: .utf8) else {
            throw XCTSkip("the sources are not on this device")
        }
        let hub = LuaSimulatedHub(), host = PanelHost()
        hub.refusals = 0
        let homes = LuaSmartHomes(store: LuaMemorySecrets(), http: hub, network: hub)
        let storage = FileManager.default.temporaryDirectory.appendingPathComponent("lights-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: storage) }
        func run(_ execution: LuaExecution, sensing: LuaSensing? = nil) throws -> LuaInterpreter {
            let lua = try LuaInterpreter(configuration: LuaConfiguration(
                storageURL: storage, interface: execution.isOnScreen ? host : nil, smartHomes: homes, widgets: host,
                sensing: sensing, execution: execution))
            try lua.execute(source, chunkName: "lights.lua")
            return lua
        }

        let sensing = LuaSensing(motion: nil, microphone: nil)
        sensing.onEvent = { _ in }
        defer { sensing.stop() }
        let lua = try run(LuaExecution(.editor, isOnScreen: true, date: Date()), sensing: sensing)
        XCTAssertEqual(host.buttons, ["Ceiling on", "Desk lamp", "All off"])
        XCTAssertEqual(host.panel.filter { $0.type == "section" }.compactMap { $0.string("title") }, ["Kitchen", "Study", "Scenes"])
        func widget(_ title: String) throws -> LuaWidget { try XCTUnwrap(host.panel.first { $0.string("title") == title }) }
        try lua.send(.change(try widget("Desk lamp").id, .boolean(true)))
        XCTAssertEqual(hub.changes, ["desk isOn=true"])
        // Only where the finger stops counts.
        let slider = try XCTUnwrap(host.panel.last { $0.type == "slider" && $0.number("value") == 80 })
        for value in [60.0, 50, 45] { try lua.send(.change(slider.id, .number(value))) }
        XCTAssertEqual(host.startedTimers.count, 3)
        for timer in host.startedTimers { try lua.send(.timer(timer)) }
        XCTAssertEqual(hub.changes, ["desk isOn=true", "desk lightLevel=45.0"])
        // Its power is off: the switch goes back.
        try lua.send(.change(try widget("Shelf").id, .boolean(false)))
        XCTAssertEqual(try widget("Shelf").properties["value"], .boolean(true))

        func tap(_ button: String) throws { _ = try run(LuaExecution(.button(button), isOnScreen: false, date: Date())) }
        try tap("light set:ceiling")
        XCTAssertEqual(hub.changes.last, "set/ceiling isOn=false")
        XCTAssertEqual(host.buttons, ["Ceiling", "Desk lamp on", "All off"])
        try tap("off")
        XCTAssertEqual(host.buttons, ["Ceiling", "Desk lamp", "All off"])
        // Away from home.
        hub.host = ""
        Thread.sleep(forTimeInterval: 1.1)
        try tap("off")
        XCTAssertEqual(host.buttons.dropLast(), ["Ceiling", "Desk lamp"])
        XCTAssertTrue(host.buttons.last?.hasPrefix("Hub not reached at ") == true, "\(host.buttons)")
    }
}
