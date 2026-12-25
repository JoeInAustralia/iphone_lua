#if canImport(Network) && canImport(Security)
import Foundation
import LuaRuntime
import XCTest

/// The `trust` option against real servers with certificates of their own.
final class DeviceTrustTests: XCTestCase {
    private var hub: DeviceServer!
    private var impostor: DeviceServer!
    private let client = LuaURLSessionClient(configuration: .ephemeral)

    override func setUpWithError() throws {
        hub = try DeviceServer(.hub)
        impostor = try DeviceServer(.impostor)
    }

    override func tearDown() {
        hub?.stop()
        impostor?.stop()
    }

    private func get(_ server: DeviceServer, _ path: String = "/", trust: DeviceServer.Certificate?,
                     headers: [String: String] = [:]) async throws -> LuaHTTPResponse {
        try await client.send(LuaHTTPRequest(url: URL(string: server.address() + path)!, headers: headers, timeout: 10,
                                             trustedFingerprint: trust?.fingerprint))
    }

    private func assertRefused(_ server: DeviceServer, _ path: String = "/", trust: DeviceServer.Certificate?,
                               line: UInt = #line) async {
        do {
            let response = try await get(server, path, trust: trust, headers: ["Authorization": "secret"])
            XCTFail("answered with \(response.status)", line: line)
        } catch {
            guard trust != nil else {
                XCTAssertTrue(error is URLError, "\(error)", line: line)
                return
            }
            XCTAssertEqual(error.localizedDescription, "the server's certificate is not the one given in 'trust'",
                           line: line)
        }
    }

    func testFingerprintIsReadWithoutSendingARequest() async throws {
        let fingerprint = try await client.fingerprint(of: URL(string: hub.address())!, timeout: 10)
        XCTAssertEqual(fingerprint, DeviceServer.Certificate.hub.fingerprint)
        XCTAssertEqual(hub.requests, [])
    }

    func testTrustedDeviceAnswers() async throws {
        for _ in 1...3 {
            let response = try await get(hub, trust: .hub)
            XCTAssertEqual(response.status, 200)
            XCTAssertEqual(String(decoding: response.body, as: UTF8.self), "hello")
        }
        XCTAssertEqual(hub.requests.count, 3)
    }

    func testOtherCertificatesGetNothing() async {
        await assertRefused(impostor, trust: .hub)
        await assertRefused(hub, trust: .impostor)
        XCTAssertEqual(impostor.requests + hub.requests, [])
    }

    /// Trust must not outlive its request: not in open connections, cached
    /// answers or remembered decisions.
    func testTrustIsForOneRequestOnly() async throws {
        await assertRefused(hub, trust: nil)
        for _ in 1...3 {
            _ = try await get(hub, trust: .hub)
            await assertRefused(hub, trust: nil)
            await assertRefused(hub, trust: .impostor)
        }
        XCTAssertEqual(hub.requests.count, 3)
    }

    func testOrdinaryAndTrustingRequestsAtTheSameTime() async throws {
        await withTaskGroup(of: Void.self) { group in
            for _ in 1...10 {
                group.addTask {
                    let response = try? await self.get(self.hub, trust: .hub)
                    XCTAssertEqual(response?.status, 200)
                }
                group.addTask { await self.assertRefused(self.hub, trust: nil) }
            }
        }
        XCTAssertEqual(hub.requests.count, 10)
    }

    func testRedirectionsAreCheckedToo() async throws {
        let same = try await get(hub, "/redirect?" + hub.address(), trust: .hub)
        XCTAssertEqual(same.status, 200)
        await assertRefused(hub, "/redirect?" + impostor.address(), trust: .hub)
        XCTAssertEqual(impostor.requests, [])
        // Plain HTTP has no certificate to check, so the script gets the
        // redirection itself.
        let plain = try DeviceServer(nil)
        defer { plain.stop() }
        let response = try await get(hub, "/redirect?" + plain.address(), trust: .hub)
        XCTAssertEqual(response.status, 302)
        XCTAssertEqual(plain.requests, [])
    }

    func testCookiesAreKeptBetweenRequests() async throws {
        _ = try await get(hub, "/sign-in", trust: .hub)
        _ = try await get(hub, trust: .hub)
        XCTAssertTrue(try XCTUnwrap(hub.requests.last).contains("Cookie: session=abc"))
    }

    func testScript() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(timeLimit: 30, http: client))
        XCTAssertEqual(try lua.execute("""
            local hub, impostor = '\(hub.address())', '\(impostor.address())'
            local trust = assert(http.fingerprint(hub))
            local r = assert(http.get(hub, {trust = trust}))
            local plain, plain_err = http.get(hub)
            local wrong, wrong_err = http.get(impostor, {trust = trust})
            return r.status, r.body, plain, type(plain_err), wrong, wrong_err
            """), [200, "hello", nil, "string", nil,
                   .string("\(impostor.address()): the server's certificate is not the one given in 'trust'")])
    }
}
#endif
