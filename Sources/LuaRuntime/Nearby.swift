import Foundation

// The `nearby` library: scripts on different phones that talk to each other.
// One hosts under a name, others join it. This file decides who may connect
// and passes messages on; NearbyChannel.swift encrypts them and proves who
// is who, and NearbyNetwork.swift finds the phones.

// MARK: - What the app gives

/// A phone found nearby whose script hosts.
public struct LuaNearbyService: @unchecked Sendable {
    /// Tells services apart.
    public var key: String
    /// The name that the script hosts under.
    public var room: String
    /// What the phone calls itself. Not proven.
    public var phone: String
    /// For the network that found it.
    public var address: Any?

    public init(key: String, room: String, phone: String, address: Any? = nil) {
        self.key = key
        self.room = room
        self.phone = phone
        self.address = address
    }
}

/// How finding phones goes.
public enum LuaNearbyStatus: Sendable, Equatable {
    case ready
    /// The user has not (or not yet) allowed the app to use the local network.
    case denied
    case failed(String)
}

public protocol LuaNearbyActivity: Sendable {
    /// For an advertisement: the key of its service.
    var key: String? { get }
    func stop()
}

/// Finds and connects phones. `LuaSystemNearbyNetwork` is the real one.
/// Handlers may be called on any thread.
public protocol LuaNearbyNetwork: Sendable {
    /// Lets other phones find this one, until stopped.
    func advertise(room: String, phone: String,
                   onChange: @escaping @Sendable (LuaNearbyStatus) -> Void,
                   onConnection: @escaping @Sendable (any LuaNearbyConnection) -> Void) -> any LuaNearbyActivity
    /// Looks for phones, until stopped; `onFound` gets all there are, each
    /// time that changes.
    func browse(onChange: @escaping @Sendable (LuaNearbyStatus) -> Void,
                onFound: @escaping @Sendable ([LuaNearbyService]) -> Void) -> any LuaNearbyActivity
    func connect(to service: LuaNearbyService) async throws -> any LuaNearbyConnection
}

/// What this phone remembers for the `nearby` library. Methods are called on
/// any thread.
public protocol LuaNearbyMemory: Sendable {
    /// The phone's secret key, which makes its ID. Make it with
    /// `LuaNearby.makeIdentity()` the first time, and keep it safe: who has
    /// it can pass for this phone.
    func identity() throws -> Data
    /// What this phone calls itself, once the user has said.
    var phoneName: String? { get }
    func setPhoneName(_ name: String)
    /// Whether the user has allowed the phone `id` in `script`.
    func isAllowed(_ id: String, in script: String) -> Bool
    func allow(_ id: String, name: String, in script: String)
}

// MARK: - The library

/// The `nearby` library of one run. Give a new one to each interpreter
/// (`LuaConfiguration.nearby`), and to its `LuaInterfaceSession`, which
/// delivers the events and shows the questions.
public final class LuaNearby: @unchecked Sendable {
    /// Another phone that is connected.
    private final class Phone: @unchecked Sendable {
        let number: Int
        /// The room of this phone that it joined; `nil` for a host that this
        /// phone joined.
        let room: Int?
        let channel: NearbyChannel
        /// Whether the script wants to hear from it.
        let listens: Bool
        // Guarded by the library's lock.
        var questions: [UInt32: NearbyPromise<NearbyFrame?>] = [:]
        var waitingItems = 0
        /// Measures where it is; `nil` when this phone cannot.
        var ranging: NearbyRanging?
        /// Whether functions of the script hear where it is.
        var isWatched = false
        var watchUsesCamera = false
        /// Waiting to be told where it is.
        var readers: [Int: (promise: NearbyPromise<Result<LuaNearbyPosition, LuaServiceError>>, usesCamera: Bool)] = [:]
        /// A script that asks again and again gets its answers sooner when
        /// the measuring goes on in between.
        var lingering: (number: Int, usesCamera: Bool)?
        /// What the functions have not heard yet: just the latest.
        var news: News?
        /// The latest measurement, and when it was.
        var latest: (position: LuaNearbyPosition, time: TimeInterval)?
        var isLost = false

        var wantsPosition: Bool { isWatched || !readers.isEmpty || lingering != nil }
        var usesCamera: Bool {
            isWatched && watchUsesCamera || readers.values.contains(where: \.usesCamera) || lingering?.usesCamera == true
        }

        init(number: Int, room: Int?, channel: NearbyChannel, listens: Bool) {
            self.number = number
            self.room = room
            self.channel = channel
            self.listens = listens
        }

        var description: [String: Any] { ["phone": number, "id": channel.peerID, "name": channel.peerName] }
    }

    /// Where a phone is now, or why that is not known.
    private struct News {
        var position = LuaNearbyPosition()
        var problem: LuaServiceError?
        /// Whether the script hears no more after this.
        var isOver = false
        var time = ProcessInfo.processInfo.systemUptime
    }

    private struct Room {
        var name: String
        var isScripted: Bool
        var activity: (any LuaNearbyActivity)?
        /// Connections that are not through yet.
        var arriving = 0
    }

    private enum Verdict { case yes, no, ask }

    /// A phone that the script's `allow` function has to decide about.
    private struct Applicant {
        var room: Int?
        var id: String
        var name: String
        var verdict: NearbyPromise<Verdict>
        /// For joining: the outcome.
        var outcome: NearbyPromise<Result<Phone, LuaServiceError>>?
    }

