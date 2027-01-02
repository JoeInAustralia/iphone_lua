import CLua
import Foundation

// IKEA's Dirigera hub, for the `smart_home` library.
//
// IKEA does not document the hub's interface, and may change it. What is here
// follows two open source clients, github.com/lpgera/dirigera and
// github.com/Leggin/dirigera (both MIT licensed): JSON over HTTPS at port 8443,
// a key that the hub gives out when its button is pressed, and a WebSocket that
// tells of changes. The hub signs its own certificate, so the app remembers the
// one it saw when pairing and accepts no other.

struct DirigeraSystem: SmartHomeSystem {
    let type = "dirigera"
    let title = "IKEA Dirigera hub"
    let instructions = "Press the button on the bottom of the hub once, then tap Continue."

    static let port = 8443
    /// What the hub calls itself on the network.
    static let serviceType = "_ihsp._tcp"

    let http: any LuaHTTPClient
    let network: (any LuaNetwork)?

    func controller(for hub: LuaPairedHub, onMove: @escaping @Sendable (LuaPairedHub) -> Void) -> any LuaHomeController {
        DirigeraHub(hub, system: self, onMove: onMove)
    }

    // MARK: Finding a hub

    /// The addresses of the hubs on this network.
    func hosts(patience: TimeInterval) async throws -> [String] {
        guard let network else { return [] }
        let names = NearbyLatest<[String]>(), status = NearbyLatest<LuaNearbyStatus>()
        let activity = network.browse(type: Self.serviceType, onChange: { status.value = $0 }, onFound: { names.value = $0 })
        defer { activity.stop() }
        var left = patience
        // The first time, the user may still be answering iOS.
        var permission = 20.0
        while names.value?.isEmpty != false, left > 0 {
            try await Task.sleep(nanoseconds: 100_000_000)
            if status.value == .denied, permission > 0 { permission -= 0.1 } else { left -= 0.1 }
        }
        if status.value == .denied { throw LuaServiceError(localNetworkDenied, .permissionDenied) }
        // Others may answer a little later.
        try await Task.sleep(nanoseconds: 300_000_000)
        var hosts: [String] = []
        for name in names.value ?? [] {
            if let service = try? await network.resolve(name: name, type: Self.serviceType, timeout: 4) {
                hosts.append(service.host)
            }
        }
        return hosts
    }

