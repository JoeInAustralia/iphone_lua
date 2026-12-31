import Foundation

// MQTT 3.1.1, as a client, with qualities of service 0 and 1.

final class MQTTItem: NetworkItem, @unchecked Sendable {
    let connection: any LuaNetworkConnection
    private let lock = NSLock()
    private var lastPacket: UInt16 = 0
    /// What waits for the broker's answer, by packet number.
    private var waiting: [UInt16: NearbyPromise<Data?>] = [:]
    private var filters: Set<String> = []
    private var lastHeard = Date()
    private var hasClosed = false

    init(_ connection: any LuaNetworkConnection) {
        self.connection = connection
        super.init(library: "mqtt", listens: false)
    }

    override func shutDown() {
        let waiting = lock.withLock { () -> [UInt16: NearbyPromise<Data?>]? in
            guard !hasClosed else { return nil }
            hasClosed = true
            defer { self.waiting = [:] }
            return self.waiting
        }
        guard let waiting else { return }
        for promise in waiting.values { promise.fulfil(nil) }
        let connection = connection
        Task {
            try? await LuaNetworking.send(MQTTPacket(.disconnect).data, over: connection)
            connection.finish()
        }
    }

    // MARK: Packets that are answered

    /// Sends a packet with a number, and waits for the answer to it.
    func ask(_ seconds: TimeInterval, _ packet: @Sendable (UInt16) -> MQTTPacket) async throws -> Data {
        let answer = NearbyPromise<Data?>()
        let number = try lock.withLock { () -> UInt16 in
            guard !hasClosed else { throw LuaServiceError("closed", .disconnected) }
            repeat { lastPacket = lastPacket == .max ? 1 : lastPacket + 1 } while waiting[lastPacket] != nil
            waiting[lastPacket] = answer
            return lastPacket
        }
        defer { _ = lock.withLock { waiting.removeValue(forKey: number) } }
        try await LuaNetworking.send(packet(number).data, over: connection)
        let data = try await withNetworkDeadline(seconds, cancel: { answer.fulfil(nil) }) { () -> Data in
            guard let data = await answer.value else { throw LuaServiceError("closed", .disconnected) }
            return data
        }
        return data
    }

    func answered(_ number: UInt16, _ data: Data) { lock.withLock { waiting[number] }?.fulfil(data) }

    // MARK: Subscriptions

    func setFilter(_ filter: String, _ isWanted: Bool) {
        lock.withLock {
            if isWanted { filters.insert(filter) } else { filters.remove(filter) }
        }
    }

    /// The subscriptions that a message is for.
    func filters(for topic: String) -> [String] {
        lock.withLock { filters.filter { Self.matches(topic, $0) }.sorted() }
    }

    static func matches(_ topic: String, _ filter: String) -> Bool {
        let topic = topic.split(separator: "/", omittingEmptySubsequences: false)
        let filter = filter.split(separator: "/", omittingEmptySubsequences: false)
        // Topics such as $SYS are not for everyone.
        if topic[0].hasPrefix("$"), filter[0] == "#" || filter[0] == "+" { return false }
        for (i, part) in filter.enumerated() {
            if part == "#" { return true }
            guard i < topic.count, part == "+" || part == topic[i] else { return false }
        }
        return topic.count == filter.count
    }

    static func isValid(filter: String) -> Bool {
        let parts = filter.split(separator: "/", omittingEmptySubsequences: false)
        return isValid(text: filter) && parts.enumerated().allSatisfy { i, part in
            part == "+" || (part == "#" && i == parts.count - 1) || !part.contains { $0 == "+" || $0 == "#" }
        }
    }

    static func isValid(topic: String) -> Bool {
        isValid(text: topic) && !topic.contains { $0 == "+" || $0 == "#" }
    }

    private static func isValid(text: String) -> Bool {
        !text.isEmpty && text.utf8.count <= 65535 && !text.contains("\0")
    }

    // MARK: Being there

    func heard() { lock.withLock { lastHeard = Date() } }
    var silence: TimeInterval { lock.withLock { Date().timeIntervalSince(lastHeard) } }
}

struct MQTTPacket {
    enum Kind: UInt8 {
        case connect = 1, connected, publish, published, received, release, complete, subscribe, subscribed
        case unsubscribe, unsubscribed, ping, pong, disconnect
    }

    /// The largest packet taken, in bytes.
    static let largest = 16 * 1024 * 1024

    var kind: Kind
    var flags: UInt8
    var body = Data()

    init(_ kind: Kind, flags: UInt8 = 0) {
        self.kind = kind
        self.flags = flags
    }

    mutating func add(_ text: String) { add(field: Data(text.utf8)) }
    mutating func add(field data: Data) {
        add(UInt16(data.count))
        body.append(data)
    }
    mutating func add(_ number: UInt16) { body.append(contentsOf: [UInt8(number >> 8), UInt8(number & 255)]) }