    /// Something that a function of the script has to hear about.
    private enum Item {
        case allow(Int)
        case joined(Phone)
        case left(Phone)
        case message(Phone, NearbyFrame, TimeInterval)
        /// See `news`.
        case moved(Phone)
    }

    private let script: String
    private let network: any LuaNearbyNetwork
    private let memory: any LuaNearbyMemory
    private let ranger: (any LuaNearbyRanger)?

    private let lock = NSLock()
    private var _onEvent: (@Sendable (LuaInterfaceEvent) -> Void)?
    private var _present: (@Sendable (LuaDialog) async -> LuaDialogResponse)?
    private var rooms: [Int: Room] = [:]
    private var phones: [Int: Phone] = [:]
    private var applicants: [Int: Applicant] = [:]
    private var items: [Item] = []
    /// Phones that the user refused: not asked about again in this run.
    private var refused: Set<String> = []
    /// What to cancel when the script ends.
    private var tasks: [Int: Task<Void, Never>] = [:]
    private var lastNumber = 0

    /// Phones that may be connecting to a room at once.
    private static let mostArriving = 12
    /// How long the users may take to compare the codes.
    private static let patience: TimeInterval = 120
    /// How long measuring goes on after the script has got its answer.
    private static let lingering: TimeInterval = 5

    /// `script` names the script: phones are allowed for each separately.
    /// Without a `ranger`, scripts cannot find out where phones are.
    public init(script: String, network: any LuaNearbyNetwork, memory: any LuaNearbyMemory,
                ranger: (any LuaNearbyRanger)? = nil) {
        self.script = script
        self.network = network
        self.memory = memory
        self.ranger = ranger
    }

    /// Makes a secret key for this phone.
    public static func makeIdentity() -> Data { NearbyChannel.makeIdentity() }

    /// The ID that other phones know a phone with this secret key by.
    public static func id(ofIdentity identity: Data) throws -> String { try NearbyChannel.id(ofIdentity: identity) }

    /// Receives events for the script, on any thread.
    public var onEvent: (@Sendable (LuaInterfaceEvent) -> Void)? {
        get { lock.withLock { _onEvent } }
        set { lock.withLock { _onEvent = newValue } }
    }

    /// Asks the user a question. Without it, phones that are not known are
    /// refused.
    public var present: (@Sendable (LuaDialog) async -> LuaDialogResponse)? {
        get { lock.withLock { _present } }
        set { lock.withLock { _present = newValue } }
    }

    /// Whether the script waits for other phones, so that it has not
    /// finished when its last line has run.
    public var isListening: Bool {
        lock.withLock { !rooms.isEmpty || !items.isEmpty || phones.values.contains { $0.listens || $0.isWatched } }
    }

    /// The script can take events now: says again what is waiting.
    public func eventsStarted() {
        for _ in 0..<lock.withLock({ items.count }) { announce() }
    }

    /// Ends all connections: the script has ended.
    public func stop() {
        let (rooms, phones, applicants, tasks) = lock.withLock {
            defer {
                self.rooms = [:]
                self.phones = [:]
                self.applicants = [:]
                self.tasks = [:]
                items = []
                refused = []
            }
            return (self.rooms, self.phones, self.applicants, self.tasks)
        }
        for room in rooms.values { room.activity?.stop() }
        for phone in phones.values { end(phone) }
        for task in tasks.values { task.cancel() }
        for applicant in applicants.values {
            applicant.verdict.fulfil(.no)
            applicant.outcome?.fulfil(.failure(LuaServiceError("stopped", .disconnected)))
        }
    }

    // MARK: Helpers

    private func newNumber() -> Int {
        lock.withLock {
            lastNumber += 1
            return lastNumber
        }
    }

    private func announce() {
        var event = LuaInterfaceEvent(["event": .string("nearby")])
        event.library = "nearby"
        onEvent?(event)
    }

    /// Runs work that the end of the script cancels.
    private func start(_ work: @escaping @Sendable () async -> Void) {
        let number = newNumber()
        lock.withLock {
            tasks[number] = Task { [weak self] in
                await work()
                self?.lock.withLock { _ = self?.tasks.removeValue(forKey: number) }
            }
        }
    }

    /// Waits on the script's thread, at most `seconds`; throws when the
    /// script has been stopped.
    private func wait<T>(for promise: NearbyPromise<T>, atMost seconds: TimeInterval? = nil,
                         keepGoing: () -> Bool) throws -> T? {
        let deadline = seconds.map { Date().addingTimeInterval($0) }
        while true {
            if let value = promise.current { return value }
            guard keepGoing() else { throw Stopped() }
            var step = 0.05
            if let deadline {
                let left = deadline.timeIntervalSinceNow
                if left <= 0 { return nil }
                step = min(step, left)
            }
            promise.wait(atMost: step)
        }
    }

    /// Closes a phone's connection, after what was sent; no more is heard
    /// from it.
    private func end(_ phone: Phone) {
        phone.channel.close()
        let (questions, readers) = lock.withLock {
            defer {
                phone.questions = [:]
                phone.readers = [:]
                phone.isWatched = false
                phone.lingering = nil
            }
            return (phone.questions, phone.readers)
        }
        phone.ranging?.stop()
        for question in questions.values { question.fulfil(nil) }
        for reader in readers.values { reader.promise.fulfil(.failure(Self.notConnected)) }
    }

    private static let notConnected = LuaServiceError("not connected", .disconnected)

