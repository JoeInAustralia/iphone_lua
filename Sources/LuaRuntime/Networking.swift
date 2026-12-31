import Foundation

// The libraries `socket`, `websocket`, `mqtt`, `webserver` and `bonjour`.
// This file keeps what a script has open and passes on what arrives, either
// to the script's functions or to a call that waits for it. WebSocket.swift,
// MQTT.swift and WebServer.swift speak the protocols.

/// Something that arrived for a script.
struct NetworkEvent {
    var kind: String
    var fields: [String: Any] = [:]
    var data: Data?
    /// When it arrived, by the system's uptime.
    var time = ProcessInfo.processInfo.systemUptime

    /// The script's own clock makes a time of this.
    var age: Double { ProcessInfo.processInfo.systemUptime - time }
}

/// Something that a script has open.
class NetworkItem: @unchecked Sendable {
    fileprivate(set) var id = 0
    let library: String

    // Guarded by the library's lock.
    /// Whether functions of the script get the events. Otherwise they wait
    /// here for a call such as `connection:receive`.
    fileprivate(set) var listens: Bool
    fileprivate var events: [NetworkEvent] = []
    fileprivate var waitingBytes = 0
    /// More than this is not taken from the network until the script has
    /// taken some.
    fileprivate var mostWaitingBytes = NetworkItem.usualBytes
    fileprivate(set) var isClosed = false
    fileprivate var problem: LuaServiceError?

    static let usualBytes = 1024 * 1024

    init(library: String, listens: Bool) {
        self.library = library
        self.listens = listens
    }

    /// Ends it, after what was sent.
    func shutDown() {}
}

private final class SocketItem: NetworkItem, @unchecked Sendable {
    let connection: any LuaNetworkConnection

    init(_ connection: any LuaNetworkConnection, listens: Bool) {
        self.connection = connection
        super.init(library: "socket", listens: listens)
    }

    override func shutDown() { connection.finish() }
}

private final class ListenerItem: NetworkItem, @unchecked Sendable {
    let listener = NearbyLatest<any LuaNetworkListener>()
    override func shutDown() { listener.value?.stop() }
}

/// Whether the item listens at the port. The system may let two do so, and
/// give connections to either.
private func listens(_ item: NetworkItem, at port: Int) -> Bool {
    let listener = (item as? ListenerItem)?.listener ?? (item as? WebServerItem)?.listener
    return listener?.value?.port == port
}

private final class DatagramItem: NetworkItem, @unchecked Sendable {
    let socket = NearbyLatest<DatagramSocket>()
    override func shutDown() { socket.value?.stop() }
}

/// Looking for services, or announcing one.
private final class ServiceItem: NetworkItem, @unchecked Sendable {
    let activity = NearbyLatest<any LuaNetworkActivity>()
    override func shutDown() { activity.value?.stop() }
}

/// The networking libraries of one run. Give a new one to each interpreter
/// (`LuaConfiguration.networking`), and to its `LuaInterfaceSession`, which
/// delivers the events. Without one, call `stop` when the script has ended.
public final class LuaNetworking: @unchecked Sendable {
    static let libraries: Set<String> = ["socket", "websocket", "mqtt", "webserver", "bonjour"]

    let network: (any LuaNetwork)?

    /// Guards everything below, and tells of changes.
    private let lock = NSCondition()
    private var _onEvent: (@Sendable (LuaInterfaceEvent) -> Void)?
    private var items: [Int: NetworkItem] = [:]
    /// Events for the script's functions, by library.
    private var pending: [String: [(item: NetworkItem, event: NetworkEvent)]] = [:]
    private var lastID = 0

    /// `network` is by default the system's, where there is one.
    public init(network: (any LuaNetwork)? = LuaSystemNetwork.available) {
        self.network = network
    }

    /// Receives events for the script, on any thread. Without it, scripts
    /// cannot give functions for what arrives.
    public var onEvent: (@Sendable (LuaInterfaceEvent) -> Void)? {
        get { lock.withLock { _onEvent } }
        set { lock.withLock { _onEvent = newValue } }
    }

