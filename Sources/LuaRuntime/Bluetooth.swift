import Foundation

// The `bluetooth` library's view of Bluetooth Low Energy devices. The package
// does not use Core Bluetooth itself: the app gives a `LuaBluetoothRadio`
// that does. What the bytes mean is up to bluetooth.lua.

/// Whether Bluetooth can be used.
public enum LuaBluetoothState: String, Sendable {
    case on, off
    /// The user has not been asked for permission yet.
    case notAsked = "not_asked"
    case notAllowed = "not_allowed"
    /// This device has no Bluetooth Low Energy.
    case unsupported
}

/// A device nearby, as far as it tells everyone about itself.
public struct LuaBluetoothDevice: Sendable, Equatable {
    /// Stays the same on this phone; other phones have another one.
    public var id: String
    public var name: String?
    /// Strength of its signal in dBm, such as -60.
    public var signal: Int?
    /// UUIDs of services, as Core Bluetooth writes them: `180D`, or 36
    /// characters in capitals.
    public var services: [String]
    public var manufacturerData: Data?
    /// By service.
    public var serviceData: [String: Data]
    public var isConnectable: Bool

    public init(id: String, name: String? = nil, signal: Int? = nil, services: [String] = [],
                manufacturerData: Data? = nil, serviceData: [String: Data] = [:], isConnectable: Bool = true) {
        self.id = id
        self.name = name
        self.signal = signal
        self.services = services
        self.manufacturerData = manufacturerData
        self.serviceData = serviceData
        self.isConnectable = isConnectable
    }

    /// Devices say only part of it each time: adds what was known before.
    func adding(_ earlier: LuaBluetoothDevice?) -> LuaBluetoothDevice {
        guard let earlier else { return self }
        var device = self
        device.name = name ?? earlier.name
        device.signal = signal ?? earlier.signal
        device.services = earlier.services + services.filter { !earlier.services.contains($0) }
        device.manufacturerData = manufacturerData ?? earlier.manufacturerData
        device.serviceData = earlier.serviceData.merging(serviceData) { $1 }
        device.isConnectable = isConnectable || earlier.isConnectable
        return device
    }

    var fields: [String: Any] {
        var fields: [String: Any] = ["id": id, "services": services, "connectable": isConnectable,
                                     "service_data": serviceData.mapValues(\.hex)]
        fields["name"] = name
        fields["signal"] = signal.map(Double.init)
        fields["manufacturer"] = manufacturerData?.hex
        return fields
    }
}

/// Something about a connected device that can be read, written or watched.
public struct LuaBluetoothCharacteristic: Sendable, Equatable {
    /// Names it among those of its device, also after connecting again.
    public var id: String
    public var uuid: String
    public var service: String
    public var isReadable: Bool
    public var isWritable: Bool
    /// Whether the device sends new values by itself.
    public var isWatchable: Bool

    public init(id: String, uuid: String, service: String, isReadable: Bool = false, isWritable: Bool = false,
                isWatchable: Bool = false) {
        self.id = id
        self.uuid = uuid
        self.service = service
        self.isReadable = isReadable
        self.isWritable = isWritable
        self.isWatchable = isWatchable
    }
}