    /// Takes a phone that has gone out of the list, and tells the script's
    /// functions. Returns how many things they have to hear. With the lock.
    private func remove(_ phone: Phone) -> Int {
        guard phones.removeValue(forKey: phone.number) != nil else { return 0 }
        var count = 0
        if phone.isWatched, tell(News(problem: Self.notConnected, isOver: true), about: phone) { count += 1 }
        if phone.listens {
            items.append(.left(phone))
            count += 1
        }
        return count
    }

    // MARK: Letting phones in

    /// Finds out whether both sides want the connection, asking the users
    /// where needed. Throws the reason if not.
    private func admit(_ channel: NearbyChannel, room: String, isHost: Bool,
                       verdict: @escaping @Sendable () async -> Verdict) async throws {
        let admission = Admission(present: present, code: LuaDialog(
            kind: .alert, title: "Connecting to \(channel.peerName)",
            message: "Its screen asks whether both phones show the same code. This one shows:\n\n\(channel.code)",
            buttons: ["OK"]))
        let question = LuaDialog(
            kind: .confirm, title: isHost ? "Allow \(channel.peerName)?" : "Connect to \(channel.peerName)?",
            message: (isHost ? "It wants to join “\(room)” in \(script)." : "It hosts “\(room)”.")
                + " Go on only if its screen shows the same code:\n\n\(channel.code)",
            buttons: isHost ? ["Don't Allow", "Allow"] : ["Cancel", "Connect"])

        let mine = Task { () -> Bool in
            var answer = await verdict()
            var asked = false
            if answer == .ask {
                asked = true
                channel.send(NearbyFrame(kind: .asking))
                answer = await admission.ask(question) ? .yes : .no
                if answer == .no, !Task.isCancelled {
                    _ = self.lock.withLock { self.refused.insert(channel.peerID) }
                }
            }
            guard answer == .yes, !Task.isCancelled else {
                if !Task.isCancelled { admission.refused() }
                channel.send(NearbyFrame(kind: .refuse))
                channel.close()
                return false
            }
            channel.send(NearbyFrame(kind: .accept))
            if !asked { admission.accepted() }
            return true
        }
        let theirs = Task { () -> Bool in
            while true {
                switch try await channel.receive(atMost: NearbyChannel.largestEarlyFrame).kind {
                case .asking: admission.peerAsks()
                case .accept: return true
                case .refuse, .bye: return false
                default: throw NearbyError.malformed
                }
            }
        }
        let clock = Task {
            try await Task.sleep(nanoseconds: UInt64(Self.patience * 1_000_000_000))
            channel.cancel()
        }
        defer {
            clock.cancel()
            admission.finish()
        }
        let (isIn, wasRefused) = await withTaskCancellationHandler {
            let answer = await theirs.result
            // No use in asking any longer.
            if (try? answer.get()) != true { mine.cancel() }
            let isIn = await mine.value
            var refused = false
            if case .success(false) = answer { refused = !admission.wasRefusedHere }
            return (isIn && (try? answer.get()) == true, refused)
        } onCancel: {
            mine.cancel()
            channel.cancel()
        }
        guard isIn, !Task.isCancelled else {
            channel.close()
            throw LuaServiceError(wasRefused ? "\(channel.peerName) refused the connection"
                                  : "\(channel.peerName) was not connected", .permissionDenied)
        }
    }

    /// Whether the user has allowed the phone in this script, or refused it
    /// in this run.
    private func remembered(_ id: String) -> Verdict {
        if memory.isAllowed(id, in: script) { return .yes }
        return lock.withLock { refused.contains(id) } ? .no : .ask
    }

    /// Asks the script's `allow` function about a phone.
    private func scripted(_ channel: NearbyChannel, room: Int) async -> Verdict {
        let verdict = NearbyPromise<Verdict>()
        let number = newNumber()
        let isOpen = lock.withLock {
            guard rooms[room] != nil else { return false }
            applicants[number] = Applicant(room: room, id: channel.peerID, name: channel.peerName, verdict: verdict)
            items.append(.allow(number))
            return true
        }
        guard isOpen else { return .no }
        announce()
        defer { lock.withLock { applicants[number] = nil } }
        return await self.answer(to: verdict)
    }

    /// What the script says; no when the other phone has given up.
    private func answer(to verdict: NearbyPromise<Verdict>) async -> Verdict {
        await withTaskCancellationHandler { await verdict.value } onCancel: { verdict.fulfil(.no) }
    }

    /// Another phone has connected to a room.
    private func arrive(_ connection: any LuaNearbyConnection, at number: Int) {
        let room = lock.withLock { () -> Room? in
            guard let room = rooms[number], room.arriving < Self.mostArriving else { return nil }
            rooms[number]?.arriving += 1
            return room
        }
        guard let room else { return connection.cancel() }
        start { [weak self] in
            await self?.welcome(connection, to: room, number)
            self?.lock.withLock { self?.rooms[number]?.arriving -= 1 }
        }
    }

    private func welcome(_ connection: any LuaNearbyConnection, to room: Room, _ number: Int) async {
        do {
            let channel = try await open(connection, as: .hosts, room: room.name)
            try await admit(channel, room: room.name, isHost: true) { [weak self] in
                guard let self else { return .no }
                return room.isScripted ? await self.scripted(channel, room: number)
                    : self.remembered(channel.peerID)
            }
            if !room.isScripted { memory.allow(channel.peerID, name: channel.peerName, in: script) }
            let phone = makePhone(room: number, channel: channel, listens: true)
            var announcements = 1
            let (isOpen, old) = lock.withLock { () -> (Bool, Phone?) in
                guard rooms[number] != nil else { return (false, nil) }
                // It has come back before its old connection was missed.
                let old = phones.values.first { $0.room == number && $0.channel.peerID == channel.peerID }
                if let old { announcements += remove(old) }
                phones[phone.number] = phone
                items.append(.joined(phone))
                return (true, old)
            }
            guard isOpen else { return channel.close() }
            if let old { end(old) }
            for _ in 0..<announcements { announce() }
            listen(to: phone)
        } catch {
            // Strangers and lost connections are no concern of the script.
            connection.cancelSoon()
        }
    }

