import Foundation

// The `webserver` library: an HTTP/1.1 server whose pages a script makes.

enum HTTPMessage {
    /// The first line, and the fields by lower case name.
    static func head(_ text: String) -> (String, [String: String]) {
        var lines = text.components(separatedBy: "\r\n")
        let first = lines.removeFirst()
        var fields: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            fields[name] = fields[name].map { $0 + ", " + value } ?? value
        }
        return (first, fields)
    }

    /// A line for a field, without any breaks that would start another.
    static func field(_ name: String, _ value: String) -> String {
        String(String.UnicodeScalarView("\(name): \(value)".unicodeScalars.filter { $0.value >= 32 || $0.value == 9 }))
    }

    /// Reads "a=1&b=two+words".
    static func form(_ text: String) -> [String: String] {
        var fields: [String: String] = [:]
        for part in text.split(separator: "&") {
            let pair = part.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map {
                let text = $0.replacingOccurrences(of: "+", with: " ")
                return text.removingPercentEncoding ?? text
            }
            fields[pair[0]] = pair.count > 1 ? pair[1] : ""
        }
        return fields
    }

    static let reasons = [
        200: "OK", 201: "Created", 204: "No Content", 301: "Moved Permanently", 302: "Found", 303: "See Other",
        304: "Not Modified", 307: "Temporary Redirect", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden",
        404: "Not Found", 405: "Method Not Allowed", 413: "Content Too Large", 500: "Internal Server Error",
        501: "Not Implemented", 503: "Service Unavailable",
    ]

    private static let types = [
        "html": "text/html; charset=utf-8", "htm": "text/html; charset=utf-8", "css": "text/css; charset=utf-8",
        "js": "text/javascript; charset=utf-8", "json": "application/json", "txt": "text/plain; charset=utf-8",
        "lua": "text/plain; charset=utf-8", "csv": "text/csv; charset=utf-8", "xml": "application/xml",
        "jpg": "image/jpeg", "jpeg": "image/jpeg", "png": "image/png", "gif": "image/gif", "svg": "image/svg+xml",
        "webp": "image/webp", "heic": "image/heic", "ico": "image/x-icon", "pdf": "application/pdf",
        "mp3": "audio/mpeg", "m4a": "audio/mp4", "wav": "audio/wav", "mp4": "video/mp4", "mov": "video/quicktime",
        "zip": "application/zip",
    ]

    static func type(ofFile path: String) -> String {
        types[(path as NSString).pathExtension.lowercased()] ?? "application/octet-stream"
    }

    /// What the bytes look like: a page, a picture or text.
    static func type(of body: Data) -> String {
        if body.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
        if body.starts(with: [0xFF, 0xD8, 0xFF]) { return "image/jpeg" }
        if body.starts(with: Data("%PDF-".utf8)) { return "application/pdf" }
        guard String(validatingUTF8: body) != nil else { return "application/octet-stream" }
        let first = body.first { ![9, 10, 13, 32].contains($0) }
        return first == UInt8(ascii: "<") ? "text/html; charset=utf-8" : "text/plain; charset=utf-8"
    }
}

struct HTTPReply: Sendable {
    var status: Int
    var headers: [String: String] = [:]
    var body = Data()

    static func plain(_ status: Int) -> HTTPReply {
        HTTPReply(status: status, body: Data("\(status) \(HTTPMessage.reasons[status] ?? "")\n".utf8))
    }

    func data(isLast: Bool, withBody: Bool) -> Data {
        var fields = headers
        func add(_ name: String, _ value: String) {
            if !fields.keys.contains(where: { $0.lowercased() == name.lowercased() }) { fields[name] = value }
        }
        let hasBody = status != 204 && status != 304
        if hasBody {
            add("Content-Type", HTTPMessage.type(of: body))
            fields["Content-Length"] = String(body.count)
        }
        // Pages that a script makes change.
        add("Cache-Control", "no-store")
        fields["Connection"] = isLast ? "close" : "keep-alive"
        var head = "HTTP/1.1 \(status) \(HTTPMessage.reasons[status] ?? "Status")\r\n"
        for (name, value) in fields.sorted(by: { $0.key < $1.key }) {
            head += HTTPMessage.field(name, value) + "\r\n"
        }
        return Data((head + "\r\n").utf8) + (hasBody && withBody ? body : Data())
    }
}

