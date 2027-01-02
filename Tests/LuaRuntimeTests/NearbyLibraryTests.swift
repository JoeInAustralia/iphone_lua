#if canImport(CryptoKit) || canImport(Crypto)
import Foundation
import XCTest
@testable import LuaRuntime

/// A connection between two phones in memory.
final class FakeConnection: LuaNearbyConnection, @unchecked Sendable {
    private let lock = NSLock()
    private var received = Data()
    private var isOver = false
    private weak var peer: FakeConnection?
    private var strongPeer: FakeConnection?
    /// Everything sent, as someone listening in would see it.
    private(set) var sent = Data()
    /// Changes what is sent, given the number of the message.
    var tamper: ((Int, Data) -> Data)?
    private var count = 0

    static func pair() -> (FakeConnection, FakeConnection) {
        let a = FakeConnection(), b = FakeConnection()
        a.strongPeer = b
        b.strongPeer = a
        return (a, b)
    }

    func send(_ data: Data, completion: @escaping @Sendable (Error?) -> Void) {
        let data = lock.withLock {
            count += 1
            sent += data
            return tamper?(count, data) ?? data
        }
        strongPeer?.lock.withLock { strongPeer?.received += data }
        completion(nil)
    }

    func receive(_ count: Int) async throws -> Data {
        while true {
            let (data, over): (Data?, Bool) = lock.withLock {
                guard received.count >= count else { return (nil, isOver) }
                defer { received = Data(received.dropFirst(count)) }
                return (Data(received.prefix(count)), false)
            }
            if let data { return data }
            if over || Task.isCancelled { throw NearbyError.closed }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    func close() { cancel() }
    func cancel() {
        lock.withLock { isOver = true }
        strongPeer?.lock.withLock { strongPeer?.isOver = true }
    }
}

/// The phones that can find each other.
final class FakeAir: LuaNearbyNetwork, @unchecked Sendable {
    private struct Activity: LuaNearbyActivity {
        var key: String?
        var onStop: @Sendable () -> Void
        func stop() { onStop() }
    }

    private let lock = NSLock()
    private var services: [String: (LuaNearbyService, @Sendable (any LuaNearbyConnection) -> Void)] = [:]
    private var browsers: [String: @Sendable ([LuaNearbyService]) -> Void] = [:]
    private var _connections: [FakeConnection] = []
    var isDenied = false

    var connections: [FakeConnection] { lock.withLock { _connections } }
    var isQuiet: Bool { lock.withLock { services.isEmpty && browsers.isEmpty } }

    private func tell() {
        let (list, browsers) = lock.withLock { (services.values.map(\.0), Array(self.browsers.values)) }
        for browser in browsers { browser(list) }
    }

    func advertise(room: String, phone: String, onChange: @escaping @Sendable (LuaNearbyStatus) -> Void,
                   onConnection: @escaping @Sendable (any LuaNearbyConnection) -> Void) -> any LuaNearbyActivity {
        let key = UUID().uuidString
        lock.withLock { services[key] = (LuaNearbyService(key: key, room: room, phone: phone), onConnection) }
        onChange(.ready)
        tell()
        return Activity(key: key) { [weak self] in
            self?.lock.withLock { _ = self?.services.removeValue(forKey: key) }
        }
    }

    func browse(onChange: @escaping @Sendable (LuaNearbyStatus) -> Void,
                onFound: @escaping @Sendable ([LuaNearbyService]) -> Void) -> any LuaNearbyActivity {
        let key = UUID().uuidString
        onChange(isDenied ? .denied : .ready)
        lock.withLock { browsers[key] = onFound }
        if !isDenied { tell() }
        return Activity(key: nil) { [weak self] in
            self?.lock.withLock { _ = self?.browsers.removeValue(forKey: key) }
        }
    }

    func connect(to service: LuaNearbyService) async throws -> any LuaNearbyConnection {
        guard let accept = lock.withLock({ services[service.key]?.1 }) else { throw NearbyError.closed }
        let (mine, theirs) = FakeConnection.pair()
        lock.withLock { _connections.append(mine) }
        accept(theirs)
        return mine
    }
}

final class FakeMemory: LuaNearbyMemory, @unchecked Sendable {
    private let lock = NSLock()
    private let key: Data
    private var name: String?
    private var _allowed: Set<String> = []

    init(name: String?, key: Data = LuaNearby.makeIdentity()) {
        self.name = name
        self.key = key
    }

    var allowed: Set<String> { lock.withLock { _allowed } }
    func identity() throws -> Data { key }
    var phoneName: String? { lock.withLock { name } }
    func setPhoneName(_ name: String) { lock.withLock { self.name = name } }
    func isAllowed(_ id: String, in script: String) -> Bool { allowed.contains(script + " " + id) }
    func allow(_ id: String, name: String, in script: String) {
        lock.withLock { _ = _allowed.insert(script + " " + id) }
    }
}

/// A phone that runs a script, with a user who answers its questions.
final class TestPhone: @unchecked Sendable {
    let memory: FakeMemory
    let nearby: LuaNearby
    let lua: LuaInterpreter
    private let output = OutputLog()
    private let lock = NSLock()
    private var _dialogs: [LuaDialog] = []
    private var ran = false
    private let queue = DispatchQueue(label: "TestPhone")

    var dialogs: [LuaDialog] { lock.withLock { _dialogs } }
    var text: String { output.text }

    /// `answer` gives the button to tap, or `nil` to wait until the dialog
    /// goes away by itself.
    init(_ name: String?, on air: FakeAir, script: String = "game.lua", memory: FakeMemory? = nil,
         ranger: (any LuaNearbyRanger)? = nil,
         answer: @escaping @Sendable (LuaDialog) -> LuaDialogResponse? = { _ in LuaDialogResponse(button: 2) }) throws {
        self.memory = memory ?? FakeMemory(name: name)
        nearby = LuaNearby(script: script, network: air, memory: self.memory, ranger: ranger)
        let output = output
        lua = try LuaInterpreter(configuration: LuaConfiguration(nearby: nearby)) { output.add($1) }
        nearby.present = { [weak self] dialog in
            self?.lock.withLock { self?._dialogs.append(dialog) }
            if let response = answer(dialog) { return response }
            while !Task.isCancelled { try? await Task.sleep(nanoseconds: 1_000_000) }
            return LuaDialogResponse(button: 1)
        }
        nearby.onEvent = { [weak self] event in
            guard let self else { return }
            self.queue.async {
                // As in the app, events count once the last line has run.
                guard self.lock.withLock({ self.ran }) else { return }
                do { try self.lua.send(event) } catch { output.add("error: \(error)\n") }
            }
        }
    }

    deinit { nearby.stop() }

    /// Runs a script to its last line, after which it takes events.
    func run(_ code: String) throws {
        try queue.sync {
            try lua.execute(code)
            lock.withLock { ran = true }
        }
        nearby.eventsStarted()
    }

    /// Runs code while the script goes on.
    @discardableResult
    func then(_ code: String) throws -> [LuaValue] { try queue.sync { try lua.execute(code) } }
}

private final class OutputLog: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = ""
    var text: String { lock.withLock { stored } }
    func add(_ text: String) { lock.withLock { stored += text } }
}

final class NearbyLibraryTests: XCTestCase {
    private func waitFor(_ what: String, seconds: TimeInterval = 10, line: UInt = #line, _ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            guard Date() < deadline else { return XCTFail("no \(what)", line: line) }
            Thread.sleep(forTimeInterval: 0.005)
        }
    }

