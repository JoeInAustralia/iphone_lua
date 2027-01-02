import AVFoundation
import LuaRuntime
import NearbyInteraction

#if targetEnvironment(simulator)

/// The Simulator has no Ultra Wideband radio: makes up another phone that
/// walks around this one, in and out of view.
final class NearbyRanger: LuaNearbyRanger {
    static let shared = NearbyRanger()

    var isSupported: Bool { true }

    func prepare(camera: Bool) async throws {}

    func makeSession(handler: @escaping @Sendable (LuaNearbyRangingEvent) -> Void) throws -> any LuaNearbyRangingSession {
        Session(handler: handler)
    }

    private final class Session: LuaNearbyRangingSession, @unchecked Sendable {
        let token = Data(UUID().uuidString.utf8)
        private let timer: DispatchSourceTimer
        private let lock = NSLock()
        private var isRunning = false

        init(handler: @escaping @Sendable (LuaNearbyRangingEvent) -> Void) {
            timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "NearbyRanger"))
            let start = ProcessInfo.processInfo.systemUptime
            timer.schedule(deadline: .now() + 0.3, repeating: 0.1)
            timer.setEventHandler {
                let time = ProcessInfo.processInfo.systemUptime - start
                let angle = 80 * sin(time / 4 + 0.5)
                // The radio only sees directions near the middle.
                handler(.moved(abs(angle) > 60
                    ? LuaNearbyPosition(distance: 2.5 + cos(time / 3))
                    : LuaNearbyPosition(distance: 2.5 + cos(time / 3), angle: angle, elevation: 8 * sin(time))))
            }
        }

        func run(with peerToken: Data, camera: Bool) {
            lock.withLock {
                if !isRunning { timer.resume() }
                isRunning = true
            }
        }

        func stop() {
            timer.cancel()
            // A timer that never ran may not be freed.
            lock.withLock {
                if !isRunning { timer.resume() }
                isRunning = true
            }
        }
    }
}

#else

/// Measures where other phones are for the `nearby` library, with Nearby
/// Interaction. iOS asks the user the first time.
final class NearbyRanger: LuaNearbyRanger {
    static let shared = NearbyRanger()

    var isSupported: Bool { NISession.deviceCapabilities.supportsPreciseDistanceMeasurement }

    func prepare(camera: Bool) async throws {
        guard camera else { return }
        guard NISession.deviceCapabilities.supportsCameraAssistance else {
            throw LuaServiceError("the camera of this device cannot help to find phones", .unsupported)
        }
        guard !AppCamera.shared.isInUse else {
            throw LuaServiceError("the script uses the camera already", .busy)
        }
        guard await AppCamera.shared.authorize() else {
            throw LuaServiceError("this app may not use the camera; allow it in Settings, under Privacy & Security",
                                  .permissionDenied)
        }
    }

    func makeSession(handler: @escaping @Sendable (LuaNearbyRangingEvent) -> Void) throws -> any LuaNearbyRangingSession {
        try RangingSession(handler: handler)
    }
}

/// One session, with one other phone.
private final class RangingSession: NSObject, LuaNearbyRangingSession, @unchecked Sendable {
    let token: Data
    private let session: NISession
    private let handler: @Sendable (LuaNearbyRangingEvent) -> Void

    /// The rest is used here, and the delegate is called here.
    private let queue = DispatchQueue(label: "RangingSession")
    private var configuration: NINearbyPeerConfiguration?
    private var isOver = false

    @MainActor private static var count = 0

    init(handler: @escaping @Sendable (LuaNearbyRangingEvent) -> Void) throws {
        let session = NISession()
        self.session = session
        self.handler = handler
        guard let token = session.discoveryToken else {
            throw LuaServiceError("distances cannot be measured at the moment", .unavailable)
        }
        self.token = try NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
        super.init()
        session.delegateQueue = queue
        session.delegate = self
        Self.keepAwake(1)
    }

    /// A phone that locks itself can no longer be found. That goes for the
    /// one that is looked for, too.
    private static func keepAwake(_ change: Int) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                count += change
                KeepAwake.set(.ranging, count > 0)
            }
        }
    }

    func run(with peerToken: Data, camera: Bool) {
        queue.async { [self] in
            guard !isOver else { return }
            guard let peer = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NIDiscoveryToken.self, from: peerToken) else {
                return handler(.failed(LuaServiceError("the other phone sent something that is not understood", .invalidData)))
            }
            let configuration = NINearbyPeerConfiguration(peerToken: peer)
            configuration.isCameraAssistanceEnabled = camera
            self.configuration = configuration
            session.run(configuration)
        }
    }

    func stop() {
        queue.async { [self] in
            guard !isOver else { return }
            isOver = true
            session.invalidate()
            Self.keepAwake(-1)
        }
    }

    private func isPeer(_ object: NINearbyObject) -> Bool { object.discoveryToken == configuration?.peerDiscoveryToken }

    private static func position(of object: NINearbyObject) -> LuaNearbyPosition {
        let distance = object.distance.map(Double.init)
        var position = LuaNearbyPosition(distance: distance)
        if let direction = object.direction {
            position = LuaNearbyPosition(distance: distance, x: Double(direction.x), y: Double(direction.y),
                                         z: Double(direction.z))
        }
        // Only with the camera's help: it does not depend on how the phone is
        // tilted, and is known in more cases.
        if let angle = object.horizontalAngle { position.angle = Double(angle) * 180 / .pi }
        switch object.verticalDirectionEstimate {
        case .same: position.height = .same
        case .above: position.height = .above
        case .below: position.height = .below
        case .aboveOrBelow: position.height = .different
        default: break
        }
        return position
    }
}

extension RangingSession: NISessionDelegate {
    func session(_ session: NISession, didUpdate nearbyObjects: [NINearbyObject]) {
        guard !isOver, let object = nearbyObjects.first(where: isPeer) else { return }
        let position = Self.position(of: object)
        // Out of reach, iOS says at first that it knows nothing.
        handler(position == LuaNearbyPosition() ? .lost : .moved(position))
    }

    func session(_ session: NISession, didRemove nearbyObjects: [NINearbyObject], reason: NINearbyObject.RemovalReason) {
        // It may be about the other phone's session before this.
        guard !isOver, nearbyObjects.contains(where: isPeer) else { return }
        if reason == .timeout {
            handler(.lost)
            // Looks for it again.
            if let configuration { session.run(configuration) }
        } else {
            handler(.ended)
        }
    }

    func sessionWasSuspended(_ session: NISession) {
        if !isOver { handler(.lost) }
    }

    func sessionSuspensionEnded(_ session: NISession) {
        if !isOver, let configuration { session.run(configuration) }
    }

    func session(_ session: NISession, didInvalidateWith error: Error) {
        guard !isOver else { return }
        switch (error as? NIError)?.code {
        case .userDidNotAllow:
            handler(.failed(LuaServiceError("this app may not measure distances; allow it in Settings, under Privacy & Security > Nearby Interactions",
                                            .permissionDenied)))
        case .unsupportedPlatform, .incompatiblePeerDevice:
            handler(.failed(LuaServiceError("these two devices cannot measure the distance between them", .unsupported)))
        case .activeSessionsLimitExceeded:
            handler(.failed(LuaServiceError("this device cannot measure the distance to more phones at once", .busy)))
        case .invalidARConfiguration:
            handler(.failed(LuaServiceError("the camera cannot be used now", .unavailable)))
        default:
            handler(.ended)
        }
    }
}

#endif
