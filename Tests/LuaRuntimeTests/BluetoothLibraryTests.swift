import Foundation
import XCTest
@testable import LuaRuntime

/// A radio with a few devices around it.
final class FakeRadio: LuaBluetoothRadio, @unchecked Sendable {
    static let strap = "11111111-1111-1111-1111-111111111111"
    static let board = "22222222-2222-2222-2222-222222222222"
    static let far = "33333333-3333-3333-3333-333333333333"
    static let watch = "44444444-4444-4444-4444-444444444444"
    static let uart = "6E400001-B5A3-F393-E0A9-E50E24DCCA9E"

    private let lock = NSLock()
    private var scans: [UUID: ([String], @Sendable (LuaBluetoothDevice) -> Void)] = [:]
    private var links: [String: @Sendable (String?) -> Void] = [:]
    private var watches: [UUID: (key: String, handler: @Sendable (Data) -> Void)] = [:]
    private var values: [String: Data] = [
        "\(board)/temperature": Data([0x66, 0x08]), "\(board)/battery": Data([85]),
        "\(board)/model": Data("ESP32\0\0".utf8), "\(board)/raw": Data([0xff, 0xfe, 0x01, 0x02]),
        "\(board)/short": Data([1]),
    ]
    private var writes: [String] = []
    var isAllowed = true
    /// Devices that do not answer now.
    var outOfReach: Set<String> = [far]

