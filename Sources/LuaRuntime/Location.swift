import Foundation

/// Where the phone was at some moment.
public struct LuaPosition: Sendable, Equatable {
    public var latitude: Double
    public var longitude: Double
    /// The true place is probably at most this many meters away.
    public var accuracy: Double
    /// In meters above the sea.
    public var altitude: Double?
    /// In meters per second.
    public var speed: Double?
    /// Which way the phone moves, in degrees from north.
    public var course: Double?
    public var date: Date

    public init(latitude: Double, longitude: Double, accuracy: Double, altitude: Double? = nil, speed: Double? = nil,
                course: Double? = nil, date: Date = Date()) {
        self.latitude = latitude
        self.longitude = longitude
        self.accuracy = accuracy
        self.altitude = altitude
        self.speed = speed
        self.course = course
        self.date = date
    }

    var point: LuaCoordinate { LuaCoordinate(latitude: latitude, longitude: longitude) }

    var fields: [String: Any] {
        var fields: [String: Any] = ["latitude": latitude, "longitude": longitude, "accuracy": accuracy,
                                     "timestamp": date.timeIntervalSince1970]
        fields["altitude"] = altitude
        fields["speed"] = speed
        fields["course"] = course
        return fields
    }
}

/// An address or another place on the map.
public struct LuaPlace: Sendable, Equatable {
    public var latitude: Double
    public var longitude: Double
    /// The other parts by the names that scripts know them by: `address`,
    /// `name`, `street`, `suburb`, `city`, `state`, `postal_code`, `country`,
    /// `country_code` and `timezone`.
    public var parts: [String: String]

    public init(latitude: Double, longitude: Double, parts: [String: String] = [:]) {
        self.latitude = latitude
        self.longitude = longitude
        self.parts = parts
    }

    var fields: [String: Any] {
        var fields: [String: Any] = parts
        fields["latitude"] = latitude
        fields["longitude"] = longitude
        return fields
    }
}

/// Finds out where the phone is, and what is where, for the `location`
/// library.
public protocol LuaLocationSource: Sendable {
    /// Asks the user for permission, if they have not been asked; returns
    /// whether it is allowed.
    func authorize() async throws -> Bool
    /// Sends positions to `handler`, on any thread, until `stop`. The first
    /// ones may be old or rough.
    func start(handler: @escaping @Sendable (LuaPosition) -> Void)
    func stop()
    /// Says why there is no position, if there is a known reason.
    var problem: String? { get }
    /// The place with this address; `nil` when there is none.
    func place(at address: String) async throws -> LuaPlace?
    /// The address of a place; `nil` when it has none.
    func address(latitude: Double, longitude: Double) async throws -> LuaPlace?
}

/// A place on the Earth, whose shape is taken to be the WGS 84 ellipsoid that
/// GPS uses. The formulas are Vincenty's, good to less than a millimeter.
struct LuaCoordinate: Equatable {
    var latitude: Double
    var longitude: Double

    private static let a = 6_378_137.0, f = 1 / 298.257223563, b = (1 - f) * a

    /// The shortest way to `other`: meters, and the direction in degrees
    /// from north in which it starts.
    func path(to other: LuaCoordinate) -> (distance: Double, bearing: Double) {
        if self == other { return (0, 0) }
        let (a, b, f) = (Self.a, Self.b, Self.f)
        let u1 = atan((1 - f) * tan(latitude.radians)), u2 = atan((1 - f) * tan(other.latitude.radians))
        let difference = remainder(other.longitude - longitude, 360).radians
        var lambda = difference
        for _ in 0..<200 {
            let x = cos(u2) * sin(lambda)
            let y = cos(u1) * sin(u2) - sin(u1) * cos(u2) * cos(lambda)
            let sinSigma = hypot(x, y)
            if sinSigma == 0 { return (0, 0) }
            let cosSigma = sin(u1) * sin(u2) + cos(u1) * cos(u2) * cos(lambda)
            let sigma = atan2(sinSigma, cosSigma)
            let sinAlpha = cos(u1) * cos(u2) * sin(lambda) / sinSigma
            let cosSqAlpha = 1 - sinAlpha * sinAlpha
            let cos2 = cosSqAlpha > 1e-12 ? cosSigma - 2 * sin(u1) * sin(u2) / cosSqAlpha : 0
            let c = f / 16 * cosSqAlpha * (4 + f * (4 - 3 * cosSqAlpha))
            let last = lambda
            lambda = difference + (1 - c) * f * sinAlpha
                * (sigma + c * sinSigma * (cos2 + c * cosSigma * (2 * cos2 * cos2 - 1)))
            guard abs(lambda) <= .pi + 1e-9 else { break }
            guard abs(lambda - last) < 1e-12 else { continue }
            let (scale, correction) = Self.series(cosSqAlpha * (a * a - b * b) / (b * b), sinSigma, cosSigma, cos2)
            return (b * scale * (sigma - correction), atan2(x, y).degrees.wrapped)
        }
        // Almost opposite ends of the Earth, where the formulas give no
        // answer: takes it for a ball.
        return onBall(to: other)
    }

