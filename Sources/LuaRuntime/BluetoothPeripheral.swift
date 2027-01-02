import Foundation

// The iPhone as a Bluetooth Low Energy device for others: what
// `bluetooth.advertise` offers.

/// What the phone offers to devices nearby.
public struct LuaBluetoothOffer: Sendable, Equatable {
    /// One value that others can read, change or subscribe to.
    public struct Value: Sendable, Equatable {
        /// Names it among those of the offer.
        public var id: String
        public var uuid: String
        public var service: String
        public var isReadable: Bool
        public var isWritable: Bool
        /// Whether others can subscribe to it.
        public var isWatchable: Bool
        /// A line of bytes: what does not fit in one message goes in several.
        public var isStream: Bool
        public var data: Data
    }

    /// The name that others find it by.
    public var name: String
    /// What it says it is when there are no values.
    public var service: String
    public var values: [Value]

    /// The services, in the order of their first values.
    public var services: [String] {
        let all = values.map(\.service)
        return values.isEmpty ? [service] : all.enumerated().filter { all.firstIndex(of: $1) == $0 }.map(\.element)
    }
}

/// What other devices do with an offer. `sender` tells them apart.
public enum LuaBluetoothVisit: Sendable, Equatable {
    case wrote(Data, to: String, sender: String)
    /// A device began or ended to listen to a value, which `count` now do.
    case subscribed(Bool, to: String, count: Int, sender: String)
}

/// What the script of a `BluetoothService` offers, at most one thing at a time.
final class BluetoothOfferService: @unchecked Sendable {
    private struct Offer {
        var key: Int
        var values: [String: Data]
        var end: (@Sendable () -> Void)?
    }

    private enum Listener {
        case written(String)
        case subscriptions
    }

    private let radio: any LuaBluetoothRadio
    private let emit: @Sendable (Int, [String: Any]) -> Void

    /// Guards what follows. Never held while calling out.
    private let lock = NSLock()
    private var offer: Offer?
    private var listeners: [Int: Listener] = [:]
    private var lastKey = 0

    /// `emit` adds the time to an event.
    init(radio: any LuaBluetoothRadio, emit: @escaping @Sendable (Int, [String: Any]) -> Void) {
        self.radio = radio
        self.emit = emit
    }

    /// Other devices may come at any time.
    var isOffering: Bool { lock.withLock { offer != nil } }

    func stop(key: Int? = nil) {
        let end: (@Sendable () -> Void)? = lock.withLock {
            guard let offer, key == nil || offer.key == key else { return nil }
            defer {
                self.offer = nil
                listeners = [:]
            }
            return offer.end
        }
        end?()
    }

    func stopListening(_ id: Int) { lock.withLock { listeners[id] = nil } }

    /// `nil` when the call is not about offers.
    func handle(_ call: String, _ request: [String: Any], canListen: Bool, keepGoing: () -> Bool) throws -> Answer? {
        let key = Int(HostBridge.number(request["offer"]) ?? 0)
        let id = Int(HostBridge.number(request["id"]) ?? 0)
        let characteristic = request["characteristic"] as? String ?? ""
        switch call {
        case "advertise":
            guard canListen else {
                return .failure("bluetooth.advertise only works in a script on screen", .unavailable)
            }
            return try advertise(request, keepGoing: keepGoing)
        case "offer":
            guard let data = Data(hex: request["data"] as? String ?? "") else { throw LuaServiceError("no data to send") }
            try change(key) { $0.values[characteristic] = data }
            let radio = radio
            try BluetoothService.wait(atMost: 30, "the other device does not take the value", keepGoing: keepGoing) {
                try await radio.update(characteristic, to: data)
            }
            return Answer(value: [String: Any]())
        case "offered":
            var data = Data()
            try change(key) { data = $0.values[characteristic] ?? Data() }
            return Answer(value: ["data": data.hex])
        case "on_written", "on_subscription":
            try change(key) { _ in listeners[id] = call == "on_written" ? .written(characteristic) : .subscriptions }
            return Answer(value: [String: Any]())
        case "stop_offer":
            stop(key: key)
            return Answer()
        default:
            return nil
        }
    }

    /// Does something with the offer, if it is still there.
    private func change(_ key: Int, _ body: (inout Offer) -> Void) throws {
        try lock.withLock {
            guard var offer, offer.key == key else {
                throw LuaServiceError("the iPhone no longer offers this (it was stopped)", .unavailable)
            }
            body(&offer)
            self.offer = offer
        }
    }

    private func advertise(_ request: [String: Any], keepGoing: () -> Bool) throws -> Answer {
        let service = request["main_service"] as? String ?? ""
        let values = (request["values"] as? [[String: Any]] ?? []).map { given in
            LuaBluetoothOffer.Value(
                id: given["id"] as? String ?? "", uuid: given["uuid"] as? String ?? "",
                service: given["service"] as? String ?? "", isReadable: given["readable"] as? Bool ?? false,
                isWritable: given["writable"] as? Bool ?? false, isWatchable: given["watchable"] as? Bool ?? false,
                isStream: given["stream"] as? Bool ?? false, data: Data(hex: given["data"] as? String ?? "") ?? Data())
        }
        let offered = LuaBluetoothOffer(name: request["name"] as? String ?? "", service: service, values: values)
        if let wrong = ([service] + offered.services).first(where: { !BluetoothService.isUUID($0) }) {
            return .failure("'\(wrong)' is not a service (use a name such as \"heart_rate\", or a UUID)")
        }
        if let wrong = values.first(where: { !BluetoothService.isUUID($0.uuid) }) {
            return .failure("'\(wrong.uuid)' is not a value (use a name such as \"temperature\", or a UUID)")
        }
        let key: Int? = lock.withLock {
            guard offer == nil else { return nil }
            lastKey += 1
            offer = Offer(key: lastKey, values: Dictionary(values.map { ($0.id, $0.data) }) { $1 })
            return lastKey
        }
        guard let key else {
            return .failure("the script advertises already (stop that first, or advertise all values together)", .busy)
        }
        let radio = radio
        do {
            // The first use may ask for permission, which takes its time.
            try HostBridge.wait(keepGoing: keepGoing) { [self] in
                let end = try await radio.advertise(offered) { [weak self] in self?.visited($0, key: key) }
                let isWanted = lock.withLock {
                    guard offer?.key == key else { return false }
                    offer?.end = end
                    return true
                }
                // The script may have ended meanwhile.
                if !isWanted { end() }
            }
        } catch {
            stop(key: key)
            throw error
        }
        return Answer(value: key)
    }

    private func visited(_ visit: LuaBluetoothVisit, key: Int) {
        let (ids, event): ([Int], [String: Any]) = lock.withLock {
            guard offer?.key == key else { return ([], [:]) }
            switch visit {
            case .wrote(let data, let id, let sender):
                offer?.values[id] = data
                let ids = listeners.filter { if case .written(id) = $0.value { true } else { false } }.keys.sorted()
                return (ids, ["data": data.hex, "sender": sender])
            case .subscribed(let isSubscribed, let id, let count, let sender):
                let ids = listeners.filter { if case .subscriptions = $0.value { true } else { false } }.keys.sorted()
                return (ids, ["subscribed": isSubscribed, "characteristic": id, "count": Double(count), "sender": sender])
            }
        }
        ids.forEach { emit($0, event) }
    }
}
