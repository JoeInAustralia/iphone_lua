import CoreMotion
import Foundation
import LuaRuntime

/// The phone's motion sensors, for the `sensors` library. The Simulator has
/// none, so there it makes up a phone that swings gently in someone's hand,
/// to try scripts with.
final class AppMotionSource: LuaMotionSource, @unchecked Sendable {
    /// Apple asks for no more than one motion manager in an app.
    static let shared = AppMotionSource()

    private static let g = 9.80665
    private static let degrees = 180 / Double.pi

    private let manager = CMMotionManager()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "AppMotionSource"
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
        return queue
    }()
    #if targetEnvironment(simulator)
    private var timer: DispatchSourceTimer?
    #endif

    func isAvailable(_ sensor: LuaSensor) -> Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return manager.isDeviceMotionAvailable && (sensor != .magneticField || manager.isMagnetometerAvailable)
        #endif
    }

    func start(rate: Double, handler: @escaping @Sendable (LuaMotionSample) -> Void) throws {
        stop()
        KeepAwake.set(.motion, true)
        #if targetEnvironment(simulator)
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "AppMotionSource.simulated"))
        timer.schedule(deadline: .now(), repeating: 1 / rate)
        timer.setEventHandler { handler(Self.simulated(at: ProcessInfo.processInfo.systemUptime)) }
        timer.resume()
        self.timer = timer
        #else
        manager.deviceMotionUpdateInterval = 1 / rate
        manager.magnetometerUpdateInterval = 1 / rate
        if manager.isMagnetometerAvailable { manager.startMagnetometerUpdates() }
        // The frame with a corrected vertical uses the magnetometer, which
        // is what makes iOS work out the calibrated magnetic field.
        let frame: CMAttitudeReferenceFrame =
            CMMotionManager.availableAttitudeReferenceFrames().contains(.xArbitraryCorrectedZVertical)
            ? .xArbitraryCorrectedZVertical : .xArbitraryZVertical
        manager.startDeviceMotionUpdates(using: frame, to: queue) { [manager] motion, _ in
            guard let motion else { return }
            handler(Self.sample(motion, raw: manager.magnetometerData?.magneticField))
        }
        #endif
    }

    func stop() {
        #if targetEnvironment(simulator)
        timer?.cancel()
        timer = nil
        #else
        manager.stopDeviceMotionUpdates()
        manager.stopMagnetometerUpdates()
        #endif
        KeepAwake.set(.motion, false)
    }

    private static func sample(_ motion: CMDeviceMotion, raw: CMMagneticField?) -> LuaMotionSample {
        let accuracy: String? = switch motion.magneticField.accuracy {
        case .low: "low"
        case .medium: "medium"
        case .high: "high"
        default: nil
        }
        let field = motion.magneticField.field
        return LuaMotionSample(
            time: motion.timestamp,
            gravity: LuaVector(motion.gravity.x * g, motion.gravity.y * g, motion.gravity.z * g),
            acceleration: LuaVector(motion.userAcceleration.x * g, motion.userAcceleration.y * g,
                                    motion.userAcceleration.z * g),
            rotation: LuaVector(motion.rotationRate.x * degrees, motion.rotationRate.y * degrees,
                                motion.rotationRate.z * degrees),
            pitch: motion.attitude.pitch * degrees,
            roll: motion.attitude.roll * degrees,
            // Core Motion counts it counterclockwise.
            yaw: -motion.attitude.yaw * degrees,
            magneticField: accuracy == nil ? nil : LuaVector(field.x, field.y, field.z),
            magneticAccuracy: accuracy,
            rawMagneticField: raw.map { LuaVector($0.x, $0.y, $0.z) })
    }

    #if targetEnvironment(simulator)
    private static func simulated(at time: TimeInterval) -> LuaMotionSample {
        let speed = 2 * Double.pi / 1.6
        let pitch = 0.6 + 0.25 * sin(speed * time)
        let roll = 0.15 * sin(speed * time / 2)
        return LuaMotionSample(
            time: time,
            gravity: LuaVector(g * cos(pitch) * sin(roll), -g * sin(pitch), -g * cos(pitch) * cos(roll)),
            acceleration: LuaVector(1.5 * sin(speed * time), 0.8 * cos(speed * time), 0.4 * sin(2 * speed * time)),
            rotation: LuaVector(0.25 * speed * cos(speed * time) * degrees,
                                0.075 * speed * cos(speed * time / 2) * degrees, 0),
            pitch: pitch * degrees, roll: roll * degrees, yaw: 0,
            magneticField: LuaVector(20, 5 * sin(speed * time / 4), -40), magneticAccuracy: "high",
            rawMagneticField: LuaVector(20, 5 * sin(speed * time / 4), -40))
    }
    #endif
}