    private func onBall(to other: LuaCoordinate) -> (distance: Double, bearing: Double) {
        let p1 = latitude.radians, p2 = other.latitude.radians, dl = (other.longitude - longitude).radians
        let h = pow(sin((p2 - p1) / 2), 2) + cos(p1) * cos(p2) * pow(sin(dl / 2), 2)
        let bearing = atan2(sin(dl) * cos(p2), cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl))
        return (2 * 6_371_008.8 * asin(min(1, h.squareRoot())), bearing.degrees.wrapped)
    }

    /// Where the shortest way that starts in this direction gets to.
    func destination(bearing: Double, distance: Double) -> LuaCoordinate {
        if distance == 0 { return self }
        let (a, b, f) = (Self.a, Self.b, Self.f)
        let alpha = bearing.radians
        let u1 = atan((1 - f) * tan(latitude.radians))
        let sigma1 = atan2(tan(u1), cos(alpha))
        let sinAlpha = cos(u1) * sin(alpha), cosSqAlpha = 1 - sinAlpha * sinAlpha
        let uSq = cosSqAlpha * (a * a - b * b) / (b * b)
        var sigma = distance / b, cos2 = 0.0
        for _ in 0..<100 {
            cos2 = cos(2 * sigma1 + sigma)
            let (scale, correction) = Self.series(uSq, sin(sigma), cos(sigma), cos2)
            let next = distance / (b * scale) + correction
            defer { sigma = next }
            if abs(next - sigma) < 1e-12 { break }
        }
        cos2 = cos(2 * sigma1 + sigma)
        let x = sin(u1) * sin(sigma) - cos(u1) * cos(sigma) * cos(alpha)
        let latitude = atan2(sin(u1) * cos(sigma) + cos(u1) * sin(sigma) * cos(alpha), (1 - f) * hypot(sinAlpha, x))
        let lambda = atan2(sin(sigma) * sin(alpha), cos(u1) * cos(sigma) - sin(u1) * sin(sigma) * cos(alpha))
        let c = f / 16 * cosSqAlpha * (4 + f * (4 - 3 * cosSqAlpha))
        let l = lambda - (1 - c) * f * sinAlpha
            * (sigma + c * sin(sigma) * (cos2 + c * cos(sigma) * (2 * cos2 * cos2 - 1)))
        return LuaCoordinate(latitude: latitude.degrees, longitude: remainder(longitude + l.degrees, 360))
    }

    /// Vincenty's A and Δσ.
    private static func series(_ uSq: Double, _ sinSigma: Double, _ cosSigma: Double,
                               _ cos2: Double) -> (Double, Double) {
        let scale = 1 + uSq / 16_384 * (4096 + uSq * (-768 + uSq * (320 - 175 * uSq)))
        let k = uSq / 1024 * (256 + uSq * (-128 + uSq * (74 - 47 * uSq)))
        let inner = cosSigma * (2 * cos2 * cos2 - 1)
            - k / 6 * cos2 * (4 * sinSigma * sinSigma - 3) * (4 * cos2 * cos2 - 3)
        return (scale, k * sinSigma * (cos2 + k / 4 * inner))
    }
}

private extension Double {
    var radians: Double { self * .pi / 180 }
    var degrees: Double { self * 180 / .pi }
    /// From 0 up to 360.
    var wrapped: Double {
        let angle = truncatingRemainder(dividingBy: 360)
        return angle < 0 ? angle + 360 : angle
    }
}

/// The `location` library's calls, and its listeners.
final class LocationService: @unchecked Sendable {
    private struct Listener {
        /// How far the phone must have moved since the last reading.
        var meters: Double
        var last: LuaCoordinate?
        var deliver: (LuaPosition) -> Void
    }

    private let source: any LuaLocationSource
    /// Guards the listeners. Never held while calling out.
    private let lock = NSLock()
    /// Makes starting and stopping the source happen in order.
    private let control = NSLock()
    private var listeners: [Int: Listener] = [:]
    private var nextWaiter = -1

    /// A position no better than this is worth waiting a little for.
    private static let goodAccuracy = 20.0
    private static let patience: TimeInterval = 4
    /// iOS starts with the last position it had, however old.
    private static let maximumAge: TimeInterval = 10

    init(source: any LuaLocationSource) { self.source = source }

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

    private func receive(_ position: LuaPosition) {
        guard position.date.timeIntervalSinceNow > -Self.maximumAge else { return }
        var deliveries: [(LuaPosition) -> Void] = []
        lock.withLock {
            for (id, var listener) in listeners {
                if let last = listener.last, listener.meters > 0,
                   last.path(to: position.point).distance < listener.meters { continue }
                listener.last = position.point
                listeners[id] = listener
                deliveries.append(listener.deliver)
            }
        }
        deliveries.forEach { $0(position) }
    }