    private func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }

    var devices = [
        LuaBluetoothDevice(id: board, name: "Board", signal: -70, services: [uart],
                           manufacturerData: Data([0, 255, 10]), serviceData: ["181A": Data([1, 2])]),
        LuaBluetoothDevice(id: strap, name: "Heart Strap", signal: -50, services: ["180D", "180F"]),
        LuaBluetoothDevice(id: far, signal: -95, isConnectable: false),
    ]

    var written: [String] { withLock { writes } }
    var watched: [String] { withLock { watches.values.map(\.key).sorted() } }
    var connected: [String] { withLock { links.keys.sorted() } }
    var scanCount: Int { withLock { scans.count } }

    func state() async -> LuaBluetoothState { isAllowed ? .on : .notAllowed }
    func authorize() async throws -> Bool { isAllowed }

    private func check() throws {
        if !isAllowed { throw LuaServiceError("this app may not use Bluetooth", .permissionDenied) }
    }

    func device(id: String) async throws -> LuaBluetoothDevice? {
        try check()
        return devices.first { $0.id == id }.map { LuaBluetoothDevice(id: $0.id, name: $0.name) }
    }

    func connectedDevices(services: [String]) async throws -> [LuaBluetoothDevice] {
        try check()
        return services.isEmpty || services.contains("180A")
            ? [LuaBluetoothDevice(id: Self.watch, name: "Watch", services: ["180A"])] : []
    }

    func scan(services: [String],
              handler: @escaping @Sendable (LuaBluetoothDevice) -> Void) async throws -> @Sendable () -> Void {
        try check()
        let token = UUID()
        withLock { scans[token] = (services, handler) }
        devices.forEach(advertise)
        return { [weak self] in self?.withLock { _ = self?.scans.removeValue(forKey: token) } }
    }

    func advertise(_ device: LuaBluetoothDevice) {
        withLock { Array(scans.values) }
            .filter { $0.0.isEmpty || !Set($0.0).isDisjoint(with: device.services) }
            .forEach { $0.1(device) }
    }

    func connect(_ id: String,
                 onLoss: @escaping @Sendable (String?) -> Void) async throws -> [LuaBluetoothCharacteristic] {
        try check()
        while withLock({ outOfReach.contains(id) }) { try await Task.sleep(nanoseconds: 10_000_000) }
        withLock { links[id] = onLoss }
        func has(_ name: String, _ uuid: String, _ service: String, _ uses: String) -> LuaBluetoothCharacteristic {
            LuaBluetoothCharacteristic(id: name, uuid: uuid, service: service, isReadable: uses.contains("r"),
                                       isWritable: uses.contains("w"), isWatchable: uses.contains("n"))
        }
        if id == Self.strap { return [has("rate", "2A37", "180D", "n"), has("battery", "2A19", "180F", "rn")] }
        return [has("temperature", "2A6E", "181A", "r"), has("battery", "2A19", "180F", "r"),
                has("model", "2A24", "180A", "r"), has("alert", "2A06", "1802", "w"),
                has("in", "6E400002-B5A3-F393-E0A9-E50E24DCCA9E", Self.uart, "w"),
                has("out", "6E400003-B5A3-F393-E0A9-E50E24DCCA9E", Self.uart, "n"),
                has("raw", "FFE1", "FFE0", "rwn"), has("short", "2A6F", "181A", "r")]
    }

    func disconnect(_ id: String) { drop(id) }

    private func drop(_ id: String) {
        withLock {
            links[id] = nil
            watches = watches.filter { !$0.value.key.hasPrefix(id) }
        }
    }

    /// The device goes away without a word.
    func lose(_ id: String, comesBack: Bool) {
        let loss = withLock {
            if !comesBack { outOfReach.insert(id) }
            return links[id]
        }
        drop(id)
        loss?("The connection has timed out unexpectedly.")
    }

    func comeBack(_ id: String) { withLock { _ = outOfReach.remove(id) } }

    private func checkLink(_ id: String) throws {
        try withLock { if links[id] == nil { throw LuaServiceError("the device is not connected", .disconnected) } }
    }

    func value(of characteristic: String, device: String) async throws -> Data {
        try checkLink(device)
        return withLock { values["\(device)/\(characteristic)"] ?? Data() }
    }

    func setValue(_ value: Data, of characteristic: String, device: String) async throws {
        try checkLink(device)
        withLock { writes.append("\(characteristic)=\(value.hex)") }
        if characteristic == "in" { send(Data("got ".utf8) + value, from: device, "out") }
    }

    func watch(_ characteristic: String, device: String,
               handler: @escaping @Sendable (Data) -> Void) async throws -> @Sendable () -> Void {
        try checkLink(device)
        let token = UUID()
        withLock { watches[token] = ("\(device)/\(characteristic)", handler) }
        if characteristic == "rate" { send(Data([0, 72]), from: device, "rate") }
        return { [weak self] in self?.withLock { _ = self?.watches.removeValue(forKey: token) } }
    }

    func send(_ value: Data, from device: String, _ characteristic: String) {
        withLock { watches.values.filter { $0.key == "\(device)/\(characteristic)" }.map(\.handler) }
            .forEach { $0(value) }
    }

    func signal(of id: String) async throws -> Int {
        try checkLink(id)
        return -61
    }

    private var _offer: LuaBluetoothOffer?
    private var visitor: (@Sendable (LuaBluetoothVisit) -> Void)?
    private var _updates: [String] = []
    /// How iOS answers an offer.
    var refusal: LuaServiceError?

    var offer: LuaBluetoothOffer? { withLock { _offer } }
    var updates: [String] { withLock { _updates } }

    func advertise(_ offer: LuaBluetoothOffer,
                   handler: @escaping @Sendable (LuaBluetoothVisit) -> Void) async throws -> @Sendable () -> Void {
        try check()
        if let refusal { throw refusal }
        withLock { (_offer, visitor) = (offer, handler) }
        return { [weak self] in
            self?.withLock {
                self?._offer = nil
                self?.visitor = nil
            }
        }
    }

    func update(_ value: String, to data: Data) async throws {
        withLock { _updates.append("\(value.split(separator: "/").last!)=\(data.hex)") }
    }

    /// Another device does something with what the phone offers.
    func visit(_ visit: LuaBluetoothVisit) { withLock { visitor }?(visit) }
}

final class BluetoothLibraryTests: XCTestCase {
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

