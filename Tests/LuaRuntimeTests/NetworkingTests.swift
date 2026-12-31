import Foundation
import XCTest
@testable import LuaRuntime

private final class Printed: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = ""
    var text: String { lock.withLock { stored } }
    func add(_ text: String) { lock.withLock { stored += text } }
}

/// A script that goes on after its last line, as in the app.
private final class RunningScript: @unchecked Sendable {
    let networking: LuaNetworking
    let lua: LuaInterpreter
    private let lock = NSLock()
    private let printed = Printed()
    private var ran = false
    private let queue = DispatchQueue(label: "RunningScript")

    var text: String { printed.text }

    init(_ network: any LuaNetwork, directory: URL? = nil, interface: (any LuaInterfaceHost)? = nil) throws {
        networking = LuaNetworking(network: network)
        let printed = printed
        lua = try LuaInterpreter(configuration: LuaConfiguration(
            fileAccess: directory.map { [LuaFileAccess($0)] } ?? [], interface: interface,
            networking: networking)) { printed.add($1) }
        networking.onEvent = { [weak self] event in
            guard let self else { return }
            self.queue.async {
                guard self.lock.withLock({ self.ran }) else { return }
                do { try self.lua.send(event) } catch {
                    printed.add("error: \((error as? LuaError)?.message ?? "\(error)")\n")
                    self.networking.stop()
                }
            }
        }
    }

    func end() {
        networking.stop()
        queue.sync {}
    }

    @discardableResult
    func run(_ code: String) throws -> [LuaValue] {
        let values = try queue.sync {
            let values = try lua.execute(code, chunkName: "test.lua")
            lock.withLock { ran = true }
            return values
        }
        networking.eventsStarted()
        return values
    }
}

final class NetworkingTests: XCTestCase {
    private let network = TestNetwork()
    private var scripts: [RunningScript] = []

    override func tearDown() {
        for script in scripts { script.end() }
        scripts = []
    }

    private func script(directory: URL? = nil) throws -> RunningScript {
        let script = try RunningScript(network, directory: directory)
        scripts.append(script)
        return script
    }

    private func waitFor(_ text: String, in script: RunningScript, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(15)
        while !script.text.contains(text) {
            guard Date() < deadline else { return XCTFail("no \(text) in \(script.text)", line: line) }
            Thread.sleep(forTimeInterval: 0.005)
        }
    }

    private func port(_ values: [LuaValue]) throws -> Int {
        guard case .integer(let port)? = values.first else { throw LuaServiceError("no port: \(values)") }
        return Int(port)
    }

    // MARK: TCP

    private let echo = """
        listener = assert(socket.listen({port = 0,
          on_connect = function(c) print("connect " .. c.address) end,
          on_data = function(event) print("got " .. #event.data) assert(event.connection:send(event.data)) end,
          on_close = function(event) print("closed", event.reason) end,
        }))
        return listener.port
        """

    func testConnectionToAScriptThatListens() throws {
        let server = try script(), client = try script()
        let port = try port(server.run(echo))
        XCTAssertTrue(server.networking.isListening)
        XCTAssertEqual(try client.run("""
            c = assert(socket.connect({"127.0.0.1", port = \(port)}))
            assert(c:send("one\\r\\ntwo\\n\\nfour\\0x"))
            local a, b, d = c:read_line(), c:read_line(), c:read_line()
            local e = c:read({count = 4})
            local rest = c:receive()
            local none, problem = c:receive({timeout = 0.05})
            c:close()
            c:close()
            local ok, closed = c:send("late")
            return a, b, d, e, rest, none, problem, ok, closed, c.address, c.port
            """), ["one", "two", "", "four", "\0x", nil, "timeout", nil, "closed", "127.0.0.1", .integer(Int64(port))])
        XCTAssertFalse(client.networking.isListening)
        waitFor("closed\tnil", in: server)
        XCTAssertTrue(server.text.hasPrefix("connect 127.0.0.1\ngot "), server.text)
    }