    private func add(_ id: Int, meters: Double, deliver: @escaping (LuaPosition) -> Void) {
        control.withLock {
            let isFirst = lock.withLock {
                let isFirst = listeners.isEmpty
                listeners[id] = Listener(meters: meters, deliver: deliver)
                return isFirst
            }
            if isFirst { source.start { [weak self] in self?.receive($0) } }
        }
    }

    private func remove(_ id: Int) {
        control.withLock {
            let isLast = lock.withLock { listeners.removeValue(forKey: id) != nil && listeners.isEmpty }
            if isLast { source.stop() }
        }
    }

    private func requireAccess(_ keepGoing: () -> Bool) throws {
        let source = source
        guard try HostBridge.wait(keepGoing: keepGoing, { try await source.authorize() }) else {
            throw LuaServiceError("this app may not know the location; allow it in Settings, under Privacy & Security > Location Services", .permissionDenied)
        }
    }

    /// The best position there is within a few seconds of the first.
    private func current(timeout: TimeInterval, keepGoing: () -> Bool) throws -> LuaPosition {
        try requireAccess(keepGoing)
        let found = Found()
        let waiter = lock.withLock {
            nextWaiter -= 1
            return nextWaiter
        }
        add(waiter, meters: 0, deliver: found.add)
        defer { remove(waiter) }
        let start = Date()
        while true {
            guard keepGoing() else { throw Stopped() }
            let (best, since) = found.state
            if let best, best.accuracy <= Self.goodAccuracy || Date().timeIntervalSince(since) >= Self.patience {
                return best
            }
            if Date().timeIntervalSince(start) >= timeout {
                if let best { return best }
                throw source.problem.map { LuaServiceError($0, .unavailable) }
                    ?? LuaServiceError("the location could not be found within \(Int(timeout)) seconds", .timeout)
            }
            Thread.sleep(forTimeInterval: 0.02)
        }
    }

    private final class Found: @unchecked Sendable {
        private let lock = NSLock()
        private var best: LuaPosition?
        private var since = Date()

        var state: (LuaPosition?, Date) { lock.withLock { (best, since) } }

        func add(_ position: LuaPosition) {
            lock.withLock {
                if best == nil { since = Date() }
                if position.accuracy <= best?.accuracy ?? .infinity { best = position }
            }
        }
    }

    /// Those that need no phone.
    static func calculate(_ call: String, _ request: [String: Any]) -> Answer? {
        func point(_ name: String) -> LuaCoordinate {
            let fields = request[name] as? [String: Any] ?? [:]
            return LuaCoordinate(latitude: HostBridge.number(fields["latitude"]) ?? 0,
                            longitude: HostBridge.number(fields["longitude"]) ?? 0)
        }
        switch call {
        case "distance":
            return Answer(value: point("from").path(to: point("to")).distance)
        case "bearing":
            return Answer(value: point("from").path(to: point("to")).bearing)
        case "destination":
            let end = point("from").destination(bearing: HostBridge.number(request["bearing"]) ?? 0,
                                                distance: HostBridge.number(request["meters"]) ?? 0)
            return Answer(value: ["latitude": end.latitude, "longitude": end.longitude])
        default:
            return nil
        }
    }

    /// `emit` sends a reading to the script; `nil` when it takes none.
    func handle(_ call: String, _ request: [String: Any], keepGoing: () -> Bool,
                emit: ((Int, [String: Any]) -> Void)?) throws -> Answer {
        let id = Int(HostBridge.number(request["id"]) ?? 0)
        let source = source
        switch call {
        case "authorize":
            return Answer(value: try HostBridge.wait(keepGoing: keepGoing) { try await source.authorize() })
        case "current":
            return Answer(value: try current(timeout: HostBridge.number(request["timeout"]) ?? 15,
                                             keepGoing: keepGoing).fields)
        case "watch":
            guard let emit else {
                return .failure("location.watch only works in a script on screen; use location.current here", .unavailable)
            }
            try requireAccess(keepGoing)
            add(id, meters: HostBridge.number(request["meters"]) ?? 0) { emit(id, $0.fields) }
            return Answer()
        case "stop":
            remove(id)
            return Answer()
        case "find":
            let address = request["address"] as? String ?? ""
            guard address.contains(where: { !$0.isWhitespace }) else { return Answer() }
            return Answer(value: try HostBridge.wait(keepGoing: keepGoing) { try await source.place(at: address) }?.fields)
        case "address":
            let point: LuaCoordinate
            if let fields = request["position"] as? [String: Any] {
                point = LuaCoordinate(latitude: HostBridge.number(fields["latitude"]) ?? 0,
                                 longitude: HostBridge.number(fields["longitude"]) ?? 0)
            } else {
                point = try current(timeout: 15, keepGoing: keepGoing).point
            }
            return Answer(value: try HostBridge.wait(keepGoing: keepGoing) {
                try await source.address(latitude: point.latitude, longitude: point.longitude)
            }?.fields)
        default:
            return .failure("unknown location call '\(call)'")
        }
    }
}