    /// Takes a text off the front.
    mutating func takeText() throws -> String {
        let count = Int(try takeNumber())
        guard body.count >= count else { throw Self.malformed }
        defer { body = Data(body.dropFirst(count)) }
        return String(decoding: body.prefix(count), as: UTF8.self)
    }

    mutating func takeNumber() throws -> UInt16 {
        guard body.count >= 2 else { throw Self.malformed }
        defer { body = Data(body.dropFirst(2)) }
        return UInt16(body[0]) << 8 | UInt16(body[1])
    }

    static let malformed = LuaServiceError("the server does not follow the MQTT protocol", .invalidData)

    var data: Data {
        var data = Data([kind.rawValue << 4 | flags])
        var length = body.count
        repeat {
            data.append(UInt8(length & 127) | (length > 127 ? 128 : 0))
            length >>= 7
        } while length > 0
        return data + body
    }

    static func read(_ reader: NetworkReader) async throws -> MQTTPacket {
        let first = try await reader.read(1)[0]
        guard let kind = Kind(rawValue: first >> 4) else { throw malformed }
        var length = 0
        for i in 0... {
            guard i < 4 else { throw malformed }
            let byte = try await reader.read(1)[0]
            length |= Int(byte & 127) << (7 * i)
            if byte < 128 { break }
        }
        guard length <= largest else { throw LuaServiceError("the message is too large", .invalidData) }
        var packet = MQTTPacket(kind, flags: first & 15)
        packet.body = try await reader.read(length)
        return packet
    }

    static func publish(_ topic: String, _ message: Data, isRetained: Bool, number: UInt16?) -> MQTTPacket {
        var packet = MQTTPacket(.publish, flags: (isRetained ? 1 : 0) | (number == nil ? 0 : 2))
        packet.add(topic)
        if let number { packet.add(number) }
        packet.body.append(message)
        return packet
    }
}

extension LuaNetworking {
    func mqtt(_ call: String, _ request: [String: Any], payload: Data?, _ network: any LuaNetwork,
              keepGoing: () -> Bool) throws -> Answer {
        if call == "connect" { return try connectMQTT(request, network, keepGoing: keepGoing) }
        let topic = request["topic"] as? String ?? ""
        let isValid = call == "publish" ? MQTTItem.isValid(topic: topic) : MQTTItem.isValid(filter: topic)
        guard isValid else {
            return .failure("'\(topic)' is not a valid topic" + (call == "publish" ? " to publish to" : ""))
        }
        guard let item = mqttClient(request), isOpen(item) else { return .failure("closed", .disconnected) }
        let quality = UInt8(HostBridge.number(request["qos"]) ?? 0)
        switch call {
        case "publish":
            let message = payload ?? Data(), isRetained = request["retain"] as? Bool ?? false
            guard message.count <= MQTTPacket.largest - 70000 else { return .failure("the message is too large") }
            return try attempt(keepGoing: keepGoing) {
                if quality == 0 {
                    let packet = MQTTPacket.publish(topic, message, isRetained: isRetained, number: nil)
                    try await Self.send(packet.data, over: item.connection)
                } else {
                    _ = try await item.ask(10) { .publish(topic, message, isRetained: isRetained, number: $0) }
                }
                return Answer(value: [:] as [String: Any])
            }
        case "subscribe":
            // Messages may come right after the answer, or before it.
            item.setFilter(topic, true)
            if request["listens"] as? Bool == true { startListening(item) }
            let answer = try attempt(keepGoing: keepGoing) {
                let answer = try await item.ask(10) { number in
                    var packet = MQTTPacket(.subscribe, flags: 2)
                    packet.add(number)
                    packet.add(topic)
                    packet.body.append(quality)
                    return packet
                }
                guard let first = answer.first, first <= 2 else {
                    throw LuaServiceError("the server refused the subscription", .permissionDenied)
                }
                return Answer(value: [:] as [String: Any])
            }
            if answer.error != nil { item.setFilter(topic, false) }
            return answer
        case "unsubscribe":
            item.setFilter(topic, false)
            return try attempt(keepGoing: keepGoing) {
                _ = try await item.ask(10) { number in
                    var packet = MQTTPacket(.unsubscribe, flags: 2)
                    packet.add(number)
                    packet.add(topic)
                    return packet
                }
                return Answer(value: [:] as [String: Any])
            }
        default:
            return .failure("unknown mqtt call '\(call)'")
        }
    }

