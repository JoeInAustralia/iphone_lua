import AVFAudio
import CoreHaptics
import LuaRuntime
import UIKit

/// Taps and vibrations for the `haptics` library.
@MainActor
final class HapticController {
    static let shared = HapticController()

    private var engine: CHHapticEngine?
    private var player: CHHapticPatternPlayer?

    func play(_ haptic: LuaHaptic) {
        allowWhileRecording()
        switch haptic {
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .selection: UISelectionFeedbackGenerator().selectionChanged()
        case .light: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .medium: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .heavy: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case .soft: UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        case .rigid: UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        }
    }

    func play(_ events: [LuaHapticEvent]) throws {
        guard AppHaptics.isSupported else { return }
        allowWhileRecording()
        do {
            let engine = try self.engine ?? CHHapticEngine()
            self.engine = engine
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = true
            // Does nothing when it runs already. iOS stops it when the app
            // leaves the screen.
            try engine.start()
            let pattern = try CHHapticPattern(events: events.map { event in
                let parameters = [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(event.strength)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(event.sharpness)),
                ]
                guard let duration = event.duration else {
                    return CHHapticEvent(eventType: .hapticTransient, parameters: parameters, relativeTime: event.time)
                }
                return CHHapticEvent(eventType: .hapticContinuous, parameters: parameters, relativeTime: event.time,
                                     duration: duration)
            }, parameters: [])
            stop()
            let player = try engine.makePlayer(with: pattern)
            self.player = player
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // The next one starts afresh.
            engine = nil
            player = nil
            throw LuaServiceError("the phone cannot vibrate now: \(error.localizedDescription)", .unavailable)
        }
    }

    func stop() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
    }

    /// iOS keeps the phone still while the microphone is on, unless asked
    /// not to.
    private func allowWhileRecording() {
        try? AVAudioSession.sharedInstance().setAllowHapticsAndSystemSoundsDuringRecording(true)
    }
}

/// `haptics` for scripts run in the app.
struct AppHaptics: LuaHapticPlayer {
    static let isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    var isAvailable: Bool { Self.isSupported }

    func play(_ haptic: LuaHaptic) async throws { await HapticController.shared.play(haptic) }
    func play(_ events: [LuaHapticEvent]) async throws { try await HapticController.shared.play(events) }

    func stop() {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { HapticController.shared.stop() }
        }
    }
}