/// Reaches Bluetooth Low Energy devices for the `bluetooth` library. All
/// waiting ends when the task is cancelled. Handlers are called on any
/// thread, but in order.
public protocol LuaBluetoothRadio: Sendable {
    /// Does not ask the user for permission.
    func state() async -> LuaBluetoothState
    /// Asks the user for permission, if they have not been asked; returns
    /// whether it is allowed.
    func authorize() async throws -> Bool
    /// A device this phone has seen before.
    func device(id: String) async throws -> LuaBluetoothDevice?
    /// Devices that the phone is connected to, which often cannot be found
    /// by scanning.
    func connectedDevices(services: [String]) async throws -> [LuaBluetoothDevice]
    /// Sends what devices tell about themselves, again and again, until the
    /// function returned is called. With `services`, only those having one.
    func scan(services: [String],
              handler: @escaping @Sendable (LuaBluetoothDevice) -> Void) async throws -> @Sendable () -> Void
    /// Connects, however long it takes, and finds out what the device has.
    /// At once when it is connected. Once connected, `onLoss` is called if
    /// the connection ends other than by `disconnect`; that ends watches too.
    func connect(_ id: String,
                 onLoss: @escaping @Sendable (String?) -> Void) async throws -> [LuaBluetoothCharacteristic]
    /// Does nothing when it is not connected.
    func disconnect(_ id: String)
    func value(of characteristic: String, device: String) async throws -> Data
    func setValue(_ value: Data, of characteristic: String, device: String) async throws
    /// Sends new values to `handler` until the function returned is called.
    func watch(_ characteristic: String, device: String,
               handler: @escaping @Sendable (Data) -> Void) async throws -> @Sendable () -> Void
    /// Measures the strength of a connected device's signal, in dBm.
    func signal(of id: String) async throws -> Int
    /// Has the phone act as a device that offers values, and sends what
    /// others do with them to `handler`, until the function returned is
    /// called. There is one offer at a time. The radio answers others that
    /// read a value with the last that was written, by them or by `update`.
    func advertise(_ offer: LuaBluetoothOffer,
                   handler: @escaping @Sendable (LuaBluetoothVisit) -> Void) async throws -> @Sendable () -> Void
    /// Changes an offered value and sends it to those that subscribed; waits
    /// until iOS has taken it. Without Bluetooth, just keeps it for later.
    func update(_ value: String, to data: Data) async throws
}

/// What the `bluetooth` library of one run does: which devices it has
/// connected, and what it listens to. Makes lost connections again while the
/// script listens to the device.
final class BluetoothService: @unchecked Sendable {
    typealias End = @Sendable () -> Void

    private enum Link { case opening, open }

    private struct Scan {
        var name: String?
        var weakest: Int?
        var repeats: Bool
        var seen: [String: (device: LuaBluetoothDevice, reported: TimeInterval?)] = [:]
        var end: End?
    }

    private struct Watch {
        var device: String
        var characteristic: String
        var end: End?
    }

    private let radio: any LuaBluetoothRadio
    private let started: TimeInterval
    private let emit: @Sendable (Int, [String: Any]) -> Void
    /// The phone as a device itself.
    private let offers: BluetoothOfferService

    /// Guards what follows. Never held while calling out.
    private let lock = NSLock()
    private var links: [String: Link] = [:]
    private var scans: [Int: Scan] = [:]
    private var watches: [Int: Watch] = [:]
    /// Listeners of `device:on_connection`: the devices.
    private var connectionListeners: [Int: String] = [:]
    private var repairs: [String: Task<Void, Never>] = [:]

    /// How long to wait before trying again to make a lost connection.
    private let retryDelay: TimeInterval
    /// A device that is always there is reported this often, with `repeats`.
    private static let interval: TimeInterval = 0.5
    /// Long enough for the user to answer when iOS asks to pair.
    private static let answerTime: TimeInterval = 30

    init(radio: any LuaBluetoothRadio, started: TimeInterval, retryDelay: TimeInterval = 2,
         emit: @escaping @Sendable (Int, [String: Any]) -> Void) {
        self.radio = radio
        self.started = started
        self.retryDelay = retryDelay
        self.emit = emit
        offers = BluetoothOfferService(radio: radio) { id, event in
            var event = event
            event["time"] = Self.time(since: started)
            emit(id, event)
        }
    }

    var isListening: Bool {
        offers.isOffering || lock.withLock { !scans.isEmpty || !watches.isEmpty || !connectionListeners.isEmpty }
    }

    private var time: Double { Self.time(since: started) }

    private static func time(since started: TimeInterval) -> Double {
        ((ProcessInfo.processInfo.systemUptime - started) * 10_000).rounded() / 10_000
    }

    /// The script has ended: ends everything and disconnects its devices.
    /// The console prompt may start anew.
    func stop() {
        offers.stop()
        let (devices, ends, tasks) = lock.withLock {
            defer {
                links = [:]
                scans = [:]
                watches = [:]
                connectionListeners = [:]
                repairs = [:]
            }
            return (Set(links.keys).union(repairs.keys),
                    scans.values.compactMap(\.end) + watches.values.compactMap(\.end), Array(repairs.values))
        }
        tasks.forEach { $0.cancel() }
        ends.forEach { $0() }
        devices.forEach(radio.disconnect)
    }