final class WebServerItem: NetworkItem, @unchecked Sendable {
    /// The largest request taken, in bytes.
    static let largest = 16 * 1024 * 1024
    private static let mostConnections = 64

    let listener = NearbyLatest<any LuaNetworkListener>()
    private let lock = NSLock()
    private var lastRequest = 0
    /// Requests that the script has not answered, by number.
    private var waiting: [Int: NearbyPromise<HTTPReply?>] = [:]
    private var connections: [ObjectIdentifier: any LuaNetworkConnection] = [:]
    private var isStopped = false

    init() { super.init(library: "webserver", listens: true) }

    override func shutDown() {
        let (waiting, connections) = lock.withLock {
            isStopped = true
            defer { (self.waiting, self.connections) = ([:], [:]) }
            return (self.waiting, self.connections)
        }
        listener.value?.stop()
        for promise in waiting.values { promise.fulfil(nil) }
        // Lets the last answers go out.
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
            for connection in connections.values { connection.finish() }
        }
    }

    func arrive(_ connection: any LuaNetworkConnection) -> Bool {
        lock.withLock {
            guard !isStopped, connections.count < Self.mostConnections else { return false }
            connections[ObjectIdentifier(connection as AnyObject)] = connection
            return true
        }
    }

    func leave(_ connection: any LuaNetworkConnection) {
        lock.withLock { _ = connections.removeValue(forKey: ObjectIdentifier(connection as AnyObject)) }
    }

    func expect() -> (Int, NearbyPromise<HTTPReply?>) {
        let promise = NearbyPromise<HTTPReply?>()
        let number = lock.withLock {
            lastRequest += 1
            if !isStopped { waiting[lastRequest] = promise }
            return lastRequest
        }
        if lock.withLock({ isStopped }) { promise.fulfil(nil) }
        return (number, promise)
    }

    func answer(_ number: Int, _ reply: HTTPReply?) {
        lock.withLock { waiting.removeValue(forKey: number) }?.fulfil(reply)
    }

    // MARK: Requests

    struct Request {
        var method: String
        var target: String
        var headers: [String: String]
        var body = Data()
        var isLast: Bool
    }

    struct Refusal: Error { var status: Int }

    static func read(_ reader: NetworkReader) async throws -> Request {
        let head = String(decoding: try await reader.read(until: "\r\n\r\n", atMost: 65536), as: UTF8.self)
        // Some clients end a request with an empty line too many.
        let (first, headers) = HTTPMessage.head(head.hasPrefix("\r\n") ? String(head.dropFirst()) : head)
        let parts = first.split(separator: " ").map(String.init)
        guard parts.count == 3, parts[2].hasPrefix("HTTP/1.") else { throw Refusal(status: 400) }
        var request = Request(method: parts[0].uppercased(), target: parts[1], headers: headers, isLast: false)
        let wish = headers["connection"]?.lowercased() ?? ""
        request.isLast = parts[2] == "HTTP/1.0" ? !wish.contains("keep-alive") : wish.contains("close")

        let coding = headers["transfer-encoding"]?.lowercased()
        let length = headers["content-length"].map { Int($0) }
        // Both at once is a known trick.
        guard coding == nil || length == nil else { throw Refusal(status: 400) }
        if coding != nil || (length ?? 0) != 0, headers["expect"]?.lowercased() == "100-continue" {
            try await LuaNetworking.send(Data("HTTP/1.1 100 Continue\r\n\r\n".utf8), over: reader.connection)
        }
        if let coding {
            guard coding == "chunked" else { throw Refusal(status: 501) }
            while true {
                let line = String(decoding: try await reader.read(until: "\r\n", atMost: 1024), as: UTF8.self)
                let size = line.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
                guard let count = Int(size, radix: 16), count >= 0 else { throw Refusal(status: 400) }
                guard count <= largest - request.body.count else { throw Refusal(status: 413) }
                if count == 0 { break }
                request.body.append(try await reader.read(count))
                guard try await reader.read(2) == Data("\r\n".utf8) else { throw Refusal(status: 400) }
            }
            while try await !reader.read(until: "\r\n", atMost: 65536).isEmpty {}
        } else if let length {
            guard let length, length >= 0 else { throw Refusal(status: 400) }
            guard length <= largest else { throw Refusal(status: 413) }
            request.body = try await reader.read(length)
        }
        return request
    }

    /// What the script sees of a request.
    static func describe(_ request: Request, from connection: any LuaNetworkConnection) -> [String: Any] {
        let parts = request.target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        var value: [String: Any] = [
            // The answer's body is left out afterwards.
            "method": request.method == "HEAD" ? "GET" : request.method,
            "path": parts[0].removingPercentEncoding ?? parts[0],
            "query": HTTPMessage.form(parts.count > 1 ? parts[1] : ""),
            "headers": request.headers, "address": connection.address,
        ]
        if request.headers["content-type"]?.lowercased().hasPrefix("application/x-www-form-urlencoded") == true {
            value["form"] = HTTPMessage.form(String(decoding: request.body, as: UTF8.self))
        }
        return value
    }
}

