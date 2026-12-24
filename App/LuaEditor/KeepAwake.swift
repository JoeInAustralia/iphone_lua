import UIKit

/// Keeps the screen on while scripts use the sensors or the microphone: a
/// phone that lies still for an experiment would lock itself, and iOS stops
/// both then.
enum KeepAwake {
    enum Reason {
        case motion, microphone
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
