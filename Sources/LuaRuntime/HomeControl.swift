import Foundation

// The `homekit` library's view of the user's homes. The package does not use
// HomeKit itself: the app gives a `LuaHomeController` that does.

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
    public var minimum: Double?
    public var maximum: Double?
    public var step: Double?
    public var unit: String?
    /// The numbers it supports, when it does not support all of its type.
    public var validValues: [Int]?

    public init(id: String, name: String, format: Format, isReadable: Bool = true, isWritable: Bool = true,
                minimum: Double? = nil, maximum: Double? = nil, step: Double? = nil, unit: String? = nil,
                validValues: [Int]? = nil) {
        self.id = id
        self.name = name
        self.format = format
        self.isReadable = isReadable
        self.isWritable = isWritable
        self.minimum = minimum
        self.maximum = maximum
        self.step = step
        self.unit = unit
        self.validValues = validValues
    }
}

/// The value of a characteristic, as HomeKit has it: states are numbers.
public enum LuaHomeValue: Sendable, Equatable {
    case bool(Bool)
    case number(Double)
    case string(String)
}

/// An accessory or scene did not do what it was asked, for example because
/// it is switched off at the wall. Scripts get nil and the message. (Other
/// errors, such as `LuaServiceError`, stop the script.)
public struct LuaHomeDeviceError: Error, LocalizedError, Equatable {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Reaches the user's homes for the `homekit` library.
public protocol LuaHomeController: Sendable {
    /// Asks the user for access, if they have not been asked; returns
    /// whether it is allowed.
    func authorize() async throws -> Bool
    func homes() async throws -> [LuaHome]
    /// Asks the accessory for the value of a characteristic.
    func value(ofCharacteristic id: String) async throws -> LuaHomeValue?
    func setValue(_ value: LuaHomeValue, ofCharacteristic id: String) async throws
    func runScene(id: String) async throws
}

extension HostBridge {
    static func homekit(_ call: String, _ request: [String: Any], controller: any LuaHomeController,
                        keepGoing: () -> Bool) throws -> Answer {
        let id = request["id"] as? String ?? ""
        do {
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
                case nil: return Answer(value: ["failed": "the accessory gave no value"])
                }
            case "write":
                let value: LuaHomeValue
                switch request["format"] as? String {
                case "bool": value = .bool(request["value"] as? Bool ?? false)
                case "string": value = .string(request["value"] as? String ?? "")
                default: value = .number(number(request["value"]) ?? 0)
                }
                try wait(keepGoing: keepGoing) { try await controller.setValue(value, ofCharacteristic: id) }
                return Answer(value: [String: Any]())
            case "run_scene":
                try wait(keepGoing: keepGoing) { try await controller.runScene(id: id) }
                return Answer(value: [String: Any]())
            default:
                return .failure("unknown homekit call '\(call)'")
            }
        } catch let error as LuaHomeDeviceError {
            return Answer(value: ["failed": error.message])
        }
    }

    private static func object(_ home: LuaHome) -> [String: Any] {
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
                                     "writable": characteristic.isWritable]
        object["min"] = characteristic.minimum.map(jsonNumber)
        object["max"] = characteristic.maximum.map(jsonNumber)
        object["step"] = characteristic.step.map(jsonNumber)
        object["unit"] = characteristic.unit
        object["valid"] = characteristic.validValues
        return object
    }

    private static func jsonNumber(_ value: Double) -> Any {
        if let whole = Int(exactly: value) { return whole }
        return value
    }
}