extension LuaNetworking {
    func webServers(_ call: String, _ request: [String: Any], payload: Data?, _ network: any LuaNetwork,
                    keepGoing: () -> Bool) throws -> Answer {
        switch call {
        case "start":
            let port = Int(HostBridge.number(request["port"]) ?? 0)
            let item = WebServerItem()
            add(item)
            let answer = try attempt(keepGoing: keepGoing) {
                let listener = try await self.listen(network, port: port) { [weak self] connection in
                    guard let self, item.arrive(connection) else { return connection.cancel() }
                    Task {
                        await self.serve(connection, for: item)
                        item.leave(connection)
                    }
                }
                item.listener.value = listener
                if !self.isOpen(item) { listener.stop() }
                let own = NetworkAddresses.own() ?? "localhost"
                return Answer(value: ["server": item.id, "port": listener.port,
                                      "url": "http://\(own.contains(":") ? "[\(own)]" : own):\(listener.port)"])
            }
            if item.listener.value == nil {
                _ = try handle("webserver", "close", ["id": item.id], payload: nil, keepGoing: keepGoing)
            }
            return answer
        case "respond":
            guard let item = webServer(request) else { return Answer() }
            let number = Int(HostBridge.number(request["request"]) ?? 0)
            var reply = HTTPReply(status: Int(HostBridge.number(request["status"]) ?? 200),
                                  headers: request["headers"] as? [String: String] ?? [:], body: payload ?? Data())
            if let path = request["file"] as? String {
                guard let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) else {
                    item.answer(number, .plain(404))
                    return Answer()
                }
                reply.body = data
                if !reply.headers.keys.contains(where: { $0.lowercased() == "content-type" }) {
                    reply.headers["Content-Type"] = HTTPMessage.type(ofFile: path)
                }
            } else if request["empty"] as? Bool == true, reply.status != 204, reply.status != 304 {
                let isOwn = !reply.headers.isEmpty
                reply.body = HTTPReply.plain(reply.status).body
                if isOwn, (300..<400).contains(reply.status) { reply.body = Data() }
            }
            item.answer(number, reply)
            return Answer()
        default:
            return .failure("unknown webserver call '\(call)'")
        }
    }

    /// Answers the requests of one connection.
    private func serve(_ connection: any LuaNetworkConnection, for item: WebServerItem) async {
        let reader = NetworkReader(connection)
        do {
            while true {
                // Browsers keep connections in case they need them again.
                let request = try await withNetworkDeadline(60, cancel: { connection.cancel() }) {
                    try await WebServerItem.read(reader)
                }
                let (number, promise) = item.expect()
                var fields = WebServerItem.describe(request, from: connection)
                fields["request"] = number
                deliver(NetworkEvent(kind: "request", fields: fields, data: request.body), from: item)
                let clock = Task {
                    try await Task.sleep(nanoseconds: 60_000_000_000)
                    item.answer(number, .plain(503))
                }
                let reply = await promise.value
                clock.cancel()
                // The script has ended, perhaps with an error.
                let isLast = request.isLast || reply == nil
                try await Self.send((reply ?? .plain(500)).data(isLast: isLast, withBody: request.method != "HEAD"),
                                    over: connection)
                if isLast { break }
            }
        } catch let refusal as WebServerItem.Refusal {
            try? await Self.send(HTTPReply.plain(refusal.status).data(isLast: true, withBody: true), over: connection)
        } catch {
            return connection.cancel()
        }
        connection.finish()
    }
}