    /// Whether the script waits for something from the network, so that it
    /// has not finished when its last line has run.
    public var isListening: Bool {
        lock.withLock { pending.values.contains { !$0.isEmpty } || items.values.contains { $0.listens && !$0.isClosed } }
    }

    /// The script can take events now: says again what is waiting.
    public func eventsStarted() {
        for (library, events) in lock.withLock({ pending }) { events.forEach { _ in announce(library) } }
    }

    /// Ends everything: the script has ended.
    public func stop() {
        let items = lock.withLock {
            defer {
                self.items = [:]
                pending = [:]
                lock.broadcast()
            }
            return self.items
        }
        for item in items.values { item.shutDown() }
    }

    private func announce(_ library: String) {
        var event = LuaInterfaceEvent(["event": .string("network")])
        event.library = library
        onEvent?(event)
    }

    // MARK: Items

    /// Keeps an item, and returns its number.
    @discardableResult
    func add(_ item: NetworkItem) -> Int {
        lock.withLock {
            lastID += 1
            item.id = lastID
            items[lastID] = item
            return lastID
        }
    }

    private func item<Item>(_ request: [String: Any], as type: Item.Type = Item.self) -> Item? {
        let id = Int(HostBridge.number(request["id"]) ?? 0)
        return lock.withLock { items[id] as? Item }
    }

    /// Forgets an item: the script closed it.
    private func remove(_ item: NetworkItem) {
        lock.withLock {
            items[item.id] = nil
            pending[item.library]?.removeAll { $0.item === item }
            lock.broadcast()
        }
        item.shutDown()
    }

    /// Whether the script still has it open.
    func isOpen(_ item: NetworkItem) -> Bool {
        lock.withLock { items[item.id] === item && !item.isClosed }
    }

    func deliver(_ event: NetworkEvent, from item: NetworkItem) {
        let isNew = lock.withLock { () -> Bool in
            guard items[item.id] === item, !item.isClosed else { return false }
            item.waitingBytes += event.data?.count ?? 0
            defer { lock.broadcast() }
            guard item.listens else {
                Self.append(event, to: &item.events)
                return false
            }
            // A stream's data has no borders.
            if event.kind == "data", let last = pending[item.library]?.last, last.item === item, last.event.kind == "data" {
                pending[item.library]![pending[item.library]!.count - 1].event.data!.append(event.data!)
                return false
            }
            pending[item.library, default: []].append((item, event))
            return true
        }
        if isNew { announce(item.library) }
    }

    private static func append(_ event: NetworkEvent, to events: inout [NetworkEvent]) {
        if event.kind == "data", events.last?.kind == "data" {
            events[events.count - 1].data!.append(event.data!)
        } else {
            events.append(event)
        }
    }

