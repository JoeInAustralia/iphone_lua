import Foundation

// What `sensors` knows apart from the motion sensors: the compass, the air
// pressure, the battery, what is close to the screen, what the person does
// and how they move their head. The app gives a `LuaSurroundingsSource`
// that asks iOS for these.

public enum LuaSurroundingsSensor: String, Sendable, CaseIterable {
    case compass, pressure, battery, proximity, activity
    /// The person's head, by their headphones.
    case head

    /// Whether it has something to say only when something changes.
    var isChanging: Bool {
        switch self {
        case .battery, .proximity, .activity: return true
        case .compass, .pressure, .head: return false
        }
    }

    /// Whether iOS gives it to scripts that run out of sight.
    var worksInBackground: Bool { self == .battery || self == .pressure || self == .activity }
}

public enum LuaBatteryState: String, Sendable, CaseIterable {
    case unknown, unplugged, charging, full
}

/// What the person who carries the phone does.
public enum LuaActivity: String, Sendable, CaseIterable {
    case still, walking, running, cycling, driving, unknown
}

public enum LuaActivityConfidence: String, Sendable, CaseIterable {
    case low, medium, high
}

public enum LuaSurroundingsReading: Sendable, Equatable {
    /// Where the top of the phone points, in degrees clockwise from the
    /// magnetic north and, if that is known, from the true north; and by how
    /// many degrees this may be wrong.
    case compass(magnetic: Double, north: Double?, accuracy: Double)
    /// In hectopascals.
    case pressure(Double)
    /// The level is from 0 to 100, or `nil` when unknown.
    case battery(level: Double?, state: LuaBatteryState, isLowPower: Bool)
    case proximity(isNear: Bool)
    case activity(LuaActivity, confidence: LuaActivityConfidence)
    /// In degrees: positive when looking up (pitch, -90 to 90), leaning to
    /// the right shoulder (roll), and turning to the right (yaw), which the
    /// library has start at 0.
    case head(pitch: Double, roll: Double, yaw: Double)

    var sensor: LuaSurroundingsSensor {
        switch self {
        case .compass: return .compass
        case .pressure: return .pressure
        case .battery: return .battery
        case .proximity: return .proximity
        case .activity: return .activity
        case .head: return .head
        }
    }
}

public protocol LuaSurroundingsSource: Sendable {
    func isAvailable(_ sensor: LuaSurroundingsSensor) -> Bool
    /// Asks the user for permission, if that is needed and they have not
    /// been asked. Throws an error that says what to do when the sensor may
    /// not be used.
    func authorize(_ sensor: LuaSurroundingsSensor) async throws
    /// Sends readings to `handler`, on any thread, until `stop`. The battery,
    /// the proximity and the activity are sent at once and when they
    /// change; the others go on coming, also when nothing changes.
    func start(_ sensor: LuaSurroundingsSensor, handler: @escaping @Sendable (LuaSurroundingsReading) -> Void) throws
    func stop(_ sensor: LuaSurroundingsSensor)
}

/// The triggers that these sensors notice.
enum SurroundingsTrigger: String, CaseIterable {
    case covered, uncovered
    case pluggedIn = "plugged_in"
    case unplugged
    case activity
    case nod
    case headShake = "head_shake"

    var sensor: LuaSurroundingsSensor {
        switch self {
        case .covered, .uncovered: return .proximity
        case .pluggedIn, .unplugged: return .battery
        case .activity: return .activity
        case .nod, .headShake: return .head
        }
    }
}

/// Recognizes nodding and shaking the head.
struct HeadGestureDetector {
    /// Counts how often an angle turns back.
    private struct Swings {
        /// Degrees that count as a movement.
        let least: Double
        private var direction = 0.0
        private var extreme: Double?
        private(set) var times: [TimeInterval] = []

        init(least: Double) { self.least = least }

        mutating func add(_ angle: Double, at time: TimeInterval) {
            times.removeAll { time - $0 > HeadGestureDetector.window }
            guard let last = extreme else {
                extreme = angle
                return
            }
            if direction == 0 {
                guard abs(angle - last) >= least else { return }
                direction = angle > last ? 1 : -1
            } else if (angle - last) * direction >= 0 {
                extreme = angle
                return
            } else {
                guard abs(angle - last) >= least else { return }
                direction = -direction
            }
            extreme = angle
            times.append(time)
        }