    private func wait(_ what: String, line: UInt = #line, until isDone: () -> Bool) {
        let deadline = Date().addingTimeInterval(10)
        while !isDone(), Date() < deadline { Thread.sleep(forTimeInterval: 0.01) }
        XCTAssertTrue(isDone(), what, line: line)
    }

    func testListsDevicesStrongestFirst() throws {
        XCTAssertEqual(try lua.execute("""
            local list = bluetooth.devices({seconds = 0.1})
            local a, b = list[1], list[2]
            return #list, a.name, a.signal, math.type(a.signal), table.concat(a.services, ","), a.connectable,
                   b.name, b.services[1], b.manufacturer == "\\0\\255\\10", b.service_data.environmental_sensing == "\\1\\2",
                   list[3].name, list[3].connectable, list[4].name, tostring(a)
            """), [4, "Heart Strap", -50, "integer", "heart_rate,battery", true, "Board", "uart", true, true,
                   nil, false, "Watch", "device: Heart Strap"])
        XCTAssertEqual(radio.scanCount, 0)
        XCTAssertEqual(try lua.execute("return #bluetooth.devices({seconds = 0.1, services = {'heart_rate'}})"), [1])
        XCTAssertEqual(try lua.execute("""
            return #bluetooth.devices({seconds = 0.1, services = {"0000180d-0000-1000-8000-00805f9b34fb"}})
            """), [1])
    }

    func testFindsByNameServiceAndID() throws {
        XCTAssertEqual(try lua.execute("""
            local id = bluetooth.find("heart strap").id
            return id, bluetooth.find(id).name, bluetooth.find({services = {"uart"}}).name, bluetooth.find("Watch").name
            """), [.string(FakeRadio.strap), "Heart Strap", "Board", "Watch"])
        XCTAssertEqual(try lua.execute("return bluetooth.find({'Nothing', timeout = 0.1})"),
                       [nil])
        assertError("bluetooth.find()", contains: "needs a 'name' or 'services'")
        assertError("bluetooth.find({'x', second = 1})", contains: "unknown argument 'second'")
        assertError("bluetooth.find({'x', services = {'nonsense'}})", contains: "'NONSENSE' is not a service")
        assertError("bluetooth.devices({services = 5})", contains: "'services' must be a list")
        assertError("bluetooth.devices({seconds = -1})", contains: "'seconds' must be from 0")
    }

    func testReads() throws {
        XCTAssertEqual(try lua.execute("""
            local board = assert(bluetooth.connect("Board"))
            return board:is_connected(), board:read("temperature"), board:read("battery_level"), board:read("model_number"),
                   board:read({"FFE1", format = "uint16"}), board:read({"ffe1", format = ">I2"}), board:read("FFE1") == "\\255\\254\\1\\2",
                   board:read({"FFE1", format = "<bbI2"})[2], board:read({"0000FFE1-0000-1000-8000-00805F9B34FB", format = "bytes"}) == "\\255\\254\\1\\2",
                   board:read("battery/battery_level"), board:read_signal(), board.signal
            """), [true, 21.5, 85, "ESP32", 65279, 65534, true, -2, true, 85, -61, -61])
        XCTAssertEqual(try lua.execute("return bluetooth.connect('Board'):read('humidity')"),
                       [nil, "the device sent 1 bytes that are not a humidity", "invalid_data"])
        XCTAssertEqual(try lua.execute("return bluetooth.connect('Board'):read({'humidity', format = 'uint32'})"),
                       [nil, "the device sent 1 bytes that are not 'uint32'", "invalid_data"])
    }

    /// A heart rate is only sent; reading it waits for the next one.
    func testReadsWhatIsOnlySent() throws {
        XCTAssertEqual(try lua.execute("return bluetooth.connect('Heart Strap'):read('heart_rate')"), [72])
        XCTAssertEqual(radio.watched, [])
    }

