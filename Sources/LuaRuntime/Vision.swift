import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(CoreVideo)
import CoreVideo
#endif

// The `vision` library: what is in a picture, from a file or the camera, and
// triggers for things that come into the camera's view. What Apple's Vision
// framework finds comes from `LuaSystemVision`; the rest is here, so that it
// can be tested without a phone.

/// What to look for in a picture. The names are those of the library's
/// functions.
public enum LuaSight: String, Sendable, CaseIterable {
    /// Lines of text.
    case text
    /// What the picture as a whole shows.
    case classify
    case faces
    /// Cats and dogs.
    case animals
    case bodies
    case hands
}

/// A picture to look at, the right way up unless it says otherwise.
public enum LuaPicture: @unchecked Sendable {
    /// An image file.
    case file(URL)
    /// The contents of an image file.
    case data(Data)
    #if canImport(CoreGraphics)
    case image(CGImage)
    #endif
    #if canImport(CoreVideo)
    /// A picture from the camera, which must be turned clockwise by these
    /// degrees, a multiple of 90, to be upright.
    case pixels(CVPixelBuffer, rotation: Int)
    #endif
}

public struct LuaSightOptions: Sendable, Hashable {
    /// The languages of the text, such as `fr`, the likeliest first; none to
    /// find out by itself.
    public var languages: [String]
    /// Reads text quickly rather than well.
    public var isFast: Bool

    public init(languages: [String] = [], isFast: Bool = false) {
        self.languages = languages
        self.isFast = isFast
    }
}

/// A part of a picture, in fractions of it from the top left.
public struct LuaPictureBox: Sendable, Equatable {
    public var left: Double
    public var top: Double
    public var width: Double
    public var height: Double

    public init(left: Double, top: Double, width: Double, height: Double) {
        self.left = left
        self.top = top
        self.width = width
        self.height = height
    }

    /// The smallest box around some points; `nil` when there are none.
    public init?(around points: some Collection<LuaPicturePoint>) {
        guard let first = points.first else { return nil }
        var low = first, high = first
        for point in points {
            low = LuaPicturePoint(x: min(low.x, point.x), y: min(low.y, point.y))
            high = LuaPicturePoint(x: max(high.x, point.x), y: max(high.y, point.y))
        }
        self.init(left: low.x, top: low.y, width: high.x - low.x, height: high.y - low.y)
    }

    var x: Double { left + width / 2 }
    var y: Double { top + height / 2 }
    var corners: [LuaPicturePoint] {
        [LuaPicturePoint(x: left, y: top), LuaPicturePoint(x: left + width, y: top + height)]
    }
}

/// One thing that was found in a picture.
public struct LuaSeen: Sendable, Equatable {
    /// How the head is held, in degrees; 0 when it looks straight at the
    /// camera. Positive: the picture of it turned clockwise (roll), turned to
    /// its own right (yaw), looking up (pitch).
    public struct Head: Sendable, Equatable {
        public var roll: Double
        public var yaw: Double
        public var pitch: Double

        public init(roll: Double, yaw: Double, pitch: Double) {
            self.roll = roll
            self.yaw = yaw
            self.pitch = pitch
        }
    }

    /// From 0 to 1.
    public var confidence: Double
    /// `nil` for what the whole picture shows.
    public var box: LuaPictureBox?
    /// For a line of text.
    public var text: String?
    /// What it is, such as `cat`.
    public var name: String?
    /// The joints of a body or a hand by name, those that can be seen; the
    /// `nose` and `mouth` of a face.
    public var points: [String: LuaPicturePoint]
    /// A face's, from left to right in the picture.
    public var eyes: [LuaPicturePoint]
    public var head: Head?
    /// `left` or `right`: which hand it is.
    public var side: String?
    /// How many fingers of a hand are stretched out, the thumb included.
    public var fingers: Int?

    public init(confidence: Double, box: LuaPictureBox? = nil, text: String? = nil, name: String? = nil,
                points: [String: LuaPicturePoint] = [:], eyes: [LuaPicturePoint] = [], head: Head? = nil,
                side: String? = nil, fingers: Int? = nil) {
        self.confidence = confidence
        self.box = box
        self.text = text
        self.name = name
        self.points = points
        self.eyes = eyes
        self.head = head
        self.side = side
        self.fingers = fingers
    }
}

