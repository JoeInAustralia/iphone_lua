import UIKit

/// Keeps the screen on while scripts use the sensors, the microphone or the
/// camera: a phone that nobody touches would lock itself, and iOS stops them
/// then.
enum KeepAwake {
    enum Reason {
        case motion, microphone, camera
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