    func testWritesAndAsks() throws {
        XCTAssertEqual(try lua.execute("""
            board = bluetooth.connect("Board")
            return board:write({"FFE1", value = "on\\n"}), board:write({"FFE1", value = 513, format = "uint16"}), board:write({"FFE1", value = {1, -1}, format = "<bb"}),
                   board:write({"alert_level", value = "high"}), board:ask({"uart", value = "hi"})
            """), [true, true, true, true, "got hi"])
        XCTAssertEqual(radio.written, ["raw=6f6e0a", "raw=0102", "raw=01ff", "alert=02", "in=6869"])
        XCTAssertEqual(radio.watched, [])
        XCTAssertEqual(try lua.execute("return board:ask({'FFE1', value = 'hi', timeout = 0.1})"),
                       [nil, "the device sent nothing", "timeout"])
        assertError("board:write({'FFE1', value = 5})", contains: "a number needs a format to be sent")
        assertError("board:write({'FFE1', value = 300, format = 'uint8'})", contains: "cannot be sent as 'uint8'")
        assertError("board:write({'FFE1', value = 3, format = 'uint9'})", contains: "there is no format 'uint9'")
        assertError("board:write({'alert_level', value = 'loud'})", contains: "must be \"none\", \"mild\" or \"high\", not loud")
        assertError("board:write({'temperature', value = 'x'})", contains: "'temperature' of 'Board' cannot be written")
        assertError("board:read('alert_level')", contains: "cannot be read")
        assertError("board:read('hue')", contains: "has no 'hue' (it has: temperature, battery_level,")
        assertError("board:on_value({'temperature', on_event = print})", contains: "does not send values")
        assertError("board.read('hue')", contains: "with a colon, as in device:read(...)")
        assertError("bluetooth.find('Heart Strap'):read('heart_rate')", contains: "has not been connected")
    }

    func testStandardValues() throws {
        try lua.execute("strap = bluetooth.connect('Heart Strap') strap:on_value({'heart_rate', on_event = function(e) rate = e.value end})")
        radio.send(Data([1, 0x2c, 1]), from: FakeRadio.strap, "rate")
        try deliver()
        XCTAssertEqual(try lua.execute("return rate"), [300])
    }

    func testCharacteristics() throws {
        XCTAssertEqual(try lua.execute("""
            local list = bluetooth.connect("Board"):characteristics()
            local c = list[5]
            return #list, c.name, c.uuid, c.service, c.readable, c.writable, c.watchable, list[7].name
            """), [8, "uart", "6E400002-B5A3-F393-E0A9-E50E24DCCA9E", "uart", false, true, false, "FFE1"])
    }

    func testHearsValues() throws {
        try lua.execute("""
            seen = {}
            board = bluetooth.connect("Board")
            all = board:on_value({"FFE1", on_event = function(e) seen[#seen + 1] = e.value last = e end, format = "uint8"})
            board:on_value({"FFE1", on_event = function(e) pressed = e.elapsed end, format = "uint8", value = 1})
            """)
        XCTAssertTrue(sensing.isListening)
        for byte: UInt8 in [0, 0, 255] { radio.send(Data([byte]), from: FakeRadio.board, "raw") }
        try deliver()
        XCTAssertEqual(try lua.execute("return table.concat(seen, ' '), pressed, tostring(last.device), last.name, last.data == '\\255'"),
                       ["0 0 255", nil, "device: Board", "FFE1", true])
        radio.send(Data([1]), from: FakeRadio.board, "raw")
        try deliver()
        XCTAssertEqual(try lua.execute("return pressed > 0"), [true])
        try lua.execute("all:stop() all:stop()")
        XCTAssertEqual(radio.watched.count, 1)
        try lua.execute("board:disconnect()")
        XCTAssertFalse(sensing.isListening)
        XCTAssertEqual(radio.connected, [])
        XCTAssertEqual(try lua.execute("return board:is_connected(), board:read('temperature')"),
                       [false, nil, "the device is not connected", "disconnected"])
        XCTAssertEqual(try lua.execute("return board:on_value({'FFE1', on_event = print})"), [nil, "the device is not connected", "disconnected"])
        XCTAssertFalse(sensing.isListening)
    }

