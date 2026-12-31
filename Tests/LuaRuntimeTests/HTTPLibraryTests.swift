import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
import LuaRuntime

/// Answers requests with a closure and records them.
final class FakeHTTPClient: LuaHTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [LuaHTTPRequest] = []
    private let handler: @Sendable (LuaHTTPRequest) async throws -> LuaHTTPResponse

    init(handler: @escaping @Sendable (LuaHTTPRequest) async throws -> LuaHTTPResponse) {
        self.handler = handler
    }

    var requests: [LuaHTTPRequest] {
        withLock { recorded }
    }

    func send(_ request: LuaHTTPRequest) async throws -> LuaHTTPResponse {
        withLock { recorded.append(request) }
        return try await handler(request)
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}

final class HTTPLibraryTests: XCTestCase {
    private func interpreter(_ client: (any LuaHTTPClient)?, timeLimit: TimeInterval? = nil) throws -> LuaInterpreter {
        try LuaInterpreter(configuration: LuaConfiguration(timeLimit: timeLimit, http: client))
    }

    private let echo = FakeHTTPClient { request in
        LuaHTTPResponse(status: 200, url: request.url, headers: ["Content-Type": "application/json", "X-Method": request.method],
                        body: Data(#"{"items": [1, 2, 3], "name": "lua"}"#.utf8))
    }

    func testGet() throws {
        let lua = try interpreter(echo)
        XCTAssertEqual(try lua.execute("""
            local r = http.get({'https://example.com/api', headers = {Accept = 'application/json'}})
            local data = r:json()
            return r.status, r.ok, r.headers['content-type'], r.headers['x-method'], #data.items, data.name, r.url
            """), [200, true, "application/json", "GET", 3, "lua", "https://example.com/api"])
        let request = try XCTUnwrap(echo.requests.first)
        XCTAssertEqual(request.method, "GET")
        XCTAssertEqual(request.headers, ["Accept": "application/json"])
        XCTAssertNil(request.body)
        XCTAssertEqual(request.timeout, 60)
    }

    func testQueryIsEncodedAndAppended() throws {
        let lua = try interpreter(echo)
        try lua.execute("""
            http.get({'https://example.com/search', query = {q = 'lua & c', page = 2, tag = {'a', 'b'}}})
            http.get({'https://example.com/search?x=1', query = {y = true}})
            """)
        XCTAssertEqual(echo.requests.map(\.url.absoluteString), [
            "https://example.com/search?page=2&q=lua%20%26%20c&tag=a&tag=b",
            "https://example.com/search?x=1&y=true",
        ])
    }

    func testPostBodies() throws {
        let lua = try interpreter(echo)
        try lua.execute("""
            http.post({'https://example.com/a', body = 'plain text'})
            http.post({'https://example.com/b', body = {name = 'Ada', tags = json.array()}})
            http.request({url = 'https://example.com/c', method = 'put', form = {a = '1 2', b = 'x'}})
            http.request({url = 'https://example.com/d', body = '<x/>', headers = {['content-type'] = 'text/xml'}})
            http.request({'https://example.com/e', method = 'DELETE', timeout = 5})
            """)
        let requests = echo.requests
        XCTAssertEqual(requests.map(\.method), ["POST", "POST", "PUT", "POST", "DELETE"])
        XCTAssertEqual(requests[0].body, Data("plain text".utf8))
        XCTAssertEqual(requests[0].headers, [:])
        XCTAssertEqual(requests[1].body, Data(#"{"name":"Ada","tags":[]}"#.utf8))
        XCTAssertEqual(requests[1].headers, ["Content-Type": "application/json"])
        XCTAssertEqual(requests[2].body, Data("a=1%202&b=x".utf8))
        XCTAssertEqual(requests[2].headers, ["Content-Type": "application/x-www-form-urlencoded"])
        XCTAssertEqual(requests[3].headers, ["content-type": "text/xml"])
        XCTAssertNil(requests[4].body)
        XCTAssertEqual(requests[4].timeout, 5)
    }

    func testErrorStatusesAreResponses() throws {
        let client = FakeHTTPClient { _ in LuaHTTPResponse(status: 404, body: Data("not here".utf8)) }
        let lua = try interpreter(client)
        XCTAssertEqual(try lua.execute("""
            local r = http.get('https://example.com/missing')
            local data, err = r:json()
            return r.status, r.ok, r.body, data, err ~= nil
            """), [404, false, "not here", nil, true])
    }

    func testBinaryBodies() throws {
        let bytes = Data((0...255).map { UInt8($0) })
        let client = FakeHTTPClient { request in LuaHTTPResponse(status: 200, body: request.body ?? Data()) }
        let lua = try interpreter(client)
        XCTAssertEqual(try lua.execute("""
            local data = {}
            for i = 0, 255 do data[#data + 1] = string.char(i) end
            data = table.concat(data)
            local r = http.post({'https://example.com/echo', body = data})
            return #r.body, r.body == data
            """), [256, true])
        XCTAssertEqual(client.requests.first?.body, bytes)
    }

    func testFailures() throws {
        struct Offline: LocalizedError { var errorDescription: String? { "The Internet connection appears to be offline." } }
        let client = FakeHTTPClient { _ in throw Offline() }
        let lua = try interpreter(client)
        XCTAssertEqual(try lua.execute("return http.get('https://example.com/')"),
                       [nil, "https://example.com/: The Internet connection appears to be offline.", "failed"])
        for (address, problem) in ["ftp://example.com/": "only http and https addresses are supported", "https://": "not a valid address"] {
            XCTAssertThrowsError(try lua.execute("return http.get('\(address)')")) {
                XCTAssertTrue(($0 as? LuaError)?.message.hasSuffix("\(address): \(problem)") == true, "\($0)")
            }
        }
        XCTAssertThrowsError(try lua.execute("http.request({})"))
        XCTAssertThrowsError(try lua.execute("http.request({url = 'https://x.org', timeout = 0})"))
        XCTAssertThrowsError(try lua.execute("http.request({url = 'https://x.org', body = print})"))
        let offline = try interpreter(nil)
        XCTAssertEqual(try offline.execute("return http.get('https://example.com/')"),
                       [nil, "network access is not available", "unavailable"])
    }

    func testTrust() throws {
        let lua = try interpreter(echo)
        let fingerprint = String(repeating: "0a", count: 32)
        let printed = Array(repeating: "0A", count: 32).joined(separator: ":")
        try lua.execute("""
            http.get({'https://192.168.1.20:8443/', trust = '\(fingerprint)'})
            http.post({'https://192.168.1.20:8443/', body = 'x', trust = '\(printed)'})
            http.get({'https://192.168.1.20:8443/', trust = nil})
            """)
        XCTAssertEqual(echo.requests.map(\.trustedFingerprint), [fingerprint, fingerprint, nil])
        // A bad fingerprint never becomes an ordinary request.
        for bad in ["''", "'0a'", "'\(fingerprint)0'", "'\(fingerprint.dropLast())g'", "true"] {
            XCTAssertThrowsError(try lua.execute("http.get({'https://192.168.1.20/', trust = \(bad)})"), bad)
        }
        XCTAssertThrowsError(try lua.execute("http.get({'http://192.168.1.20/', trust = '\(fingerprint)'})"))
        XCTAssertEqual(echo.requests.count, 3)
    }

    func testFingerprintErrors() throws {
        let lua = try interpreter(echo)
        XCTAssertThrowsError(try lua.execute("return http.fingerprint('http://example.com/')")) {
            XCTAssertTrue(($0 as? LuaError)?.message.hasSuffix("http://example.com/: only https addresses have a certificate") == true, "\($0)")
        }
        XCTAssertEqual(try lua.execute("return http.fingerprint({'https://example.com/', timeout = 5})"),
                       [nil, "https://example.com/: reading certificates is not available here", "unsupported"])
        XCTAssertThrowsError(try lua.execute("http.fingerprint({'https://example.com/', timeout = 0})"))
        XCTAssertThrowsError(try lua.execute("http.fingerprint()"))
    }

    func testURLEncode() throws {
        let lua = try interpreter(nil)
        XCTAssertEqual(try lua.execute("""
            return http.url_encode('a b&c/é'), http.url_encode({b = 2, a = 'x y', list = {1, 2}}), http.url_encode({})
            """), ["a%20b%26c%2F%C3%A9", "a=x%20y&b=2&list=1&list=2", ""])
    }

    func testTimeLimitStopsAWaitingRequest() throws {
        let client = FakeHTTPClient { _ in
            try await Task.sleep(nanoseconds: 10_000_000_000)
            return LuaHTTPResponse(status: 200)
        }
        let lua = try interpreter(client, timeLimit: 0.3)
        let start = Date()
        XCTAssertThrowsError(try lua.execute("http.get('https://example.com/slow')")) { error in
            XCTAssertEqual((error as? LuaError)?.kind, .timeLimit)
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    func testCancelStopsAWaitingRequest() throws {
        let client = FakeHTTPClient { _ in
            try await Task.sleep(nanoseconds: 10_000_000_000)
            return LuaHTTPResponse(status: 200)
        }
        let lua = try interpreter(client)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { lua.cancel() }
        XCTAssertThrowsError(try lua.execute("local ok = pcall(http.get, 'https://example.com/slow') return ok")) { error in
            XCTAssertEqual((error as? LuaError)?.kind, .cancelled)
        }
    }

    /// The URLSession client, with a protocol that answers in-process.
    func testURLSessionClient() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        let client = LuaURLSessionClient(configuration: configuration)
        let response = try await client.send(LuaHTTPRequest(method: "POST", url: URL(string: "https://stub.test/echo")!,
                                                            headers: ["X-Test": "1"], body: Data("hello".utf8)))
        XCTAssertEqual(response.status, 201)
        XCTAssertEqual(response.headers["x-echo-method"], "POST")
        XCTAssertEqual(response.headers["x-echo-test"], "1")
        XCTAssertEqual(response.url?.absoluteString, "https://stub.test/echo")
        XCTAssertEqual(String(decoding: response.body, as: UTF8.self), "reply")
    }
}

final class StubProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "stub.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: "HTTP/1.1", headerFields: [
            "X-Echo-Method": request.httpMethod ?? "",
            "X-Echo-Test": request.value(forHTTPHeaderField: "X-Test") ?? "",
        ])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("reply".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