    private let echo = """
        host = nearby.host({"game",
          on_join = function(phone) print("join " .. phone.name) end,
          on_leave = function(phone) print("leave " .. phone.name) end,
          on_message = function(event)
            print("got " .. tostring(event.message) .. " from " .. event.phone.name)
            return event.message
          end,
        })
        """

    // MARK: Connecting

    func testFirstMeetingAsksBothUsersWithTheSameCode() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex's iPhone", on: air), sam = try TestPhone("Sam's iPhone", on: air)
        try alex.run(echo)
        try sam.run("p = assert(nearby.join('game')) print(p.name, p:send('hello'))")
        XCTAssertEqual(sam.text, "Alex's iPhone\ttrue\n")
        waitFor("message") { alex.text.contains("got hello from Sam's iPhone") }
        XCTAssertTrue(alex.text.hasPrefix("join Sam's iPhone\n"))

        XCTAssertEqual(alex.dialogs.map(\.title), ["Allow Sam's iPhone?"])
        XCTAssertEqual(sam.dialogs.map(\.title), ["Connect to Alex's iPhone?"])
        func code(_ dialog: LuaDialog) -> String { String(dialog.message!.suffix(7)) }
        XCTAssertEqual(code(alex.dialogs[0]), code(sam.dialogs[0]))
        XCTAssertNotNil(code(sam.dialogs[0]).range(of: #"^\d{3} \d{3}$"#, options: .regularExpression))
        XCTAssertTrue(alex.dialogs[0].message!.contains("game.lua"))
    }

    func testPhonesThatHaveMetAreNotAskedAgain() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air), sam = try TestPhone("Sam", on: air)
        try alex.run(echo)
        let id = try sam.then("local p = assert(nearby.join('game')) p:disconnect() return p.id")
        waitFor("leaving") { alex.text.contains("leave Sam") }
        XCTAssertEqual(id, try sam.then("return assert(nearby.join('game')).id"))
        XCTAssertEqual(id, try alex.then("return nearby.me().id"))
        XCTAssertEqual(alex.dialogs.count, 1)
        XCTAssertEqual(sam.dialogs.count, 1)
    }

    func testPermissionIsForOneScript() throws {
        let air = FakeAir()
        let samsMemory = FakeMemory(name: "Sam"), alexsMemory = FakeMemory(name: "Alex")
        for (script, questions) in [("game.lua", 1), ("camera.lua", 1), ("game.lua", 0)] {
            let alex = try TestPhone(nil, on: air, script: script, memory: alexsMemory)
            let sam = try TestPhone(nil, on: air, script: "remote.lua", memory: samsMemory) { dialog in
                // Sam's script knows Alex after the first time, and shows
                // the code for Alex to compare.
                dialog.kind == .confirm ? LuaDialogResponse(button: 2) : nil
            }
            try alex.run(echo)
            try sam.run("assert(nearby.join('game'))")
            waitFor("joining") { alex.text == "join Sam\n" }
            XCTAssertEqual(alex.dialogs.count, questions, script)
            alex.nearby.stop()
            waitFor("silence") { air.isQuiet }
        }
        XCTAssertEqual(alexsMemory.allowed.count, 2)
    }

    /// Only one of the two has forgotten the other: both need the code.
    func testAPhoneThatKnowsTheOtherShowsTheCode() throws {
        let air = FakeAir()
        let sams = FakeMemory(name: "Sam")
        let alex = try TestPhone("Alex", on: air) { _ in
            Thread.sleep(forTimeInterval: 0.2)  // time to look at the other phone
            return LuaDialogResponse(button: 2)
        }
        sams.allow(try LuaNearby.id(ofIdentity: alex.memory.identity()), name: "Alex", in: "game.lua")
        let sam = try TestPhone(nil, on: air, memory: sams) { _ in nil }
        try alex.run(echo)
        try sam.run("assert(nearby.join('game'))")
        XCTAssertEqual(sam.dialogs.map(\.title), ["Connecting to Alex"])
        XCTAssertEqual(sam.dialogs.first?.message?.suffix(7), alex.dialogs.first?.message?.suffix(7))
    }

    func testRefusing() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air) { _ in LuaDialogResponse(button: 1) }
        // Sam's question goes away when Alex refuses.
        let sam = try TestPhone("Sam", on: air) { _ in nil }
        try alex.run(echo)
        try sam.run("print(nearby.join('game')) print(nearby.join('game'))")
        XCTAssertEqual(sam.text, String(repeating: "nil\tAlex refused the connection\tpermission_denied\n", count: 2))
        XCTAssertEqual(alex.dialogs.count, 1, "asked again")
        XCTAssertEqual(alex.text, "")
        XCTAssertTrue(alex.memory.allowed.isEmpty)
        XCTAssertTrue(sam.memory.allowed.isEmpty)
    }

    func testTheJoiningUserCanRefuse() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air) { _ in nil }
        let sam = try TestPhone("Sam", on: air) { _ in LuaDialogResponse(button: 1) }
        try alex.run(echo)
        try sam.run("print(nearby.join('game'))")
        XCTAssertEqual(sam.text, "nil\tAlex was not connected\tpermission_denied\n")
        XCTAssertTrue(alex.memory.allowed.isEmpty)
    }

    func testAScriptDecidesByItself() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air), sam = try TestPhone("Sam", on: air), kim = try TestPhone("Kim", on: air)
        let sams = try LuaNearby.id(ofIdentity: sam.memory.identity())
        try alex.run("""
            local players = {["\(sams)"] = "Gandalf"}
            nearby.host({"game",
              allow = function(phone) return players[phone.id] ~= nil end,
              on_join = function(phone) print(players[phone.id]) end,
            })
            """)
        let trusting = "print(nearby.join({'game', allow = function(phone) return phone.name == 'Alex' end}))"
        try sam.run(trusting)
        try kim.run(trusting)
        waitFor("player") { alex.text == "Gandalf\n" }
        XCTAssertEqual(sam.text, "phone: Alex\n")
        XCTAssertEqual(kim.text, "nil\tAlex refused the connection\tpermission_denied\n")
        XCTAssertTrue((alex.dialogs + sam.dialogs + kim.dialogs).isEmpty)
        XCTAssertTrue(alex.memory.allowed.isEmpty, "the script keeps its own list")
    }

    func testAScriptCanHaveTheUserAsked() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air), sam = try TestPhone("Sam", on: air)
        try alex.run("""
            local known = {}
            nearby.host({"game",
              allow = function(phone) return known[phone.id] or "ask" end,
              on_join = function(phone) known[phone.id] = true print("join") end,
            })
            """)
        try sam.run("assert(nearby.join('game')):disconnect()")
        waitFor("first") { alex.text == "join\n" }
        try sam.then("assert(nearby.join('game'))")
        waitFor("second") { alex.text == "join\njoin\n" }
        XCTAssertEqual(alex.dialogs.count, 1)
    }

    func testNobodyThere() throws {
        let air = FakeAir()
        let sam = try TestPhone("Sam", on: air)
        try sam.run("print(nearby.join({'game', timeout = 0.1}))")
        XCTAssertEqual(sam.text, "nil\tno phone nearby hosts 'game'\tnot_found\n")
        air.isDenied = true
        try sam.then("print(nearby.join({'game', timeout = 0.1}))")
        XCTAssertTrue(sam.text.contains("may not use the local network"))
        XCTAssertFalse(sam.nearby.isListening)
    }

    func testChoosingBetweenHosts() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air), kim = try TestPhone("Kim", on: air)
        try alex.run(echo)
        try kim.run(echo)
        let sam = try TestPhone("Sam", on: air) { dialog in
            LuaDialogResponse(button: dialog.title == "Which Phone?" ? 3 : 2)
        }
        try sam.run("print(nearby.join('game').name)")
        XCTAssertEqual(sam.dialogs.first?.buttons, ["Cancel", "Alex", "Kim"])
        XCTAssertEqual(sam.text, "Kim\n")
    }

    func testAsksForThePhonesNameOnce() throws {
        let sam = try TestPhone(nil, on: FakeAir()) { _ in LuaDialogResponse(button: 2, text: " Sam's\n phone ") }
        try sam.run("print(nearby.me().name) print(nearby.me().name)")
        XCTAssertEqual(sam.text, "Sam's phone\nSam's phone\n")
        XCTAssertEqual(sam.dialogs.map(\.kind), [.prompt])
    }

    // MARK: Messages

    func testValuesArriveAsTheyWere() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air), sam = try TestPhone("Sam", on: air)
        try alex.run(echo)
        try sam.run("""
            p = assert(nearby.join('game'))
            local all = {}
            for i = 0, 255 do all[#all + 1] = string.char(i) end
            local bytes = table.concat(all)
            assert(p:ask(bytes) == bytes)
            assert(p:ask("") == "")
            assert(p:ask(42) == 42 and math.type(p:ask(42)) == "integer")
            assert(p:ask(false) == false)
            local t = p:ask({roll = {3, 5}, name = "Zoë"})
            assert(t.roll[2] == 5 and t.name == "Zoë")
            local big = ("x"):rep(3000000)
            assert(p:ask(big) == big)
            """)
        XCTAssertFalse(alex.text.contains("error"))
    }

    func testMistakes() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air), sam = try TestPhone("Sam", on: air)
        try alex.run(echo)
        try sam.run("p = assert(nearby.join('game'))")
        for (code, message) in [
            ("nearby.host(true)", "nearby.host: 'name' must be a string, not true"),
            ("nearby.host('')", "'name' must have 1 to 60 bytes"),
            ("nearby.host({'a', on_mesage = print})", "nearby.host: unknown argument 'on_mesage'"),
            ("nearby.join({'a', timeout = 'x'})", "nearby.join: 'timeout' must be a number, not a string"),
            ("p.send('a')", "with a colon, as in phone:send("),
            ("p:send()", "phone:send: 'value' is missing"),
            ("p:send(print)", "phone:send: 'value' must be a string"),
            ("p:send(('x'):rep(17000000))", "the message is too large: at most 16 MB"),
        ] {
            XCTAssertThrowsError(try sam.then("\n" + code), code) { error in
                let error = error as? LuaError
                XCTAssertTrue(error?.message.contains(message) == true, "\(code): \(error?.message ?? "")")
                XCTAssertEqual(error?.line, 2, code)
            }
        }
    }

    func testMessagesComeInOrderAndBothWays() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air), sam = try TestPhone("Sam", on: air), kim = try TestPhone("Kim", on: air)
        try alex.run("""
            total = 0
            host = nearby.host({"game", on_message = function(event)
              assert(event.message == (event.phone.last or 0) + 1, "out of order")
              event.phone.last = event.message
              if event.message == 500 then event.phone:send("done") end
            end})
            """)
        for phone in [sam, kim] {
            try phone.run("""
                local p = assert(nearby.join({"game", on_message = function(event) print(event.message) end}))
                for i = 1, 500 do assert(p:send(i)) end
                """)
        }
        for phone in [sam, kim] { waitFor("answer") { phone.text == "done\n" } }
        XCTAssertEqual(try alex.then("return #host:phones(), host:send('all')"), [.integer(2), .integer(2)])
        for phone in [sam, kim] { waitFor("all") { phone.text == "done\nall\n" } }
        XCTAssertEqual(alex.text, "")
    }

    func testAskingAHostWithoutFunctions() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air), sam = try TestPhone("Sam", on: air)
        try alex.run("host = nearby.host('game')")
        try sam.run("p = assert(nearby.join('game')) print(p:ask(1))")
        XCTAssertEqual(sam.text, "nil\n")
        // Sam's script does not listen, so asking it gives nothing either.
        XCTAssertFalse(sam.nearby.isListening)
        XCTAssertEqual(try alex.then("return host:phones()[1]:ask(1)"), [.nil])
    }

    func testAnswersThatNeverCome() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air), sam = try TestPhone("Sam", on: air)
        try alex.run("nearby.host({'game', on_message = function() while not stop do end end})")
        try sam.run("p = assert(nearby.join('game')) print(p:ask(1, {timeout = 0.2}))")
        XCTAssertEqual(sam.text, "nil\tno answer from Alex\ttimeout\n")
        alex.lua.cancel()
        alex.nearby.stop()
        waitFor("end") { (try? sam.then("return p:send(1)")) != [.boolean(true)] }
        XCTAssertEqual(try sam.then("return p:ask(1)"), [.nil, .string("not connected"), .string("disconnected")])
    }

    // MARK: Ending

    func testLeaving() throws {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air), sam = try TestPhone("Sam", on: air)
        try alex.run(echo)
        try sam.run("nearby.join({'game', on_leave = function() print('gone') end}):send('last words')")
        XCTAssertTrue(sam.nearby.isListening)
        // What was sent just before the end still arrives.
        sam.nearby.stop()
        XCTAssertFalse(sam.nearby.isListening)
        waitFor("leaving") { alex.text.contains("leave Sam") }
        XCTAssertEqual(alex.text, "join Sam\ngot last words from Sam\nleave Sam\n")

        try sam.then("nearby.join({'game', on_leave = function(p) print(p.name .. ' gone') end})")
        try alex.then("host:close() host:close()")
        waitFor("leaving") { sam.text == "Alex gone\n" }
        XCTAssertFalse(sam.nearby.isListening)
        XCTAssertFalse(alex.nearby.isListening)
        XCTAssertTrue(air.isQuiet)
    }

    func testStoppingWhileWaiting() throws {
        let sam = try TestPhone("Sam", on: FakeAir())
        let started = Date()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { sam.lua.cancel() }
        XCTAssertThrowsError(try sam.run("nearby.join({'game', timeout = 60})")) {
            XCTAssertEqual(($0 as? LuaError)?.kind, .cancelled)
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 3)
    }

    func testNotAvailable() throws {
        let lua = try LuaInterpreter()
        assertFailure(lua, "nearby.join('game')", .unavailable, contains: "nearby is not available here")
    }
}