    func testConnectsAgainWhileListening() throws {
        try lua.execute("""
            seen = {}
            board = bluetooth.connect("Board")
            board:on_value({"FFE1", on_event = function(e) seen[#seen + 1] = e.data end})
            board:on_connection(function(e) seen[#seen + 1] = tostring(e.connected) .. (e.reason and "!" or "") end)
            """)
        radio.lose(FakeRadio.board, comesBack: false)
        XCTAssertEqual(try lua.execute("return board:is_connected()"), [false])
        XCTAssertTrue(sensing.isListening)
        radio.comeBack(FakeRadio.board)
        wait("connected again") { radio.watched == ["\(FakeRadio.board)/raw"] }
        wait("told so") { (try? lua.execute("return board:is_connected()")) == [true] }
        radio.send(Data("x".utf8), from: FakeRadio.board, "raw")
        // The event about the connection comes just after it is made.
        wait("events") {
            try? deliver()
            return (try? lua.execute("return #seen")) == [3]
        }
        XCTAssertEqual(try lua.execute("table.sort(seen) return table.concat(seen, ' ')"), ["false! true x"])
    }

    func testStopsLookingForALostDevice() throws {
        try lua.execute("""
            board = bluetooth.connect("Board")
            listener = board:on_connection(print)
            """)
        radio.lose(FakeRadio.board, comesBack: false)
        try lua.execute("listener:stop()")
        radio.comeBack(FakeRadio.board)
        Thread.sleep(forTimeInterval: 0.1)
        XCTAssertEqual(radio.connected, [])
        XCTAssertFalse(sensing.isListening)
    }

    /// Without a listener nobody waits for the device.
    func testALostDeviceStaysLostWithoutListeners() throws {
        try lua.execute("board = bluetooth.connect('Board')")
        radio.lose(FakeRadio.board, comesBack: true)
        Thread.sleep(forTimeInterval: 0.1)
        XCTAssertEqual(radio.connected, [])
        XCTAssertEqual(try lua.execute("return board:connect(), board:read('battery_level')"), [true, 85])
    }

    func testUnreachableDevice() throws {
        let start = Date()
        XCTAssertEqual(try lua.execute("return bluetooth.connect({'\(FakeRadio.far)', timeout = 0.2})"),
                       [nil, "the device could not be reached", "timeout"])
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
        XCTAssertEqual(try lua.execute("return bluetooth.connect({'Nothing', timeout = 0.1})"),
                       [nil, "no device named 'Nothing' was found", "not_found"])
    }

    func testWatchesForDevices() throws {
        try lua.execute("""
            seen = {}
            function note(event) local d = event.device seen[#seen + 1] = (d.name or "?") .. d.signal end
            near = bluetooth.watch({note, signal = -80})
            """)
        try deliver()
        XCTAssertEqual(try lua.execute("table.sort(seen) return table.concat(seen, ' ')"), ["Board-70 Heart Strap-50"])
        // Again only when there is news.
        radio.advertise(LuaBluetoothDevice(id: FakeRadio.board, signal: -40))
        radio.advertise(LuaBluetoothDevice(id: FakeRadio.far, signal: -40))
        radio.advertise(LuaBluetoothDevice(id: FakeRadio.far, name: "Far", signal: -41))
        try deliver()
        XCTAssertEqual(try lua.execute("return table.concat(seen, ' ', 3)"), ["?-40 Far-41"])
        try lua.execute("near:stop()")
        XCTAssertEqual(radio.scanCount, 0)
        XCTAssertFalse(sensing.isListening)

        try lua.execute("seen = {} bluetooth.watch({note, name = 'board', repeats = true})")
        radio.advertise(LuaBluetoothDevice(id: FakeRadio.board, signal: -40))
        Thread.sleep(forTimeInterval: 0.6)
        radio.advertise(LuaBluetoothDevice(id: FakeRadio.board, signal: -30))
        try deliver()
        XCTAssertEqual(try lua.execute("return table.concat(seen, ' ')"), ["Board-70 Board-30"])
    }

