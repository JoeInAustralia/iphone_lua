import Foundation

// Where another phone of the `nearby` library is: how far away, and in which
// direction. The phones measure this by radio (Ultra Wideband). Both have to
// take part, each knowing the other's token, which they send each other over
// their encrypted connection. This file agrees on that; the app gives a
// `LuaNearbyRanger` that measures.

// MARK: - What the app gives

/// Where another phone is, as seen from this one.
public struct LuaNearbyPosition: Sendable, Equatable {
    public enum Height: String, Sendable {
        case same, above, below
        /// Not on the same level, but which is unclear.
        case different
    }

    /// In meters.
    public var distance: Double?
    /// To the side, in degrees: 0 is where the back of the phone points, and
    /// more is further right.
    public var angle: Double?
    /// Up or down from there, in degrees; up is more.
    public var elevation: Double?
    public var height: Height?

    public init(distance: Double? = nil, angle: Double? = nil, elevation: Double? = nil, height: Height? = nil) {
        self.distance = distance
        self.angle = angle
        self.elevation = elevation
        self.height = height
    }

    /// `x`, `y` and `z` point to the other phone, as Nearby Interaction gives
    /// them: to the right, up and out of the screen.
    public init(distance: Double?, x: Double, y: Double, z: Double) {
        self.init(distance: distance, angle: atan2(x, -z) * 180 / .pi,
                  elevation: atan2(y, (x * x + z * z).squareRoot()) * 180 / .pi)
    }

    var fields: [String: Any] {
        var fields: [String: Any] = [:]
        fields["distance"] = distance
        fields["angle"] = angle
        fields["elevation"] = elevation
        fields["height"] = height?.rawValue
        return fields
    }
}

public enum LuaNearbyRangingEvent: Sendable {
    case moved(LuaNearbyPosition)
    /// Out of reach; the session goes on, and may find the phone again.
    case lost
    /// The session is over, or the other phone's is: a new one may work.
    case ended
    /// A new session would not work either.
    case failed(LuaServiceError)
}

/// Measures where one other phone is.
public protocol LuaNearbyRangingSession: AnyObject, Sendable {
    /// What the other phone needs to take part.
    var token: Data { get }
    /// Starts to measure, or goes on with another token or setting. Failures
    /// come as events.
    func run(with peerToken: Data, camera: Bool)
    func stop()
}

/// Measures where other phones are, for the `nearby` library.
public protocol LuaNearbyRanger: Sendable {
    /// Whether this device has the radio for it.
    var isSupported: Bool { get }
    /// Called before the script measures; asks the user for the camera if it
    /// is to help. Throws when that cannot be.
    func prepare(camera: Bool) async throws
    /// `handler` may be called on any thread, but in order.
    func makeSession(handler: @escaping @Sendable (LuaNearbyRangingEvent) -> Void) throws -> any LuaNearbyRangingSession
}

// MARK: - Agreeing with the other phone

/// This phone's part in measuring where one other phone is, and being
/// measured by it. There is a session while either script wants one.
///
/// A `measure` frame has the sender's token, and as its number whether the
/// sender's script wants to measure (1) and whether the sender still needs
/// the receiver's token (2). `measureEnd` says that the script no longer
/// wants to, and `measureFailed` that the phone cannot.
final class NearbyRanging: @unchecked Sendable {
    enum Report: Sendable {
        case moved(LuaNearbyPosition)
        case lost
        case failed(LuaServiceError)
    }

    private let ranger: any LuaNearbyRanger
    private let peerName: String
    private let send: @Sendable (NearbyFrame) -> Void
    private let report: @Sendable (Report) -> Void
    /// How long to wait before the first new session, in seconds.
    private let patience: TimeInterval

    /// Everything below is used on this queue.
    private let queue = DispatchQueue(label: "NearbyRanging")
    private var isWanted = false
    private var usesCamera = false
    private var peerWants = false
    private var session: (any LuaNearbyRangingSession)?
    /// Tells the events of the current session from those of earlier ones.
    private var generation = 0
    private var peerToken: Data?
    private var running: (token: Data, camera: Bool)?
    /// New sessions made since the last measurement.
    private var renewals = 0
    /// Counts measurements, to see whether there were new ones.
    private var moves = 0

    private static let wants: UInt32 = 1, needsToken: UInt32 = 2