        mutating func clear() { times.removeAll() }
    }

    static let window: TimeInterval = 1.6
    /// Down, up and down again: a single look down does not count.
    private static let swingsNeeded = 3

    private var pitch = Swings(least: 7)
    private var yaw = Swings(least: 10)
    private var recent: [(time: TimeInterval, pitch: Double, yaw: Double)] = []
    private var quietUntil: TimeInterval = -.infinity

    mutating func process(pitch newPitch: Double, yaw newYaw: Double, at time: TimeInterval) -> SurroundingsTrigger? {
        // Goes on past 180 degrees.
        let turned = recent.last.map { $0.yaw + remainder(newYaw - $0.yaw, 360) } ?? newYaw
        recent.append((time, newPitch, turned))
        recent.removeAll { time - $0.time > Self.window }
        pitch.add(newPitch, at: time)
        yaw.add(turned, at: time)
        guard time >= quietUntil else {
            pitch.clear()
            yaw.clear()
            return nil
        }
        func range(_ values: [Double]) -> Double { (values.max() ?? 0) - (values.min() ?? 0) }
        let isNodding = range(recent.map(\.pitch)) > range(recent.map(\.yaw))
        guard (isNodding ? pitch : yaw).times.count >= Self.swingsNeeded else { return nil }
        pitch.clear()
        yaw.clear()
        // The rest of the same gesture.
        quietUntil = time + 1
        return isNodding ? .nod : .headShake
    }
}

/// The readings and triggers of a `LuaSurroundingsSource` for the script of a
/// `LuaSensing`.
final class SurroundingsService: @unchecked Sendable {
    /// What a script reads: `height` comes from the air pressure.
    private enum Name: Equatable {
        case sensor(LuaSurroundingsSensor)
        case height

        init?(_ name: String) {
            if name == "height" {
                self = .height
            } else if let sensor = LuaSurroundingsSensor(rawValue: name) {
                self = .sensor(sensor)
            } else {
                return nil
            }
        }

        var sensor: LuaSurroundingsSensor { if case .sensor(let sensor) = self { sensor } else { .pressure } }
        var text: String { self == .height ? "height" : sensor.rawValue }
    }

    private struct Listener {
        enum Kind {
            case readings(Name, rate: Double)
            case trigger(SurroundingsTrigger, activity: LuaActivity?)
        }
        var kind: Kind
        var lastTime: TimeInterval?
        var lastReading: LuaSurroundingsReading?
        var deliver: ([String: Any]) -> Void

        var sensor: LuaSurroundingsSensor {
            switch kind {
            case .readings(let name, _): return name.sensor
            case .trigger(let trigger, _): return trigger.sensor
            }
        }
    }

    private let source: any LuaSurroundingsSource
    private let started: TimeInterval
    /// Guards the listeners and what was read. Never held while calling out.
    private let lock = NSLock()
    /// Makes starting and stopping the source happen in order.
    private let control = NSLock()
    private var listeners: [Int: Listener] = [:]
    private var running: Set<LuaSurroundingsSensor> = []
    private var last: [LuaSurroundingsSensor: (reading: LuaSurroundingsReading, time: TimeInterval)] = [:]
    /// The first air pressure of the script: height 0.
    private var ground: Double?
    /// The first yaw since the head is being followed: 0.
    private var forward: Double?
    private var activity: LuaActivity?
    private var gestures = HeadGestureDetector()
    private var nextWaiter = -1
    /// Counts the uses, to know whether there was one in the meantime.
    /// Guarded by `control`.
    private var uses: [LuaSurroundingsSensor: Int] = [:]

    /// How long a sensor stays on after its last use, so that a script that
    /// reads in a loop does not switch it on and off.
    private static let linger: TimeInterval = 2
    /// The air pressure comes once a second.
    private static let pressureAge: TimeInterval = 1.5

    init(source: any LuaSurroundingsSource, started: TimeInterval) {
        self.source = source
        self.started = started
    }

