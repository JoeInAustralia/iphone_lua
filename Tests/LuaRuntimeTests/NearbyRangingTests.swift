#if canImport(CryptoKit) || canImport(Crypto)
import Foundation
import XCTest
@testable import LuaRuntime

/// The room that the phones are in: measures between sessions that run with
/// each other's tokens, again and again, as Nearby Interaction does.
final class FakeSpace: @unchecked Sendable {
    final class Session: LuaNearbyRangingSession, @unchecked Sendable {
        let token: Data
        let space: FakeSpace
        let ranger: Ranger
        let handler: @Sendable (LuaNearbyRangingEvent) -> Void

        init(number: Int, space: FakeSpace, ranger: Ranger, handler: @escaping @Sendable (LuaNearbyRangingEvent) -> Void) {
            token = Data("token \(number) \(UUID())".utf8)
            self.space = space
            self.ranger = ranger
            self.handler = handler
        }

        func run(with peerToken: Data, camera: Bool) {
            if let refusal = ranger.refusal { return handler(.failed(refusal)) }
            space.lock.withLock { space.running[token] = (self, peerToken, camera) }
        }

        func stop() {
            let peer = space.lock.withLock { () -> Session? in
                guard let peerToken = space.running.removeValue(forKey: token)?.peer,
                      let peer = space.running[peerToken], peer.peer == token else { return nil }
                return peer.session
            }
            peer?.handler(.ended)
        }
    }

    final class Ranger: LuaNearbyRanger, @unchecked Sendable {
        let space: FakeSpace
        let isSupported: Bool
        var refusal: LuaServiceError?
        var cameraRefusal: LuaServiceError?

        init(_ space: FakeSpace, isSupported: Bool = true) {
            self.space = space
            self.isSupported = isSupported
        }

        func prepare(camera: Bool) async throws { if let cameraRefusal { throw cameraRefusal } }

        func makeSession(handler: @escaping @Sendable (LuaNearbyRangingEvent) -> Void) throws -> any LuaNearbyRangingSession {
            Session(number: space.lock.withLock {
                space.made += 1
                return space.made
            }, space: space, ranger: self, handler: handler)
        }
    }

    fileprivate let lock = NSLock()
    fileprivate var running: [Data: (session: Session, peer: Data, camera: Bool)] = [:]
    fileprivate var made = 0
    private var isLost = false
    private var timer: DispatchSourceTimer?
    private var position = LuaNearbyPosition(distance: 2.5, angle: -30.5, elevation: 5.5)

    init() {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "FakeSpace"))
        timer.schedule(deadline: .now(), repeating: 0.02)
        timer.setEventHandler { [weak self] in self?.measure() }
        timer.resume()
        self.timer = timer
    }

    deinit { timer?.cancel() }

    var sessionsMade: Int { lock.withLock { made } }
    var isQuiet: Bool { lock.withLock { running.isEmpty } }
    var cameras: Int { lock.withLock { running.values.filter(\.camera).count } }

    private var pairs: [Session] {
        lock.withLock { running.values.filter { running[$0.peer]?.peer == $0.session.token }.map(\.session) }
    }

    fileprivate func measure() {
        guard let position = lock.withLock({ isLost ? nil : self.position }) else { return }
        for session in pairs { session.handler(.moved(position)) }
    }

    func move(to position: LuaNearbyPosition) {
        lock.withLock { (self.position, isLost) = (position, false) }
    }

    func lose() {
        lock.withLock { isLost = true }
        for session in pairs { session.handler(.lost) }
    }

    /// iOS ends all sessions, as it does now and then.
    func breakDown() {
        let all = lock.withLock {
            defer { running = [:] }
            return running.values.map(\.session)
        }
        for session in all { session.handler(.ended) }
    }
}

final class NearbyRangingTests: XCTestCase {
    /// Phones that go end their connections.
    private var phones: [TestPhone] = []

