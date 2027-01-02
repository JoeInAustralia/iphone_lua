import Foundation

/// A made-up Dirigera hub with a few devices, for tests and the iOS Simulator.
/// It stands in for the network: it answers the requests to the hub, and sends
/// its events over a WebSocket.
public final class LuaSimulatedHub: LuaHTTPClient, LuaNetwork, @unchecked Sendable {
    private struct Activity: LuaNetworkActivity { func stop() {} }

    private let lock = NSLock()
    private var devices: [[String: Any]]
    private var sockets: [Socket] = []
    private var log: [String] = []
    private var tokenRequests = 0

    /// The address that it answers at; others take no connections.
    public var host: String { get { lock.withLock { _host } } set { lock.withLock { _host = newValue } } }
    private var _host = "gw2-simulated.local"
    /// What its certificate has.
    public var certificate: String { get { lock.withLock { _certificate } } set { lock.withLock { _certificate = newValue } } }
    private var _certificate = String(repeating: "ab", count: 32)
    /// How often it refuses a key before its button counts as pressed.
    public var refusals: Int { get { lock.withLock { _refusals } } set { lock.withLock { _refusals = newValue } } }
    private var _refusals = 1
    /// Whether it still knows the keys that it gave out.
    public var acceptsKeys: Bool { get { lock.withLock { _acceptsKeys } } set { lock.withLock { _acceptsKeys = newValue } } }
    private var _acceptsKeys = true

    public init() {
        func device(_ id: String, _ type: String, _ name: String, _ room: String, _ attributes: [String: Any],
                    receives: [String] = [], set: String? = nil, isReachable: Bool = true) -> [String: Any] {
            ["id": id, "type": type, "deviceType": type, "isReachable": isReachable,
             "attributes": attributes.merging(["customName": name, "manufacturer": "IKEA of Sweden", "model": type]) { $1 },
             "capabilities": ["canSend": [], "canReceive": ["customName"] + receives],
             "room": ["id": room, "name": room],
             "deviceSet": set.map { [["id": $0.lowercased(), "name": $0]] } ?? []]
        }
        let white: [String: Any] = ["colorTemperature": 2700, "colorTemperatureMin": 4000, "colorTemperatureMax": 2202]
        let dims = ["isOn", "lightLevel", "colorTemperature"]
        devices = [
            device("hub", "gateway", "My Hub", "Hall", [:]),
            device("desk", "light", "Desk lamp", "Study",
                   white.merging(["isOn": false, "lightLevel": 80, "colorHue": 200.0, "colorSaturation": 0.7]) { $1 },
                   receives: dims + ["colorHue", "colorSaturation"]),
            device("bulb1", "light", "Bulb 1", "Kitchen", white.merging(["isOn": true, "lightLevel": 60]) { $1 },
                   receives: dims, set: "Ceiling"),
            device("bulb2", "light", "Bulb 2", "Kitchen", white.merging(["isOn": true, "lightLevel": 60]) { $1 },
                   receives: dims, set: "Ceiling"),
            device("shelf", "light", "Shelf", "Study", ["isOn": true, "lightLevel": 30], receives: ["isOn", "lightLevel"],
                   isReachable: false),
            device("fan", "outlet", "Fan", "Study", ["isOn": false, "lightLevel": 1, "currentActivePower": 3.5],
                   receives: ["isOn", "lightLevel"]),
            device("blind", "blinds", "Blind", "Study", ["blindsCurrentLevel": 30, "blindsTargetLevel": 30, "batteryPercentage": 81],
                   receives: ["blindsTargetLevel", "blindsState"]),
            device("door", "openCloseSensor", "Front door", "Hall", ["isOpen": false, "batteryPercentage": 90]),
            device("air", "environmentSensor", "Air", "Study", ["currentTemperature": 21.4, "currentRH": 45, "currentPM25": 6]),
            device("move_1", "occupancySensor", "Hall sensor", "Hall", ["isDetected": false]),
            device("move_2", "lightSensor", "", "Hall", ["illuminance": 120]),
            device("button", "shortcutController", "Button", "Hall", ["isOn": false, "batteryPercentage": 70]),
        ]
    }