    /// Whether these are the names of a sensor or a trigger from here.
    static func knows(sensor: String?, trigger: String?) -> Bool {
        sensor.flatMap(Name.init) != nil || trigger.flatMap(SurroundingsTrigger.init) != nil
    }

    var isListening: Bool { lock.withLock { listeners.keys.contains { $0 > 0 } } }

    func stop() {
        control.withLock {
            let sensors = lock.withLock {
                defer { running.removeAll() }
                listeners.removeAll()
                last.removeAll()
                return running
            }
            for sensor in sensors {
                uses[sensor, default: 0] += 1
                source.stop(sensor)
            }
        }
    }

    // MARK: Readings

    private static func round(_ value: Double, _ places: Double) -> Double {
        value.isFinite ? (value * places).rounded() / places : 0
    }

    /// Meters between two air pressures, in the standard atmosphere.
    static func height(from ground: Double, to pressure: Double) -> Double {
        guard ground > 0, pressure > 0 else { return 0 }
        return 44_330.77 * (1 - pow(pressure / ground, 0.190263))
    }

    /// Needs `lock`.
    private func fields(_ reading: LuaSurroundingsReading, as name: Name, time: TimeInterval) -> [String: Any] {
        var fields: [String: Any] = ["time": Self.round(time, 10_000)]
        switch reading {
        case .compass(let magnetic, let north, let accuracy):
            // Rounding must not give 360.
            func wrapped(_ angle: Double) -> Double {
                Self.round(angle - 360 * (angle / 360).rounded(.down), 10).truncatingRemainder(dividingBy: 360)
            }
            fields["heading"] = wrapped(north ?? magnetic)
            fields["magnetic"] = wrapped(magnetic)
            fields["north"] = north == nil ? "magnetic" : "true"
            fields["accuracy"] = Self.round(accuracy, 10)
        case .pressure(let pressure):
            if name == .height {
                fields["height"] = Self.round(Self.height(from: ground ?? pressure, to: pressure), 100)
            } else {
                fields["pressure"] = Self.round(pressure, 1000)
            }
        case .battery(let level, let state, let isLowPower):
            fields["level"] = level.map { Self.round($0, 1) }
            fields["state"] = state.rawValue
            fields["low_power"] = isLowPower
        case .proximity(let isNear):
            fields["near"] = isNear
        case .activity(let activity, let confidence):
            fields["activity"] = activity.rawValue
            fields["confidence"] = confidence.rawValue
        case .head(let pitch, let roll, let yaw):
            fields["pitch"] = Self.round(pitch, 100)
            fields["roll"] = Self.round(roll, 100)
            fields["yaw"] = Self.round(yaw, 100)
        }
        return fields
    }

    /// What happened with this reading. Needs `lock`.
    private func triggers(_ reading: LuaSurroundingsReading, after previous: LuaSurroundingsReading?,
                          time: TimeInterval) -> [SurroundingsTrigger] {
        // How it was when the script began to listen is no news.
        switch (reading, previous) {
        case (.proximity(let now), .proximity(let before)) where now != before:
            return [now ? .covered : .uncovered]
        case (.battery(_, let now, _), .battery(_, let before, _)) where now != .unknown && before != .unknown:
            guard (now == .unplugged) != (before == .unplugged) else { return [] }
            return [now == .unplugged ? .unplugged : .pluggedIn]
        case (.activity(let now, _), nil):
            activity = now
            return []
        case (.activity(let now, let confidence), _):
            guard now != .unknown, confidence != .low, now != activity else { return [] }
            activity = now
            return [.activity]
        case (.head(let pitch, _, let yaw), _):
            return gestures.process(pitch: pitch, yaw: yaw, at: time).map { [$0] } ?? []
        default:
            return []
        }
    }