/// Finds things in pictures.
public protocol LuaPictureReader: Sendable {
    /// What it finds, the likeliest or topmost first. Throws when the
    /// picture cannot be read.
    func look(for sight: LuaSight, in picture: LuaPicture, options: LuaSightOptions) async throws -> [LuaSeen]
    /// The names that `classify` can give.
    func names() async throws -> [String]
    /// The languages that text can be read in, such as `fr-FR`.
    func languages() async throws -> [String]
}

/// The joints of a hand, and what they say about it.
public enum LuaHand {
    /// From the wrist outwards, each with four joints: `index_base`,
    /// `index_lower`, `index_upper` and `index_tip`.
    public static let fingers = ["thumb", "index", "middle", "ring", "little"]

    /// How many fingers are stretched out; `nil` when too little of the hand
    /// can be seen. `aspect` is the picture's width divided by its height.
    public static func stretchedFingers(_ joints: [String: LuaPicturePoint], aspect: Double) -> Int? {
        func distance(_ a: String, _ b: String) -> Double? {
            guard let a = joints[a], let b = joints[b] else { return nil }
            return ((a.x - b.x) * (a.x - b.x) * aspect * aspect + (a.y - b.y) * (a.y - b.y)).squareRoot()
        }
        guard joints["wrist"] != nil else { return nil }
        var count = 0, seen = 0
        for finger in fingers.dropFirst() {
            guard let knuckle = distance("\(finger)_lower", "wrist") else { continue }
            seen += 1
            // A bent finger's tip comes back towards the wrist. One that
            // cannot be seen is behind the hand.
            if let tip = distance("\(finger)_tip", "wrist"), tip > knuckle * 1.1 { count += 1 }
        }
        guard seen >= 3 else { return nil }
        // A folded thumb lies across the palm, towards the little finger.
        if let tip = distance("thumb_tip", "little_base"), let joint = distance("thumb_upper", "little_base"),
           tip > joint * 1.1 {
            count += 1
        }
        return count
    }
}

/// Decides when something that comes and goes is there anew.
struct SightTracker {
    /// It counts as new after this long out of view.
    var gap: TimeInterval
    private var isInView = false
    private var lastSeen: TimeInterval?

    /// `lastSeen`: when it was last there before, if it was.
    init(gap: TimeInterval, lastSeen: TimeInterval? = nil) {
        self.gap = gap
        self.lastSeen = lastSeen
    }

    /// Returns whether it has come into view. Looking may take longer than
    /// the gap, so what was there at the last look is never new.
    mutating func update(_ isThere: Bool, at time: TimeInterval) -> Bool {
        defer { isInView = isThere }
        guard isThere else { return false }
        let isNew = !isInView && (lastSeen.map { time - $0 >= gap } ?? true)
        lastSeen = time
        return isNew
    }
}

/// What the `vision` library of one run needs; part of a `LuaSensing`.
final class VisionService: @unchecked Sendable {
    /// What a trigger wants to see.
    private struct Wanted: Hashable {
        var sight: LuaSight
        var options: LuaSightOptions
        var text: String?
        var name: String?
        var side: String?
        var fingers: Int?
        var count = 1
        var confidence = 0.0
        var area = LuaCameraArea.all
    }

    private enum Kind {
        case trigger(Wanted, SightTracker)
        /// `wait_for`, whose trackers outlive it, in `waited`.
        case wait(Wanted, gap: TimeInterval)
        /// Everything found, at each look.
        case readings(LuaSight, LuaSightOptions, confidence: Double, rate: Double)

        var look: Look {
            switch self {
            case .trigger(let wanted, _), .wait(let wanted, _): return Look(sight: wanted.sight, options: wanted.options)
            case .readings(let sight, let options, _, _): return Look(sight: sight, options: options)
            }
        }

        var rate: Double {
            if case .readings(_, _, _, let rate) = self { return rate }
            return VisionService.triggerRate
        }
    }

    private struct Listener {
        var kind: Kind
        /// Keeps the camera on.
        var cameraUser: Int
        var deliver: (Any) -> Void
        var lastTime = -Double.infinity
    }

    /// Several listeners can share one.
    private struct Look: Hashable {
        var sight: LuaSight
        var options: LuaSightOptions
    }

    private let reader: any LuaPictureReader
    private let camera: CameraService?
    private let started: TimeInterval
    /// Sends a reading or an event for a listener.
    private let send: @Sendable (Int, _ isReading: Bool, Any) -> Void

    /// Guards the rest. Never held while calling out.
    private let lock = NSLock()
    private var listeners: [Int: Listener] = [:]
    /// What `wait_for` has returned and may still be in view, so that a
    /// script that waits in a loop gets it once.
    private var waited: [Wanted: SightTracker] = [:]
    private var isLooking = false
    private var nextWaiter = -1
    /// Counts `stop`s, so that what was starting then does not go on.
    private var generation = 0

