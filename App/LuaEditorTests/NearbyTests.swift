import LuaRuntime
import XCTest
@testable import LuaEditor

/// The `nearby` library in the app: the keychain, and two scripts that find
/// each other with Bonjour. Both run on this Simulator, as two phones.
@MainActor
final class NearbyTests: XCTestCase {
    private var stores: [NearbyPhones] = []

    override func tearDown() async throws {
        for store in stores { store.erase() }
        stores = []
    }

    private func store(_ name: String) -> NearbyPhones {
        let service = "nearby-test-" + UUID().uuidString
        let store = NearbyPhones(service: service)
        store.setPhoneName(name)
        stores.append(store)
        return store
    }

    private func waitFor(_ text: String, in runner: RunController, seconds: Double = 30) async {
        let deadline = Date().addingTimeInterval(seconds)
        while !runner.entries.contains(where: { $0.text.contains(text) }) {
            guard Date() < deadline else {
                return XCTFail("no \(text) in \(runner.entries.map(\.text).joined())")
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    func testKeepsTheKeyAndThePhones() throws {
        let service = "nearby-test-" + UUID().uuidString
        let first = NearbyPhones(service: service), second = NearbyPhones(service: service)
        stores.append(first)
        XCTAssertNil(first.phoneName)
        let key = try first.identity()
        first.setPhoneName(" Sam's iPhone ")
        first.allow("1234", name: "Alex", in: "game.lua")
        first.allow("5678", name: "Kim", in: "game.lua")

        XCTAssertEqual(try second.identity(), key)
        XCTAssertEqual(second.phoneName, "Sam's iPhone")
        XCTAssertTrue(second.isAllowed("1234", in: "game.lua"))
        XCTAssertFalse(second.isAllowed("1234", in: "camera.lua"))

        second.scriptsMoved([("game.lua", "games/game.lua")])
        XCTAssertEqual(second.allowed.map(\.name), ["Alex", "Kim"])
        XCTAssertTrue(second.isAllowed("1234", in: "games/game.lua"))
        XCTAssertFalse(second.isAllowed("1234", in: "game.lua"))
        second.forget(second.allowed[0])
        XCTAssertEqual(NearbyPhones(service: service).allowed.map(\.name), ["Kim"])
        second.forget(scripts: ["games/game.lua"])
        XCTAssertTrue(NearbyPhones(service: service).allowed.isEmpty)
    }

    func testTwoScriptsFindEachOther() async throws {
        let alex = store("Alex"), sam = store("Sam")
        alex.allow(try LuaNearby.id(ofIdentity: sam.identity()), name: "Sam", in: "main.lua")
        sam.allow(try LuaNearby.id(ofIdentity: alex.identity()), name: "Alex", in: "main.lua")
        let host = RunController(), guest = RunController()
        host.nearbyPhones = alex
        guest.nearbyPhones = sam
        // The Mac that runs the test may have other Simulators.
        let room = "test " + UUID().uuidString.prefix(8)

        host.run("""
            nearby.host({"\(room)",
              on_join = function(phone) print("join", phone.name) end,
              on_leave = function(phone) print("leave", phone.name) end,
              on_message = function(event) return #event.message end,
            })
            print("hosting")
            """)
        await waitFor("Listening", in: host)
        guest.run("""
            local p = assert(nearby.join("\(room)"))
            print("joined", p.name)
            print("answer", p:ask(("x"):rep(2000000)))
            """)
        await waitFor("Finished", in: guest)
        await waitFor("joined\tAlex\nanswer\t2000000", in: guest)
        await waitFor("join\tSam\nleave\tSam", in: host)
        XCTAssertTrue(host.isRunning)
        host.stop()
        await host.waitUntilFinished()
        XCTAssertFalse(host.isRunning)
    }

    /// In the Simulator, what is measured is made up.
    func testMeasuresWhereAPhoneIs() async throws {
        let alex = store("Alex"), sam = store("Sam")
        alex.allow(try LuaNearby.id(ofIdentity: sam.identity()), name: "Sam", in: "main.lua")
        sam.allow(try LuaNearby.id(ofIdentity: alex.identity()), name: "Alex", in: "main.lua")
        let host = RunController(), guest = RunController()
        host.nearbyPhones = alex
        guest.nearbyPhones = sam
        let room = "test " + UUID().uuidString.prefix(8)
        host.run("nearby.host('\(room)')")
        await waitFor("Listening", in: host)
        guest.run("""
            local p = assert(nearby.join("\(room)"))
            local position = assert(p:read_position())
            print("distance", position.distance > 1, "angle", position.angle ~= nil)
            local listener
            listener = p:on_position(function(event)
              print("event", event.distance > 1, event.phone.name)
              listener:stop()
            end)
            """)
        await waitFor("distance\ttrue\tangle\ttrue", in: guest)
        await waitFor("event\ttrue\tAlex", in: guest)
        await waitFor("Finished", in: guest)
        host.stop()
        await host.waitUntilFinished()
    }

    func testAsksToMeasure() {
        XCTAssertNotNil(Bundle.main.object(forInfoDictionaryKey: "NSNearbyInteractionUsageDescription"))
    }

    func testNobodyThere() async {
        let runner = RunController()
        runner.nearbyPhones = store("Sam")
        runner.run("print(nearby.join({'nobody hosts this', timeout = 0.5}))")
        await waitFor("nil\tno phone nearby hosts 'nobody hosts this'", in: runner)
    }

    func testInfoPlistNamesTheService() {
        let types = Bundle.main.object(forInfoDictionaryKey: "NSBonjourServices") as? [String]
        XCTAssertEqual(types?.contains(LuaSystemNearbyNetwork.serviceType), true)
    }
}
