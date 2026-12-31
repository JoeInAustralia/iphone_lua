import CLua
import Foundation

// WebSocket connections (RFC 6455), as a client.

final class WebSocketItem: NetworkItem, @unchecked Sendable {
    /// The largest message, in bytes.
    static let largest = 16 * 1024 * 1024

    enum Opcode: UInt8 {
        case more = 0, text = 1, binary = 2, close = 8, ping = 9, pong = 10
    }

    let connection: any LuaNetworkConnection
    private let hasClosed = NearbyLatest<Bool>()

    init(_ connection: any LuaNetworkConnection, listens: Bool) {
        self.connection = connection
        super.init(library: "websocket", listens: listens)
    }

    /// Says goodbye, once.
    override func shutDown() {
        guard hasClosed.value == nil else { return }
        hasClosed.value = true
        let connection = connection
        Task {
            try? await LuaNetworking.send(Self.frame(.close, Data([0x03, 0xE8])), over: connection)
            connection.finish()
        }
    }

    /// Clients hide what they send with a random mask, for the sake of old
    /// proxies.
    static func frame(_ opcode: Opcode, _ data: Data,
                      mask: [UInt8] = (0..<4).map { _ in UInt8.random(in: 0...255) }) -> Data {
        var frame = Data(capacity: data.count + 14)
        frame.append(0x80 | opcode.rawValue)
        switch data.count {
        case ..<126:
            frame.append(0x80 | UInt8(data.count))
        case ..<65536:
            frame.append(0x80 | 126)
            frame.append(contentsOf: [UInt8(data.count >> 8), UInt8(data.count & 255)])
        default:
            frame.append(0x80 | 127)
            frame.append(contentsOf: (0..<8).reversed().map { UInt8(truncatingIfNeeded: data.count >> ($0 * 8)) })
        }
        frame.append(contentsOf: mask)
        var bytes = [UInt8](data)
        for i in bytes.indices { bytes[i] ^= mask[i & 3] }
        frame.append(contentsOf: bytes)
        return frame
    }

    static func readFrame(_ reader: NetworkReader) async throws -> (opcode: Opcode, isLast: Bool, data: Data) {
        let start = [UInt8](try await reader.read(2))
        // Extensions were not asked for, and servers do not mask.
        guard start[0] & 0x70 == 0, start[1] & 0x80 == 0, let opcode = Opcode(rawValue: start[0] & 0x0F) else {
            throw LuaServiceError("the server does not follow the WebSocket protocol", .invalidData)
        }
        var length = Int(start[1])
        if length >= 126 {
            let bytes = try await reader.read(length == 126 ? 2 : 8)
            guard bytes.count == 2 || bytes[0] == 0 else { throw LuaServiceError("the message is too large", .invalidData) }
            length = bytes.reduce(0) { $0 << 8 | Int($1) }
        }
        guard length <= largest else { throw LuaServiceError("the message is too large", .invalidData) }
        return (opcode, start[0] & 0x80 != 0, try await reader.read(length))
    }

    /// Starts a WebSocket on a new connection.
    static func shakeHands(_ reader: NetworkReader, host: String, path: String, headers: [String: String],
                           protocols: [String]) async throws -> String? {
        let key = Data((0..<16).map { _ in UInt8.random(in: 0...255) }).base64EncodedString()
        var lines = ["GET \(path) HTTP/1.1", "Host: \(host)", "Upgrade: websocket", "Connection: Upgrade",
                     "Sec-WebSocket-Key: \(key)", "Sec-WebSocket-Version: 13"]
        if !protocols.isEmpty { lines.append("Sec-WebSocket-Protocol: " + protocols.joined(separator: ", ")) }
        lines += headers.sorted { $0.key < $1.key }.map { HTTPMessage.field($0.key, $0.value) }
        try await LuaNetworking.send(Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8), over: reader.connection)