    /// Looks a second for triggers. More would only warm the phone.
    private static let triggerRate = 4.0
    static let standardGap = 2.0

    init(reader: any LuaPictureReader, camera: CameraService?, started: TimeInterval,
         send: @escaping @Sendable (Int, _ isReading: Bool, Any) -> Void) {
        self.reader = reader
        self.camera = camera
        self.started = started
        self.send = send
    }

    var isListening: Bool { lock.withLock { listeners.keys.contains { $0 > 0 } } }

    /// Stops everything: the script has ended.
    func stop() {
        let users = lock.withLock {
            generation += 1
            waited = [:]
            defer { listeners = [:] }
            return listeners.values.map(\.cameraUser)
        }
        for user in users { camera?.closePreview(user) }
    }

    // MARK: Requests

    func handle(_ call: String, _ request: [String: Any], payload: Data?, isOnScreen: Bool,
                keepGoing: () -> Bool) throws -> Answer {
        let reader = reader
        func number(_ name: String) -> Double? { HostBridge.number(request[name]) }
        let id = Int(number("id") ?? 0)
        let options = LuaSightOptions(languages: request["languages"] as? [String] ?? [],
                                      isFast: request["fast"] as? Bool ?? false)

        switch call {
        case "look":
            let sight = try Self.sight(request)
            var picture: LuaPicture?
            if let path = request["path"] as? String {
                guard FileManager.default.fileExists(atPath: path) else {
                    return .failure("\(request["name"] as? String ?? path): no such file", .notFound)
                }
                picture = .file(URL(fileURLWithPath: path))
            } else if request["has_image"] as? Bool == true {
                picture = .data(payload ?? Data())
            }
            let given = picture
            let camera = given == nil ? try self.requireCamera() : nil
            let seen = try HostBridge.wait(keepGoing: keepGoing) {
                if let given { return try await reader.look(for: sight, in: given, options: options) }
                let camera = camera!
                let user = try await camera.openPreview()
                defer { camera.closePreview(user) }
                return try await reader.look(for: sight, in: try await camera.nextPicture(settled: true),
                                             options: options)
            }
            let lowest = Self.confidence(request, sight)
            return Answer(value: seen.filter { $0.confidence >= lowest }.map { Self.fields($0, sight) })
        case "names":
            return Answer(value: try HostBridge.wait(keepGoing: keepGoing) { try await reader.names() })
        case "languages":
            return Answer(value: try HostBridge.wait(keepGoing: keepGoing) { try await reader.languages() })
        case "watch":
            guard isOnScreen else { return .failure("vision.watch only works in a script on screen", .unavailable) }
            let sight = try Self.sight(request)
            let send = send
            try add(id, .readings(sight, options, confidence: Self.confidence(request, sight),
                                  rate: number("rate") ?? 10),
                    keepGoing: keepGoing) { send(id, true, $0) }
            return Answer()
        case "on":
            guard isOnScreen else { return .failure("vision.on only works in a script on screen", .unavailable) }
            let wanted = try wanted(request, options, keepGoing: keepGoing)
            let send = send
            try add(id, .trigger(wanted, SightTracker(gap: number("gap") ?? Self.standardGap)),
                    keepGoing: keepGoing) { send(id, false, $0) }
            return Answer()
        case "wait":
            let wanted = try wanted(request, options, keepGoing: keepGoing)
            let inbox = Inbox { !$0.isEmpty }
            let waiter = lock.withLock {
                nextWaiter -= 1
                return nextWaiter
            }
            defer { remove(waiter) }
            try add(waiter, .wait(wanted, gap: number("gap") ?? Self.standardGap), keepGoing: keepGoing) {
                if let event = $0 as? [String: Any] { inbox.add(event) }
            }
            try inbox.wait(atMost: number("timeout"), keepGoing: keepGoing)
            return Answer(value: inbox.all.first)
        case "stop":
            remove(id)
            return Answer()
        default:
            return .failure("unknown vision call '\(call)'")
        }
    }

    private static func sight(_ request: [String: Any]) throws -> LuaSight {
        let name = request["sight"] as? String ?? ""
        guard let sight = LuaSight(rawValue: name) else { throw LuaServiceError("vision cannot look for '\(name)'") }
        return sight
    }

    /// The lowest to report. `classify` has an opinion on everything.
    private static func confidence(_ request: [String: Any], _ sight: LuaSight) -> Double {
        HostBridge.number(request["confidence"]) ?? (sight == .classify ? 0.3 : 0)
    }