    /// Waits while the script has much to do still, which slows the other
    /// side down.
    func waitForRoom(_ item: NetworkItem) async {
        while lock.withLock({
            items[item.id] === item && (item.waitingBytes >= item.mostWaitingBytes || item.events.count >= 1000
                                        || (pending[item.library]?.count ?? 0) >= 1000)
        }) {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    /// The connection ended, not because the script wanted it.
    func ended(_ item: NetworkItem, _ problem: LuaServiceError?, fields: [String: Any] = [:]) {
        var fields = fields
        fields["problem"] = problem?.message
        fields["failure"] = problem?.code?.rawValue
        deliver(NetworkEvent(kind: "close", fields: fields), from: item)
        lock.withLock {
            item.isClosed = true
            item.problem = problem
            lock.broadcast()
        }
        item.shutDown()
    }

    /// From now on, functions of the script get an item's events.
    func startListening(_ item: NetworkItem) {
        let count = lock.withLock { () -> Int in
            guard !item.listens else { return 0 }
            item.listens = true
            defer { item.events = [] }
            pending[item.library, default: []] += item.events.map { (item, $0) }
            return item.events.count
        }
        for _ in 0..<count { announce(item.library) }
    }

    /// The next event for the script's functions.
    private func next(_ library: String) -> Answer {
        let next = lock.withLock { () -> (item: NetworkItem, event: NetworkEvent)? in
            guard pending[library]?.isEmpty == false else { return nil }
            let next = pending[library]!.removeFirst()
            next.item.waitingBytes -= next.event.data?.count ?? 0
            if next.event.kind == "close" { items[next.item.id] = nil }
            return next
        }
        guard let next else { return Answer() }
        var value = next.event.fields
        value["id"] = next.item.id
        value["kind"] = next.event.kind
        value["age"] = next.event.age
        return Answer(value: value, payload: next.event.data)
    }

    /// Waits on the script's thread until `find` gives something, which it
    /// is asked again whenever something has changed.
    private func wait<T>(for item: NetworkItem, seconds: TimeInterval, keepGoing: () -> Bool,
                         _ find: () -> T?) throws -> Result<T, LuaServiceError> {
        let deadline = Date().addingTimeInterval(seconds)
        lock.lock()
        defer { lock.unlock() }
        while true {
            if let found = find() { return .success(found) }
            if item.isClosed || items[item.id] !== item { return .failure(item.problem ?? LuaServiceError("closed", .disconnected)) }
            if Date() >= deadline { return .failure(LuaServiceError("timeout", .timeout)) }
            _ = lock.wait(until: min(deadline, Date().addingTimeInterval(0.05)))
            // This may take the lock for something else.
            lock.unlock()
            let goesOn = keepGoing()
            lock.lock()
            guard goesOn else { throw Stopped() }
        }
    }

    /// The next event of an item, for a call of the script that waits.
    private func receive(_ request: [String: Any], keepGoing: () -> Bool) throws -> Answer {
        guard let item = item(request, as: NetworkItem.self) else { return .failure("closed", .disconnected) }
        let outcome = try wait(for: item, seconds: Self.seconds(request), keepGoing: keepGoing) { () -> NetworkEvent? in
            guard let event = item.events.first, event.kind != "close" else { return nil }
            item.events.removeFirst()
            item.waitingBytes -= event.data?.count ?? 0
            return event
        }
        switch outcome {
        case .failure(let problem): return .failure(problem)
        case .success(let event):
            return Answer(value: event.fields.merging(["age": event.age]) { $1 }, payload: event.data)
        }
    }

    // MARK: Requests

    static func seconds(_ request: [String: Any]) -> TimeInterval { HostBridge.number(request["seconds"]) ?? 10 }

    static func security(_ request: [String: Any], isSecure: Bool) -> LuaNetworkSecurity {
        if let trust = request["trust"] as? String { return .trusting(trust) }
        return isSecure ? .tls : .none
    }

    /// Does something that may fail as networks do.
    func attempt(keepGoing: () -> Bool, _ body: @escaping @Sendable () async throws -> Answer) throws -> Answer {
        do {
            let box = try HostBridge.wait(keepGoing: keepGoing) { AnswerBox(answer: try await body()) }
            return box.answer
        } catch is Stopped {
            throw Stopped()
        } catch {
            return .failure(networkProblem(error))
        }
    }

    private struct AnswerBox: @unchecked Sendable { var answer: Answer }

    /// Sends, but does not wait forever for a side that takes nothing.
    static func send(_ data: Data, over connection: any LuaNetworkConnection) async throws {
        try await withNetworkDeadline(30, cancel: { connection.cancel() }) { try await connection.send(data) }
    }

    func handle(_ library: String, _ call: String, _ request: [String: Any], payload: Data?,
                keepGoing: () -> Bool) throws -> Answer {
        if call == "next" { return next(library) }
        if request["listens"] as? Bool == true, onEvent == nil {
            return .failure("nothing can call functions of this script later, as it ends with its last line; "
                + (library == "webserver" ? "run it on screen" : "leave them out and wait for what arrives instead"), .unavailable)
        }
        switch call {
        case "receive":
            return try receive(request, keepGoing: keepGoing)
        case "close":
            if let item = item(request, as: NetworkItem.self) { remove(item) }
            return Answer()
        default:
            break
        }
        switch library {
        case "socket" where call == "udp" || call == "send_to" || call == "address":
            return try datagrams(call, request, payload: payload, keepGoing: keepGoing)
        default:
            break
        }
        guard let network else { return .failure("\(library) is not available on this system", .unsupported) }
        switch library {
        case "socket": return try sockets(call, request, payload: payload, network, keepGoing: keepGoing)
        case "websocket": return try webSockets(call, request, payload: payload, network, keepGoing: keepGoing)
        case "mqtt": return try mqtt(call, request, payload: payload, network, keepGoing: keepGoing)
        case "webserver": return try webServers(call, request, payload: payload, network, keepGoing: keepGoing)
        default: return try services(call, request, network, keepGoing: keepGoing)
        }
    }

    func webSocket(_ request: [String: Any]) -> WebSocketItem? { item(request) }
    func mqttClient(_ request: [String: Any]) -> MQTTItem? { item(request) }
    func webServer(_ request: [String: Any]) -> WebServerItem? { item(request) }

    // MARK: TCP

    /// Starts listening, unless the script does so already.
    func listen(_ network: any LuaNetwork, port: Int,
                _ onConnection: @escaping @Sendable (any LuaNetworkConnection) -> Void) async throws -> any LuaNetworkListener {
        guard port == 0 || !lock.withLock({ items.values.contains { listens($0, at: port) } }) else {
            throw LuaServiceError("address already in use", .busy)
        }
        return try await network.listen(port: port, onConnection: onConnection)
    }

    /// Takes in a connection's data.
    private func pump(_ item: SocketItem) {
        Task { [weak self] in
            var problem: LuaServiceError?
            do {
                while let data = try await item.connection.receive() {
                    guard let self else { return item.connection.cancel() }
                    self.deliver(NetworkEvent(kind: "data", data: data), from: item)
                    await self.waitForRoom(item)
                }
            } catch {
                problem = networkProblem(error)
            }
            self?.ended(item, problem)
        }
    }

    private static func describe(_ item: SocketItem) -> [String: Any] {
        ["connection": item.id, "address": item.connection.address, "port": item.connection.port]
    }

    private func sockets(_ call: String, _ request: [String: Any], payload: Data?, _ network: any LuaNetwork,
                         keepGoing: () -> Bool) throws -> Answer {
        let listens = request["listens"] as? Bool ?? false
        let port = Int(HostBridge.number(request["port"]) ?? 0)
        switch call {
        case "connect":
            let host = request["host"] as? String ?? ""
            let security = Self.security(request, isSecure: request["tls"] as? Bool ?? false)
            let seconds = Self.seconds(request)
            return try attempt(keepGoing: keepGoing) {
                let connection = try await network.connect(host: host, port: port, security: security, timeout: seconds)
                guard !Task.isCancelled else {
                    connection.cancel()
                    throw CancellationError()
                }
                let item = SocketItem(connection, listens: listens)
                self.add(item)
                self.pump(item)
                return Answer(value: Self.describe(item))
            }
        case "send":
            guard let item = item(request, as: SocketItem.self), isOpen(item) else { return .failure("closed", .disconnected) }
            let data = payload ?? Data()
            return try attempt(keepGoing: keepGoing) {
                try await Self.send(data, over: item.connection)
                return Answer(value: [:] as [String: Any])
            }
        case "read":
            return try read(request, keepGoing: keepGoing)
        case "listen":
            let item = ListenerItem(library: "socket", listens: listens)
            let connectionsListen = request["connections_listen"] as? Bool ?? false
            add(item)
            let answer = try attempt(keepGoing: keepGoing) {
                let listener = try await self.listen(network, port: port) { [weak self] connection in
                    guard let self, self.isOpen(item) else { return connection.cancel() }
                    let accepted = SocketItem(connection, listens: connectionsListen)
                    self.add(accepted)
                    self.deliver(NetworkEvent(kind: "connect", fields: Self.describe(accepted)), from: item)
                    self.pump(accepted)
                }
                item.listener.value = listener
                if !self.isOpen(item) { listener.stop() }
                return Answer(value: ["listener": item.id, "port": listener.port])
            }
            if item.listener.value == nil { remove(item) }
            return answer
        default:
            return .failure("unknown socket call '\(call)'")
        }
    }

    /// Reads a line, or so many bytes, of a connection.
    private func read(_ request: [String: Any], keepGoing: () -> Bool) throws -> Answer {
        guard let item = item(request, as: SocketItem.self) else { return .failure("closed", .disconnected) }
        let count = HostBridge.number(request["count"]).map { Int($0) }
        let largest = 16 * 1024 * 1024
        lock.withLock { item.mostWaitingBytes = max(NetworkItem.usualBytes, count ?? largest) }
        defer { lock.withLock { item.mostWaitingBytes = NetworkItem.usualBytes } }
        /// The first bytes that cannot be the end of the line.
        var searched = 0
        let outcome = try wait(for: item, seconds: Self.seconds(request), keepGoing: keepGoing) { () -> Data? in
            guard let event = item.events.first, event.kind == "data", let data = event.data else { return nil }
            let end: Int, next: Int
            if let count {
                guard data.count >= count else { return nil }
                (end, next) = (count, count)
            } else if let newline = data.dropFirst(searched).firstIndex(of: 10) {
                next = newline - data.startIndex + 1
                end = newline > data.startIndex && data[newline - 1] == 13 ? next - 2 : next - 1
            } else if item.isClosed || data.count >= largest {
                // The last line may have no end.
                (end, next) = (data.count, data.count)
            } else {
                searched = data.count
                return nil
            }
            if next == data.count {
                item.events.removeFirst()
            } else {
                item.events[0].data = Data(data.dropFirst(next))
            }
            item.waitingBytes -= next
            return Data(data.prefix(end))
        }
        switch outcome {
        case .failure(let problem): return .failure(problem)
        case .success(let data): return Answer(value: [:] as [String: Any], payload: data)
        }
    }

    // MARK: UDP

    private func datagrams(_ call: String, _ request: [String: Any], payload: Data?,
                           keepGoing: () -> Bool) throws -> Answer {
        let port = Int(HostBridge.number(request["port"]) ?? 0)
        switch call {
        case "address":
            return Answer(value: NetworkAddresses.own())
        case "udp":
            let item = DatagramItem(library: "socket", listens: request["listens"] as? Bool ?? false)
            add(item)
            do {
                item.socket.value = try DatagramSocket(port: port) { [weak self, weak item] message in
                    guard let self, let item else { return }
                    guard let (data, address, port) = message else {
                        return self.ended(item, LuaServiceError("the system closed the socket", .disconnected))
                    }
                    // Nobody can be slowed down here, so what is too much
                    // is lost, as UDP allows.
                    guard self.lock.withLock({ item.waitingBytes < NetworkItem.usualBytes
                                               && item.events.count + (self.pending["socket"]?.count ?? 0) < 1000 })
                    else { return }
                    self.deliver(NetworkEvent(kind: "message", fields: ["address": address, "port": port], data: data),
                                 from: item)
                }
            } catch {
                remove(item)
                return .failure(networkProblem(error))
            }
            return Answer(value: ["socket": item.id, "port": item.socket.value?.port ?? port])
        default:
            guard let socket = item(request, as: DatagramItem.self)?.socket.value else { return .failure("closed", .disconnected) }
            let host = request["host"] as? String ?? "", data = payload ?? Data()
            return try attempt(keepGoing: keepGoing) {
                try socket.send(data, to: try await NetworkAddresses.find(host), port: port)
                return Answer(value: [:] as [String: Any])
            }
        }
    }

    // MARK: Bonjour

    private func services(_ call: String, _ request: [String: Any], _ network: any LuaNetwork,
                          keepGoing: () -> Bool) throws -> Answer {
        let type = request["type"] as? String ?? ""
        let known = network.serviceTypes?.filter { $0 != "_lua-nearby._tcp" }
        func refusal() -> Answer? {
            guard let known, !known.contains(type) else { return nil }
            return .failure("iOS lets this app look only for the types of services that bonjour.types lists, "
                + "and '\(type)' is not one of them", .unsupported)
        }
        switch call {
        case "types":
            return Answer(value: known?.sorted())
        case "find":
            if let refusal = refusal() { return refusal }
            let seconds = Self.seconds(request)
            return try attempt(keepGoing: keepGoing) {
                let names = NearbyLatest<[String]>(), status = NearbyLatest<LuaNearbyStatus>()
                let activity = network.browse(type: type, onChange: { status.value = $0 }, onFound: { names.value = $0 })
                defer { activity.stop() }
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                // The first time, the user may still be answering iOS.
                var patience = 60
                while status.value == .denied, patience > 0 {
                    try await Task.sleep(nanoseconds: 250_000_000)
                    patience -= 1
                    if status.value == .ready { try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
                }
                switch status.value {
                case .denied: throw LuaServiceError(localNetworkDenied, .permissionDenied)
                case .failed(let problem) where names.value == nil: throw LuaServiceError(problem, .connectionFailed)
                default: break
                }
                let found = await Self.resolve(names.value ?? [], type: type, in: network)
                return Answer(value: ["services": found.map(Self.describe)])
            }
        case "watch":
            if let refusal = refusal() { return refusal }
            let item = ServiceItem(library: "bonjour", listens: true)
            add(item)
            let latest = NearbyLatest<[String]>()
            let (changes, change) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
            Task { [weak self] in
                var known: [String: LuaNetworkService] = [:]
                for await _ in changes {
                    let names = latest.value ?? []
                    let new = await Self.resolve(names.filter { known[$0] == nil }, type: type, in: network)
                    for service in new { known[service.name] = service }
                    known = known.filter { names.contains($0.key) }
                    let list = known.values.sorted { $0.name < $1.name }.map(Self.describe)
                    self?.deliver(NetworkEvent(kind: "services", fields: ["services": list]), from: item)
                }
            }
            item.activity.value = Watching(change: change, activity: network.browse(type: type, onChange: { [weak self] in
                // A refusal may be only until the user has answered iOS; the
                // app's settings show it otherwise.
                guard case .failed(let problem) = $0 else { return }
                self?.deliver(NetworkEvent(kind: "problem", fields: ["problem": problem]), from: item)
            }, onFound: {
                latest.value = $0
                change.yield()
            }))
            return Answer(value: ["service": item.id])
        case "advertise":
            let service = LuaNetworkService(name: request["name"] as? String ?? "", type: type,
                                            port: Int(HostBridge.number(request["port"]) ?? 0),
                                            details: request["details"] as? [String: String] ?? [:])
            return try attempt(keepGoing: keepGoing) {
                let activity = try await network.advertise(service)
                guard !Task.isCancelled else {
                    activity.stop()
                    throw CancellationError()
                }
                let item = ServiceItem(library: "bonjour", listens: false)
                item.activity.value = activity
                self.add(item)
                return Answer(value: ["service": item.id])
            }
        default:
            return .failure("unknown bonjour call '\(call)'")
        }
    }

    private struct Watching: LuaNetworkActivity {
        let change: AsyncStream<Void>.Continuation
        let activity: any LuaNetworkActivity
        func stop() {
            activity.stop()
            change.finish()
        }
    }

    /// Finds out where services are; leaves out those that do not answer,
    /// which may be gone.
    private static func resolve(_ names: [String], type: String, in network: any LuaNetwork) async -> [LuaNetworkService] {
        await withTaskGroup(of: LuaNetworkService?.self) { group in
            for name in names {
                group.addTask { try? await network.resolve(name: name, type: type, timeout: 4) }
            }
            var found: [LuaNetworkService] = []
            for await service in group { if let service { found.append(service) } }
            return found.sorted { $0.name < $1.name }
        }
    }

    private static func describe(_ service: LuaNetworkService) -> [String: Any] {
        ["name": service.name, "type": service.type, "host": service.host, "port": service.port,
         "details": service.details]
    }
}
