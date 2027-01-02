import UIKit

/// Keeps the screen on while scripts use the sensors, the microphone, the
/// camera or the location, play music, measure where other phones are, or wait
/// for phones, the network, accessories or Siri: a phone that
/// lies still would lock itself, and iOS stops all of these then.
enum KeepAwake {
    enum Reason {
        case music, motion, microphone, camera, nearby, networking, signal, steps, surroundings, location, homekit, smartHome, bluetooth, peripheral, ranging
    }

    @MainActor private static var reasons: Set<Reason> = []

    /// May be called on any thread.
    static func set(_ reason: Reason, _ isActive: Bool) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if isActive { reasons.insert(reason) } else { reasons.remove(reason) }
                UIApplication.shared.isIdleTimerDisabled = !reasons.isEmpty
            }
        }
    }
}