    private func requireCamera() throws -> CameraService {
        guard let camera else { throw LuaServiceError("the camera is not available here; give a picture", .unavailable) }
        return camera
    }

    private func wanted(_ request: [String: Any], _ options: LuaSightOptions, keepGoing: () -> Bool) throws -> Wanted {
        let sights: [String: LuaSight] = ["text": .text, "object": .classify, "face": .faces, "animal": .animals,
                                          "body": .bodies, "hand": .hands]
        let trigger = request["trigger"] as? String ?? ""
        guard let sight = sights[trigger] else { throw LuaServiceError("there is no vision trigger '\(trigger)'") }
        var wanted = Wanted(sight: sight, options: options)
        wanted.text = request["text"] as? String
        wanted.side = request["side"] as? String
        wanted.fingers = HostBridge.number(request["fingers"]).map { Int($0) }
        wanted.count = HostBridge.number(request["count"]).map { Int($0) } ?? 1
        wanted.area = LuaCameraArea(request["area"])
        wanted.name = (request["name"] as? String).map(Self.plainName)
        if sight == .classify, let name = wanted.name {
            wanted.confidence = HostBridge.number(request["confidence"]) ?? 0.5
            let reader = reader
            let names = try HostBridge.wait(keepGoing: keepGoing) { try await reader.names() }
            guard names.contains(name) else {
                throw LuaServiceError("there is no object '\(name)'; vision.names lists those there are")
            }
        }
        return wanted
    }