    func testLargeDataAndHugeReads() throws {
        let server = try script(), client = try script()
        let port = try port(server.run(echo))
        XCTAssertEqual(try client.run("""
            local c = assert(socket.connect({"127.0.0.1", port = \(port)}))
            local sent = ("0123456789abcdef"):rep(250000)
            assert(c:send(sent))
            return c:read({count = #sent}) == sent
            """), [true])
    }

    func testEndOfAConnection() throws {
        let server = try script(), client = try script()
        let port = try port(server.run("""
            socket.listen({port = 0})
            local l = assert(socket.listen({port = 0, on_connect = function(c) c:send("a\\nlast") c:close() end}))
            return l.port
            """))
        XCTAssertEqual(try client.run("""
            local c = assert(socket.connect({"localhost", port = \(port)}))
            local a, b = c:read_line(), c:read_line()
            local none, problem = c:read_line()
            return a, b, none, problem
            """), ["a", "last", nil, "closed"])
    }

    func testAcceptWaits() throws {
        let server = try script(), client = try script()
        let port = try port(server.run("""
            l = assert(socket.listen({port = 0}))
            print(l:accept({timeout = 0.01}))
            return l.port
            """))
        XCTAssertEqual(server.text, "nil\ttimeout\ttimeout\n")
        XCTAssertFalse(server.networking.isListening)
        try client.run("c = assert(socket.connect({'127.0.0.1', port = \(port), on_data = function(e) print(e.data) end})) c:send('hi\\n')")
        XCTAssertEqual(try server.run("""
            local c = assert(l:accept())
            local line = c:read_line()
            c:send("bye")
            c:close()
            l:close()
            return line, tostring(l)
            """), ["hi", .string("tcpserver: \(port)")])
        waitFor("bye", in: client)
        client.networking.eventsStarted()
        let deadline = Date().addingTimeInterval(5)
        while client.networking.isListening, Date() < deadline { Thread.sleep(forTimeInterval: 0.01) }
        XCTAssertFalse(client.networking.isListening, "a script whose connections have ended is done")
    }

    func testNobodyListens() throws {
        let client = try script()
        XCTAssertEqual(try client.run("""
            local l = assert(socket.listen({port = 0}))
            local port = l.port
            l:close()
            local c, problem = nil
            for _ = 1, 50 do  -- until the port is free
              c, problem = socket.connect({"127.0.0.1", port = port, timeout = 5})
              if not c then break end
              c:close()
            end
            return c, problem
            """), [nil, "connection refused"])
    }

    func testMistakesAreErrors() throws {
        let client = try script()
        func message(_ code: String) -> String {
            do {
                try client.run(code)
                return "no error"
            } catch { return (error as? LuaError)?.message ?? "\(error)" }
        }
        XCTAssertEqual(message("socket.connect({'a', port = 70000})"),
                       "test.lua:1: 'port' must be from 1 to 65535, not 70000")
        XCTAssertEqual(message("socket.connect('a')"),
                       "test.lua:1: socket.connect: 'port' is missing")
        XCTAssertEqual(message("socket.connect({'a', port = 1, tsl = true})"),
                       "test.lua:1: socket.connect: unknown argument 'tsl' (it takes host, port, tls, trust, timeout, on_data and on_close)")
        XCTAssertTrue(message("socket.connect({'a', port = 1, trust = '12'})").contains("'trust' must be a certificate's"))
        XCTAssertTrue(message("socket.listen({port = 0, on_connect = print}):accept()")
            .contains("'accept' cannot be used here: what arrives goes to the functions you gave"))
        XCTAssertTrue(message("socket.listen({port = 0}).accept()").contains("with a colon, as in tcpserver:accept("))
        XCTAssertTrue(message("mqtt.connect({'a', password = 'x'})").contains("needs a 'username'"))
        XCTAssertTrue(message("webserver.start({port = 0})").contains("webserver.start: 'on_request' is missing"))
    }