// MARK: - Security

final class NearbyChannelTests: XCTestCase {
    private func meet(_ a: FakeConnection, _ b: FakeConnection, rooms: (String, String) = ("r", "r"),
                      keys: (Data, Data) = (NearbyChannel.makeIdentity(), NearbyChannel.makeIdentity()))
        async throws -> (NearbyChannel, NearbyChannel) {
        // Either's failure ends the connection for both.
        @Sendable func open(_ connection: FakeConnection, _ role: NearbyChannel.Role, _ key: Data, _ name: String,
                  _ room: String) async throws -> NearbyChannel {
            do {
                return try await NearbyChannel.open(connection, as: role, identity: key, name: name, room: room)
            } catch {
                connection.cancel()
                throw error
            }
        }
        async let joining = open(a, .joins, keys.0, "J", rooms.0)
        async let hosting = open(b, .hosts, keys.1, "H", rooms.1)
        return try await (joining, hosting)
    }

    private func assertFails(_ what: String, _ work: () async throws -> Void) async {
        do {
            try await work()
            XCTFail("accepted \(what)")
        } catch {}
    }

    func testBothKnowWhoTheOtherIs() async throws {
        let (a, b) = FakeConnection.pair()
        let keys = (NearbyChannel.makeIdentity(), NearbyChannel.makeIdentity())
        let (joining, hosting) = try await meet(a, b, keys: keys)
        XCTAssertEqual(joining.peerID, try NearbyChannel.id(ofIdentity: keys.1))
        XCTAssertEqual(hosting.peerID, try NearbyChannel.id(ofIdentity: keys.0))
        XCTAssertEqual(joining.peerID.count, 32)
        XCTAssertEqual(joining.peerName, "H")
        XCTAssertEqual(joining.code, hosting.code)

        joining.send(NearbyFrame(kind: .ask, number: 70_000, payload: Data("secret words".utf8)))
        let frame = try await hosting.receive(atMost: 100)
        XCTAssertEqual(frame.kind, .ask)
        XCTAssertEqual(frame.number, 70_000)
        XCTAssertEqual(frame.payload, Data("secret words".utf8))
        XCTAssertNil(a.sent.range(of: Data("secret".utf8)))
    }