    static func plainName(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: "_", with: " ")
    }

    // MARK: Looking

    private func add(_ id: Int, _ kind: Kind, keepGoing: () -> Bool, deliver: @escaping (Any) -> Void) throws {
        let camera = try requireCamera(), reader = reader
        let look = kind.look
        let generation = lock.withLock { self.generation }
        let box = Delivery(deliver)
        let start = Starting(kind)
        try HostBridge.wait(keepGoing: keepGoing) { [weak self] in
            let user = try await camera.openPreview()
            do {
                // A first look, so that what goes wrong shows at the line
                // of the script, and the phone has loaded what it needs.
                let picture = try await camera.nextPicture(settled: false)
                _ = try await reader.look(for: look.sight, in: picture, options: look.options)
                guard let self, self.start(id, start.kind, user, box, generation) else { throw Stopped() }
            } catch {
                camera.closePreview(user)
                throw error
            }
        }
    }

    /// Carry what is not `Sendable` to where the camera is started.
    private struct Delivery: @unchecked Sendable {
        let deliver: (Any) -> Void
        init(_ deliver: @escaping (Any) -> Void) { self.deliver = deliver }
    }
    private struct Starting: @unchecked Sendable {
        let kind: Kind
        init(_ kind: Kind) { self.kind = kind }
    }

    /// Returns false when the script has ended in the meantime.
    private func start(_ id: Int, _ kind: Kind, _ user: Int, _ delivery: Delivery, _ generation: Int) -> Bool {
        lock.withLock {
            guard self.generation == generation else { return false }
            listeners[id] = Listener(kind: kind, cameraUser: user, deliver: delivery.deliver)
            if !isLooking {
                isLooking = true
                Task { await self.keepLooking() }
            }
            return true
        }
    }

    private func remove(_ id: Int) {
        if let listener = lock.withLock({ listeners.removeValue(forKey: id) }) {
            camera?.closePreview(listener.cameraUser)
        }
    }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Looks at one picture after another for as long as there are listeners.
    private func keepLooking() async {
        while true {
            let begun = Self.now
            let rate: Double? = lock.withLock {
                let rate = listeners.values.map(\.kind.rate).max()
                if rate == nil { isLooking = false }
                return rate
            }
            guard let rate, let camera else { return }
            var pause = 1 / rate
            do {
                let picture = try await camera.nextPicture(settled: false)
                let time = Self.now
                for look in looksDue(at: time) {
                    receive(try await reader.look(for: look.sight, in: picture, options: look.options), look, at: time)
                }
            } catch {
                // Such as when iOS has taken the camera away for a moment.
                pause = max(pause, 0.5)
            }
            let left = begun + pause - Self.now
            // Always a little, so that other work gets its turn.
            try? await Task.sleep(nanoseconds: UInt64(max(left, 0.005) * 1_000_000_000))
        }
    }

    private static func isDue(_ listener: Listener, at time: TimeInterval) -> Bool {
        time - listener.lastTime >= 0.8 / listener.kind.rate
    }

    private func looksDue(at time: TimeInterval) -> [Look] {
        lock.withLock {
            Array(Set(listeners.values.filter { Self.isDue($0, at: time) }.map(\.kind.look)))
        }
    }

    private func receive(_ seen: [LuaSeen], _ look: Look, at time: TimeInterval) {
        var deliveries: [() -> Void] = []
        let shownTime = Self.rounded(time - started)
        lock.withLock {
            for (id, var listener) in listeners where listener.kind.look == look && Self.isDue(listener, at: time) {
                listener.lastTime = time
                let deliver = listener.deliver
                var value: Any?
                switch listener.kind {
                case .readings(let sight, _, let confidence, _):
                    value = seen.filter { $0.confidence >= confidence }.map { Self.fields($0, sight) }
                case .trigger(let wanted, var tracker):
                    let event = Self.event(seen, wanted, time: shownTime)
                    if tracker.update(event != nil, at: time) { value = event }
                    listener.kind = .trigger(wanted, tracker)
                case .wait(let wanted, let gap):
                    let event = Self.event(seen, wanted, time: shownTime)
                    var tracker = waited[wanted] ?? SightTracker(gap: gap)
                    tracker.gap = gap
                    if tracker.update(event != nil, at: time) { value = event }
                    waited[wanted] = tracker
                }
                listeners[id] = listener
                if let value { deliveries.append { deliver(value) } }
            }
        }
        deliveries.forEach { $0() }
    }

    // MARK: Results

    /// What to tell the script, if what it wants is there.
    private static func event(_ seen: [LuaSeen], _ wanted: Wanted, time: Double) -> [String: Any]? {
        var found = seen.filter { one in
            one.confidence >= wanted.confidence
                && (one.box.map { wanted.area.contains($0.x, $0.y) } ?? true)
                && (wanted.name == nil || one.name == wanted.name)
                && (wanted.side == nil || one.side == wanted.side)
                && (wanted.fingers == nil || one.fingers == wanted.fingers)
                && (wanted.text.map { contains(one.text ?? "", $0) } ?? true)
        }
        guard found.count >= wanted.count, !found.isEmpty else { return nil }
        var event: [String: Any]
        if wanted.sight == .text, wanted.text == nil {
            // Everything that can be read, as one.
            let all = LuaSeen(confidence: found.map(\.confidence).min() ?? 0,
                              box: LuaPictureBox(around: found.compactMap(\.box).flatMap(\.corners)),
                              text: found.compactMap(\.text).joined(separator: "\n"))
            event = fields(all, .text)
        } else {
            // The nearest, which is the largest.
            func size(_ one: LuaSeen) -> Double { one.box.map { $0.width * $0.height } ?? 0 }
            found.sort { size($0) > size($1) }
            event = fields(found[0], wanted.sight)
            event["count"] = Double(found.count)
        }
        event["time"] = time
        return event
    }

    /// Text is seldom read with the right capitals, accents and spaces.
    static func contains(_ text: String, _ part: String) -> Bool {
        func plain(_ text: String) -> String {
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        return plain(text).contains(plain(part))
    }

    private static func fields(_ seen: LuaSeen, _ sight: LuaSight) -> [String: Any] {
        func place(_ point: LuaPicturePoint) -> [String: Any] { ["x": rounded(point.x), "y": rounded(point.y)] }
        var fields: [String: Any] = ["confidence": rounded(seen.confidence)]
        if let box = seen.box {
            fields["x"] = rounded(box.x)
            fields["y"] = rounded(box.y)
            fields["box"] = ["x": rounded(box.left), "y": rounded(box.top),
                             "width": rounded(box.width), "height": rounded(box.height)]
        }
        fields["text"] = seen.text
        fields["name"] = seen.name
        fields["side"] = seen.side
        if let fingers = seen.fingers { fields["fingers"] = Double(fingers) }
        let points = seen.points.mapValues(place)
        switch sight {
        case .bodies, .hands:
            fields["joints"] = points
        case .faces:
            fields["eyes"] = seen.eyes.map(place)
            fields.merge(points) { old, _ in old }
            if let head = seen.head {
                fields["roll"] = rounded(head.roll)
                fields["yaw"] = rounded(head.yaw)
                fields["pitch"] = rounded(head.pitch)
            }
        case .text, .classify, .animals:
            break
        }
        return fields
    }

    private static func rounded(_ value: Double) -> Double {
        value.isFinite ? (value * 10_000).rounded() / 10_000 : 0
    }
}
