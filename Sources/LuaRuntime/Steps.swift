import Foundation

/// What the phone counted while it was carried.
public struct LuaSteps: Sendable, Equatable {
    public var steps: Int
    /// In meters, if the phone estimates it.
    public var distance: Double?
    public var floorsUp: Int?
    public var floorsDown: Int?

    public init(steps: Int, distance: Double? = nil, floorsUp: Int? = nil, floorsDown: Int? = nil) {
        self.steps = steps
        self.distance = distance
        self.floorsUp = floorsUp
        self.floorsDown = floorsDown
    }

    var fields: [String: Any] {
        var fields: [String: Any] = ["steps": steps]
        if let distance { fields["distance"] = distance.rounded() }
        if let floorsUp { fields["floors_up"] = floorsUp }
        if let floorsDown { fields["floors_down"] = floorsDown }
        return fields
    }
}

/// Counts steps, for the `sensors` library.
public protocol LuaPedometer: Sendable {
    var isAvailable: Bool { get }
    /// The first use asks the user for permission.
    func steps(from start: Date, to end: Date) async throws -> LuaSteps
    /// Sends the number of steps since the start to `handler`, on any
    /// thread, whenever there are more.
    func start(handler: @escaping @Sendable (Int) -> Void)
    func stop()
}

/// The steps for the script of a `LuaSensing`: how many there were, and the
/// trigger "steps".
final class StepService: @unchecked Sendable {
    private struct Listener {
        var every: Int
        /// The count when it began to listen.
        var base: Int
        /// The steps at the last event.
        var told = 0
        var deliver: ([String: Any]) -> Void
    }

    private let source: any LuaPedometer
    private let started: TimeInterval
    /// Guards what follows. Never held while calling out.
    private let lock = NSLock()
    /// Makes starting and stopping the source happen in order.
    private let control = NSLock()
    private var listeners: [Int: Listener] = [:]
    private var count = 0
    private var nextWaiter = -1

    init(source: any LuaPedometer, started: TimeInterval) {
        self.source = source
        self.started = started
    }

    var isListening: Bool { lock.withLock { listeners.keys.contains { $0 > 0 } } }

    func stop() {
        control.withLock {
            let wasEmpty = lock.withLock {
                defer { listeners.removeAll() }
                return listeners.isEmpty
            }
            if !wasEmpty { source.stop() }
        }
    }

    private func receive(_ total: Int) {
        let time = ((ProcessInfo.processInfo.systemUptime - started) * 10_000).rounded() / 10_000
        var deliveries: [() -> Void] = []
        lock.withLock {
            count = total
            for (id, var listener) in listeners {
                let steps = total - listener.base
                // The phone reports several steps at a time.
                guard steps / listener.every > listener.told / listener.every else { continue }
                listener.told = steps
                listeners[id] = listener
                let deliver = listener.deliver
                deliveries.append { deliver(["time": time, "steps": Double(steps)]) }
            }
        }
        deliveries.forEach { $0() }
    }

    func add(_ id: Int, every: Int, keepGoing: () -> Bool, deliver: @escaping ([String: Any]) -> Void) throws {
        guard source.isAvailable else { throw LuaServiceError("this device cannot count steps", .unsupported) }
        // Asks for permission, or says that there is none.
        let source = source
        _ = try HostBridge.wait(keepGoing: keepGoing) { try await source.steps(from: Date(timeIntervalSinceNow: -1), to: Date()) }
        control.withLock {
            let isFirst = lock.withLock {
                let isFirst = listeners.isEmpty
                if isFirst { count = 0 }
                listeners[id] = Listener(every: max(1, every), base: count, deliver: deliver)
                return isFirst
            }
            if isFirst { source.start { [weak self] in self?.receive($0) } }
        }
    }

    func remove(_ id: Int) {
        control.withLock {
            let isLast = lock.withLock { listeners.removeValue(forKey: id) != nil && listeners.isEmpty }
            if isLast { source.stop() }
        }
    }

    /// Waits for the trigger.
    func wait(every: Int, atMost seconds: TimeInterval?, keepGoing: () -> Bool) throws -> [String: Any]? {
        let inbox = Inbox { !$0.isEmpty }
        let waiter = lock.withLock {
            nextWaiter -= 1
            return nextWaiter
        }
        try add(waiter, every: every, keepGoing: keepGoing, deliver: inbox.add)
        defer { remove(waiter) }
        try inbox.wait(atMost: seconds, keepGoing: keepGoing)
        return inbox.all.first
    }

    /// The steps of a time, by default of today until now.
    func steps(from: Double?, to: Double?, keepGoing: () -> Bool) throws -> Answer {
        guard source.isAvailable else { throw LuaServiceError("this device cannot count steps", .unsupported) }
        let end = to.map(Date.init(timeIntervalSince1970:)) ?? Date()
        let start = from.map(Date.init(timeIntervalSince1970:)) ?? Calendar.current.startOfDay(for: end)
        guard start <= end else { throw LuaServiceError("the steps must be from an earlier time to a later one") }
        let source = source
        return Answer(value: try HostBridge.wait(keepGoing: keepGoing) { try await source.steps(from: start, to: end) }.fields)
    }
}