    private func receive(_ reading: LuaSurroundingsReading) {
        var reading = reading
        let time = ProcessInfo.processInfo.systemUptime - started
        let sensor = reading.sensor
        var deliveries: [() -> Void] = []
        lock.withLock {
            // It may come after the sensor was stopped.
            guard running.contains(sensor) else { return }
            if case .pressure(let pressure) = reading, ground == nil { ground = pressure }
            if case .head(let pitch, let roll, let yaw) = reading {
                let forward = self.forward ?? yaw
                self.forward = forward
                reading = .head(pitch: pitch, roll: LuaAngle.turn(roll), yaw: LuaAngle.turn(yaw - forward))
            }
            let found = triggers(reading, after: last[sensor]?.reading, time: time)
            last[sensor] = (reading, time)
            for (id, var listener) in listeners where listener.sensor == sensor {
                let deliver = listener.deliver
                let event: [String: Any]
                switch listener.kind {
                case .trigger(let trigger, let wanted):
                    guard found.contains(trigger), wanted == nil || wanted == activity else { continue }
                    var fields: [String: Any] = ["time": Self.round(time, 10_000)]
                    if trigger == .activity { fields["activity"] = activity?.rawValue }
                    event = fields
                case .readings(let name, let rate):
                    if sensor.isChanging {
                        guard listener.lastReading != reading else { continue }
                    } else {
                        // The source is often faster than the listener wants.
                        // Being a little early keeps the rate right.
                        let due = listener.lastTime.map { $0 + 1 / rate } ?? time
                        guard time >= due - min(0.015, 0.4 / rate) else { continue }
                        listener.lastTime = time - due < 0.5 / rate ? due : time
                    }
                    event = fields(reading, as: name, time: time)
                }
                listener.lastReading = reading
                listeners[id] = listener
                deliveries.append { deliver(event) }
            }
        }
        deliveries.forEach { $0() }
    }

    // MARK: Listeners

    private func add(_ id: Int, _ kind: Listener.Kind, keepGoing: () -> Bool,
                     deliver: @escaping ([String: Any]) -> Void) throws {
        var listener = Listener(kind: kind, deliver: deliver)
        let sensor = listener.sensor
        let source = source
        try HostBridge.wait(keepGoing: keepGoing) { try await source.authorize(sensor) }
        let (known, problem): ([String: Any]?, Error?) = control.withLock {
            uses[sensor, default: 0] += 1
            let (isFirst, known): (Bool, [String: Any]?) = lock.withLock {
                var known: [String: Any]?
                let now = ProcessInfo.processInfo.systemUptime - started
                // The next reading of these may be long in coming.
                if case .readings(let name, _) = kind, let (reading, time) = last[sensor],
                   sensor.isChanging || sensor == .pressure && now - time < Self.pressureAge {
                    known = fields(reading, as: name, time: sensor.isChanging ? now : time)
                    listener.lastReading = reading
                    listener.lastTime = time
                }
                listeners[id] = listener
                let isFirst = running.insert(sensor).inserted
                if isFirst, sensor == .head { forward = nil }
                return (isFirst, known)
            }
            guard isFirst else { return (known, nil) }
            do {
                try source.start(sensor) { [weak self] in self?.receive($0) }
                return (nil, nil)
            } catch {
                lock.withLock {
                    listeners[id] = nil
                    running.remove(sensor)
                }
                return (nil, error)
            }
        }
        if let problem { throw problem }
        if let known {
            // Not now: the script is still in the middle of this call.
            DispatchQueue.global().async { deliver(known) }
        }
    }

    /// The script can take events now. What was sent before, while its last
    /// lines still ran, is lost, and the battery may not change for a long
    /// time: says again how things are.
    func eventsStarted() {
        var deliveries: [() -> Void] = []
        lock.withLock {
            let now = ProcessInfo.processInfo.systemUptime - started
            for (id, var listener) in listeners.sorted(by: { $0.key < $1.key }) where id > 0 && listener.sensor.isChanging {
                guard case .readings(let name, _) = listener.kind, let reading = last[listener.sensor]?.reading else { continue }
                listener.lastReading = reading
                listeners[id] = listener
                let deliver = listener.deliver, event = fields(reading, as: name, time: now)
                deliveries.append { deliver(event) }
            }
        }
        deliveries.forEach { $0() }
    }

    func remove(_ id: Int) {
        control.withLock {
            let unused: LuaSurroundingsSensor? = lock.withLock {
                guard let sensor = listeners.removeValue(forKey: id)?.sensor else { return nil }
                return listeners.values.contains { $0.sensor == sensor } ? nil : sensor
            }
            guard let sensor = unused else { return }
            let count = uses[sensor]
            DispatchQueue.global().asyncAfter(deadline: .now() + Self.linger) { [weak self] in
                guard let self else { return }
                control.withLock {
                    guard self.uses[sensor] == count else { return }
                    let wasOn = self.lock.withLock {
                        self.last[sensor] = nil
                        return self.running.remove(sensor) != nil
                    }
                    if wasOn { self.source.stop(sensor) }
                }
            }
        }
    }