    static func url(_ host: String, _ path: String, query: [String: String] = [:]) throws -> URL {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        parts.port = port
        parts.path = "/v1/" + path
        if !query.isEmpty { parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard let url = parts.url, parts.host?.isEmpty == false else {
            throw LuaServiceError("'\(host)' is not a valid address of a hub")
        }
        return url
    }

    // MARK: Pairing

    func pair(host: String?, onReady: @escaping @Sendable () -> Void) async throws -> LuaPairedHub {
        let address: String
        if let host {
            address = host
        } else {
            let found = try await hosts(patience: 6)
            guard let first = found.first else {
                throw LuaServiceError("no \(title) was found on this network; if its address is known, give it as 'host'", .notFound)
            }
            guard found.count == 1 else {
                throw LuaServiceError("there are several hubs (\(found.joined(separator: ", "))): give the address of one as 'host'", .failed)
            }
            address = first
        }
        let fingerprint = try await http.fingerprint(of: Self.url(address, "hub/status"), timeout: 10)
        let token = try await token(host: address, fingerprint: fingerprint, onReady: onReady)
        var hub = LuaPairedHub(type: type, id: "", name: "", details: ["host": address, "fingerprint": fingerprint, "token": token])
        let home = try await DirigeraHub(hub, system: self, onMove: { _ in }).askForHome()
        let about = home["hub"] as? [String: Any]
        hub.id = about?["id"] as? String ?? fingerprint
        let name = (about?["attributes"] as? [String: Any])?["customName"] as? String ?? ""
        hub.name = name.isEmpty ? "Dirigera" : name
        return hub
    }

    /// Asks for a key until the user has pressed the button. This is OAuth with
    /// PKCE: whoever sent the digest of a secret gets the key for the secret.
    private func token(host: String, fingerprint: String, onReady: @Sendable () -> Void) async throws -> String {
        while true {
            let verifier = Self.base64URL(Data((0..<96).map { _ in UInt8.random(in: 0...255) }))
            var digest = [UInt8](repeating: 0, count: 32)
            let secret = Array(verifier.utf8)
            luart_sha256(secret, secret.count, &digest)
            let answer = try await http.send(LuaHTTPRequest(
                url: Self.url(host, "oauth/authorize", query: [
                    "audience": "homesmart.local", "response_type": "code",
                    "code_challenge": Self.base64URL(Data(digest)), "code_challenge_method": "S256",
                ]), timeout: 10, trustedFingerprint: fingerprint))
            guard let code = DirigeraHub.object(answer.body)?["code"] as? String else {
                throw LuaServiceError("the device at \(host) does not answer as a \(title)", .invalidData)
            }
            onReady()
            var fields = URLComponents()
            fields.queryItems = [URLQueryItem(name: "code", value: code), URLQueryItem(name: "name", value: "Lua"),
                                 URLQueryItem(name: "grant_type", value: "authorization_code"),
                                 URLQueryItem(name: "code_verifier", value: verifier)]
            let request = LuaHTTPRequest(method: "POST", url: try Self.url(host, "oauth/token"),
                                         headers: ["Content-Type": "application/x-www-form-urlencoded"],
                                         body: Data((fields.percentEncodedQuery ?? "").utf8), timeout: 10,
                                         trustedFingerprint: fingerprint)
            // The hub forgets the code after a minute; then it takes another.
            let end = ProcessInfo.processInfo.systemUptime + 50
            while ProcessInfo.processInfo.systemUptime < end {
                // It refuses until the button is pressed.
                let response = try? await http.send(request)
                try Task.checkCancellation()
                if let response, let token = DirigeraHub.object(response.body)?["access_token"] as? String { return token }
                try await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - What devices have

/// A characteristic, and the hub's attribute behind it. Names, units and types
/// are those of the `homekit` library, except that color temperatures are in
/// kelvins.
private struct DirigeraTrait: Sendable {
    var name: String
    var attribute: String
    var format = LuaHomeCharacteristic.Format.float
    var unit: String?
    var range: ClosedRange<Double>?
    /// The device types that have it; `nil` for any with the attribute.
    var types: Set<String>?
    var isWritable = false
    /// What the hub's numbers are multiplied by.
    var factor = 1.0
    /// Whether the hub counts from the other end: a percentage, or a flag.
    var isReversed = false
    var words: [String]?

    static let presses = ["singlePress": "single", "doublePress": "double", "longPress": "long"]
    static let controllers: Set = ["lightController", "shortcutController", "soundController", "blindsController", "genericSwitch"]

    static let all = [
        DirigeraTrait(name: "on", attribute: "isOn", format: .bool, types: ["light", "outlet"], isWritable: true),
        DirigeraTrait(name: "brightness", attribute: "lightLevel", format: .int, unit: "percent", range: 0...100,
                      types: ["light"], isWritable: true),
        DirigeraTrait(name: "color_temperature", attribute: "colorTemperature", format: .int, unit: "kelvin",
                      types: ["light"], isWritable: true),
        DirigeraTrait(name: "hue", attribute: "colorHue", unit: "degrees", range: 0...360, types: ["light"], isWritable: true),
        DirigeraTrait(name: "saturation", attribute: "colorSaturation", unit: "percent", range: 0...100, types: ["light"],
                      isWritable: true, factor: 100),
        // Percent open here, percent closed there.
        DirigeraTrait(name: "target_position", attribute: "blindsTargetLevel", format: .int, unit: "percent", range: 0...100,
                      types: ["blinds"], isWritable: true, isReversed: true),
        DirigeraTrait(name: "current_position", attribute: "blindsCurrentLevel", format: .int, unit: "percent", range: 0...100,
                      types: ["blinds"], isReversed: true),
        DirigeraTrait(name: "fan_mode", attribute: "fanMode", format: .string, types: ["airPurifier"], isWritable: true,
                      words: ["off", "low", "medium", "high", "auto"]),
        DirigeraTrait(name: "target_temperature", attribute: "thermostatTemperatureSetPoint", unit: "celsius",
                      types: ["thermostat"], isWritable: true),
        DirigeraTrait(name: "temperature", attribute: "thermostatLocalTemperature", unit: "celsius"),
        DirigeraTrait(name: "volume", attribute: "volume", format: .int, unit: "percent", range: 0...100, types: ["speaker"],
                      isWritable: true),
        DirigeraTrait(name: "motion", attribute: "isDetected", format: .bool, types: ["motionSensor"]),
        // Older motion sensors say it like this.
        DirigeraTrait(name: "motion", attribute: "isOn", format: .bool, types: ["motionSensor"]),
        DirigeraTrait(name: "occupancy", attribute: "isDetected", format: .bool, types: ["occupancySensor"]),
        // True while closed.
        DirigeraTrait(name: "contact", attribute: "isOpen", format: .bool, isReversed: true),
        DirigeraTrait(name: "leak", attribute: "waterLeakDetected", format: .bool),
        DirigeraTrait(name: "temperature", attribute: "currentTemperature", unit: "celsius"),
        DirigeraTrait(name: "humidity", attribute: "currentRH", unit: "percent"),
        DirigeraTrait(name: "pm2_5_density", attribute: "currentPM25", unit: "micrograms_per_cubic_meter"),
        DirigeraTrait(name: "carbon_dioxide_level", attribute: "currentCO2", unit: "ppm"),
        DirigeraTrait(name: "voc_index", attribute: "vocIndex"),
        DirigeraTrait(name: "light_level", attribute: "illuminance"),
        DirigeraTrait(name: "power", attribute: "currentActivePower", unit: "watts"),
        DirigeraTrait(name: "voltage", attribute: "currentVoltage", unit: "volts"),
        DirigeraTrait(name: "current", attribute: "currentAmps", unit: "amperes"),
        DirigeraTrait(name: "energy", attribute: "totalEnergyConsumed", unit: "kilowatt_hours"),
        DirigeraTrait(name: "lock_controls", attribute: "childLock", format: .bool, isWritable: true),
        DirigeraTrait(name: "battery_level", attribute: "batteryPercentage", format: .int, unit: "percent", range: 0...100),
    ]

    static let typeNames = [
        "light": "lightbulb", "blinds": "blind", "airPurifier": "air_purifier", "openCloseSensor": "contact_sensor",
        "waterSensor": "leak_sensor", "motionSensor": "motion_sensor", "occupancySensor": "occupancy_sensor",
        "lightSensor": "light_sensor", "environmentSensor": "environment_sensor", "electricalSensor": "power_meter",
    ]

    func value(_ attributes: [String: Any]) -> LuaHomeValue? {
        guard let raw = attributes[attribute] else { return nil }
        switch format {
        case .bool:
            return (raw as? Bool).map { .bool($0 != isReversed) }
        case .string:
            return (raw as? String).map { .string($0) }
        case .int, .float:
            guard var number = HostBridge.number(raw) else { return nil }
            number *= factor
            if isReversed { number = 100 - number }
            // Without the noise that binary fractions bring.
            return .number(format == .int ? number.rounded() : (number * 1000).rounded() / 1000)
        }
    }

    func raw(_ value: LuaHomeValue) -> Any {
        switch value {
        case .bool(let value): return value != isReversed
        case .string(let value): return value
        case .number(let number):
            let number = (isReversed ? 100 - number : number) / factor
            return format == .int ? Int(number.rounded()) : number
        }
    }
}

/// A device as the hub describes it, kept up to date with what it reports.
private struct DirigeraDevice {
    var id: String
    var type: String
    var name: String
    var room: String?
    var isReachable: Bool
    var canReceive: Set<String>
    var attributes: [String: Any]
    var sets: [(id: String, name: String)]

    init?(_ object: [String: Any]) {
        guard let id = object["id"] as? String, let type = object["deviceType"] as? String ?? object["type"] as? String else {
            return nil
        }
        self.id = id
        self.type = type
        attributes = object["attributes"] as? [String: Any] ?? [:]
        name = attributes["customName"] as? String ?? ""
        room = (object["room"] as? [String: Any])?["name"] as? String
        isReachable = object["isReachable"] as? Bool ?? true
        canReceive = Set((object["capabilities"] as? [String: Any])?["canReceive"] as? [String] ?? [])
        sets = (object["deviceSet"] as? [[String: Any]] ?? []).compactMap { set in
            (set["id"] as? String).map { ($0, set["name"] as? String ?? "") }
        }
    }

    var traits: [DirigeraTrait] {
        var names: Set<String> = []
        return DirigeraTrait.all.filter { trait in
            attributes[trait.attribute] != nil && trait.types?.contains(type) != false && names.insert(trait.name).inserted
        }
    }

    /// The warmest and the coolest white. Some bulbs give them in mireds,
    /// though their color temperature is in kelvins.
    private var temperatures: ClosedRange<Double>? {
        let ends = ["colorTemperatureMin", "colorTemperatureMax"].compactMap { HostBridge.number(attributes[$0]) }
            .filter { $0 > 0 }.map { $0 < 1000 ? (1_000_000 / $0).rounded() : $0 }.sorted()
        return ends.count == 2 ? ends[0]...ends[1] : nil
    }

    /// `key` is what its characteristics' ids start with.
    func characteristics(_ key: String) -> [LuaHomeCharacteristic] {
        var list = traits.map { trait in
            let range = trait.name == "color_temperature" ? temperatures : trait.range
            return LuaHomeCharacteristic(id: key + "/" + trait.name, name: trait.name, format: trait.format,
                                         isWritable: trait.isWritable && canReceive.contains(trait.attribute),
                                         minimum: range?.lowerBound, maximum: range?.upperBound,
                                         unit: trait.unit, words: trait.words)
        }
        if DirigeraTrait.controllers.contains(type) {
            list.insert(LuaHomeCharacteristic(id: key + "/button_press", name: "button_press", format: .string,
                                              isReadable: false, isWritable: false, words: ["single", "double", "long"]), at: 0)
        }
        return list
    }

    var typeName: String { DirigeraTrait.controllers.contains(type) ? "button" : DirigeraTrait.typeNames[type] ?? type }
}

// MARK: - The hub

final class DirigeraHub: LuaHomeController, @unchecked Sendable {
    private struct Watcher {
        var key: String
        var name: String
        var handler: @Sendable (LuaHomeValue) -> Void
    }

    private let system: DirigeraSystem
    private let onMove: @Sendable (LuaPairedHub) -> Void

    /// Guards everything below. Never held while calling out.
    private let lock = NSLock()
    private var hub: LuaPairedHub
    private var devices: [DirigeraDevice] = []
    private var latest: (home: LuaHome, time: TimeInterval)?
    private var watchers: [UUID: Watcher] = [:]
    private var listening: Task<Void, Never>?

    /// The hub's answer about the home has every value in it, and each request
    /// takes a moment. A script that connects, looks for its devices and reads
    /// them all gets by with one.
    private static let freshness: TimeInterval = 1
    /// The ids of device sets have this in front, where those of devices are.
    private static let setMark = "set:"

    init(_ hub: LuaPairedHub, system: DirigeraSystem, onMove: @escaping @Sendable (LuaPairedHub) -> Void) {
        self.hub = hub
        self.system = system
        self.onMove = onMove
    }

    private var host: String { lock.withLock { hub.details["host"] ?? "" } }
    private var fingerprint: String { hub.details["fingerprint"] ?? "" }
    private var token: String { hub.details["token"] ?? "" }

    // MARK: Requests

    static func object(_ data: Data) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] }

    private func send(_ method: String, _ path: String, _ body: Data? = nil) async throws -> Data {
        func attempt() async throws -> LuaHTTPResponse {
            var headers = ["Authorization": "Bearer " + token]
            if body != nil { headers["Content-Type"] = "application/json" }
            return try await system.http.send(LuaHTTPRequest(
                method: method, url: DirigeraSystem.url(host, path), headers: headers, body: body, timeout: 6,
                trustedFingerprint: fingerprint))
        }
        let response: LuaHTTPResponse
        do {
            response = try await attempt()
        } catch {
            let problem = LuaServiceError(error)
            guard [.connectionFailed, .timeout].contains(problem.code), !Task.isCancelled else { throw error }
            guard await hasMoved() else {
                if problem == LuaURLSessionClient.wrongCertificate {
                    throw LuaServiceError("""
                        the device at \(host) is not the hub that was paired, or the hub has a new certificate; \
                        if it is your hub, run smart_home.pair again
                        """, .connectionFailed)
                }
                throw LuaServiceError("the hub does not answer: \(problem.message)", problem.code)
            }
            response = try await attempt()
        }
        switch response.status {
        case 200...299:
            return response.body
        case 401, 403:
            throw LuaServiceError("the hub does not accept this app any more; run smart_home.pair again", .permissionDenied)
        case 404:
            throw LuaServiceError("the hub does not know it any more", .notFound)
        default:
            let words = Self.object(response.body).flatMap { $0["message"] as? String ?? $0["error"] as? String }
            throw LuaServiceError("the hub refused: " + (words ?? "status \(response.status)"), .failed)
        }
    }

    /// Looks for the hub at another address, as routers give out new ones.
    private func hasMoved() async -> Bool {
        let old = host
        for new in (try? await system.hosts(patience: 2)) ?? [] where new != old {
            guard let url = try? DirigeraSystem.url(new, "hub/status"),
                  (try? await system.http.fingerprint(of: url, timeout: 5)) == fingerprint else { continue }
            let moved = lock.withLock {
                hub.details["host"] = new
                return hub
            }
            onMove(moved)
            return true
        }
        return false
    }

    // MARK: The home

    func askForHome() async throws -> [String: Any] {
        guard let home = Self.object(try await send("GET", "home")), home["devices"] is [[String: Any]] else {
            throw LuaServiceError("the hub answered in a way this app does not know", .invalidData)
        }
        return home
    }

    func authorize() async throws -> Bool { true }

    func homes() async throws -> [LuaHome] {
        if let home = lock.withLock({ recentHome }) { return [home] }
        return [try await refresh()]
    }

    /// The last answer, while it is fresh. Call with the lock.
    private var recentHome: LuaHome? {
        latest.flatMap { ProcessInfo.processInfo.systemUptime - $0.time < Self.freshness ? $0.home : nil }
    }

    @discardableResult
    private func refresh() async throws -> LuaHome {
        let answer = try await askForHome()
        let devices = (answer["devices"] as? [[String: Any]] ?? []).compactMap(DirigeraDevice.init)
        func names(_ key: String) -> [String] {
            (answer[key] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        }
        let scenes = (answer["scenes"] as? [[String: Any]] ?? []).compactMap { scene -> LuaHomeScene? in
            guard let id = scene["id"] as? String, let name = (scene["info"] as? [String: Any])?["name"] as? String else {
                return nil
            }
            return LuaHomeScene(id: id, name: name)
        }
        return lock.withLock {
            self.devices = devices
            let home = LuaHome(id: hub.key, name: hub.name, isPrimary: true, rooms: names("rooms"),
                               accessories: Self.accessories(devices), scenes: scenes)
            latest = (home, ProcessInfo.processInfo.systemUptime)
            return home
        }
    }

    private static func accessories(_ devices: [DirigeraDevice]) -> [LuaHomeAccessory] {
        // The sets first, so that their names are found first.
        var sets: [(id: String, name: String)] = []
        for device in devices { for set in device.sets where !sets.contains(where: { $0.id == set.id }) { sets.append(set) } }
        let groups = sets.compactMap { set -> LuaHomeAccessory? in
            let members = devices.filter { $0.sets.contains { $0.id == set.id } }
            guard let first = members.first else { return nil }
            let key = setMark + set.id
            let traits = members.reduce(into: Set<String>()) { $0.formUnion($1.traits.map(\.name)) }
            var characteristics: [LuaHomeCharacteristic] = []
            // Each from the first that has it.
            for trait in DirigeraTrait.all where traits.contains(trait.name) && !characteristics.contains(where: { $0.name == trait.name }) {
                if let found = members.lazy.compactMap({ $0.characteristics(key).first { $0.name == trait.name } }).first {
                    characteristics.append(found)
                }
            }
            var group = LuaHomeAccessory(id: key, name: set.name, room: first.room,
                                         isReachable: members.contains(where: \.isReachable), services: [
                LuaHomeService(id: key, name: set.name, type: first.typeName, characteristics: characteristics),
            ])
            group.members = members.map(\.name)
            return group
        }
        return groups + devices.filter { $0.type != "gateway" }.map { device in
            // Of a device with several parts, only the first may have a name.
            var name = device.name
            if name.isEmpty, let split = device.id.lastIndex(of: "_") {
                name = devices.first { $0.id.hasPrefix(device.id[...split]) && !$0.name.isEmpty }?.name ?? ""
            }
            var accessory = LuaHomeAccessory(
                id: device.id, name: name, room: device.room, isReachable: device.isReachable,
                manufacturer: device.attributes["manufacturer"] as? String, model: device.attributes["model"] as? String,
                services: [LuaHomeService(id: device.id, name: name, type: device.typeName,
                                          characteristics: device.characteristics(device.id))])
            accessory.group = device.sets.first?.name
            return accessory
        }
    }

    // MARK: Values

    /// The id of a characteristic is the device's, a slash and its name.
    private static func parts(_ id: String) -> (key: String, name: String) {
        let split = id.lastIndex(of: "/") ?? id.endIndex
        return (String(id[..<split]), String(id[split...].dropFirst()))
    }

    private static func isPart(_ device: DirigeraDevice, of key: String) -> Bool {
        device.id == key || device.sets.contains { setMark + $0.id == key }
    }

    /// Call with the lock.
    private func current(_ key: String, _ name: String) -> LuaHomeValue? {
        let members = devices.filter { Self.isPart($0, of: key) }
        // What an unreachable bulb last said is old.
        let values = (members.filter(\.isReachable) + members.filter { !$0.isReachable }).compactMap { device in
            device.traits.first { $0.name == name }?.value(device.attributes)
        }
        // A lamp is on when any of its bulbs is.
        if name == "on", values.contains(.bool(true)) { return .bool(true) }
        return values.first
    }

    func value(ofCharacteristic id: String) async throws -> LuaHomeValue? {
        let (key, name) = Self.parts(id)
        if lock.withLock({ recentHome }) == nil { try await ask(about: key) }
        return lock.withLock { current(key, name) }
    }

    /// Learns anew what a device, or all of a set, is like.
    private func ask(about key: String) async throws {
        if key.hasPrefix(Self.setMark) {
            try await refresh()
        } else if let device = Self.object(try await send("GET", "devices/" + key)).flatMap(DirigeraDevice.init) {
            lock.withLock {
                if let index = devices.firstIndex(where: { $0.id == key }) { devices[index] = device } else { devices.append(device) }
            }
        }
    }

    private func isReachable(_ key: String) -> Bool {
        lock.withLock { devices.contains { Self.isPart($0, of: key) && $0.isReachable } }
    }

    func setValue(_ value: LuaHomeValue, ofCharacteristic id: String) async throws {
        let (key, name) = Self.parts(id)
        // The hub takes changes for devices without power, and nothing happens.
        if !isReachable(key) {
            try await ask(about: key)
            guard isReachable(key) else { throw LuaServiceError("the accessory does not answer; is its power off?", .unavailable) }
        }
        let attributes: [String: Any] = try lock.withLock {
            let members = devices.filter { Self.isPart($0, of: key) }
            guard let trait = members.lazy.compactMap({ $0.traits.first { $0.name == name } }).first else {
                throw LuaServiceError("the accessory has no '\(name)' any more", .notFound)
            }
            // The hub's lamps have no brightness of 0.
            if name == "brightness", value == .number(0) { return ["isOn": false] }
            var attributes = [trait.attribute: trait.raw(value)]
            // It wants both halves of a color.
            for (half, other) in [("hue", "colorSaturation"), ("saturation", "colorHue")] where name == half {
                attributes[other] = members.lazy.compactMap { $0.attributes[other] }.first
            }
            return attributes
        }
        let path = key.hasPrefix(Self.setMark) ? "devices/set/" + key.dropFirst(Self.setMark.count) : "devices/" + key
        _ = try await send("PATCH", path, try JSONSerialization.data(withJSONObject: [["attributes": attributes]]))
        lock.withLock {
            for index in devices.indices where Self.isPart(devices[index], of: key) {
                for (attribute, value) in attributes where devices[index].attributes[attribute] != nil {
                    devices[index].attributes[attribute] = value
                }
            }
        }
    }

    func runScene(id: String) async throws {
        _ = try await send("POST", "scenes/\(id)/trigger")
        lock.withLock { latest = nil }
    }

    // MARK: Changes

    func watch(characteristic id: String,
               handler: @escaping @Sendable (LuaHomeValue) -> Void) async throws -> LuaHomeWatch {
        guard let network = system.network else { throw LuaServiceError("changes cannot be heard here", .unavailable) }
        let (key, name) = Self.parts(id)
        let watcher = UUID()
        let value: LuaHomeValue? = lock.withLock {
            watchers[watcher] = Watcher(key: key, name: name, handler: handler)
            if listening == nil {
                listening = Task { [weak self] in await Self.listen({ [weak self] in self }, network) }
            }
            return current(key, name)
        }
        return LuaHomeWatch(value: value) { [weak self] in
            self?.lock.withLock {
                guard let self else { return }
                self.watchers[watcher] = nil
                if self.watchers.isEmpty {
                    self.listening?.cancel()
                    self.listening = nil
                }
            }
        }
    }

    /// Listens until cancelled, and connects again whenever that ends: the hub
    /// itself ends it now and then, and iOS does when the app is left.
    private static func listen(_ hub: @Sendable () -> DirigeraHub?, _ network: any LuaNetwork) async {
        var pause = 1.0
        while !Task.isCancelled {
            let start = ProcessInfo.processInfo.systemUptime
            do {
                guard let hub = hub() else { return }
                try await hub.listenOnce(network)
            } catch {
                // Tried again below.
            }
            if ProcessInfo.processInfo.systemUptime - start > 60 { pause = 1 }
            try? await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000))
            pause = min(pause * 2, 30)
        }
    }

    private func listenOnce(_ network: any LuaNetwork) async throws {
        let host = host
        let connection = try await network.connect(host: host, port: DirigeraSystem.port, security: .trusting(fingerprint), timeout: 10)
        defer { connection.cancel() }
        let reader = NetworkReader(connection)
        try await withNetworkDeadline(10, cancel: { connection.cancel() }) {
            _ = try await WebSocketItem.shakeHands(reader, host: "\(host):\(DirigeraSystem.port)", path: "/v1",
                                                   headers: ["Authorization": "Bearer " + self.token], protocols: [])
        }
        // What changed while nobody listened. Asked now, so that nothing falls
        // in between.
        try await refresh()
        tell { _ in true }

        // The hub hangs up on those who say nothing.
        let pings = Task {
            while true {
                try await Task.sleep(nanoseconds: 30_000_000_000)
                let ping = try JSONSerialization.data(withJSONObject: [
                    "id": UUID().uuidString, "specversion": "1.1.0", "source": "urn:lua", "type": "ping",
                    "time": ISO8601DateFormatter().string(from: Date()), "data": NSNull(),
                ] as [String: Any])
                try await LuaNetworking.send(WebSocketItem.frame(.text, ping), over: connection)
            }
        }
        defer { pings.cancel() }
        var message = Data()
        while true {
            // It answers pings, so a longer silence means that it is gone.
            let frame = try await withNetworkDeadline(75, cancel: { connection.cancel() }) { try await WebSocketItem.readFrame(reader) }
            switch frame.opcode {
            case .ping: try await LuaNetworking.send(WebSocketItem.frame(.pong, frame.data), over: connection)
            case .pong: break
            case .close: return
            case .text, .binary, .more:
                message.append(frame.data)
                guard message.count <= WebSocketItem.largest else { return }
                if frame.isLast {
                    if let event = Self.object(message) { receive(event) }
                    message = Data()
                }
            }
        }
    }

    private func receive(_ event: [String: Any]) {
        guard let data = event["data"] as? [String: Any], let id = data["id"] as? String else { return }
        switch event["type"] as? String {
        case "deviceStateChanged", "deviceConfigurationChanged":
            lock.withLock {
                guard let index = devices.firstIndex(where: { $0.id == id }) else { return }
                devices[index].attributes.merge(data["attributes"] as? [String: Any] ?? [:]) { $1 }
                if let isReachable = data["isReachable"] as? Bool { devices[index].isReachable = isReachable }
            }
            tell { $0.id == id }
        case "remotePressEvent":
            guard let press = (data["clickPattern"] as? String).flatMap({ DirigeraTrait.presses[$0] }) else { return }
            let handlers = lock.withLock { watchers.values.filter { $0.key == id && $0.name == "button_press" }.map(\.handler) }
            handlers.forEach { $0(.string(press)) }
        default:
            break
        }
    }

    /// Passes the values of some devices, and of the sets they are in, to who
    /// watches them. These find out themselves whether it is a change.
    private func tell(about isMeant: (DirigeraDevice) -> Bool) {
        let calls = lock.withLock {
            let meant = devices.filter(isMeant)
            return watchers.values.compactMap { watcher -> (() -> Void)? in
                guard watcher.name != "button_press", meant.contains(where: { Self.isPart($0, of: watcher.key) }),
                      let value = current(watcher.key, watcher.name) else { return nil }
                return { watcher.handler(value) }
            }
        }
        calls.forEach { $0() }
    }
}