    // MARK: Requests

    func handle(_ call: String, _ request: [String: Any], canListen: Bool, keepGoing: () -> Bool) throws -> Answer {
        let id = Int(HostBridge.number(request["id"]) ?? 0)
        let device = request["device"] as? String ?? ""
        let characteristic = request["characteristic"] as? String ?? ""
        let seconds = HostBridge.number(request["seconds"])
        let services = request["services"] as? [String] ?? []
        let radio = radio
        if let wrong = services.first(where: { !Self.isUUID($0) }) {
            return .failure("'\(wrong)' is not a service (use a name such as \"heart_rate\", or a UUID)")
        }
        func reach<T>(_ seconds: TimeInterval = Self.answerTime, _ late: String = "the device did not answer",
                      _ operation: @escaping @Sendable () async throws -> T) throws -> T {
            try Self.wait(atMost: seconds, late, keepGoing: keepGoing, operation)
        }
        switch call {
        case "state":
            return Answer(value: try HostBridge.wait(keepGoing: keepGoing) { await radio.state().rawValue })
        case "authorize":
            return Answer(value: try HostBridge.wait(keepGoing: keepGoing) { try await radio.authorize() })
        case "devices":
            return Answer(value: try devices(services: services, seconds: seconds ?? 5, keepGoing: keepGoing)
                .map(\.fields))
        case "find":
            let found = try find(request["name"] as? String ?? "", services: services, seconds: seconds ?? 10,
                                 keepGoing: keepGoing)
            return Answer(value: found.map(\.fields) ?? [String: Any]())
        case "scan":
            guard canListen else { return .failure("bluetooth.watch only works in a script on screen", .unavailable) }
            try scan(id, Scan(name: (request["name"] as? String)?.lowercased(),
                              weakest: HostBridge.number(request["signal"]).map { Int($0) },
                              repeats: request["repeats"] as? Bool ?? false),
                     services: services, keepGoing: keepGoing)
            return Answer()
        case "connect":
            let found = try connect(device, seconds: seconds ?? 15, keepGoing: keepGoing)
            return Answer(value: ["characteristics": found.map {
                ["id": $0.id, "uuid": $0.uuid, "service": $0.service, "readable": $0.isReadable,
                 "writable": $0.isWritable, "watchable": $0.isWatchable] as [String: Any]
            }])
        case "disconnect":
            disconnect(device)
            return Answer()
        case "connected":
            return Answer(value: lock.withLock { links[device] == .open })
        case "read":
            let value = try reach { try await radio.value(of: characteristic, device: device) }
            return Answer(value: ["data": value.hex])
        case "write":
            let data = try Self.data(request)
            try reach { try await radio.setValue(data, of: characteristic, device: device) }
            return Answer(value: [String: Any]())
        case "next":
            let data = request["data"] == nil ? nil : try Self.data(request)
            let value = try next(characteristic, device: device, seconds: seconds ?? 10, asking: data,
                                 of: request["question"] as? String ?? "", keepGoing: keepGoing)
            return Answer(value: ["data": value.hex])
        case "signal":
            return Answer(value: ["signal": try reach { try await radio.signal(of: device) }])
        case "watch":
            guard canListen else { return .failure("device:on_value only works in a script on screen", .unavailable) }
            try watch(id, characteristic, device: device, keepGoing: keepGoing)
            return Answer(value: [String: Any]())
        case "on_connection":
            guard canListen else { return .failure("device:on_connection only works in a script on screen", .unavailable) }
            try lock.withLock {
                guard links[device] == .open else { throw Self.notConnected }
                connectionListeners[id] = device
            }
            return Answer(value: [String: Any]())
        case "stop":
            stopListening(id)
            return Answer()
        default:
            return try offers.handle(call, request, canListen: canListen, keepGoing: keepGoing)
                ?? .failure("unknown bluetooth call '\(call)'")
        }
    }

    private static let notConnected = LuaServiceError("the device is not connected", .disconnected)

