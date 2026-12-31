import Foundation

/// The kinds of taps that iOS itself uses, for `haptics.play`.
public enum LuaHaptic: String, Sendable, CaseIterable {
    case success, warning, error
    case selection
    case light, medium, heavy, soft, rigid
}

/// A tap or a vibration of a pattern.
public struct LuaHapticEvent: Sendable, Equatable {
    /// Seconds from the start of the pattern.
    public var time: TimeInterval
    /// How long it vibrates; `nil` for a tap.
    public var duration: TimeInterval?
    /// From 0 to 1.
    public var strength: Double
    /// From 0 (dull) to 1 (crisp).
    public var sharpness: Double

    public init(time: TimeInterval = 0, duration: TimeInterval? = nil, strength: Double = 1, sharpness: Double = 0.5) {
        self.time = time
        self.duration = duration
        self.strength = strength
        self.sharpness = sharpness
    }
}

/// Makes the phone tap and vibrate, for the `haptics` library. Where it
/// cannot (as on an iPad), it is not asked to play.
public protocol LuaHapticPlayer: Sendable {
    var isAvailable: Bool { get }
    /// Both return once it has started.
    func play(_ haptic: LuaHaptic) async throws
    func play(_ events: [LuaHapticEvent]) async throws
    func stop()
}

extension HostBridge {
    static func haptics(_ call: String, _ request: [String: Any], player: any LuaHapticPlayer,
                        keepGoing: () -> Bool) throws -> Answer {
        if call == "play" || call == "pattern", !player.isAvailable {
            return .failure("this device cannot vibrate", .unsupported)
        }
        switch call {
        case "available":
            return Answer(value: player.isAvailable)
        case "play":
            guard let haptic = LuaHaptic(rawValue: request["name"] as? String ?? "") else {
                return .failure("there is no such haptic")
            }
            try wait(keepGoing: keepGoing) { try await player.play(haptic) }
            return Answer()
        case "pattern":
            let events = (request["events"] as? [[String: Any]] ?? []).map { event in
                LuaHapticEvent(time: number(event["at"]) ?? 0, duration: number(event["seconds"]),
                               strength: number(event["strength"]) ?? 1, sharpness: number(event["sharpness"]) ?? 0.5)
            }
            try wait(keepGoing: keepGoing) { try await player.play(events) }
            return Answer()
        case "stop":
            player.stop()
            return Answer()
        default:
            return .failure("unknown haptics call '\(call)'")
        }
    }
}