    func testScriptsThatEndWithTheirLastLineGetNoFunctions() throws {
        let networking = LuaNetworking(network: network)
        defer { networking.stop() }
        let lua = try LuaInterpreter(configuration: LuaConfiguration(networking: networking))
        assertFailure(lua, "webserver.start({port = 0, on_request = print})", .unavailable, contains: "run it on screen")
        XCTAssertEqual(try lua.execute("return (socket.listen({port = 0})) ~= nil"), [true])
        assertFailure(try LuaInterpreter(), "socket.listen({port = 0})", .unavailable, contains: "socket is not available here")
    }

    func testStoppingTheScriptEndsWaiting() throws {
        let client = try script()
        let started = Date()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { client.lua.cancel() }
        XCTAssertThrowsError(try client.run("socket.listen({port = 0}):accept({timeout = 60})"))
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
    }

    #if canImport(Network) && canImport(Security)
    func testTLS() throws {
        let hub = try DeviceServer(.hub)
        defer { hub.stop() }
        let port = try XCTUnwrap(Int(hub.address().split(separator: ":").last ?? ""))
        XCTAssertEqual(try script().run("""
            local trust, other = "\(DeviceServer.Certificate.hub.fingerprint)", "\(DeviceServer.Certificate.impostor.fingerprint)"
            local c = assert(socket.connect({"127.0.0.1", port = \(port), trust = trust:upper():gsub("..", "%0:", 31)}))
            c:send("GET / HTTP/1.1\\r\\n\\r\\n")
            local line = c:read_line()
            c:close()
            local wrong, wrong_problem = socket.connect({"127.0.0.1", port = \(port), trust = other})
            local strict, strict_problem = socket.connect({"127.0.0.1", port = \(port), tls = true})
            return line, wrong, wrong_problem, strict, strict_problem:match("^no secure connection") ~= nil
            """), ["HTTP/1.1 200 OK", nil, "the server's certificate is not the one given in 'trust'", nil, true])
        XCTAssertEqual(hub.requests.count, 1)
    }
    #endif

    // MARK: UDP

    func testDatagrams() throws {
        let a = try script(), b = try script()
        let port = try port(a.run("""
            udp = assert(socket.udp({on_message = function(event)
              print(#event.message, event.address)
              event.udp:send({message = "re: " .. event.message, host = event.address, port = event.port})
            end}))
            return udp.port
            """))
        XCTAssertEqual(try b.run("""
            local udp = assert(socket.udp())
            assert(udp:send({message = "hello", host = "localhost", port = \(port)}))
            local first = udp:receive()
            assert(udp:send({message = "", host = "127.0.0.1", port = \(port)}))
            local empty = udp:receive().message
            local none, problem = udp:receive({timeout = 0.01})
            local ok, large = pcall(udp.send, udp, {message = ("x"):rep(70000), host = "127.0.0.1", port = \(port)})
            udp:close()
            return first.message, first.address, first.port, empty, none, problem, ok, large:match("the message.*")
            """), ["re: hello", "127.0.0.1", .integer(Int64(port)), "re: ", nil, "timeout", false,
                   "the message is too large for UDP"])
        waitFor("5\t127.0.0.1\n0\t127.0.0.1", in: a)
    }

    func testAddressesFromOtherWriting() async throws {
        let address = try await NetworkAddresses.find("127.0.0.1")
        XCTAssertEqual(address, "127.0.0.1")
        if let own = NetworkAddresses.own() { XCTAssertFalse(own.hasPrefix("127.")) }
    }

    // MARK: WebSocket