    init(ranger: any LuaNearbyRanger, peerName: String, patience: TimeInterval = 2,
         send: @escaping @Sendable (NearbyFrame) -> Void, report: @escaping @Sendable (Report) -> Void) {
        self.ranger = ranger
        self.peerName = peerName
        self.patience = patience
        self.send = send
        self.report = report
    }

    deinit { session?.stop() }

    /// Whether the script wants to know where the phone is.
    func want(_ isWanted: Bool, camera: Bool) {
        queue.async { [self] in
            let wanted = self.isWanted
            self.isWanted = isWanted
            usesCamera = camera
            if isWanted, session == nil {
                open()
            } else if isWanted {
                if !wanted { sendToken() }
                run()
            } else if wanted {
                send(NearbyFrame(kind: .measureEnd))
                if peerWants { run() } else { close() }
            }
        }
    }

    /// The connection has ended.
    func stop() {
        queue.async { [self] in
            (isWanted, peerWants) = (false, false)
            close()
        }
    }

    /// The other phone sent one of the frames about measuring.
    func receive(_ frame: NearbyFrame) {
        queue.async { [self] in
            switch frame.kind {
            case .measure:
                peerWants = frame.number & Self.wants != 0
                // An answer that comes after this side has lost interest.
                guard isWanted || peerWants else { return close() }
                peerToken = frame.payload
                if session == nil {
                    open()
                } else {
                    if frame.number & Self.needsToken != 0 { sendToken() }
                    run()
                }
            case .measureEnd:
                peerWants = false
                if !isWanted { close() }
            case .measureFailed:
                peerWants = false
                let code = LuaFailureCode(rawValue: String(decoding: frame.payload, as: UTF8.self))
                finish(LuaServiceError(Self.words(for: code, name: peerName), code ?? .unavailable))
            default:
                break
            }
        }
    }

    private static func words(for code: LuaFailureCode?, name: String) -> String {
        switch code {
        case .permissionDenied:
            return "\(name) may not measure distances; allow it there in Settings, under Privacy & Security > Nearby Interactions"
        case .unsupported: return "\(name) cannot measure distances"
        case .busy: return "\(name) measures the distance to too many phones already"
        default: return "\(name) cannot measure distances at the moment"
        }
    }

    // MARK: On the queue

    private func sendToken() {
        guard let session else { return }
        send(NearbyFrame(kind: .measure, number: (isWanted ? Self.wants : 0) | (peerToken == nil ? Self.needsToken : 0),
                         payload: session.token))
    }

    private func open() {
        generation += 1
        let number = generation
        do {
            session = try ranger.makeSession { [weak self] event in
                guard let self else { return }
                self.queue.async {
                    if self.generation == number, self.session != nil { self.handle(event) }
                }
            }
        } catch {
            return fail(LuaServiceError(error))
        }
        sendToken()
        run()
    }

    private func run() {
        guard let session, let peerToken else { return }
        // Only this phone's script can have its camera used.
        let camera = isWanted && usesCamera
        if let running, running == (peerToken, camera) { return }
        running = (peerToken, camera)
        session.run(with: peerToken, camera: camera)
    }

    private func close() {
        generation += 1
        session?.stop()
        session = nil
        peerToken = nil
        running = nil
        renewals = 0
    }

    private func handle(_ event: LuaNearbyRangingEvent) {
        switch event {
        case .moved(let position):
            renewals = 0
            moves += 1
            if isWanted { report(.moved(position)) }
        case .lost:
            if isWanted { report(.lost) }
        case .ended:
            if isWanted { report(.lost) }
            renewLater()
        case .failed(let error):
            fail(error)
        }
    }

    /// Makes a new session, unless the other phone does so first and the
    /// measurements go on with its new token. Less and less often while that
    /// does not help.
    private func renewLater() {
        let (number, before) = (generation, moves)
        let delay = min(patience * pow(2, Double(renewals)), max(patience, 10))
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, generation == number, session != nil, moves == before else { return }
            let count = renewals + 1
            close()
            renewals = count
            open()
        }
    }

    /// This phone cannot take part, which the other has to know.
    private func fail(_ error: LuaServiceError) {
        send(NearbyFrame(kind: .measureFailed, payload: Data((error.code ?? .failed).rawValue.utf8)))
        peerWants = false
        finish(error)
    }

    private func finish(_ error: LuaServiceError) {
        let wanted = isWanted
        isWanted = false
        close()
        if wanted { report(.failed(error)) }
    }
}