    private static func data(_ request: [String: Any]) throws -> Data {
        guard let data = Data(hex: request["data"] as? String ?? "") else { throw LuaServiceError("no data to send") }
        return data
    }

    /// Core Bluetooth crashes the app when given anything else.
    static func isUUID(_ text: String) -> Bool {
        if text.count == 4 || text.count == 8 { return text.allSatisfy { $0.isASCII && $0.isHexDigit } }
        return UUID(uuidString: text) != nil
    }

    /// Waits for the answer of a device, and no longer than `seconds`.
    static func wait<T>(atMost seconds: TimeInterval, _ late: String, keepGoing: () -> Bool,
                                _ operation: @escaping @Sendable () async throws -> T) throws -> T {
        let deadline = Date().addingTimeInterval(seconds)
        var isLate = false
        do {
            return try HostBridge.wait(keepGoing: {
                isLate = Date() > deadline
                return !isLate && keepGoing()
            }, operation)
        } catch is Stopped where isLate {
            throw LuaServiceError(late, .timeout)
        }
    }

    // MARK: Finding devices

    /// Devices seen so far, for a script that waits for them.
    private final class Sightings: @unchecked Sendable {
        private let lock = NSLock()
        private var devices: [String: LuaBluetoothDevice] = [:]

        func add(_ device: LuaBluetoothDevice) {
            lock.withLock { devices[device.id] = device.adding(devices[device.id]) }
        }

        var all: [LuaBluetoothDevice] { lock.withLock { Array(devices.values) } }
    }

    /// Scans until `isEnough`, at most `seconds`. Devices that the phone is
    /// connected to count too.
    private func look(services: [String], seconds: TimeInterval, keepGoing: () -> Bool,
                      until isEnough: ([LuaBluetoothDevice]) -> Bool) throws -> [LuaBluetoothDevice] {
        let sightings = Sightings()
        let radio = radio
        // The first use may ask for permission, which takes its time.
        let end = try HostBridge.wait(keepGoing: keepGoing) {
            for device in try await radio.connectedDevices(services: services) { sightings.add(device) }
            return try await radio.scan(services: services, handler: { sightings.add($0) })
        }
        defer { end() }
        let deadline = Date().addingTimeInterval(seconds)
        while !isEnough(sightings.all), Date() < deadline {
            guard keepGoing() else { throw Stopped() }
            Thread.sleep(forTimeInterval: 0.02)
        }
        return sightings.all
    }

    private func devices(services: [String], seconds: TimeInterval,
                         keepGoing: () -> Bool) throws -> [LuaBluetoothDevice] {
        try look(services: services, seconds: seconds, keepGoing: keepGoing) { _ in false }
            .sorted { ($0.signal ?? -1000, $1.id) > ($1.signal ?? -1000, $0.id) }
    }

    /// Finds a device by its name or ID; with an empty name, the first one.
    private func find(_ name: String, services: [String], seconds: TimeInterval,
                      keepGoing: () -> Bool) throws -> LuaBluetoothDevice? {
        let radio = radio
        if UUID(uuidString: name) != nil,
           let device = try HostBridge.wait(keepGoing: keepGoing, { try await radio.device(id: name.uppercased()) }) {
            return device
        }
        let wanted = name.lowercased()
        func matches(_ device: LuaBluetoothDevice) -> Bool {
            wanted.isEmpty || device.name?.lowercased() == wanted || device.id.lowercased() == wanted
        }
        return try look(services: services, seconds: seconds, keepGoing: keepGoing) { $0.contains(where: matches) }
            .first(where: matches)
    }

    private func scan(_ id: Int, _ scan: Scan, services: [String], keepGoing: () -> Bool) throws {
        let radio = radio
        lock.withLock { scans[id] = scan }
        do {
            try HostBridge.wait(keepGoing: keepGoing) { [self] in
                let end = try await radio.scan(services: services) { [weak self] in self?.saw($0, scan: id) }
                let isWanted = lock.withLock {
                    guard scans[id] != nil else { return false }
                    scans[id]?.end = end
                    return true
                }
                // The script may have ended meanwhile.
                if !isWanted { end() }
            }
        } catch {
            stopListening(id)
            throw error
        }
    }