    /// Encrypts a new connection, which must not take long.
    private func open(_ connection: any LuaNearbyConnection, as role: NearbyChannel.Role,
                      room: String) async throws -> NearbyChannel {
        let clock = Task {
            try await Task.sleep(nanoseconds: 10_000_000_000)
            connection.cancel()
        }
        defer { clock.cancel() }
        return try await NearbyChannel.open(connection, as: role, identity: memory.identity(),
                                            name: memory.phoneName ?? "iPhone", room: room,
                                            ranges: ranger?.isSupported == true)
    }

    // MARK: Messages

    private func listen(to phone: Phone) {
        // Not one of the tasks that `stop` cancels: closing sends what is
        // still waiting first, and ends this too.
        Task { [weak self] in
            while let frame = try? await phone.channel.receive(atMost: NearbyChannel.largestMessage + 1),
                  frame.kind != .bye {
                guard let self else { break }
                await self.receive(frame, from: phone)
            }
            self?.lost(phone)
            // Both sides are done.
            phone.channel.close()
        }
    }

    private func receive(_ frame: NearbyFrame, from phone: Phone) async {
        switch frame.kind {
        case .reply:
            lock.withLock { phone.questions.removeValue(forKey: frame.number) }?.fulfil(frame)
        case .message, .ask:
            guard phone.listens else {
                if frame.kind == .ask { phone.channel.send(NearbyFrame(kind: .reply, number: frame.number)) }
                return
            }
            // A script that cannot keep up slows the other phone down,
            // unless it waits for an answer, which comes after these.
            while lock.withLock({ phone.waitingItems >= 64 && phone.questions.isEmpty
                                  && phones[phone.number] != nil }) {
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
            let isWanted = lock.withLock {
                guard phones[phone.number] != nil else { return false }
                items.append(.message(phone, frame, ProcessInfo.processInfo.systemUptime))
                phone.waitingItems += 1
                return true
            }
            if isWanted { announce() }
        case .measure, .measureEnd, .measureFailed:
            phone.ranging?.receive(frame)
        default:
            break
        }
    }

    /// The connection ended, from the other side or by itself.
    private func lost(_ phone: Phone) {
        let count = lock.withLock { remove(phone) }
        end(phone)
        for _ in 0..<count { announce() }
    }

    /// The next thing for the script's functions to hear about.
    private func next() -> Answer {
        while true {
            var news: News?
            let (item, applicant): (Item?, Applicant?) = lock.withLock {
                guard !items.isEmpty else { return (nil, nil) }
                let item = items.removeFirst()
                if case .allow(let number) = item { return (item, applicants[number]) }
                if case .message(let phone, _, _) = item { phone.waitingItems -= 1 }
                if case .moved(let phone) = item {
                    news = phone.news
                    phone.news = nil
                }
                return (item, nil)
            }
            func about(_ phone: Phone, _ kind: String) -> [String: Any] {
                var value = phone.description
                value["kind"] = kind
                value["room"] = phone.room
                return value
            }
            switch item {
            case nil:
                return Answer()
            case .allow(let number):
                guard let applicant, let room = applicant.room else { continue }
                return Answer(value: ["kind": "allow", "applicant": number, "room": room,
                                      "id": applicant.id, "name": applicant.name])
            case .joined(let phone):
                return Answer(value: about(phone, "joined"))
            case .left(let phone):
                return Answer(value: about(phone, "left"))
            case .moved(let phone):
                guard let news else { continue }
                var value = about(phone, "moved")
                value["position"] = news.position.fields
                value["reason"] = news.problem?.message
                value["code"] = news.problem?.code?.rawValue
                value["over"] = news.isOver
                value["age"] = ProcessInfo.processInfo.systemUptime - news.time
                return Answer(value: value)
            case .message(let phone, let frame, let time):
                var value = about(phone, "message")
                value["format"] = Self.format(of: frame)
                value["age"] = ProcessInfo.processInfo.systemUptime - time
                if frame.kind == .ask { value["question"] = Int(frame.number) }
                return Answer(value: value, payload: Data(frame.payload.dropFirst()))
            }
        }
    }

    /// The first byte of a message says what follows: nothing, a string's
    /// bytes or JSON.
    private static let formats = ["nil", "string", "json"]

    private static func format(of frame: NearbyFrame) -> String {
        guard let first = frame.payload.first, Int(first) < formats.count else { return "nil" }
        return formats[Int(first)]
    }

    // MARK: Requests

    func handle(_ call: String, _ request: [String: Any], payload: Data?, keepGoing: () -> Bool) throws -> Answer {
        guard NearbyChannel.isSupported else { return .failure("nearby is not available on this system", .unsupported) }
        func number(_ name: String) -> Int { Int(HostBridge.number(request[name]) ?? 0) }

        switch call {
        case "me":
            return Answer(value: ["id": try NearbyChannel.id(ofIdentity: memory.identity()),
                                  "name": try ownName(keepGoing: keepGoing)])
        case "host":
            return try host(request["name"] as? String ?? "", isScripted: request["scripted"] as? Bool ?? false,
                            keepGoing: keepGoing)
        case "close":
            closeRoom(number("room"))
            return Answer()
        case "phones":
            let room = number("room")
            let list = lock.withLock { phones.values.filter { $0.room == room } }
            return Answer(value: list.sorted { $0.number < $1.number }.map(\.description))
        case "join":
            return try join(request["name"] as? String ?? "", seconds: HostBridge.number(request["seconds"]) ?? 15,
                            listens: request["listens"] as? Bool ?? false,
                            isScripted: request["scripted"] as? Bool ?? false, keepGoing: keepGoing)
        case "decide":
            let applicant = lock.withLock { applicants[number("applicant")] }
            let verdict: Verdict = switch request["verdict"] as? String {
            case "yes": .yes
            case "ask": .ask
            default: .no
            }
            applicant?.verdict.fulfil(verdict)
            guard let outcome = applicant?.outcome else { return Answer() }
            return try joined(outcome, keepGoing: keepGoing)
        case "disconnect":
            let phone = lock.withLock { () -> Phone? in
                let phone = phones.removeValue(forKey: number("phone"))
                items.removeAll {
                    switch $0 {
                    case .message(let sender, _, _), .moved(let sender): sender === phone
                    default: false
                    }
                }
                return phone
            }
            if let phone { end(phone) }
            return Answer()
        case "send", "ask", "reply":
            var data = Data([UInt8(Self.formats.firstIndex(of: request["format"] as? String ?? "") ?? 0)])
            data.append(payload ?? Data())
            guard data.count <= NearbyChannel.largestMessage else {
                return .failure("the message is too large: at most 16 MB")
            }
            if let room = request["room"] {
                let list = lock.withLock { phones.values.filter { $0.room == Int(HostBridge.number(room) ?? 0) } }
                for phone in list { _ = try send(NearbyFrame(kind: .message, payload: data), to: phone, keepGoing) }
                return Answer(value: list.count)
            }
            guard let phone = lock.withLock({ phones[number("phone")] }) else {
                return .failure("not connected", .disconnected)
            }
            if call == "ask" {
                return try ask(data, of: phone, seconds: HostBridge.number(request["seconds"]) ?? 10, keepGoing)
            }
            let frame = call == "reply"
                ? NearbyFrame(kind: .reply, number: UInt32(truncatingIfNeeded: number("question")), payload: data)
                : NearbyFrame(kind: .message, payload: data)
            return try send(frame, to: phone, keepGoing) ? Answer(value: [:] as [String: Any]) : .failure("not connected", .disconnected)
        case "position", "watch":
            guard let phone = lock.withLock({ phones[number("phone")] }) else { return .failure(Self.notConnected) }
            let camera = request["camera"] as? Bool ?? false
            if call == "watch" {
                return try watch(phone, request["watched"] as? Bool ?? false, camera: camera, keepGoing)
            }
            return try position(of: phone, camera: camera, seconds: HostBridge.number(request["seconds"]) ?? 10, keepGoing)
        case "next":
            return next()
        default:
            return .failure("unknown nearby call '\(call)'")
        }
    }

    /// What this phone calls itself; asks the user the first time.
    private func ownName(keepGoing: () -> Bool) throws -> String {
        if let name = memory.phoneName { return name }
        guard let present else { return "iPhone" }
        let dialog = LuaDialog(kind: .prompt, title: "Name This Phone",
                               message: "Other phones see this name when their scripts connect to yours. You can change it in the editor's settings.",
                               buttons: ["Cancel", "Save"], placeholder: "Sam's iPhone")
        let response = try HostBridge.wait(keepGoing: keepGoing) { await present(dialog) }
        guard response.button == 2, let typed = response.text,
              typed.contains(where: { !$0.isWhitespace }) else { return "iPhone" }
        let name = NearbyChannel.cleanName(typed)
        memory.setPhoneName(name)
        return name
    }

    private static let deniedMessage = "this app may not use the local network; allow it in Settings, "
        + "under Privacy & Security > Local Network, then try again"

    private func host(_ name: String, isScripted: Bool, keepGoing: () -> Bool) throws -> Answer {
        guard !lock.withLock({ rooms.values.contains { $0.name == name } }) else {
            return .failure("this script already hosts '\(name)'", .busy)
        }
        let phone = try ownName(keepGoing: keepGoing)
        let number = newNumber()
        lock.withLock { rooms[number] = Room(name: name, isScripted: isScripted) }
        let ready = NearbyPromise<Void>()
        let status = NearbyLatest<LuaNearbyStatus>()
        let activity = network.advertise(room: name, phone: phone, onChange: {
            status.value = $0
            if $0 == .ready { ready.fulfil(()) }
        }, onConnection: { [weak self] connection in
            guard let self else { return connection.cancel() }
            self.arrive(connection, at: number)
        })
        lock.withLock { rooms[number]?.activity = activity }
        do {
            // The first time, this includes the user's answer to iOS.
            guard try wait(for: ready, atMost: 15, keepGoing: keepGoing) != nil else {
                closeRoom(number)
                switch status.value {
                case .denied: return .failure(Self.deniedMessage, .permissionDenied)
                case .failed(let problem): return .failure("other phones cannot find this one: \(problem)", .unavailable)
                default: return .failure("other phones cannot find this one; is Wi-Fi on?", .unavailable)
                }
            }
        } catch {
            closeRoom(number)
            throw error
        }
        return Answer(value: number)
    }

    private func closeRoom(_ number: Int) {
        let (room, guests, waiting) = lock.withLock { () -> (Room?, [Phone], [Applicant]) in
            let guests = phones.values.filter { $0.room == number }
            for phone in guests { phones[phone.number] = nil }
            items.removeAll {
                switch $0 {
                case .allow(let applicant): applicants[applicant]?.room == number
                case .joined(let phone), .left(let phone), .moved(let phone), .message(let phone, _, _): phone.room == number
                }
            }
            return (rooms.removeValue(forKey: number), guests, applicants.values.filter { $0.room == number })
        }
        room?.activity?.stop()
        for phone in guests { end(phone) }
        for applicant in waiting { applicant.verdict.fulfil(.no) }
    }

    private func join(_ name: String, seconds: TimeInterval, listens: Bool, isScripted: Bool,
                      keepGoing: () -> Bool) throws -> Answer {
        _ = try ownName(keepGoing: keepGoing)
        let services: [LuaNearbyService]
        switch try find(name, seconds: seconds, keepGoing: keepGoing) {
        case .failure(let problem): return .failure(problem)
        case .success(let found): services = found
        }

        let outcome = NearbyPromise<Result<Phone, LuaServiceError>>()
        let verdict = NearbyPromise<Verdict>()
        /// Says that the script has to decide about the phone.
        let applicant = NearbyPromise<Int?>()
        start { [weak self] in
            guard let self else { return }
            do {
                let channel = try await self.connect(to: services, room: name)
                try await self.admit(channel, room: name, isHost: false) {
                    guard isScripted else { return self.remembered(channel.peerID) }
                    let number = self.newNumber()
                    self.lock.withLock {
                        self.applicants[number] = Applicant(room: nil, id: channel.peerID, name: channel.peerName,
                                                            verdict: verdict, outcome: outcome)
                    }
                    applicant.fulfil(number)
                    return await self.answer(to: verdict)
                }
                if !isScripted { self.memory.allow(channel.peerID, name: channel.peerName, in: self.script) }
                let phone = self.makePhone(room: nil, channel: channel, listens: listens)
                self.lock.withLock { self.phones[phone.number] = phone }
                if Task.isCancelled {  // the script ended meanwhile
                    self.lock.withLock { self.phones[phone.number] = nil }
                    channel.close()
                } else {
                    self.listen(to: phone)
                }
                outcome.fulfil(.success(phone))
            } catch NearbyError.notItself {
                outcome.fulfil(.failure(LuaServiceError("'\(name)' is hosted by this phone itself", .failed)))
            } catch let error as LuaServiceError {
                outcome.fulfil(.failure(error))
            } catch {
                outcome.fulfil(.failure(LuaServiceError("the phone that hosts '\(name)' could not be reached", .connectionFailed)))
            }
            applicant.fulfil(nil)
        }
        if isScripted, let number = try wait(for: applicant, keepGoing: keepGoing) ?? nil,
           let applicant = lock.withLock({ applicants[number] }) {
            return Answer(value: ["applicant": number, "id": applicant.id, "name": applicant.name])
        }
        return try joined(outcome, keepGoing: keepGoing)
    }

    private func joined(_ outcome: NearbyPromise<Result<Phone, LuaServiceError>>,
                        keepGoing: () -> Bool) throws -> Answer {
        let result = try wait(for: outcome, keepGoing: keepGoing)
        lock.withLock { applicants = applicants.filter { $0.value.outcome !== outcome } }
        switch result {
        case .success(let phone)?: return Answer(value: phone.description)
        case .failure(let problem)?: return .failure(problem)
        case nil: return .failure("no answer", .timeout)
        }
    }

    /// Finds the phone that hosts `name`; if there are several, the one the
    /// user chooses. A phone can be there twice, once as a leftover.
    private func find(_ name: String, seconds: TimeInterval,
                      keepGoing: () -> Bool) throws -> Result<[LuaNearbyService], LuaServiceError> {
        let found = NearbyPromise<Void>()
        let services = NearbyLatest<[LuaNearbyService]>()
        let status = NearbyLatest<LuaNearbyStatus>()
        let own = Set(lock.withLock { rooms.values.compactMap { $0.activity?.key } })
        let activity = network.browse(onChange: { status.value = $0 }, onFound: { list in
            let list = list.filter { $0.room == name && !own.contains($0.key) }
            services.value = list
            if !list.isEmpty { found.fulfil(()) }
        })
        // Looking for phones slows the connection down, so it ends first.
        defer { activity.stop() }
        guard try wait(for: found, atMost: seconds, keepGoing: keepGoing) != nil else {
            if status.value == .denied { return .failure(LuaServiceError(Self.deniedMessage, .permissionDenied)) }
            return .failure(LuaServiceError("no phone nearby hosts '\(name)'", .notFound))
        }
        // Others may show up just after the first.
        _ = try wait(for: NearbyPromise<Void>(), atMost: 0.5, keepGoing: keepGoing)
        activity.stop()
        let all = services.value ?? []
        let names = Array(Set(all.map(\.phone))).sorted()
        guard names.count > 1, let present else {
            return all.isEmpty ? .failure(LuaServiceError("no phone nearby hosts '\(name)'", .notFound)) : .success(all)
        }
        let dialog = LuaDialog(kind: .confirm, title: "Which Phone?",
                               message: "More than one phone nearby hosts “\(name)”.", buttons: ["Cancel"] + names)
        let button = try HostBridge.wait(keepGoing: keepGoing) { await present(dialog) }.button
        guard button >= 2, button <= names.count + 1 else { return .failure(LuaServiceError("cancelled")) }
        return .success(all.filter { $0.phone == names[button - 2] })
    }

    private func connect(to services: [LuaNearbyService], room: String) async throws -> NearbyChannel {
        var problem: Error = NearbyError.closed
        for service in services {
            do {
                return try await open(try await network.connect(to: service), as: .joins, room: room)
            } catch {
                problem = error
            }
            try Task.checkCancellation()
        }
        throw problem
    }

    /// Returns whether the phone is still connected.
    private func send(_ frame: NearbyFrame, to phone: Phone, _ keepGoing: () -> Bool) throws -> Bool {
        // Not faster than the connection can take.
        let deadline = Date().addingTimeInterval(15)
        while phone.channel.isCongested, lock.withLock({ phones[phone.number] != nil }) {
            guard keepGoing() else { throw Stopped() }
            guard Date() < deadline else {
                phone.channel.cancel()
                return false
            }
            Thread.sleep(forTimeInterval: 0.01)
        }
        return phone.channel.send(frame)
    }

    private func ask(_ data: Data, of phone: Phone, seconds: TimeInterval, _ keepGoing: () -> Bool) throws -> Answer {
        let answer = NearbyPromise<NearbyFrame?>()
        let number = UInt32(truncatingIfNeeded: newNumber())
        lock.withLock { phone.questions[number] = answer }
        defer { _ = lock.withLock { phone.questions.removeValue(forKey: number) } }
        guard try send(NearbyFrame(kind: .ask, number: number, payload: data), to: phone, keepGoing),
              // The connection may have ended before the question was noted.
              lock.withLock({ phones[phone.number] != nil }) || answer.isFulfilled else {
            return .failure("not connected", .disconnected)
        }
        guard let reply = try wait(for: answer, atMost: seconds, keepGoing: keepGoing) else {
            return .failure("no answer from \(phone.channel.peerName)", .timeout)
        }
        guard let reply else { return .failure("not connected", .disconnected) }
        return Answer(value: ["format": Self.format(of: reply)], payload: Data(reply.payload.dropFirst()))
    }

    // MARK: Where the phones are

    private func makePhone(room: Int?, channel: NearbyChannel, listens: Bool) -> Phone {
        let phone = Phone(number: newNumber(), room: room, channel: channel, listens: listens)
        if let ranger, ranger.isSupported, channel.peerRanges {
            phone.ranging = NearbyRanging(ranger: ranger, peerName: channel.peerName, send: { channel.send($0) },
                                          report: { [weak self, weak phone] report in
                if let phone { self?.hear(report, about: phone) }
            })
        }
        return phone
    }

    /// Keeps the latest about a watched phone for the script's functions.
    /// Returns whether they have to be told that there is something. With
    /// the lock.
    private func tell(_ news: News, about phone: Phone) -> Bool {
        let isFirst = phone.news == nil
        phone.news = news
        if isFirst { items.append(.moved(phone)) }
        return isFirst
    }

    private func hear(_ report: NearbyRanging.Report, about phone: Phone) {
        let (isNew, readers) = lock.withLock { () -> (Bool, [NearbyPromise<Result<LuaNearbyPosition, LuaServiceError>>]) in
            guard phones[phone.number] != nil else { return (false, []) }
            var news = News()
            phone.latest = nil
            switch report {
            case .moved(let position):
                news.position = position
                phone.latest = (position, news.time)
                phone.isLost = false
            case .lost:
                // The script hears of it once, and who waits goes on waiting.
                guard !phone.isLost else { return (false, []) }
                phone.isLost = true
                news.problem = LuaServiceError("\(phone.channel.peerName) is out of reach", .unavailable)
                return (phone.isWatched && tell(news, about: phone), [])
            case .failed(let error):
                (news.problem, news.isOver) = (error, true)
            }
            let isNew = phone.isWatched && tell(news, about: phone)
            if case .failed = report {
                // It does not go on, until the script asks again.
                phone.isWatched = false
                phone.lingering = nil
            }
            defer { phone.readers = [:] }
            return (isNew, phone.readers.values.map(\.promise))
        }
        if isNew { announce() }
        for reader in readers {
            switch report {
            case .moved(let position): reader.fulfil(.success(position))
            case .failed(let error): reader.fulfil(.failure(error))
            case .lost: break
            }
        }
    }

    /// Tells the measuring side what the script wants now. With the lock, so
    /// that the last to change it is the last to tell.
    private func updateRanging(of phone: Phone) {
        phone.ranging?.want(phone.wantsPosition, camera: phone.usesCamera)
    }

    /// Whether the position of a phone can be measured; the reason if not.
    private func checkRanging(of phone: Phone, camera: Bool, _ keepGoing: () -> Bool) throws -> LuaServiceError? {
        guard let ranger, ranger.isSupported else {
            return LuaServiceError("this device cannot measure distances: it has no Ultra Wideband chip "
                                   + "(iPhone 11 or later has one, except some such as the SE)", .unsupported)
        }
        guard phone.ranging != nil else {
            return LuaServiceError("\(phone.channel.peerName) cannot measure distances, or has an older version of this app",
                                   .unsupported)
        }
        guard camera else { return nil }
        guard !lock.withLock({ phones.values.contains { $0 !== phone && $0.usesCamera } }) else {
            return LuaServiceError("the camera helps with one phone at a time", .busy)
        }
        do {
            try HostBridge.wait(keepGoing: keepGoing) { try await ranger.prepare(camera: true) }
            return nil
        } catch let error as Stopped {
            throw error
        } catch {
            return LuaServiceError(error)
        }
    }

    private func watch(_ phone: Phone, _ isWatched: Bool, camera: Bool, _ keepGoing: () -> Bool) throws -> Answer {
        if isWatched, let problem = try checkRanging(of: phone, camera: camera, keepGoing) { return .failure(problem) }
        let isConnected = lock.withLock {
            guard phones[phone.number] != nil else { return false }
            if isWatched, !phone.isWatched { phone.isLost = false }
            phone.isWatched = isWatched
            phone.watchUsesCamera = camera
            if !isWatched {
                phone.news = nil
                items.removeAll { if case .moved(let other) = $0 { other === phone } else { false } }
            }
            updateRanging(of: phone)
            return true
        }
        return isConnected || !isWatched ? Answer() : .failure(Self.notConnected)
    }

    private func position(of phone: Phone, camera: Bool, seconds: TimeInterval, _ keepGoing: () -> Bool) throws -> Answer {
        if let problem = try checkRanging(of: phone, camera: camera, keepGoing) { return .failure(problem) }
        let promise = NearbyPromise<Result<LuaNearbyPosition, LuaServiceError>>()
        let number = newNumber()
        let isConnected = lock.withLock {
            guard phones[phone.number] != nil else { return false }
            phone.readers[number] = (promise, camera)
            if let latest = phone.latest, ProcessInfo.processInfo.systemUptime - latest.time < 0.5 {
                promise.fulfil(.success(latest.position))
            }
            updateRanging(of: phone)
            return true
        }
        guard isConnected else { return .failure(Self.notConnected) }
        defer {
            lock.withLock {
                phone.readers[number] = nil
                if case .success = promise.current, phones[phone.number] != nil { phone.lingering = (number, camera) }
                updateRanging(of: phone)
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + Self.lingering) { [weak self, weak phone] in
                guard let self, let phone else { return }
                self.lock.withLock {
                    guard phone.lingering?.number == number else { return }
                    phone.lingering = nil
                    self.updateRanging(of: phone)
                }
            }
        }
        switch try wait(for: promise, atMost: seconds, keepGoing: keepGoing) {
        case .success(let position): return Answer(value: position.fields)
        case .failure(let error): return .failure(error)
        case nil: return .failure("\(phone.channel.peerName) was not found; move the phones closer together", .timeout)
        }
    }
}

// MARK: - The questions while connecting

/// The dialogs about one phone that wants to connect: this phone's question,
/// or the code for the other phone's question.
private final class Admission: @unchecked Sendable {
    private let present: (@Sendable (LuaDialog) async -> LuaDialogResponse)?
    private let code: LuaDialog
    private let lock = NSLock()
    private var peerIsAsking = false
    private var hasAccepted = false
    private var isFinished = false
    private var isRefusedHere = false
    private var codeTask: Task<Void, Never>?