    private func connectMQTT(_ request: [String: Any], _ network: any LuaNetwork,
                             keepGoing: () -> Bool) throws -> Answer {
        let address = request["address"] as? String ?? ""
        guard let url = URLComponents(string: address.contains("://") ? address : "mqtt://" + address),
              let host = url.host, !host.isEmpty,
              let isSecure = ["mqtt": false, "mqtts": true][url.scheme?.lowercased() ?? ""] else {
            return .failure("\(address): not an MQTT address, such as 192.168.1.5 or mqtts://example.com")
        }
        let security = Self.security(request, isSecure: isSecure)
        if !isSecure, security != .none { return .failure("option 'trust' needs an mqtts address") }
        let port = url.port ?? (isSecure ? 8883 : 1883)
        guard (1...65535).contains(port) else { return .failure("\(address): not a valid port") }
        let username = request["username"] as? String, password = request["password"] as? String
        let keepAlive = HostBridge.number(request["keep_alive"]) ?? 30
        let will = request["will"] as? [String: Any]
        if let will, !MQTTItem.isValid(topic: will["topic"] as? String ?? "") {
            return .failure("the will has no valid topic")
        }

        var flags: UInt8 = 2  // no session from an earlier connection
        var hello = MQTTPacket(.connect)
        hello.add(request["client_id"] as? String ?? "lua" + UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(16))
        if let will {
            flags |= 4 | (will["retain"] as? Bool == true ? 32 : 0)
            hello.add(will["topic"] as? String ?? "")
            hello.add(will["message"] as? String ?? "")
        }
        if let username {
            flags |= 128
            hello.add(username)
        }
        if let password {
            flags |= 64
            hello.add(password)
        }
        var start = MQTTPacket(.connect)
        start.add("MQTT")
        start.body.append(contentsOf: [4, flags])
        start.add(UInt16(keepAlive.rounded(.up)))
        hello.body = start.body + hello.body

        let packet = hello, seconds = Self.seconds(request)
        return try attempt(keepGoing: keepGoing) {
            let plain = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            let connection = try await network.connect(host: plain, port: port, security: security, timeout: seconds)
            let reader = NetworkReader(connection)
            do {
                let answer = try await withNetworkDeadline(seconds, cancel: { connection.cancel() }) {
                    try await Self.send(packet.data, over: connection)
                    return try await MQTTPacket.read(reader)
                }
                guard answer.kind == .connected, answer.body.count == 2 else { throw MQTTPacket.malformed }
                switch answer.body[1] {
                case 0: break
                case 2: throw LuaServiceError("the server refused the client_id", .permissionDenied)
                case 3: throw LuaServiceError("the server is not available now", .unavailable)
                case 4: throw LuaServiceError("the server refused the username or password", .permissionDenied)
                case 5: throw LuaServiceError("the server did not allow the connection; it may need a username and password", .permissionDenied)
                default: throw LuaServiceError("the server refused the connection (\(answer.body[1]))", .connectionFailed)
                }
                try Task.checkCancellation()
            } catch {
                connection.cancel()
                throw error
            }
            let item = MQTTItem(connection)
            self.add(item)
            if request["listens"] as? Bool == true { self.startListening(item) }
            self.pump(item, reader)
            self.keepAlive(item, every: keepAlive)
            return Answer(value: ["client": item.id])
        }
    }

    /// Takes in what the broker sends.
    private func pump(_ item: MQTTItem, _ reader: NetworkReader) {
        Task { [weak self] in
            var problem: LuaServiceError?
            do {
                while try await !reader.isAtEnd() {
                    var packet = try await MQTTPacket.read(reader)
                    item.heard()
                    guard let self else { return item.shutDown() }
                    switch packet.kind {
                    case .publish:
                        let topic = try packet.takeText()
                        let number = packet.flags & 6 == 0 ? nil : try packet.takeNumber()
                        self.deliver(NetworkEvent(kind: "message", fields: [
                            "topic": topic, "retained": packet.flags & 1 != 0, "filters": item.filters(for: topic),
                        ], data: packet.body), from: item)
                        if let number {
                            var answer = MQTTPacket(.published)
                            answer.add(number)
                            try await Self.send(answer.data, over: item.connection)
                        }
                        await self.waitForRoom(item)
                        // The broker was kept waiting.
                        item.heard()
                    case .published, .subscribed, .unsubscribed:
                        item.answered(try packet.takeNumber(), packet.body)
                    case .pong:
                        break
                    default:
                        throw MQTTPacket.malformed
                    }
                }
            } catch {
                problem = networkProblem(error)
            }
            self?.ended(item, problem)
        }
    }

    /// Lets the broker know that the script is there, and notices when the
    /// broker is not.
    private func keepAlive(_ item: MQTTItem, every seconds: TimeInterval) {
        Task { [weak self] in
            while true {
                try? await Task.sleep(nanoseconds: UInt64(seconds / 2 * 1_000_000_000))
                guard let self, self.isOpen(item) else { return }
                if item.silence > seconds * 1.5 {
                    self.ended(item, LuaServiceError("the server does not answer any more", .disconnected))
                    return item.connection.cancel()
                }
                try? await Self.send(MQTTPacket(.ping).data, over: item.connection)
            }
        }
    }
}