    /// Reports a device once, and again when its name comes later. With
    /// `repeats`, goes on reporting it.
    private func saw(_ device: LuaBluetoothDevice, scan id: Int) {
        let now = ProcessInfo.processInfo.systemUptime
        let report: LuaBluetoothDevice? = lock.withLock {
            guard var scan = scans[id] else { return nil }
            defer { scans[id] = scan }
            let before = scan.seen[device.id]
            let device = device.adding(before?.device)
            scan.seen[device.id] = (device, before?.reported)
            if let name = scan.name, device.name?.lowercased() != name { return nil }
            if let weakest = scan.weakest, (device.signal ?? -1000) < weakest { return nil }
            if let reported = before?.reported {
                let isNews = before?.device.name == nil && device.name != nil
                guard isNews || scan.repeats && now - reported >= Self.interval else { return nil }
            }
            scan.seen[device.id] = (device, now)
            return device
        }
        guard let report else { return }
        var fields = report.fields
        fields["time"] = time
        emit(id, fields)
    }

    // MARK: Connections

    private func connect(_ device: String, seconds: TimeInterval,
                         keepGoing: () -> Bool) throws -> [LuaBluetoothCharacteristic] {
        let radio = radio
        // First, as it may ask for permission. A device that can only be
        // reached after a while then has all of its time.
        guard try HostBridge.wait(keepGoing: keepGoing, { try await radio.authorize() }) else {
            throw LuaServiceError("this app may not use Bluetooth (allow it in Settings > Privacy & Security > Bluetooth)", .permissionDenied)
        }
        let late = "the device could not be reached"
        // The connection may be being made again already.
        if lock.withLock({ repairs[device] != nil }) {
            try Self.wait(atMost: seconds, late, keepGoing: keepGoing) { [self] in
                while lock.withLock({ repairs[device] != nil }) { try await Task.sleep(nanoseconds: 20_000_000) }
            }
        }
        let wasOpen = lock.withLock {
            defer { if links[device] == nil { links[device] = .opening } }
            return links[device] == .open
        }
        do {
            let found = try Self.wait(atMost: seconds, late, keepGoing: keepGoing) { [self] in
                try await radio.connect(device) { [weak self] in self?.lost(device, reason: $0) }
            }
            try lock.withLock {
                guard links[device] != nil else { throw LuaServiceError("the connection was lost", .disconnected) }
                links[device] = .open
            }
            return found
        } catch {
            if !wasOpen {
                lock.withLock { links[device] = nil }
                radio.disconnect(device)
            }
            throw error
        }
    }

    private func disconnect(_ device: String) {
        let (ends, repair) = lock.withLock {
            links[device] = nil
            let ends = watches.values.filter { $0.device == device }.compactMap(\.end)
            watches = watches.filter { $0.value.device != device }
            connectionListeners = connectionListeners.filter { $0.value != device }
            return (ends, repairs.removeValue(forKey: device))
        }
        repair?.cancel()
        ends.forEach { $0() }
        radio.disconnect(device)
    }

    private func isListening(to device: String) -> Bool {
        watches.values.contains { $0.device == device } || connectionListeners.values.contains(device)
    }

    private func lost(_ device: String, reason: String?) {
        let listeners: [Int] = lock.withLock {
            guard links.removeValue(forKey: device) == .open else { return [] }
            for id in watches.keys where watches[id]?.device == device { watches[id]?.end = nil }
            // Lost again before it was all as it had been: goes on trying.
            guard repairs[device] == nil else { return [] }
            if isListening(to: device) {
                repairs[device] = Task { [weak self] in await self?.repair(device) }
            }
            return connectionListeners.filter { $0.value == device }.keys.sorted()
        }
        var event: [String: Any] = ["connected": false, "time": time]
        event["reason"] = reason
        event["code"] = LuaFailureCode.disconnected.rawValue
        listeners.forEach { emit($0, event) }
    }

