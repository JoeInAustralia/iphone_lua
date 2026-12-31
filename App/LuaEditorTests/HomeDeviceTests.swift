import XCTest
@testable import LuaEditor

/// Devices on the home network, with this app's App Transport Security
/// settings. The Simulator has no Local Network permission to test.
@MainActor
final class HomeDeviceTests: XCTestCase {
    private func output(_ code: String) async -> String {
        let runner = RunController()
        runner.run(code)
        await runner.waitUntilFinished()
        return runner.entries.map(\.text).joined()
    }

    /// This computer's address on its network, as a device would have.
    private func networkAddress() throws -> String {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { throw XCTSkip("no network interfaces") }
        defer { freeifaddrs(first) }
        for interface in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let address = interface.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  String(cString: interface.pointee.ifa_name).hasPrefix("en") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0,
                              NI_NUMERICHOST) == 0 else { continue }
            return String(cString: host)
        }
        throw XCTSkip("not on a network")
    }

    func testTrustsADeviceByItsAddress() async throws {
        let server = try DeviceServer(.hub)
        defer { server.stop() }
        let address = server.address(host: try networkAddress())
        let text = await output("""
            local hub = "\(address)"
            local trust = assert(http.fingerprint(hub))
            local r, err = http.get({hub, trust = trust})
            print("trusted", r and r.body or err)
            print("ordinary", http.get(hub))
            """)
        XCTAssertTrue(text.contains("trusted\thello"), text)
        XCTAssertTrue(text.contains("ordinary\tnil"), text)
    }

    func testReachesAPlainDeviceByItsAddress() async throws {
        let server = try DeviceServer(nil)
        defer { server.stop() }
        let address = server.address(host: try networkAddress())
        let text = await output("""
            local r, err = http.get("\(address)")
            print("plain", r and r.body or err)
            """)
        XCTAssertTrue(text.contains("plain\thello"), text)
    }

    /// Two scripts, as on two devices: one shows a page and announces it,
    /// the other finds it with Bonjour and opens it.
    func testFindsAndOpensAScriptsPage() async {
        let name = "test " + UUID().uuidString.prefix(8)
        let server = RunController()
        server.run("""
            local server = assert(webserver.start({port = 0, on_request = function(request)
              print("asked for", request.path)
              return "<h1>" .. request.query.name .. "</h1>"
            end}))
            assert(bonjour.advertise({"\(name)", type = "_http._tcp", port = server.port, details = {path = "/scores"}}))
            print("serving")
            """)
        let deadline = Date().addingTimeInterval(30)
        while !server.entries.contains(where: { $0.text.contains("Listening") }) {
            guard Date() < deadline, server.isRunning else {
                return XCTFail(server.entries.map(\.text).joined())
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
        let text = await output("""
            local mine
            for _ = 1, 10 do
              for _, service in ipairs(assert(bonjour.services({"_http._tcp", seconds = 1}))) do
                if service.name == "\(name)" then mine = service end
              end
              if mine then break end
            end
            assert(mine, "not found")
            local r, err = http.get("http://" .. mine.host .. ":" .. mine.port .. mine.details.path .. "?name=Sam")
            print("page", r and r.body or err)
            print(select(2, bonjour.services("_unknown._tcp")))
            """)
        XCTAssertTrue(text.contains("page\t<h1>Sam</h1>"), text)
        XCTAssertTrue(text.contains("'_unknown._tcp' is not one of them"), text)
        XCTAssertTrue(server.entries.contains { $0.text.contains("asked for\t/scores") })
        server.stop()
    }

    func testAsksForTheLocalNetwork() {
        XCTAssertNotNil(Bundle.main.object(forInfoDictionaryKey: "NSLocalNetworkUsageDescription"))
    }
}