    /// The changes and scenes asked for, such as `desk isOn=true`.
    public var changes: [String] { lock.withLock { log } }
    /// Whether anyone listens to its events.
    public var hasListeners: Bool { lock.withLock { !sockets.isEmpty } }

    /// Someone uses a device: changes some of its attributes, and says so.
    public func report(_ id: String, _ attributes: [String: Any]) {
        change(attributes) { $0["id"] as? String == id }
    }

    /// Someone presses a remote control: `singlePress`, `doublePress` or `longPress`.
    public func press(_ id: String, _ pattern: String) {
        send(["type": "remotePressEvent", "data": ["id": id, "clickPattern": pattern]])
    }

    /// Plugs a device in, or pulls its plug.
    public func setReachable(_ id: String, _ isReachable: Bool) {
        lock.withLock {
            for index in devices.indices where devices[index]["id"] as? String == id { devices[index]["isReachable"] = isReachable }
        }
    }

    /// Ends the connections of those who listen.
    public func hangUp() {
        let all = lock.withLock {
            defer { sockets = [] }
            return sockets
        }
        all.forEach { $0.cancel() }
    }

    private func change(_ attributes: [String: Any], where isMeant: ([String: Any]) -> Bool) {
        let changed: [String] = lock.withLock {
            devices.indices.compactMap { index in
                guard isMeant(devices[index]) else { return nil }
                var all = devices[index]["attributes"] as? [String: Any] ?? [:]
                all.merge(attributes) { $1 }
                devices[index]["attributes"] = all
                return devices[index]["id"] as? String
            }
        }
        for id in changed { send(["type": "deviceStateChanged", "data": ["id": id, "attributes": attributes] as [String: Any]]) }
    }