    func testCodesDiffer() async throws {
        var codes: Set<String> = []
        for _ in 0..<10 {
            let (a, b) = FakeConnection.pair()
            codes.insert(try await meet(a, b).0.code)
        }
        XCTAssertGreaterThan(codes.count, 8)
    }

    /// Someone who talks to both phones, as each to the other, is not the
    /// phone they expect, and the codes on the two screens differ.
    func testSomeoneInBetweenShows() async throws {
        let sam = NearbyChannel.makeIdentity(), alex = NearbyChannel.makeIdentity(), eve = NearbyChannel.makeIdentity()
        let (a, b) = FakeConnection.pair(), (c, d) = FakeConnection.pair()
        let (sams, _) = try await meet(a, b, keys: (sam, eve))
        let (_, alexs) = try await meet(c, d, keys: (eve, alex))
        XCTAssertNotEqual(sams.code, alexs.code)
        XCTAssertNotEqual(sams.peerID, try NearbyChannel.id(ofIdentity: alex))
        XCTAssertNotEqual(alexs.peerID, try NearbyChannel.id(ofIdentity: sam))
    }

    /// Each message of the start, changed on its way, ends it.
    func testChangedMessagesAreRefused() async throws {
        for number in 1...3 {
            for changesJoining in [true, false] where changesJoining || number < 3 {
                let (a, b) = FakeConnection.pair()
                (changesJoining ? a : b).tamper = { count, data in
                    guard count == number else { return data }
                    var data = data
                    data[data.count - 1] ^= 1
                    return data
                }
                await assertFails("message \(number)") { _ = try await self.meet(a, b) }
            }
        }
    }

