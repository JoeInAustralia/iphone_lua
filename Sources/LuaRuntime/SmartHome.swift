import Foundation

// The `smart_home` library: hubs that the app talks to itself over the home
// network, rather than through HomeKit. Nothing here knows any particular
// system. To add one, write a `SmartHomeSystem` and a `LuaHomeController` for
// its hubs, and list it in `LuaSmartHomes.init`; scripts need no change.

/// A hub that the user has allowed this app to use, and what it takes to reach
/// it again.
public struct LuaPairedHub: Codable, Sendable, Equatable {
    /// The system, by the name that scripts use, such as `dirigera`.
    public var type: String
    /// Tells it from the system's other hubs.
    public var id: String
    public var name: String
    /// For the system's own use: addresses and keys.
    var details: [String: String]

    /// Its name among the saved ones, and for the Lua side.
    var key: String { type + " " + id }
}

/// A kind of hub.
protocol SmartHomeSystem: Sendable {
    /// What scripts call it.
    var type: String { get }
    /// What people call it.
    var title: String { get }
    /// What the user must do to allow the app to use a hub.
    var instructions: String { get }

    /// Finds the hub at an address, or the one on this network, and waits
    /// until the user allows the app to use it, which may take for ever. Calls
    /// `onReady` once the user can do so.
    func pair(host: String?, onReady: @escaping @Sendable () -> Void) async throws -> LuaPairedHub

    /// What controls a hub. `onMove` gets the hub with its new address, when it
    /// was found at another one.
    func controller(for hub: LuaPairedHub, onMove: @escaping @Sendable (LuaPairedHub) -> Void) -> any LuaHomeController
}

/// The hubs of the `smart_home` library. All scripts use the same ones, so an
/// app needs only one of these.
public final class LuaSmartHomes: @unchecked Sendable {
    private let store: any LuaSecretStore
    private let systems: [any SmartHomeSystem]
    private let lock = NSLock()
    private var controllers: [String: any LuaHomeController] = [:]

    /// `store` keeps the keys to the hubs: one of its own, not that of the
    /// `secrets` library. `http` and `network` are by default the system's.
    public init(store: any LuaSecretStore, http: any LuaHTTPClient = LuaURLSessionClient.shared,
                network: (any LuaNetwork)? = LuaSystemNetwork.available) {
        self.store = store
        systems = [DirigeraSystem(http: http, network: network)]
    }

    // MARK: Paired hubs

    /// The hubs that scripts can use, by name.
    public var paired: [LuaPairedHub] { (try? hubs()) ?? [] }