    /// A server that answers with what it gets, in two pieces and with a
    /// ping between them.
    private func webSocketServer(_ code: Int = 1000) async throws -> any LuaNetworkListener {
        try await network.listen(port: 0) { connection in
            Task {
                let reader = NetworkReader(connection)
                let head = String(decoding: try await reader.read(until: "\r\n\r\n", atMost: 9999), as: UTF8.self)
                let (first, fields) = HTTPMessage.head(head)
                guard first == "GET /live?a=1 HTTP/1.1", let key = fields["sec-websocket-key"],
                      fields["x-key"] == "secret" else {
                    try await connection.send(Data("HTTP/1.1 403 Forbidden\r\n\r\n".utf8))
                    return connection.finish()
                }
                func frame(_ first: UInt8, _ data: Data) -> Data {
                    let sizes = (0..<8).reversed().map { UInt8(data.count >> ($0 * 8) & 255) }
                    let length = data.count < 126 ? Data([UInt8(data.count)])
                        : data.count < 65536 ? Data([126] + sizes.suffix(2)) : Data([127] + sizes)
                    return Data([first]) + length + data
                }
                // The first frame may come together with the answer.
                try await connection.send(Data(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                    + "Sec-WebSocket-Protocol: chat\r\nSec-WebSocket-Accept: \(WebSocketItem.accept(key))\r\n\r\n").utf8)
                    + frame(0x81, Data("welcome".utf8)))
                while true {
                    let start = try await reader.read(2)
                    XCTAssertEqual(start[1] & 0x80, 0x80, "clients mask")
                    var length = Int(start[1] & 127)
                    if length >= 126 {
                        length = try await reader.read(length == 126 ? 2 : 8).reduce(0) { $0 << 8 | Int($1) }
                    }
                    let mask = try await reader.read(4)
                    var data = try await reader.read(length)
                    for i in data.indices { data[i] ^= mask[i & 3] }
                    switch start[0] & 15 {
                    case 1, 2:
                        if data == Data("close".utf8) {
                            try await connection.send(frame(0x88, Data([UInt8(code >> 8), UInt8(code & 255)] + Array("enough".utf8))))
                            return connection.finish()
                        }
                        let half = data.count / 2
                        try await connection.send(frame(start[0] & 15, data.prefix(half)) + frame(0x89, Data("p".utf8)))
                        let pong = try await reader.read(7)
                        XCTAssertEqual(pong[0], 0x8A)
                        try await connection.send(frame(0x80, Data(data.dropFirst(half))))
                    case 8:
                        return connection.finish()
                    default:
                        XCTFail("unexpected frame \(start[0])")
                    }
                }
            }
        }
    }

    func testWebSocketMessages() async throws {
        let server = try await webSocketServer()
        defer { server.stop() }
        let client = try script()
        XCTAssertEqual(try client.run("""
            ws = assert(websocket.connect({"ws://127.0.0.1:\(server.port)/live?a=1", headers = {["X-Key"] = "secret"}, protocols = {"chat"}}))
            local welcome = ws:receive().message
            assert(ws:send("h\\u{e9}"))
            local text = ws:receive()
            assert(ws:send("\\xff\\0"))
            local bytes = ws:receive()
            assert(ws:send({a = 1}))
            local json = ws:receive().message
            local long, longer = ("x"):rep(300), ("y"):rep(200000)
            ws:send(long)
            local first = ws:receive().message == long
            ws:send(longer)
            local second = ws:receive().message == longer
            local none, problem = ws:receive({timeout = 0.01})
            ws:close()
            return ws.protocol, welcome, text.message, text.type, #bytes.message, bytes.type, json, first, second, none, problem, ws:send("x")
            """), ["chat", "welcome", "h\u{e9}", "text", 2, "binary", #"{"a":1}"#, true, true, nil, "timeout",
                   nil, "closed", "disconnected"])
    }

    func testWebSocketFunctions() async throws {
        let server = try await webSocketServer(4001)
        defer { server.stop() }
        let client = try script()
        try client.run("""
            ws = assert(websocket.connect({"ws://127.0.0.1:\(server.port)/live?a=1",
              headers = {["X-Key"] = "secret"},
              on_message = function(event) print(event.message, event.type) if event.message == "welcome" then event.websocket:send("close") end end,
              on_close = function(event) print("closed", event.reason, event.code, event.close_code) end,
            }))
            """)
        waitFor("welcome\ttext\nclosed\tenough\tnil\t4001", in: client)
        XCTAssertFalse(client.networking.isListening)
    }

    func testWebSocketProblems() async throws {
        let server = try await webSocketServer()
        defer { server.stop() }
        let client = try script()
        XCTAssertEqual(try client.run("""
            local _, b = websocket.connect({"ws://127.0.0.1:\(server.port)/", headers = {X = "a\\r\\nX-Key: secret"}})
            return b
            """), ["the server answered with status 403 instead of opening a WebSocket"])
    }

    func testAddressesOfWebSockets() throws {
        XCTAssertThrowsError(try script().run("websocket.connect('http://example.com')")) {
            XCTAssertEqual(($0 as? LuaError)?.message,
                           "test.lua:1: http://example.com: not a WebSocket address, such as wss://example.com/live")
        }
    }

    func testAcceptKey() {
        // The example of RFC 6455.
        XCTAssertEqual(WebSocketItem.accept("dGhlIHNhbXBsZSBub25jZQ=="), "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")
        XCTAssertEqual([UInt8](WebSocketItem.frame(.text, Data("Hello".utf8), mask: [0x37, 0xfa, 0x21, 0x3d])),
                       [0x81, 0x85, 0x37, 0xfa, 0x21, 0x3d, 0x7f, 0x9f, 0x4d, 0x51, 0x58])
    }

    // MARK: MQTT

    func testMQTT() async throws {
        let broker = TestBroker()
        let listener = try await network.listen(port: 0) { broker.accept($0) }
        defer { listener.stop() }
        let sensor = try script(), panel = try script()
        try panel.run("""
            client = assert(mqtt.connect({"mqtt://127.0.0.1:\(listener.port)", username = "me", password = "pw", keep_alive = 2,
              on_close = function(event) print("closed", event.reason) end}))
            assert(client:subscribe({"home/+/temperature", on_message = function(event)
              print(event.topic, event.message, event.retained)
            end, qos = 1}))
            """)
        XCTAssertEqual(try sensor.run("""
            local _, refused = mqtt.connect("127.0.0.1:\(listener.port)")
            c = assert(mqtt.connect({"127.0.0.1:\(listener.port)", username = "me", password = "pw"}))
            assert(c:publish({"home/hall/temperature", message = 21.5, qos = 1, retain = true}))
            assert(c:publish({"home/hall/humidity", message = "50"}))
            assert(c:publish({"home/attic/temperature", message = {value = 3}}))
            local _, forbidden = c:subscribe("secret")
            assert(c:subscribe("home/#"))
            local got = c:receive()
            assert(c:unsubscribe("home/#"))
            c:publish({"home/x", message = "1"})
            local none, problem = c:receive({timeout = 0.05})
            c:close()
            return refused, forbidden, got.message, got.topic, got.retained, none, problem
            """), ["the server refused the username or password", "the server refused the subscription", "21.5",
                   "home/hall/temperature", true, nil, "timeout"])
        waitFor("home/hall/temperature\t21.5\tfalse\nhome/attic/temperature\t{\"value\":3}\tfalse\n", in: panel)
        XCTAssertFalse(panel.text.contains("humidity"))
        // Longer than the broker would wait for a silent client.
        try await Task.sleep(nanoseconds: 1_500_000_000)
        XCTAssertGreaterThanOrEqual(broker.pings, 1)
        broker.hangUp()
        waitFor("closed\tnil", in: panel)
    }

    func testTopics() {
        for (filter, topic, matches) in [
            ("a/b", "a/b", true), ("a/b", "a/b/c", false), ("a/+", "a/b", true), ("a/+", "a", false), ("a/#", "a", true),
            ("a/#", "a/b/c", true), ("#", "a/b", true), ("#", "$SYS/x", false), ("+/b", "/b", true), ("a/+/c", "a//c", true),
        ] {
            XCTAssertEqual(MQTTItem.matches(topic, filter), matches, "\(filter) \(topic)")
        }
        XCTAssertTrue(MQTTItem.isValid(filter: "a/+/#"))
        for bad in ["", "a/#/b", "a+", "a/b#"] { XCTAssertFalse(MQTTItem.isValid(filter: bad), bad) }
        XCTAssertFalse(MQTTItem.isValid(topic: "a/+"))
    }

    // MARK: Web server

    private func ask(_ port: Int, _ request: String) async throws -> String {
        let connection = try await network.connect(host: "127.0.0.1", port: port, security: .none, timeout: 5)
        try await connection.send(Data(request.utf8))
        var answer = Data()
        while let data = try await connection.receive() { answer += data }
        connection.cancel()
        return String(decoding: answer, as: UTF8.self)
    }

    func testWebServer() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("web-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data("body {}".utf8).write(to: directory.appendingPathComponent("style.css"))
        let server = try script(directory: directory)
        let port = try port(server.run("""
            server = assert(webserver.start({port = 0, on_request = function(request)
              if request.path == "/" then return "<h1>Hi " .. (request.query.name or "") .. "</h1>" end
              if request.path == "/json" then return {body = {got = request:json().n + 1}} end
              if request.path == "/form" then return request.form.a .. request.method .. request.headers["x-y"] end
              if request.path == "/style" then return {file = "style.css"} end
              if request.path == "/gone" then return {file = "gone.css"} end
              if request.path == "/away" then return {redirect = "/"} end
              if request.path == "/teapot" then return {status = 418, body = "short", type = "text/x", headers = {A = "1\\r\\nB: 2"}} end
              if request.path == "/echo" then return request.body end
            end}))
            assert(server.url:match("^http://.+:" .. server.port .. "$"), server.url)
            return server.port
            """))
        let end = "Host: x\r\nConnection: close\r\n\r\n"
        let page = try await ask(port, "GET /?name=A%20b+c HTTP/1.1\r\n\(end)")
        XCTAssertTrue(page.hasPrefix("HTTP/1.1 200 OK\r\n") && page.hasSuffix("\r\n\r\n<h1>Hi A b c</h1>"), page)
        XCTAssertTrue(page.contains("Content-Length: 17\r\nContent-Type: text/html"), page)

        // Several requests over one connection, the first two at once.
        let several = try await ask(port, "HEAD / HTTP/1.1\r\nHost: x\r\n\r\n"
            + "POST /json HTTP/1.1\r\nHost: x\r\nContent-Length: 7\r\n\r\n{\"n\":1}"
            + "POST /form HTTP/1.1\r\nX-Y: z\r\nContent-Type: application/x-www-form-urlencoded\r\nContent-Length: 5\r\n\r\na=%41"
            + "POST /echo HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\(end)3\r\nabc\r\n2;x=y\r\nde\r\n0\r\n\r\n")
        XCTAssertEqual(several.components(separatedBy: "HTTP/1.1 200 OK").count, 5, several)
        XCTAssertTrue(several.contains("Content-Length: 12\r\nContent-Type: text/html; charset=utf-8\r\n\r\nHTTP/1.1"), several)
        XCTAssertTrue(several.contains("application/json\r\n\r\n{\"got\":2}HTTP"), several)
        XCTAssertTrue(several.contains("\r\n\r\nAPOSTzHTTP"), several)
        XCTAssertTrue(several.hasSuffix("\r\n\r\nabcde"), several)

        let style = try await ask(port, "GET /style HTTP/1.1\r\n\(end)")
        XCTAssertTrue(style.contains("text/css") && style.hasSuffix("body {}"), style)
        let away = try await ask(port, "GET /away HTTP/1.1\r\n\(end)")
        XCTAssertTrue(away.hasPrefix("HTTP/1.1 303 See Other\r\n") && away.contains("\r\nLocation: /\r\n"), away)
        let teapot = try await ask(port, "GET /teapot HTTP/1.1\r\n\(end)")
        XCTAssertTrue(teapot.hasPrefix("HTTP/1.1 418 Status\r\nA: 1B: 2\r\n") && teapot.contains("Content-Type: text/x\r\n"), teapot)
        for path in ["/gone", "/nothing"] {
            let gone = try await ask(port, "GET \(path) HTTP/1.1\r\n\(end)")
            XCTAssertTrue(gone.hasPrefix("HTTP/1.1 404 Not Found") && gone.hasSuffix("404 Not Found\n"), gone)
        }
        for (bad, status) in [("nonsense\r\n\r\n", 400), ("GET / HTTP/1.1\r\nContent-Length: 99999999\r\n\r\n", 413),
                              ("GET / HTTP/1.1\r\nContent-Length: 1\r\nTransfer-Encoding: chunked\r\n\r\n", 400)] {
            let answer = try await ask(port, bad)
            XCTAssertTrue(answer.hasPrefix("HTTP/1.1 \(status) "), answer)
        }
        XCTAssertTrue(server.networking.isListening)
    }

    /// Examples/score-board.lua counts points from browsers.
    func testScoreBoardExample() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/score-board.lua")
        let host = QuietHost()
        let board = try RunningScript(network, interface: host)
        scripts.append(board)
        // Any free port, as the computer that runs the test may use 8080.
        try board.run(String(contentsOf: file, encoding: .utf8)
            .replacingOccurrences(of: "start(8080", with: "start(0")
            .replacingOccurrences(of: "sound.beep()", with: "") + "\nport = server.port")
        let port = try port(board.run("return port"))
        for team in ["2", "9", "x"] {
            let answer = try await ask(port, "POST /add HTTP/1.1\r\nConnection: close\r\nContent-Length: 6\r\n"
                + "Content-Type: application/x-www-form-urlencoded\r\n\r\nteam=\(team)")
            XCTAssertTrue(answer.contains("Location: /"), answer)
        }
        let scores = try await ask(port, "GET /scores HTTP/1.1\r\nConnection: close\r\n\r\n")
        XCTAssertTrue(scores.hasSuffix(#"[{"name":"Red","points":0},{"name":"Blue","points":1}]"#), scores)
        let page = try await ask(port, "GET / HTTP/1.1\r\nConnection: close\r\n\r\n")
        XCTAssertTrue(page.contains("<h2>Blue: 1</h2>"), page)
        XCTAssertEqual(host.wasShown.value, true)
        XCTAssertEqual(board.text, "")
    }

    func testAMistakeInAPageEndsTheScript() async throws {
        let server = try script()
        let port = try port(server.run("return webserver.start({port = 0, on_request = function(r) return {color = 1} end}).port"))
        let answer = try await ask(port, "GET / HTTP/1.1\r\n\r\n")
        XCTAssertTrue(answer.hasPrefix("HTTP/1.1 500 "), answer)
        XCTAssertTrue(server.text.contains("error: the answer has a field 'color'"), server.text)
    }

    func testPortInUse() throws {
        let server = try script()
        XCTAssertEqual(try server.run("""
            local first = assert(webserver.start({port = 0, on_request = print}))
            local second, problem = webserver.start({port = first.port, on_request = print})
            first:stop()
            return second, problem
            """), [nil, "address already in use"])
        XCTAssertFalse(server.networking.isListening)
    }

    // MARK: Bonjour

    func testServices() throws {
        let phone = try script(), other = try script()
        try phone.run("""
            bonjour.watch({"_http._tcp", on_event = function(services)
              local names = {}
              for i, service in ipairs(services) do names[i] = service.name end
              print(#names .. ":" .. table.concat(names, ","))
            end})
            """)
        waitFor("0:\n", in: phone)
        try other.run("s = assert(bonjour.advertise({'Score Board', type = '_http._tcp', port = 8080, details = {path = '/scores', n = 1}}))")
        waitFor("1:Score Board\n", in: phone)
        XCTAssertFalse(other.networking.isListening)
        XCTAssertEqual(try phone.run("""
            local found = assert(bonjour.services({"_http._tcp", seconds = 0.1}))
            local s = found[1]
            return #found, s.name, s.host, s.port, s.details.path, s.details.n, #assert(bonjour.services({"_x._tcp", seconds = 0}))
            """), [1, "Score Board", "phone.local", 8080, "/scores", "1", 0])
        try other.run("s:stop()")
        waitFor("1:Score Board\n0:\n", in: phone)
        phone.end()
        XCTAssertTrue(network.isQuiet)
    }

    func testTypesThatTheAppMayNotLookFor() throws {
        network.serviceTypes = ["_lua-nearby._tcp", "_http._tcp"]
        network.status = .failed("Bonjour error 1")
        let phone = try script()
        XCTAssertEqual(try phone.run("""
            local none, problem = bonjour.services("_x._tcp")
            local _, other = bonjour.services({"_http._tcp", seconds = 0})
            local types = bonjour.types()
            return none, problem:match("'_x._tcp' is not one of them") ~= nil, other, #types, types[1]
            """), [nil, true, "Bonjour error 1", 1, "_http._tcp"])
    }
}