    /// Makes a lost connection again, however long that takes.
    private func repair(_ device: String) async {
        while !Task.isCancelled {
            do {
                _ = try await radio.connect(device) { [weak self] in self?.lost(device, reason: $0) }
                let isWanted = lock.withLock {
                    // `disconnect` and `stop` take the repair away.
                    guard repairs[device] != nil, !Task.isCancelled else { return false }
                    links[device] = .open
                    return true
                }
                guard isWanted else { return }
                for (id, watch) in lock.withLock({ watches.filter { $0.value.device == device && $0.value.end == nil } }) {
                    try await start(id, watch)
                }
                let listeners: [Int]? = lock.withLock {
                    guard links[device] == .open else { return nil }
                    repairs[device] = nil
                    return connectionListeners.filter { $0.value == device }.keys.sorted()
                }
                guard let listeners else { continue }
                listeners.forEach { emit($0, ["connected": true, "time": time]) }
                return
            } catch {
                try? await Task.sleep(nanoseconds: UInt64(retryDelay * 1e9))
            }
        }
    }

    // MARK: Values

    private func watch(_ id: Int, _ characteristic: String, device: String, keepGoing: () -> Bool) throws {
        let watch = Watch(device: device, characteristic: characteristic)
        try lock.withLock {
            guard links[device] == .open else { throw Self.notConnected }
            watches[id] = watch
        }
        do {
            try Self.wait(atMost: Self.answerTime, "the device did not answer", keepGoing: keepGoing) { [self] in
                try await start(id, watch)
            }
        } catch {
            stopListening(id)
            throw error
        }
    }

    private func start(_ id: Int, _ watch: Watch) async throws {
        let end = try await radio.watch(watch.characteristic, device: watch.device) { [weak self] value in
            guard let self, self.lock.withLock({ self.watches[id] != nil }) else { return }
            self.emit(id, ["data": value.hex, "time": self.time])
        }
        let isWanted = lock.withLock {
            guard watches[id] != nil else { return false }
            watches[id]?.end = end
            return true
        }
        if !isWanted { end() }
    }

    private func stopListening(_ id: Int) {
        offers.stopListening(id)
        let (end, idle) = lock.withLock {
            let watch = watches.removeValue(forKey: id)
            let device = watch?.device ?? connectionListeners[id]
            connectionListeners[id] = nil
            let end = scans.removeValue(forKey: id)?.end ?? watch?.end
            // Nothing needs the lost connection any more.
            guard let device, repairs[device] != nil, !isListening(to: device) else {
                return (end, (device: String, repair: Task<Void, Never>)?.none)
            }
            links[device] = nil
            return (end, repairs.removeValue(forKey: device).map { (device, $0) })
        }
        end?()
        if let idle {
            idle.repair.cancel()
            radio.disconnect(idle.device)
        }
    }

    /// Waits for the next value that the device sends, after asking for it by
    /// writing `question` if there is one.
    private func next(_ characteristic: String, device: String, seconds: TimeInterval, asking question: Data?,
                      of asked: String, keepGoing: () -> Bool) throws -> Data {
        let radio = radio
        let inbox = Inbox { !$0.isEmpty }
        let end = try Self.wait(atMost: Self.answerTime, "the device did not answer", keepGoing: keepGoing) {
            // Before asking, so as not to miss the answer.
            let end = try await radio.watch(characteristic, device: device) { inbox.add(["data": $0]) }
            do {
                if let question { try await radio.setValue(question, of: asked, device: device) }
                try Task.checkCancellation()
            } catch {
                end()
                throw error
            }
            return end
        }
        defer { end() }
        try inbox.wait(atMost: seconds, keepGoing: keepGoing)
        guard let value = inbox.all.first?["data"] as? Data else {
            throw lock.withLock { links[device] } == .open
                ? LuaServiceError("the device sent nothing", .timeout)
                : LuaServiceError("the connection was lost", .disconnected)
        }
        return value
    }
}

extension Data {
    /// Two digits a byte: how bytes travel in JSON.
    var hex: String {
        let digits = Array("0123456789abcdef".utf8)
        return String(decoding: flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 15)]] }, as: UTF8.self)
    }

    init?(hex: String) {
        let digits = hex.compactMap(\.hexDigitValue)
        guard digits.count == hex.count, digits.count % 2 == 0 else { return nil }
        self.init(stride(from: 0, to: digits.count, by: 2).map { UInt8(digits[$0] * 16 + digits[$0 + 1]) })
    }
}
