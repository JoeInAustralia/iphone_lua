import Foundation

// The user's homes, as the `homekit` and `smart_home` libraries see them. The
// package does not use HomeKit itself: the app gives a `LuaHomeController` that
// does. For `smart_home` the package has controllers of its own (SmartHome.swift).

/// A home, with everything in it.
public struct LuaHome: Sendable, Equatable {
    public var id: String
    public var name: String
    public var isPrimary: Bool
    public var rooms: [String]
    public var accessories: [LuaHomeAccessory]
    public var scenes: [LuaHomeScene]

    public init(id: String, name: String, isPrimary: Bool = false, rooms: [String] = [],
                accessories: [LuaHomeAccessory] = [], scenes: [LuaHomeScene] = []) {
        self.id = id
        self.name = name
        self.isPrimary = isPrimary
        self.rooms = rooms
        self.accessories = accessories
        self.scenes = scenes
    }
}

/// A scene: actions that run together.
public struct LuaHomeScene: Sendable, Equatable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// A device in a home.
public struct LuaHomeAccessory: Sendable, Equatable {
    public var id: String
    public var name: String
    public var room: String?
    /// Whether it can be reached at the moment, as far as is known.
    public var isReachable: Bool
    public var manufacturer: String?
    public var model: String?
    /// What it does, the main service first.
    public var services: [LuaHomeService]
    /// The accessory that it is a part of: for bulbs that the user has made
    /// one lamp of. Changing that one changes them all.
    public var group: String?
    /// For such a group: the names of its parts.
    public var members: [String]?

    public init(id: String, name: String, room: String? = nil, isReachable: Bool = true,
                manufacturer: String? = nil, model: String? = nil, services: [LuaHomeService] = []) {
        self.id = id
        self.name = name
        self.room = room
        self.isReachable = isReachable
        self.manufacturer = manufacturer
        self.model = model
        self.services = services
    }
}

/// One thing an accessory does, such as a socket of a power strip.
public struct LuaHomeService: Sendable, Equatable {
    public var id: String
    public var name: String
    /// The library's name for its type, such as `lightbulb`.
    public var type: String
    public var characteristics: [LuaHomeCharacteristic]

    public init(id: String, name: String, type: String, characteristics: [LuaHomeCharacteristic] = []) {
        self.id = id
        self.name = name
        self.type = type
        self.characteristics = characteristics
    }
}

/// Something about a service that can be read or changed.
public struct LuaHomeCharacteristic: Sendable, Equatable {
    public enum Format: String, Sendable {
        case bool, int, float, string
    }

    public var id: String
    /// The library's name for its type, such as `brightness`.
    public var name: String
    public var format: Format
    public var isReadable: Bool
    public var isWritable: Bool
    /// Whether the accessory reports its changes.
    public var isWatchable: Bool
    public var minimum: Double?
    public var maximum: Double?
    public var step: Double?
    public var unit: String?
    /// The numbers it supports, when it does not support all of its type.
    public var validValues: [Int]?
    /// For a `string` that takes only some words: these.
    public var words: [String]?

    public init(id: String, name: String, format: Format, isReadable: Bool = true, isWritable: Bool = true,
                isWatchable: Bool = true,
                minimum: Double? = nil, maximum: Double? = nil, step: Double? = nil, unit: String? = nil,
                validValues: [Int]? = nil, words: [String]? = nil) {
        self.id = id
        self.name = name
        self.format = format
        self.isReadable = isReadable
        self.isWritable = isWritable
        self.isWatchable = isWatchable
        self.minimum = minimum
        self.maximum = maximum
        self.step = step
        self.unit = unit
        self.validValues = validValues
        self.words = words
    }
}

/// The value of a characteristic, as HomeKit has it: states are numbers.
public enum LuaHomeValue: Sendable, Equatable {
    case bool(Bool)
    case number(Double)
    case string(String)

    var any: Any {
        switch self {
        case .bool(let value): return value
        case .number(let value): return value
        case .string(let value): return value
        }
    }
}

