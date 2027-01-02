import Foundation
import XCTest
@testable import LuaRuntime

/// `bluetooth.advertise`: the phone as a device for others.
final class BluetoothPeripheralTests: XCTestCase {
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

    private static let own = "449D9A7C-D607-4BEC-ABA2-E60E75B9C0CF"
    private static let receives = "\(FakeRadio.uart)/6E400002-B5A3-F393-E0A9-E50E24DCCA9E"
    private static let sends = "\(FakeRadio.uart)/6E400003-B5A3-F393-E0A9-E50E24DCCA9E"

    private var radio: FakeRadio!
    private var sensing: LuaSensing!
    private var events: Events!
    private var lua: LuaInterpreter!

    override func setUpWithError() throws { try make() }
    override func tearDown() { sensing.stop() }

    private func make(libraries: LuaLibraries = .all, onScreen: Bool = true) throws {
        radio = FakeRadio()
        sensing = LuaSensing(motion: nil, microphone: nil, bluetooth: radio)
        let events = Events()
        self.events = events
        if onScreen { sensing.onEvent = { events.add($0) } }
        lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: libraries, timeLimit: 20, sensing: sensing))
    }

    private func deliver() throws { for event in events.take() { try lua.send(event) } }

    private func assertError(_ code: String, contains text: String, line: UInt = #line) {
        XCTAssertThrowsError(try lua.execute(code, chunkName: "script"), line: line) { error in
            let message = (error as? LuaError)?.message ?? "\(error)"
            XCTAssertTrue(message.contains(text), message, line: line)
            XCTAssertTrue(message.hasPrefix("script:1:"), message, line: line)
        }
    }

    private func offer() throws {
        try lua.execute("""
            phone = assert(bluetooth.advertise({"Joe", values = {
              {"temperature", value = 21.5},
              {"ffe1", value = 513, format = "uint16", writable = true},
              {name = "uart"},
            }}))
            """)
    }

    func testOffersValues() throws {
        try offer()
        let offer = try XCTUnwrap(radio.offer)
        XCTAssertEqual(offer.name, "Joe")
        XCTAssertEqual(offer.services, ["181A", Self.own, FakeRadio.uart])
        XCTAssertEqual(offer.values.map(\.id), ["181A/2A6E", "\(Self.own)/FFE1", Self.receives, Self.sends])
        XCTAssertEqual(offer.values.map(\.data.hex), ["6608", "0102", "", ""])
        XCTAssertEqual(offer.values.map(\.isReadable), [true, true, false, false])
        XCTAssertEqual(offer.values.map(\.isWritable), [false, true, true, false])
        XCTAssertEqual(offer.values.map(\.isWatchable), [true, true, false, true])
        XCTAssertEqual(offer.values.map(\.isStream), [false, false, true, true])
        XCTAssertEqual(try lua.execute("return phone.name, tostring(phone), phone:read('temperature'), phone:read('FFE1')"),
                       ["Joe", "peripheral: Joe", 21.5, 513])
        XCTAssertTrue(sensing.isListening)
    }

    func testWithoutValuesAndWithAService() throws {
        try lua.execute("phone = bluetooth.advertise('Joe')")
        XCTAssertEqual(radio.offer?.services, [Self.own])
        try lua.execute("phone:stop() phone = bluetooth.advertise({'Joe', service = 'heart_rate'})")
        XCTAssertEqual(radio.offer?.services, ["180D"])
        try lua.execute("""
            phone:stop()
            phone = bluetooth.advertise({"Joe", service = "FFE0", values = {{"temperature"}, {"FFE1", service = "fff0"}}})
            """)
        XCTAssertEqual(radio.offer?.values.map(\.id), ["FFE0/2A6E", "FFF0/FFE1"])
        XCTAssertEqual(try lua.execute("return phone:read('temperature'), phone:read('FFF0/FFE1')"), [nil, ""])
    }

    func testWrites() throws {
        try offer()
        let long = String(repeating: "x", count: 600)
        XCTAssertEqual(try lua.execute("""
            return phone:write({"temperature", value = -3.25}), phone:read("temperature"),
                   phone:write({"FFE1", value = 7}), phone:write({"uart", value = "hi"}), phone:write({"uart", value = "\(long)"})
            """), [true, -3.25, true, true, true])
        XCTAssertEqual(radio.updates.prefix(3), ["2A6E=bbfe", "FFE1=0700", "6E400003-B5A3-F393-E0A9-E50E24DCCA9E=6869"])
        assertError("phone:write({'humidity', value = 1})", contains: "'Joe' has no 'humidity' (it has: temperature, FFE1, uart)")
        assertError("phone:write({'FFE1', value = 70000})", contains: "cannot be sent as 'uint16'")
        assertError("phone:write({'temperature', value = 1000})", contains: "'temperature' cannot be 1000")
        assertError("phone:write({'temperature', value = '\(long)'})", contains: "can have at most 512 bytes, not 600")
        assertError("phone.write('x')", contains: "with a colon, as in peripheral:write(...)")
    }

    /// The bytes of each standard value, read back by the library itself.
    func testStandardValues() throws {
        XCTAssertEqual(try lua.execute("""
            local given = {heart_rate = 72, temperature = -12.34, humidity = 45.6, pressure = 1013.25, illuminance = 320.5,
                           body_temperature = 37.2, weight = 71.5, cycling_power = 250, battery_level = 80, alert_level = "high"}
            local values = {}
            for name, value in pairs(given) do values[#values + 1] = {name, value = value} end
            local phone, wrong = assert(bluetooth.advertise({"All", values = values})), ""
            for name, value in pairs(given) do
              local found = phone:read(name)
              if found ~= value and math.abs(found - value) > 1e-9 then wrong = wrong .. name .. found .. " " end
            end
            phone:write({"heart_rate", value = 300})
            return wrong, phone:read("heart_rate")
            """), ["", 300])
        XCTAssertEqual(radio.offer?.values.first { $0.uuid == "2A37" }?.data.hex, "0048")
        XCTAssertEqual(radio.offer?.values.first { $0.uuid == "2A1C" }?.data.hex, "00880e00fe")
        XCTAssertEqual(radio.updates, ["2A37=012c01"])
    }

    func testHearsWhatOthersWrite() throws {
        try offer()
        try lua.execute("""
            seen = {}
            all = phone:on_value({"FFE1", on_event = function(e) seen[#seen + 1] = tostring(e.value) last = e end})
            phone:on_value({"FFE1", on_event = function() one = true end, value = 1})
            phone:on_value({"uart", on_event = function(e) line = e.value end})
            """)
        radio.visit(.wrote(Data([2, 0]), to: "\(Self.own)/FFE1", sender: "A"))
        radio.visit(.wrote(Data("led".utf8), to: Self.receives, sender: "A"))
        try deliver()
        XCTAssertEqual(try lua.execute("""
            return seen[1], one, line, last.name, last.sender, last.peripheral == phone, last.data == "\\2\\0", last.elapsed > 0,
                   phone:read("FFE1"), phone:read("uart")
            """), ["2", nil, "led", "FFE1", "A", true, true, true, 2, "led"])
        radio.visit(.wrote(Data([1, 0]), to: "\(Self.own)/FFE1", sender: "A"))
        radio.visit(.wrote(Data([1]), to: "\(Self.own)/FFE1", sender: "A"))
        try deliver()
        XCTAssertEqual(try lua.execute("return one, table.concat(seen, ' ')"), [true, "2 1 nil"])
        XCTAssertEqual(try lua.execute("return phone:read('FFE1')"),
                       [nil, "'FFE1' has 1 bytes that do not fit it", "invalid_data"])
        try lua.execute("all:stop()")
        radio.visit(.wrote(Data([5, 0]), to: "\(Self.own)/FFE1", sender: "A"))
        try deliver()
        XCTAssertEqual(try lua.execute("return #seen"), [3])
        assertError("phone:on_value({'temperature', on_event = print})", contains: "cannot be changed by others")
    }

    func testHearsWhoListens() throws {
        try offer()
        try lua.execute("phone:on_subscription(function(e) last = e end)")
        radio.visit(.subscribed(true, to: Self.sends, count: 1, sender: "A"))
        try deliver()
        XCTAssertEqual(try lua.execute("return last.subscribed, last.name, last.count, math.type(last.count), last.sender"),
                       [true, "uart", 1, "integer", "A"])
        radio.visit(.subscribed(false, to: Self.sends, count: 0, sender: "A"))
        try deliver()
        XCTAssertEqual(try lua.execute("return last.subscribed, last.count"), [false, 0])
    }

    func testTrigger() throws {
        try offer()
        try lua.execute("""
            trigger.on(function(e) fired = e.source .. e.value end)
            trigger.use({"bluetooth", device = phone, name = "FFE1", value = 1})
            """)
        radio.visit(.wrote(Data([1, 0]), to: "\(Self.own)/FFE1", sender: "A"))
        try deliver()
        XCTAssertEqual(try lua.execute("return fired"), ["bluetooth1"])
        assertError("trigger.use({'bluetooth', device = {}, name = 'x'})", contains: "a device or a peripheral")
    }

    func testStops() throws {
        try offer()
        XCTAssertEqual(try lua.execute("return bluetooth.advertise('Two')"),
                       [nil, "the script advertises already (stop that first, or advertise all values together)", "busy"])
        XCTAssertEqual(radio.offer?.name, "Joe")
        try lua.execute("phone:on_value({'uart', on_event = print})")
        XCTAssertEqual(try lua.execute("return phone:stop(), phone:stop()"), [true, true])
        XCTAssertNil(radio.offer)
        XCTAssertFalse(sensing.isListening)
        for call in ["write({'uart', value = 'x'})", "read('uart')", "on_value({'uart', on_event = print})",
                     "on_subscription(print)"] {
            assertFailure(lua, "phone:\(call)", .unavailable, contains: "no longer offers this")
        }
        // An old one leaves the new one alone.
        try lua.execute("two = bluetooth.advertise('Two') phone:stop()")
        XCTAssertEqual(radio.offer?.name, "Two")
        sensing.stop()
        XCTAssertNil(radio.offer)
    }

    func testFailures() throws {
        radio.refusal = LuaServiceError("iOS keeps the service '180F' to itself", .unsupported)
        assertFailure(lua, "bluetooth.advertise({'Joe', service = 'battery'})", .unsupported, contains: "180F")
        XCTAssertFalse(sensing.isListening)
        radio.refusal = nil
        radio.isAllowed = false
        assertFailure(lua, "bluetooth.advertise('Joe')", .permissionDenied, contains: "may not use Bluetooth")
        try make(onScreen: false)
        assertFailure(lua, "bluetooth.advertise('Joe')", .unavailable, contains: "only works in a script on screen")
    }

    func testMistakes() throws {
        for (values, text) in [
            ("5", "must be a list of tables"), ("{}", "has no name"), ("{'FFE1', value = 5}", "a number needs a format"),
            ("{'speed'}", "'SPEED' is not a value"), ("{'FFE1', service = 'car'}", "'CAR' is not a service"),
            ("{'FFE1', writeable = true}", "unknown field 'writeable'"), ("{'FFE1', writable = 1}", "must be a boolean"),
            ("{'FFE1', name = 'x'}", "has two names"), ("{'FFE1', format = 'uint9'}", "there is no format 'uint9'"),
            ("{'uart', value = 'x'}", "cannot start with a value"), ("{'FFE1'}, {'ffe1'}", "is twice in the 'values'"),
            ("{'battery_level', value = 300}", "'battery_level' cannot be 300"),
        ] {
            assertError("bluetooth.advertise({'Joe', values = {\(values)}})", contains: text)
        }
        assertError("bluetooth.advertise()", contains: "name")
        XCTAssertFalse(sensing.isListening)
    }

    func testWorksWithoutOtherLibraries() throws {
        try make(libraries: [.bluetooth])
        XCTAssertEqual(try lua.execute("""
            local phone = bluetooth.advertise({"Joe", values = {{"FFE1", value = "a"}}})
            return phone:write({"FFE1", value = "b"}), phone:read("FFE1")
            """), [true, "b"])
    }
}