    private func newWaiter() -> Int {
        lock.withLock {
            nextWaiter -= 1
            return nextWaiter
        }
    }

    // MARK: Requests

    /// `emit` sends an event to the script (its listener, and whether it is
    /// a reading); `nil` when the script runs out of sight.
    func handle(_ call: String, _ request: [String: Any], keepGoing: () -> Bool,
                emit: ((Int, Bool, [String: Any]) -> Void)?) throws -> Answer {
        let id = Int(HostBridge.number(request["id"]) ?? 0)

        func check(_ sensor: LuaSurroundingsSensor, _ message: String) throws {
            guard source.isAvailable(sensor) else { throw LuaServiceError(message, .unsupported) }
        }
        func name() throws -> Name {
            let text = request["sensor"] as? String ?? ""
            guard let name = Name(text) else { throw LuaServiceError("there is no sensor '\(text)'") }
            guard emit != nil || name.sensor.worksInBackground else {
                throw LuaServiceError("the sensor '\(text)' only works in a script on screen", .unavailable)
            }
            try check(name.sensor, "this device cannot measure '\(text)'")
            return name
        }
        func trigger() throws -> Listener.Kind {
            let text = request["trigger"] as? String ?? ""
            guard let trigger = SurroundingsTrigger(rawValue: text) else {
                throw LuaServiceError("there is no trigger '\(text)'")
            }
            guard emit != nil else { throw LuaServiceError("the trigger '\(text)' only works in a script on screen", .unavailable) }
            try check(trigger.sensor, "this device cannot notice '\(text)'")
            return .trigger(trigger, activity: (request["activity"] as? String).flatMap(LuaActivity.init))
        }

        switch call {
        case "available":
            guard let name = Name(request["sensor"] as? String ?? "") else { return Answer(value: false) }
            return Answer(value: source.isAvailable(name.sensor) && (emit != nil || name.sensor.worksInBackground))
        case "read", "record":
            let name = try name()
            let isRecording = call == "record"
            let seconds = isRecording ? HostBridge.number(request["seconds"]) ?? 5 : 0
            let rate = isRecording ? HostBridge.number(request["rate"]) ?? 50 : 100
            let inbox = Inbox { Inbox.span($0) >= seconds - 0.5 / rate }
            let waiter = newWaiter()
            try add(waiter, .readings(name, rate: rate), keepGoing: keepGoing, deliver: inbox.add)
            defer { remove(waiter) }
            try inbox.wait(atMost: seconds + 5, keepGoing: keepGoing)
            let readings = inbox.all
            guard let first = readings.first else {
                return .failure("no reading from '\(name.text)'; " + (name.sensor == .head
                    ? "wear AirPods that can follow your head, connected to this device"
                    : "the app must be open on screen"), .unavailable)
            }
            if !isRecording { return Answer(value: first) }
            return Answer(value: readings)
        case "watch":
            let name = try name()
            guard let emit else {
                return .failure("sensors.watch only works in a script on screen; use sensors.read here", .unavailable)
            }
            try add(id, .readings(name, rate: HostBridge.number(request["rate"]) ?? 10), keepGoing: keepGoing) {
                emit(id, true, $0)
            }
            return Answer()
        case "on":
            let kind = try trigger()
            try add(id, kind, keepGoing: keepGoing) { emit?(id, false, $0) }
            return Answer()
        case "wait":
            let inbox = Inbox { !$0.isEmpty }
            let waiter = newWaiter()
            try add(waiter, try trigger(), keepGoing: keepGoing, deliver: inbox.add)
            defer { remove(waiter) }
            try inbox.wait(atMost: HostBridge.number(request["timeout"]), keepGoing: keepGoing)
            return Answer(value: inbox.all.first)
        default:
            return .failure("unknown sensors call '\(call)'")
        }
    }
}