/// Reaches the user's homes for the `homekit` library, or one hub for
/// `smart_home`.
public protocol LuaHomeController: Sendable {
    /// Asks the user for access, if they have not been asked; returns
    /// whether it is allowed.
    func authorize() async throws -> Bool
    func homes() async throws -> [LuaHome]
    /// Asks the accessory for the value of a characteristic.
    func value(ofCharacteristic id: String) async throws -> LuaHomeValue?
    func setValue(_ value: LuaHomeValue, ofCharacteristic id: String) async throws
    func runScene(id: String) async throws
    /// Starts sending the values of a characteristic to `handler`, on any
    /// thread but in order, until the watch ends. The value may be the same
    /// as before. Changes that this app makes need not be sent. An accessory
    /// that does not answer is no error: its values come once it does.
    func watch(characteristic id: String,
               handler: @escaping @Sendable (LuaHomeValue) -> Void) async throws -> LuaHomeWatch
}

/// A characteristic being watched.
public struct LuaHomeWatch: Sendable {
    /// The value when the watch started; `handler` gets every later one.
    public var value: LuaHomeValue?
    /// Ends the watch. Called once, on any thread.
    public var end: @Sendable () -> Void

    public init(value: LuaHomeValue?, end: @escaping @Sendable () -> Void) {
        self.value = value
        self.end = end
    }
}

/// The accessories that the script of a `LuaSensing` listens to: finds out
/// which of the values that the app sends are changes.
final class HomeWatchService: @unchecked Sendable {
    private struct Listener {
        var characteristic: String
        /// Whether each value is an event, such as a button's press.
        var isMomentary: Bool
        var isWritable: Bool
        /// The last value known; `nil` when it may be anything.
        var last: LuaHomeValue?
        /// Values that came before the watch had started for us.
        var waiting: [LuaHomeValue]? = []
        var end: (@Sendable () -> Void)?
        var deliver: (_ value: LuaHomeValue, _ previous: LuaHomeValue?) -> Void
    }

    /// Guards the listeners. Never held while calling out.
    private let lock = NSLock()
    /// Keeps the events in order.
    private let delivery = NSRecursiveLock()
    private var listeners: [Int: Listener] = [:]

    var isListening: Bool { lock.withLock { !listeners.isEmpty } }

    func add(_ id: Int, characteristic: String, isMomentary: Bool, isWritable: Bool,
             controller: any LuaHomeController, keepGoing: () -> Bool,
             deliver: @escaping (LuaHomeValue, LuaHomeValue?) -> Void) throws {
        lock.withLock {
            listeners[id] = Listener(characteristic: characteristic, isMomentary: isMomentary,
                                     isWritable: isWritable, deliver: deliver)
        }
        do {
            try HostBridge.wait(keepGoing: keepGoing) { [self] in
                let watch = try await controller.watch(characteristic: characteristic) { [weak self] in
                    self?.receive($0, for: id)
                }
                // The script may have ended meanwhile.
                if !started(id, watch) { watch.end() }
            }
        } catch {
            remove(id)
            throw error
        }
    }

    private func started(_ id: Int, _ watch: LuaHomeWatch) -> Bool {
        delivery.withLock {
            let waiting: [LuaHomeValue]? = lock.withLock {
                guard var listener = listeners[id] else { return nil }
                let waiting = listener.waiting
                listener.waiting = nil
                listener.last = watch.value
                listener.end = watch.end
                listeners[id] = listener
                return waiting
            }
            waiting?.forEach { receive($0, for: id) }
            return waiting != nil
        }
    }

    private func receive(_ value: LuaHomeValue, for id: Int) {
        delivery.withLock {
            let event: (() -> Void)? = lock.withLock {
                guard var listener = listeners[id] else { return nil }
                defer { listeners[id] = listener }
                if listener.waiting != nil {
                    listener.waiting?.append(value)
                    return nil
                }
                let previous = listener.isMomentary ? nil : listener.last
                if previous == value { return nil }
                listener.last = value
                let deliver = listener.deliver
                return { deliver(value, previous) }
            }
            event?()
        }
    }

    func remove(_ id: Int) {
        lock.withLock { listeners.removeValue(forKey: id) }?.end?()
    }

    func stop() {
        let all = lock.withLock {
            defer { listeners.removeAll() }
            return Array(listeners.values)
        }
        all.forEach { $0.end?() }
    }

    /// The script itself changes the value, which is no event for it, but
    /// a change back is. `nil` when it is not known what the value is now.
    func scriptChanged(_ characteristic: String, to value: LuaHomeValue?) {
        lock.withLock {
            for id in listeners.keys where listeners[id]?.characteristic == characteristic {
                listeners[id]?.last = value
            }
        }
    }