    private func waitFor(_ what: String, seconds: TimeInterval = 10, line: UInt = #line, _ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            guard Date() < deadline else { return XCTFail("no \(what)", line: line) }
            Thread.sleep(forTimeInterval: 0.005)
        }
    }

    /// Alex hosts, and Sam has joined.
    private func meet(_ space: FakeSpace, _ alexs: FakeSpace.Ranger? = nil, _ sams: FakeSpace.Ranger? = nil,
                      host: String = "") throws -> (alex: TestPhone, sam: TestPhone) {
        let air = FakeAir()
        let alex = try TestPhone("Alex", on: air, ranger: alexs ?? FakeSpace.Ranger(space))
        let sam = try TestPhone("Sam", on: air, ranger: sams ?? FakeSpace.Ranger(space))
        phones += [alex, sam]
        try alex.run("host = nearby.host({'game', on_join = function(phone) guest = phone \(host) end})")
        try sam.run("""
            p = assert(nearby.join('game'))
            local last
            function show(event)
              local text = table.concat({tostring(event.distance), tostring(event.angle), tostring(event.elevation),
                tostring(event.height), tostring(event.reason), tostring(event.code)}, "\\t")
              if text ~= last then print(text) end
              last = text
            end
            """)
        waitFor("joining") { (try? alex.then("return guest ~= nil")) == [.boolean(true)] }
        return (alex, sam)
    }

    func testReadsThePosition() throws {
        let space = FakeSpace()
        let (alex, sam) = try meet(space)
        try sam.then("show(assert(p:read_position()))")
        XCTAssertEqual(sam.text, "2.5\t-30.5\t5.5\tnil\tnil\tnil\n")
        // Both ways at once, and with the same sessions.
        try alex.then("print(guest:read_position({timeout = 5}).distance)")
        XCTAssertEqual(alex.text, "2.5\n")
        space.move(to: LuaNearbyPosition(distance: 3.5, height: .above))
        Thread.sleep(forTimeInterval: 0.1)
        XCTAssertEqual(try sam.then("local a = p:read_position() return a.distance, a.angle, a.height"),
                       [.number(3.5), .nil, .string("above")])
        XCTAssertEqual(space.sessionsMade, 2)
        XCTAssertFalse(sam.nearby.isListening)
        // Nobody asks any more.
        waitFor("silence", seconds: 8) { space.isQuiet }
    }

    func testWatchesThePosition() throws {
        let space = FakeSpace()
        let (_, sam) = try meet(space)
        try sam.then("listener = assert(p:on_position(function(e) assert(e.phone == p and e.elapsed) show(e) end))")
        XCTAssertTrue(sam.nearby.isListening)
        waitFor("first") { sam.text == "2.5\t-30.5\t5.5\tnil\tnil\tnil\n" }
        space.lose()
        space.lose()
        waitFor("loss") { sam.text.contains("Alex is out of reach\tunavailable\n") }
        space.move(to: LuaNearbyPosition(distance: 1.5))
        waitFor("return") { sam.text.hasSuffix("1.5\tnil\tnil\tnil\tnil\tnil\n") }
        XCTAssertEqual(sam.text.components(separatedBy: "out of reach").count, 2, "told twice")
        try sam.then("listener:stop() listener:stop()")
        XCTAssertFalse(sam.nearby.isListening)
        waitFor("silence") { space.isQuiet }
        let text = sam.text
        space.move(to: LuaNearbyPosition(distance: 4.5))
        Thread.sleep(forTimeInterval: 0.05)
        XCTAssertEqual(sam.text, text)
    }

    /// Each side goes on while the other stops and starts.
    func testBothWatch() throws {
        let space = FakeSpace()
        let (alex, sam) = try meet(space, host: "a = phone:on_position(function(e) print(e.distance) end)")
        try sam.then("b = p:on_position(function(e) print(e.distance) end)")
        waitFor("both") { alex.text.hasSuffix("2.5\n") && sam.text.hasSuffix("2.5\n") }
        try sam.then("b:stop()")
        Thread.sleep(forTimeInterval: 0.05)
        space.move(to: LuaNearbyPosition(distance: 3.5))
        waitFor("Alex's") { alex.text.hasSuffix("3.5\n") }
        XCTAssertFalse(sam.text.contains("3.5"))
        try alex.then("a:stop()")
        waitFor("silence") { space.isQuiet }
        for _ in 0..<5 { try sam.then("b = p:on_position(function(e) print(e.distance) end) b:stop()") }
        try sam.then("b = p:on_position(function(e) print(e.distance) end)")
        waitFor("Sam's") { sam.text.hasSuffix("3.5\n") }
    }

    func testOneListenerStopsAnother() throws {
        let space = FakeSpace()
        let (_, sam) = try meet(space)
        try sam.then("""
            local second
            p:on_position(function(e) print("first", e.distance) second:stop() end)
            second = p:on_position(function(e) print("second") end)
            """)
        waitFor("first") { sam.text.contains("first\t2.5") }
        space.move(to: LuaNearbyPosition(distance: 3.5))
        waitFor("next") { sam.text.contains("first\t3.5") }
        XCTAssertFalse(sam.text.contains("second"))
    }

    func testNewSessionsAfterABreakdown() throws {
        let space = FakeSpace()
        let (_, sam) = try meet(space)
        try sam.then("p:on_position(show)")
        waitFor("first") { sam.text.contains("2.5") }
        space.breakDown()
        waitFor("loss") { sam.text.contains("out of reach") }
        space.move(to: LuaNearbyPosition(distance: 7.5))
        waitFor("new sessions") { sam.text.hasSuffix("7.5\tnil\tnil\tnil\tnil\tnil\n") }
        // They have settled: no side keeps making new ones.
        let made = space.sessionsMade
        Thread.sleep(forTimeInterval: 2.5)
        XCTAssertEqual(space.sessionsMade, made)
    }

    func testTheConnectionEnds() throws {
        let space = FakeSpace()
        let (alex, sam) = try meet(space)
        try sam.then("p:on_position(show)")
        waitFor("first") { sam.text.contains("2.5") }
        alex.nearby.stop()
        waitFor("end") { sam.text.hasSuffix("nil\tnil\tnil\tnil\tnot connected\tdisconnected\n") }
        XCTAssertFalse(sam.nearby.isListening)
        waitFor("silence") { space.isQuiet }
        XCTAssertEqual(try sam.then("return p:read_position()"),
                       [.nil, .string("not connected"), .string("disconnected")])
    }

    func testTheOtherPhoneMayNot() throws {
        let space = FakeSpace(), alexs = FakeSpace.Ranger(space)
        alexs.refusal = LuaServiceError("no", .permissionDenied)
        let (_, sam) = try meet(space, alexs)
        XCTAssertEqual(try sam.then("return p:read_position()").last, .string("permission_denied"))
        try sam.then("p:on_position(show)")
        waitFor("reason") { sam.text.contains("Alex may not measure distances; allow it there in Settings") }
        XCTAssertFalse(sam.nearby.isListening)
        // Once the user has allowed it, asking again works.
        alexs.refusal = nil
        XCTAssertEqual(try sam.then("return p:read_position().distance"), [.number(2.5)])
    }

    func testWithoutTheChip() throws {
        let space = FakeSpace()
        let (alex, sam) = try meet(space, FakeSpace.Ranger(space, isSupported: false))
        XCTAssertEqual(try alex.then("return select(3, guest:read_position())"), [.string("unsupported")])
        XCTAssertEqual(try sam.then("return p:on_position(show)"),
                       [.nil, .string("Alex cannot measure distances, or has an older version of this app"),
                        .string("unsupported")])
        XCTAssertFalse(sam.nearby.isListening)
    }

    func testTheCamera() throws {
        let space = FakeSpace(), sams = FakeSpace.Ranger(space)
        let (_, sam) = try meet(space, nil, sams)
        try sam.then("a = p:on_position(show) b = p:on_position({show, camera = true})")
        waitFor("camera") { space.cameras == 1 }
        try sam.then("b:stop()")
        waitFor("no camera") { space.cameras == 0 && !space.isQuiet }
        sams.cameraRefusal = LuaServiceError("in use", .busy)
        XCTAssertEqual(try sam.then("return p:read_position({camera = true})"), [.nil, .string("in use"), .string("busy")])
    }

    func testTimeout() throws {
        let space = FakeSpace()
        // Connected, but too far apart to measure.
        let (_, sam) = try meet(space, FakeSpace.Ranger(FakeSpace()))
        XCTAssertEqual(try sam.then("return p:read_position({timeout = 0.2})"),
                       [.nil, .string("Alex was not found; move the phones closer together"), .string("timeout")])
        XCTAssertThrowsError(try sam.then("p:read_position({timeout = -1})"))
    }

    func testDirections() {
        func check(_ x: Double, _ y: Double, _ z: Double, _ angle: Double, _ elevation: Double, line: UInt = #line) {
            let position = LuaNearbyPosition(distance: 1, x: x, y: y, z: z)
            XCTAssertEqual(position.angle!, angle, accuracy: 0.001, line: line)
            XCTAssertEqual(position.elevation!, elevation, accuracy: 0.001, line: line)
        }
        check(0, 0, -1, 0, 0)
        check(1, 0, 0, 90, 0)
        check(-0.5, 0, -0.5, -45, 0)
        check(0, 0.5, -0.5, 0, 45)
        check(0, -0.5, -0.5, 0, -45)
    }
}
#endif