    func testTrigger() throws {
        try lua.execute("""
            seen = {}
            trigger.on(function(e) seen[#seen + 1] = e.source .. e.value end)
            button = trigger.use({"bluetooth", device = "Board", name = "FFE1", format = "uint8", value = 1})
            trigger.use({"bluetooth", device = bluetooth.connect("Heart Strap"), name = "heart_rate"})
            """)
        radio.send(Data([0]), from: FakeRadio.board, "raw")
        radio.send(Data([1]), from: FakeRadio.board, "raw")
        try deliver()
        XCTAssertEqual(try lua.execute("table.sort(seen) return table.concat(seen, ' ')"), ["bluetooth1 bluetooth72"])
        try lua.execute("button:stop()")
        XCTAssertEqual(radio.watched, ["\(FakeRadio.strap)/rate"])
        assertError("trigger.use('bluetooth')", contains: "needs a 'device'")
        assertError("trigger.use({'bluetooth', device = 'Board'})", contains: "needs the 'name' of a value")
        assertError("trigger.use({'bluetooth', device = 'Board', name = 'hue'})", contains: "has no 'hue'")
        assertError("trigger.use({'bluetooth', devise = 'Board'})", contains: "unknown argument 'devise'")
    }

    func testEndOfTheScriptEndsEverything() throws {
        try lua.execute("""
            bluetooth.connect("Board"):on_value({"FFE1", on_event = print})
            bluetooth.watch(print)
            """)
        sensing.stop()
        XCTAssertEqual(radio.connected, [])
        XCTAssertEqual(radio.watched, [])
        XCTAssertEqual(radio.scanCount, 0)
        XCTAssertFalse(sensing.isListening)
    }

    func testWithoutBluetooth() throws {
        XCTAssertEqual(try lua.execute("return bluetooth.state(), bluetooth.authorize()"), ["on", true])
        radio.isAllowed = false
        XCTAssertEqual(try lua.execute("return bluetooth.state(), bluetooth.authorize()"), ["not_allowed", false])
        for call in ["devices({seconds = 0.1})", "find('x')", "connect('x')", "watch(print)"] {
            assertFailure(lua, "bluetooth.\(call)", .permissionDenied, contains: "may not use Bluetooth")
        }
        XCTAssertFalse(sensing.isListening)
        try make(onScreen: false)
        assertFailure(lua, "bluetooth.watch(print)", .unavailable, contains: "only works in a script on screen")
        lua = try LuaInterpreter()
        assertFailure(lua, "bluetooth.devices()", .unavailable, contains: "Bluetooth only works in a script on screen")
    }

    func testWorksWithoutOtherLibraries() throws {
        try make(libraries: [.bluetooth])
        XCTAssertEqual(try lua.execute("""
            local board = bluetooth.connect("Board")
            return board:write({"FFE1", value = "a"}), board:read("FFE1") == "\\255\\254\\1\\2", board:read({"model_number", format = "text"})
            """), [true, true, "ESP32\0\0"])
    }

    func testStoppingTheScriptEndsTheWait() throws {
        lua = try LuaInterpreter(configuration: LuaConfiguration(timeLimit: 0.3, sensing: sensing))
        let start = Date()
        XCTAssertThrowsError(try lua.execute("bluetooth.connect('\(FakeRadio.far)')")) { error in
            XCTAssertEqual((error as? LuaError)?.kind, .timeLimit)
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testHex() {
        XCTAssertEqual(Data([0, 171, 255]).hex, "00abff")
        XCTAssertEqual(Data(hex: "00abff"), Data([0, 171, 255]))
        XCTAssertNil(Data(hex: "0"))
        XCTAssertNil(Data(hex: "zz"))
    }
}