private final class QuietHost: LuaInterfaceHost {
    let wasShown = NearbyLatest<Bool>()
    func show(_ layers: [LuaInterfaceLayer]) { wasShown.value = true }
    func present(_ dialog: LuaDialog) async -> LuaDialogResponse { LuaDialogResponse(button: 1) }
    func startTimer(id: Int, interval: TimeInterval, repeats: Bool) {}
    func cancelTimer(id: Int) {}
    func close() {}
}

/// A small MQTT broker.
private final class TestBroker: @unchecked Sendable {
    private let lock = NSLock()
    private var clients: [ObjectIdentifier: (any LuaNetworkConnection, Set<String>)] = [:]
    private var retained: [String: Data] = [:]
    private var _pings = 0
    var pings: Int { lock.withLock { _pings } }

    func hangUp() { for (connection, _) in lock.withLock({ Array(clients.values) }) { connection.finish() } }

    func accept(_ connection: any LuaNetworkConnection) {
        let id = ObjectIdentifier(connection as AnyObject)
        Task {
            let reader = NetworkReader(connection)
            while var packet = try? await MQTTPacket.read(reader) {
                func answer(_ kind: MQTTPacket.Kind, _ number: UInt16?, _ rest: [UInt8] = []) async {
                    var answer = MQTTPacket(kind)
                    if let number { answer.add(number) }
                    answer.body.append(contentsOf: rest)
                    try? await connection.send(answer.data)
                }
                switch packet.kind {
                case .connect:
                    let name = try packet.takeText()
                    XCTAssertEqual(name, "MQTT")
                    XCTAssertEqual(packet.body[0], 4)
                    let isKnown = packet.body.suffix(8) == Data([0, 2] + Array("me".utf8) + [0, 2] + Array("pw".utf8))
                    if isKnown { lock.withLock { clients[id] = (connection, []) } }
                    await answer(.connected, nil, [0, isKnown ? 0 : 4])
                case .publish:
                    let topic = try packet.takeText()
                    let number = packet.flags & 6 == 0 ? nil : try packet.takeNumber()
                    let others = lock.withLock {
                        if packet.flags & 1 == 1 { retained[topic] = packet.body }
                        return clients.values.filter { $0.1.contains { MQTTItem.matches(topic, $0) } }
                    }
                    for (other, _) in others {
                        try? await other.send(MQTTPacket.publish(topic, packet.body, isRetained: false, number: number).data)
                    }
                    if let number { await answer(.published, number) }
                case .subscribe:
                    let number = try packet.takeNumber(), filter = try packet.takeText()
                    guard filter != "secret" else {
                        await answer(.subscribed, number, [0x80])
                        continue
                    }
                    let old = lock.withLock {
                        clients[id]?.1.insert(filter)
                        return retained.filter { MQTTItem.matches($0.key, filter) }
                    }
                    await answer(.subscribed, number, [packet.body[0]])
                    for (topic, message) in old {
                        try? await connection.send(MQTTPacket.publish(topic, message, isRetained: true, number: nil).data)
                    }
                case .unsubscribe:
                    let number = try packet.takeNumber(), filter = try packet.takeText()
                    lock.withLock { _ = clients[id]?.1.remove(filter) }
                    await answer(.unsubscribed, number)
                case .ping:
                    lock.withLock { _pings += 1 }
                    await answer(.pong, nil)
                case .disconnect:
                    lock.withLock { clients[id] = nil }
                    connection.finish()
                default:
                    break
                }
            }
        }
    }
}