    /// The script ran a scene, which may have changed anything.
    func scriptRanScene() {
        lock.withLock {
            for id in listeners.keys where listeners[id]?.isWritable == true { listeners[id]?.last = nil }
        }
    }
}

extension HostBridge {
    /// `library` is the one that the script used.
    static func homekit(_ call: String, _ request: [String: Any], controller: any LuaHomeController,
                        library: String = "homekit", sensing: LuaSensing?, keepGoing: () -> Bool) throws -> Answer {
        let id = request["id"] as? String ?? ""
        let watches = sensing?.homeWatches(of: library)
        switch call {
        case "authorize":
            return Answer(value: try wait(keepGoing: keepGoing) { try await controller.authorize() })
        case "homes":
            let homes = try wait(keepGoing: keepGoing) { try await controller.homes() }
            return Answer(value: homes.map(object))
        case "read":
            let value = try wait(keepGoing: keepGoing) { try await controller.value(ofCharacteristic: id) }
            switch value {
            case .bool(let value): return Answer(value: ["value": value])
            case .number(let value):
                // Whole numbers become Lua integers.
                if let whole = Int(exactly: value) { return Answer(value: ["value": whole]) }
                return Answer(value: value.isFinite ? ["value": value] : [String: Any]())
            case .string(let value): return Answer(value: ["value": value])
            case nil: return .failure("the accessory gave no value", .readFailed)
            }
        case "watch":
            guard let sensing else { return .failure(needsScreen, .unavailable) }
            return try sensing.watchHome(request, library: library, controller: controller, keepGoing: keepGoing)
        case "stop":
            watches?.remove(Int(number(request["id"]) ?? 0))
            return Answer()
        case "write":
            let value: LuaHomeValue
            switch request["format"] as? String {
            case "bool": value = .bool(request["value"] as? Bool ?? false)
            case "string": value = .string(request["value"] as? String ?? "")
            default: value = .number(number(request["value"]) ?? 0)
            }
            // Before the change, as its effects may be reported at once.
            watches?.scriptChanged(id, to: value)
            do {
                try wait(keepGoing: keepGoing) { try await controller.setValue(value, ofCharacteristic: id) }
            } catch {
                watches?.scriptChanged(id, to: nil)
                throw error
            }
            return Answer(value: [String: Any]())
        case "run_scene":
            watches?.scriptRanScene()
            defer { watches?.scriptRanScene() }
            try wait(keepGoing: keepGoing) { try await controller.runScene(id: id) }
            return Answer(value: [String: Any]())
        default:
            return .failure("unknown homekit call '\(call)'")
        }
    }

    static let needsScreen = "accessory:on_change only works in a script on screen"

    static func object(_ home: LuaHome) -> [String: Any] {
        ["id": home.id, "name": home.name, "primary": home.isPrimary, "rooms": home.rooms,
         "accessories": home.accessories.map(object),
         "scenes": home.scenes.map { ["id": $0.id, "name": $0.name] }]
    }

    private static func object(_ accessory: LuaHomeAccessory) -> [String: Any] {
        var object: [String: Any] = ["id": accessory.id, "name": accessory.name,
                                     "reachable": accessory.isReachable,
                                     "services": accessory.services.map(self.object)]
        object["room"] = accessory.room
        object["manufacturer"] = accessory.manufacturer
        object["model"] = accessory.model
        object["group"] = accessory.group
        object["members"] = accessory.members
        return object
    }

    private static func object(_ service: LuaHomeService) -> [String: Any] {
        ["id": service.id, "name": service.name, "type": service.type,
         "characteristics": service.characteristics.map(object)]
    }

    private static func object(_ characteristic: LuaHomeCharacteristic) -> [String: Any] {
        var object: [String: Any] = ["id": characteristic.id, "name": characteristic.name,
                                     "format": characteristic.format.rawValue,
                                     "readable": characteristic.isReadable,
                                     "writable": characteristic.isWritable,
                                     "watchable": characteristic.isWatchable]
        object["min"] = characteristic.minimum.map(jsonNumber)
        object["max"] = characteristic.maximum.map(jsonNumber)
        object["step"] = characteristic.step.map(jsonNumber)
        object["unit"] = characteristic.unit
        object["valid"] = characteristic.validValues
        object["words"] = characteristic.words
        return object
    }

    private static func jsonNumber(_ value: Double) -> Any {
        if let whole = Int(exactly: value) { return whole }
        return value
    }
}
