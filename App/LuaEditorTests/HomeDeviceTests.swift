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
            local r, err = http.get(hub, {trust = trust})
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

    func testAsksForTheLocalNetwork() {
        XCTAssertNotNil(Bundle.main.object(forInfoDictionaryKey: "NSLocalNetworkUsageDescription"))
    }
}