        let answer = String(decoding: try await reader.read(until: "\r\n\r\n", atMost: 65536), as: UTF8.self)
        let (first, fields) = HTTPMessage.head(answer)
        let status = first.split(separator: " ").dropFirst().first ?? ""
        guard status == "101" else {
            throw LuaServiceError(status.isEmpty ? "the server does not answer as a web server"
                : "the server answered with status \(status) instead of opening a WebSocket", .connectionFailed)
        }
        guard fields["sec-websocket-accept"] == accept(key) else {
            throw LuaServiceError("the server does not follow the WebSocket protocol", .invalidData)
        }
        return fields["sec-websocket-protocol"]
    }

    /// What proves that the server knows the protocol.
    static func accept(_ key: String) -> String {
        let text = Array((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").utf8)
        var digest = [UInt8](repeating: 0, count: 20)
        luart_sha1(text, text.count, &digest)
        return Data(digest).base64EncodedString()
    }
}

extension LuaNetworking {
    func webSockets(_ call: String, _ request: [String: Any], payload: Data?, _ network: any LuaNetwork,
                    keepGoing: () -> Bool) throws -> Answer {
        switch call {
        case "connect":
            let address = request["url"] as? String ?? ""
            guard let url = URLComponents(string: address), let host = url.host, !host.isEmpty,
                  let isSecure = ["ws": false, "wss": true][url.scheme?.lowercased() ?? ""] else {
                return .failure("\(address): not a WebSocket address, such as wss://example.com/live")
            }
            let security = Self.security(request, isSecure: isSecure)
            if !isSecure, security != .none { return .failure("option 'trust' needs a wss address") }
            let port = url.port ?? (isSecure ? 443 : 80)
            guard (1...65535).contains(port) else { return .failure("\(address): not a valid port") }
            let path = (url.percentEncodedPath.isEmpty ? "/" : url.percentEncodedPath)
                + (url.percentEncodedQuery.map { "?" + $0 } ?? "")
            let headers = request["headers"] as? [String: String] ?? [:]
            let protocols = request["protocols"] as? [String] ?? []
            let seconds = Self.seconds(request), listens = request["listens"] as? Bool ?? false
            return try attempt(keepGoing: keepGoing) {
                // Brackets are for the address, not for the connection.
                let plain = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                let connection = try await network.connect(host: plain, port: port, security: security, timeout: seconds)
                let reader = NetworkReader(connection)
                let chosen: String?
                do {
                    chosen = try await withNetworkDeadline(seconds, cancel: { connection.cancel() }) {
                        try await WebSocketItem.shakeHands(
                            reader, host: (plain.contains(":") ? "[\(plain)]" : plain) + (url.port.map { ":\($0)" } ?? ""),
                            path: path, headers: headers, protocols: protocols)
                    }
                    try Task.checkCancellation()
                } catch {
                    connection.cancel()
                    throw error
                }
                let item = WebSocketItem(connection, listens: listens)
                self.add(item)
                self.pump(item, reader)
                var value: [String: Any] = ["websocket": item.id]
                value["protocol"] = chosen
                return Answer(value: value)
            }
        case "send":
            guard let item = webSocket(request), isOpen(item) else { return .failure("closed", .disconnected) }
            let data = payload ?? Data()
            guard data.count <= WebSocketItem.largest else { return .failure("the message is too large: at most 16 MB") }
            let isBinary = request["binary"] as? Bool ?? (String(validatingUTF8: data) == nil)
            return try attempt(keepGoing: keepGoing) {
                try await Self.send(WebSocketItem.frame(isBinary ? .binary : .text, data), over: item.connection)
                return Answer(value: [:] as [String: Any])
            }
        default:
            return .failure("unknown websocket call '\(call)'")
        }
    }

    /// Takes in a WebSocket's messages.
    private func pump(_ item: WebSocketItem, _ reader: NetworkReader) {
        Task { [weak self] in
            var problem: LuaServiceError?
            var fields: [String: Any] = [:]
            var message = Data(), kind: WebSocketItem.Opcode?
            do {
                reading: while true {
                    let frame = try await WebSocketItem.readFrame(reader)
                    guard let self else { return item.shutDown() }
                    switch frame.opcode {
                    case .ping:
                        try await Self.send(WebSocketItem.frame(.pong, frame.data), over: item.connection)
                    case .pong:
                        break
                    case .close:
                        if frame.data.count >= 2 {
                            fields["code"] = Int(frame.data[0]) << 8 | Int(frame.data[1])
                            fields["reason"] = String(decoding: frame.data.dropFirst(2), as: UTF8.self)
                        }
                        break reading
                    case .text, .binary, .more:
                        guard (frame.opcode == .more) == (kind != nil),
                              message.count + frame.data.count <= WebSocketItem.largest else {
                            throw LuaServiceError("the server does not follow the WebSocket protocol", .invalidData)
                        }
                        kind = kind ?? frame.opcode
                        message.append(frame.data)
                        guard frame.isLast else { continue }
                        self.deliver(NetworkEvent(kind: "message", fields: ["format": kind == .text ? "text" : "binary"],
                                                  data: message), from: item)
                        message = Data()
                        kind = nil
                        await self.waitForRoom(item)
                    }
                }
            } catch {
                problem = networkProblem(error)
            }
            self?.ended(item, problem, fields: fields)
        }
    }
}

extension String {
    /// `nil` when the bytes are no text.
    init?(validatingUTF8 data: Data) {
        guard let text = String(bytes: data, encoding: .utf8) else { return nil }
        self = text
    }
}