    func testChangedAndRepeatedFramesAreRefused() async throws {
        let changes: [(Data) -> Data] = [
            { var data = $0; data[data.count - 1] ^= 1; return data },
            { $0 + $0 },
        ]
        for (index, change) in changes.enumerated() {
            let (a, b) = FakeConnection.pair()
            let (joining, hosting) = try await meet(a, b)
            a.tamper = { change($1) }
            joining.send(NearbyFrame(kind: .message, payload: Data([1, 2, 3])))
            if index == 1 { _ = try await hosting.receive(atMost: 100) }
            await assertFails("change \(index)") { _ = try await hosting.receive(atMost: 100) }
        }
    }

    func testLimitsWhatAPhoneCanSendEarly() async throws {
        let (a, b) = FakeConnection.pair()
        let (joining, hosting) = try await meet(a, b)
        joining.send(NearbyFrame(kind: .message, payload: Data(count: 5000)))
        await assertFails("a large frame") { _ = try await hosting.receive(atMost: NearbyChannel.largestEarlyFrame) }
    }

    func testRefusesItselfAndOtherRooms() async throws {
        let key = NearbyChannel.makeIdentity()
        let (a, b) = FakeConnection.pair(), (c, d) = FakeConnection.pair()
        await assertFails("itself") { _ = try await self.meet(a, b, keys: (key, key)) }
        await assertFails("another room") { _ = try await self.meet(c, d, rooms: ("a", "b")) }
    }

    func testCleansNames() {
        XCTAssertEqual(NearbyChannel.cleanName("Sam\n\u{0}'s iPhone "), "Sam's iPhone")
        XCTAssertEqual(NearbyChannel.cleanName(" \n"), "Unnamed phone")
        XCTAssertEqual(NearbyChannel.cleanName(String(repeating: "a", count: 100)).count, 40)
    }
}
#endif