    private func hubs() throws -> [LuaPairedHub] {
        try store.secrets().keys.compactMap { key in
            try store.secret(named: key, reason: "").flatMap { try? JSONDecoder().decode(LuaPairedHub.self, from: Data($0.utf8)) }
        }.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    /// Scripts can use the hub no more until it is paired again.
    public func forget(_ hub: LuaPairedHub) {
        _ = try? store.removeSecret(named: hub.key)
        lock.withLock { controllers[hub.key] = nil }
    }

    private func save(_ hub: LuaPairedHub) throws {
        try store.setSecret(String(decoding: JSONEncoder().encode(hub), as: UTF8.self), named: hub.key, info: LuaSecretInfo())
    }

    private func controller(of hub: LuaPairedHub) throws -> any LuaHomeController {
        guard let system = systems.first(where: { $0.type == hub.type }) else {
            throw LuaServiceError("this version of the app does not know '\(hub.type)'", .unsupported)
        }
        return lock.withLock {
            if let known = controllers[hub.key] { return known }
            let new = system.controller(for: hub) { [weak self] in try? self?.save($0) }
            controllers[hub.key] = new
            return new
        }
    }

    // MARK: Calls

    func handle(_ call: String, _ request: [String: Any], interface: (any LuaInterfaceHost)?, sensing: LuaSensing?,
                keepGoing: () -> Bool) throws -> Answer {
        let types = systems.map(\.type)
        if let type = request["type"] as? String, !types.contains(type) {
            return .failure("there is no smart home system '\(type)' (use \(types.joined(separator: ", ")))")
        }
        switch call {
        case "pair":
            guard let interface else {
                return .failure("pairing with a hub needs you, so run this script in the app once", .unavailable)
            }
            let type = request["type"] as? String
            guard let system = systems.first(where: { $0.type == type }) else { return .failure("no system") }
            let host = request["host"] as? String, timeout = HostBridge.number(request["timeout"]) ?? 60
            let hub = try HostBridge.wait(keepGoing: keepGoing) {
                try await Self.pair(with: system, host: host, timeout: timeout, interface: interface)
            }
            guard let hub else { return Answer() }
            try save(hub)
            lock.withLock { controllers[hub.key] = nil }
            return try describe(hub, keepGoing: keepGoing)
        case "connect":
            let type = request["type"] as? String, name = request["name"] as? String
            let all = try hubs().filter { type == nil || $0.type == type }
            let matching = all.filter { name == nil || $0.name.lowercased() == name!.lowercased() }
            guard let hub = matching.first else {
                let names = all.map { "'\($0.name)'" }.joined(separator: ", ")
                return .failure(all.isEmpty
                    ? "no smart home hub is paired with this app yet; run smart_home.pair in the app once"
                    : "no hub named '\(name ?? "")' is paired, only \(names)", .notFound)
            }
            guard matching.count == 1 else {
                let names = matching.map { "'\($0.name)'" }.joined(separator: ", ")
                return .failure("several hubs are paired (\(names)): say which by its 'name'")
            }
            return try describe(hub, keepGoing: keepGoing)
        case "stop":
            sensing?.homeWatches(of: "smart_home").remove(Int(HostBridge.number(request["id"]) ?? 0))
            return Answer()
        default:
            let key = request["hub"] as? String
            guard let hub = try hubs().first(where: { $0.key == key }) else {
                return .failure("the hub is not paired with this app any more", .notFound)
            }
            return try HostBridge.homekit(call, request, controller: controller(of: hub), library: "smart_home",
                                          sensing: sensing, keepGoing: keepGoing)
        }
    }

    /// The home behind a hub, for Lua. Asks the hub, so that a script learns
    /// at once when it cannot be reached.
    private func describe(_ hub: LuaPairedHub, keepGoing: () -> Bool) throws -> Answer {
        let controller = try controller(of: hub)
        let homes = try HostBridge.wait(keepGoing: keepGoing) { try await controller.homes() }
        return Answer(value: ["id": hub.key, "name": hub.name, "type": hub.type,
                              "rooms": homes.flatMap(\.rooms)] as [String: Any])
    }

    /// Pairs while a dialog says what to do; returns `nil` when the user
    /// cancels it. It may already be done when they tap Continue.
    private static func pair(with system: any SmartHomeSystem, host: String?, timeout: TimeInterval,
                             interface: any LuaInterfaceHost) async throws -> LuaPairedHub? {
        let (readiness, ready) = AsyncStream<Void>.makeStream()
        let pairing = Task {
            defer { ready.finish() }
            return try await system.pair(host: host) { ready.yield() }
        }
        return try await withTaskCancellationHandler {
            defer { pairing.cancel() }
            var isReady = false
            for await _ in readiness {
                isReady = true
                break
            }
            guard isReady else { return try await pairing.value }
            let response = await interface.present(LuaDialog(kind: .confirm, title: "Allow this app to use your \(system.title)",
                                                             message: system.instructions, buttons: ["Cancel", "Continue"]))
            try Task.checkCancellation()
            guard response.button == 2 else { return nil }
            do {
                return try await withNetworkDeadline(timeout, cancel: { pairing.cancel() }) { try await pairing.value }
            } catch let error as LuaServiceError where error.code == .timeout {
                throw LuaServiceError("the \(system.title) did not allow it in time", .timeout)
            }
        } onCancel: {
            pairing.cancel()
        }
    }
}