    private func send(_ event: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: event) else { return }
        lock.withLock { sockets }.forEach { $0.deliver(Self.frame(data)) }
    }

    /// Servers do not mask what they send.
    private static func frame(_ data: Data) -> Data {
        var frame = Data([0x81])
        if data.count < 126 {
            frame.append(UInt8(data.count))
        } else {
            frame.append(contentsOf: [126, UInt8(data.count >> 8), UInt8(data.count & 255)])
        }
        return frame + data
    }

    // MARK: Requests

    private func reach(_ host: String?) throws {
        guard host == self.host else { throw LuaServiceError("could not connect", .connectionFailed) }
    }

    public func fingerprint(of url: URL, timeout: TimeInterval) async throws -> String {
        try reach(url.host)
        return certificate
    }

    public func send(_ request: LuaHTTPRequest) async throws -> LuaHTTPResponse {
        try reach(request.url.host)
        guard request.trustedFingerprint == certificate else { throw LuaURLSessionClient.wrongCertificate }
        func answer(_ value: Any, status: Int = 200) throws -> LuaHTTPResponse {
            LuaHTTPResponse(status: status, body: try JSONSerialization.data(withJSONObject: value))
        }
        let path = request.url.path.replacingOccurrences(of: "/v1/", with: "")
        switch path {
        case "oauth/authorize":
            return try answer(["code": "123"])
        case "oauth/token":
            let isPressed = lock.withLock {
                tokenRequests += 1
                return tokenRequests > _refusals
            }
            return try isPressed ? answer(["access_token": "key"]) : answer(["error": "Forbidden"], status: 403)
        default:
            break
        }
        guard request.headers["Authorization"] == "Bearer key", acceptsKeys else {
            return try answer(["error": "Unauthorized"], status: 401)
        }
        let all = lock.withLock { devices }
        let parts = path.components(separatedBy: "/")
        switch (request.method, parts[0]) {
        case ("GET", "home"):
            return try answer(["hub": all[0], "devices": all, "rooms": ["Hall", "Study", "Kitchen"].map { ["id": $0, "name": $0] },
                               "scenes": [["id": "night", "info": ["name": "Good night"]]]])
        case ("GET", "devices"):
            guard let device = all.first(where: { $0["id"] as? String == parts.last }) else {
                return try answer(["error": "Not found"], status: 404)
            }
            return try answer(device)
        case ("PATCH", "devices"):
            let body = (try? JSONSerialization.jsonObject(with: request.body ?? Data())) as? [[String: Any]]
            guard let attributes = body?.first?["attributes"] as? [String: Any] else { return LuaHTTPResponse(status: 400) }
            let words = attributes.sorted { $0.key < $1.key }.map { name, value in
                name == "isOn" ? "isOn=\(value as? Bool ?? false)" : "\(name)=\(HostBridge.number(value).map { "\($0)" } ?? "\(value)")"
            }
            lock.withLock { log.append(([parts.dropFirst().joined(separator: "/")] + words).joined(separator: " ")) }
            change(attributes) { device in
                parts[1] == "set" ? (device["deviceSet"] as? [[String: Any]])?.contains { $0["id"] as? String == parts.last } == true
                    : device["id"] as? String == parts[1]
            }
            return LuaHTTPResponse(status: 202)
        case ("POST", "scenes"):
            lock.withLock { log.append(path) }
            change(["isOn": false]) { $0["type"] as? String == "light" }
            return LuaHTTPResponse(status: 200)
        default:
            return LuaHTTPResponse(status: 404)
        }
    }

    // MARK: Network

    public var serviceTypes: [String]? { nil }

    public func connect(host: String, port: Int, security: LuaNetworkSecurity,
                        timeout: TimeInterval) async throws -> any LuaNetworkConnection {
        try reach(host)
        guard security == .trusting(certificate) else { throw LuaURLSessionClient.wrongCertificate }
        let socket = Socket()
        lock.withLock { sockets.append(socket) }
        socket.onEnd = { [weak self, weak socket] in self?.lock.withLock { self?.sockets.removeAll { $0 === socket } } }
        return socket
    }

    public func listen(port: Int, onConnection: @escaping @Sendable (any LuaNetworkConnection) -> Void)
        async throws -> any LuaNetworkListener {
        throw LuaServiceError("not in this made-up network", .unsupported)
    }

    public func browse(type: String, onChange: @escaping @Sendable (LuaNearbyStatus) -> Void,
                       onFound: @escaping @Sendable ([String]) -> Void) -> any LuaNetworkActivity {
        onChange(.ready)
        onFound(host.isEmpty ? [] : ["Dirigera"])
        return Activity()
    }

    public func resolve(name: String, type: String, timeout: TimeInterval) async throws -> LuaNetworkService {
        LuaNetworkService(name: name, type: type, host: host, port: DirigeraSystem.port)
    }

    public func advertise(_ service: LuaNetworkService) async throws -> any LuaNetworkActivity {
        throw LuaServiceError("not in this made-up network", .unsupported)
    }

    /// The listener's end of a WebSocket. What it sends after the handshake,
    /// pings, is not looked at.
    private final class Socket: LuaNetworkConnection, @unchecked Sendable {
        let address = "simulated", port = 1
        private let lock = NSLock()
        private var isOpen = false
        private var early: [Data] = []
        private let (incoming, continuation) = AsyncStream<Data>.makeStream()
        var onEnd: (() -> Void)?

        func send(_ data: Data) async throws {
            let text = String(decoding: data, as: UTF8.self)
            guard let mark = text.range(of: "Sec-WebSocket-Key: ") else { return }
            let key = String(text[mark.upperBound...].prefix { !$0.isNewline })
            continuation.yield(Data(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                + "Sec-WebSocket-Accept: \(WebSocketItem.accept(key))\r\n\r\n").utf8))
            let waiting = lock.withLock {
                isOpen = true
                defer { early = [] }
                return early
            }
            waiting.forEach { continuation.yield($0) }
        }

        func deliver(_ frame: Data) {
            guard lock.withLock({
                if !isOpen { early.append(frame) }
                return isOpen
            }) else { return }
            continuation.yield(frame)
        }

        func receive() async throws -> Data? {
            for await data in incoming { return data }
            return nil
        }

        func finish() { cancel() }

        func cancel() {
            continuation.finish()
            onEnd?()
        }
    }
}