    init(present: (@Sendable (LuaDialog) async -> LuaDialogResponse)?, code: LuaDialog) {
        self.present = present
        self.code = code
    }

    func ask(_ question: LuaDialog) async -> Bool {
        guard let present else { return false }
        return await present(question).button == 2
    }

    func peerAsks() {
        lock.withLock { peerIsAsking = true }
        showCode()
    }

    /// This phone let the other in without a question.
    func accepted() {
        lock.withLock { hasAccepted = true }
        showCode()
    }

    /// This phone's user or script said no.
    func refused() { lock.withLock { isRefusedHere = true } }
    var wasRefusedHere: Bool { lock.withLock { isRefusedHere } }

    /// Shows the code when only the other phone asks: its user has to
    /// compare it.
    private func showCode() {
        lock.withLock {
            guard peerIsAsking, hasAccepted, !isFinished, codeTask == nil, let present else { return }
            codeTask = Task { [code] in _ = await present(code) }
        }
    }

    func finish() {
        let task = lock.withLock {
            isFinished = true
            return codeTask
        }
        task?.cancel()
    }
}

// MARK: - Helpers

extension LuaNearbyConnection {
    /// Ends the connection once a last message has had time to go out.
    fileprivate func cancelSoon() {
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { self.cancel() }
    }
}

/// A value that comes later, once. Tasks and threads can wait for it.
final class NearbyPromise<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private let arrived = DispatchSemaphore(value: 0)
    private var stored: Value?
    private var waiters: [CheckedContinuation<Value, Never>] = []

    /// Only the first value counts.
    func fulfil(_ value: Value) {
        let waiters = lock.withLock { () -> [CheckedContinuation<Value, Never>] in
            guard stored == nil else { return [] }
            stored = .some(value)
            defer { self.waiters = [] }
            return self.waiters
        }
        for waiter in waiters { waiter.resume(returning: value) }
        arrived.signal()
    }

    var current: Value? { lock.withLock { stored } }
    var isFulfilled: Bool { current != nil }

    var value: Value {
        get async {
            await withCheckedContinuation { continuation in
                let value = lock.withLock { () -> Value? in
                    if stored == nil { waiters.append(continuation) }
                    return stored
                }
                if let value { continuation.resume(returning: value) }
            }
        }
    }

    func wait(atMost seconds: TimeInterval) { _ = arrived.wait(timeout: .now() + seconds) }
}

/// The latest value from another thread.
final class NearbyLatest<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value?
    var value: Value? {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}
