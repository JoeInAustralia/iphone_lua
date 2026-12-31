import CoreLocation
import CoreMotion
import Foundation
import LuaRuntime
import UIKit

/// The compass, the air pressure, the battery, the proximity sensor, what the
/// person does and how they move their head, for the `sensors` library. The
/// Simulator has none of these, so there they are made up.
final class AppSurroundings: LuaSurroundingsSource, @unchecked Sendable {
    static let shared = AppSurroundings()

    private let lock = NSLock()
    private var active: Set<LuaSurroundingsSensor> = []

    /// The screen stays on while any of them is used.
    private func setActive(_ sensor: LuaSurroundingsSensor, _ isActive: Bool) {
        let isAny = lock.withLock {
            if isActive { active.insert(sensor) } else { active.remove(sensor) }
            return !active.isEmpty
        }
        KeepAwake.set(.surroundings, isAny)
    }

    #if targetEnvironment(simulator)
    private var timers: [LuaSurroundingsSensor: DispatchSourceTimer] = [:]

    func isAvailable(_ sensor: LuaSurroundingsSensor) -> Bool { true }

    func authorize(_ sensor: LuaSurroundingsSensor) async throws {}

    func start(_ sensor: LuaSurroundingsSensor, handler: @escaping @Sendable (LuaSurroundingsReading) -> Void) throws {
        setActive(sensor, true)
        let began = ProcessInfo.processInfo.systemUptime
        let interval: TimeInterval = switch sensor {
        case .compass, .head: 1.0 / 30
        case .pressure, .battery, .proximity, .activity: 1
        }
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "AppSurroundings.simulated"))
        timer.schedule(deadline: .now(), repeating: interval)
        timer.setEventHandler {
            handler(Self.simulated(sensor, after: ProcessInfo.processInfo.systemUptime - began))
        }
        timer.resume()
        lock.withLock {
            timers[sensor]?.cancel()
            timers[sensor] = timer
        }
    }

    func stop(_ sensor: LuaSurroundingsSensor) {
        lock.withLock { timers.removeValue(forKey: sensor) }?.cancel()
        setActive(sensor, false)
    }

    /// Someone who walks in a circle up a hill, nods at times, and holds the
    /// phone to their ear for five seconds out of ten.
    private static func simulated(_ sensor: LuaSurroundingsSensor, after time: TimeInterval) -> LuaSurroundingsReading {
        switch sensor {
        case .compass:
            let north = (40 + 6 * time).truncatingRemainder(dividingBy: 360)
            return .compass(magnetic: north - 11.5, north: north, accuracy: 10)
        case .pressure:
            return .pressure(1013.25 - 0.03 * time + 0.01 * sin(time))
        case .battery:
            return .battery(level: 80, state: .unplugged, isLowPower: false)
        case .proximity:
            return .proximity(isNear: time.truncatingRemainder(dividingBy: 10) >= 5)
        case .activity:
            return .activity(time.truncatingRemainder(dividingBy: 20) < 10 ? .walking : .still, confidence: .high)
        case .head:
            let isNodding = time.truncatingRemainder(dividingBy: 6) > 4
            return .head(pitch: isNodding ? 15 * sin(2 * .pi * time * 1.5) : 0, roll: 3 * sin(time),
                         yaw: 5 * sin(time / 2))
        }
    }
    #else
    private let altimeter = CMAltimeter()
    private let activities = CMMotionActivityManager()
    private let headphones = CMHeadphoneMotionManager()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "AppSurroundings"
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
        return queue
    }()

    func isAvailable(_ sensor: LuaSurroundingsSensor) -> Bool {
        switch sensor {
        case .compass: return CLLocationManager.headingAvailable()
        case .pressure: return CMAltimeter.isRelativeAltitudeAvailable()
        case .battery: return true
        case .proximity: return Self.isPhone
        case .activity: return CMMotionActivityManager.isActivityAvailable()
        case .head: return headphones.isDeviceMotionAvailable
        }
    }

    /// iPads have no proximity sensor.
    private static var isPhone: Bool {
        func idiom() -> Bool { MainActor.assumeIsolated { UIDevice.current.userInterfaceIdiom == .phone } }
        return Thread.isMainThread ? idiom() : DispatchQueue.main.sync(execute: idiom)
    }

    func authorize(_ sensor: LuaSurroundingsSensor) async throws {
        switch sensor {
        case .battery, .proximity:
            break
        case .compass:
            // The true north depends on the place. Without permission there
            // is still the magnetic one.
            _ = try await LocationController.shared.authorize()
        case .pressure, .activity, .head:
            // One permission, Motion & Fitness, is for all three. Asking for
            // past activities waits for the user's answer.
            if CMMotionActivityManager.authorizationStatus() == .notDetermined, CMMotionActivityManager.isActivityAvailable() {
                _ = await recentActivity()
            }
            if [.denied, .restricted].contains(CMMotionActivityManager.authorizationStatus()) {
                throw LuaServiceError("this app may not use '\(sensor.rawValue)'; allow it in Settings, under Privacy & Security > Motion & Fitness", .permissionDenied)
            }
        }
    }

    func start(_ sensor: LuaSurroundingsSensor, handler: @escaping @Sendable (LuaSurroundingsReading) -> Void) throws {
        setActive(sensor, true)
        switch sensor {
        case .compass:
            onMain { CompassController.shared.start(handler: handler) }
        case .battery:
            onMain { BatteryController.shared.start(handler: handler) }
        case .proximity:
            onMain { ProximityController.shared.start(handler: handler) }
        case .pressure:
            altimeter.startRelativeAltitudeUpdates(to: queue) { data, _ in
                // From kilopascals.
                if let data { handler(.pressure(data.pressure.doubleValue * 10)) }
            }
        case .activity:
            let first = FirstOnly()
            activities.startActivityUpdates(to: queue) { activity in
                guard let activity else { return }
                first.pass()
                handler(Self.reading(activity))
            }
            // iOS may say nothing until something changes.
            Task { [self] in
                let recent = await recentActivity()
                queue.addOperation { [self] in
                    guard first.pass(), lock.withLock({ active.contains(.activity) }) else { return }
                    handler(recent.map(Self.reading) ?? .activity(.unknown, confidence: .low))
                }
            }
        case .head:
            headphones.startDeviceMotionUpdates(to: queue) { motion, _ in
                guard let attitude = motion?.attitude else { return }
                let degrees = 180 / Double.pi
                // Core Motion counts the yaw counterclockwise.
                handler(.head(pitch: attitude.pitch * degrees, roll: attitude.roll * degrees, yaw: -attitude.yaw * degrees))
            }
        }
    }

    func stop(_ sensor: LuaSurroundingsSensor) {
        switch sensor {
        case .compass: onMain { CompassController.shared.stop() }
        case .battery: onMain { BatteryController.shared.stop() }
        case .proximity: onMain { ProximityController.shared.stop() }
        case .pressure: altimeter.stopRelativeAltitudeUpdates()
        case .activity: activities.stopActivityUpdates()
        case .head: headphones.stopDeviceMotionUpdates()
        }
        setActive(sensor, false)
    }

    private func onMain(_ body: @escaping @MainActor () -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated { body() } }
    }

    /// True once.
    private final class FirstOnly: @unchecked Sendable {
        private let lock = NSLock()
        private var isPassed = false

        @discardableResult func pass() -> Bool {
            lock.withLock {
                defer { isPassed = true }
                return !isPassed
            }
        }
    }

    /// What the person did last, within the last hour.
    private func recentActivity() async -> CMMotionActivity? {
        await withCheckedContinuation { continuation in
            activities.queryActivityStarting(from: Date(timeIntervalSinceNow: -3600), to: Date(), to: queue) { list, _ in
                continuation.resume(returning: list?.last)
            }
        }
    }

    private static func reading(_ activity: CMMotionActivity) -> LuaSurroundingsReading {
        // Someone waiting at a red light is both driving and still.
        let kind: LuaActivity = if activity.automotive {
            .driving
        } else if activity.cycling {
            .cycling
        } else if activity.running {
            .running
        } else if activity.walking {
            .walking
        } else if activity.stationary {
            .still
        } else {
            .unknown
        }
        let confidence: LuaActivityConfidence = switch activity.confidence {
        case .high: .high
        case .medium: .medium
        default: .low
        }
        return .activity(kind, confidence: confidence)
    }
    #endif
}

#if !targetEnvironment(simulator)
/// Core Location wants to be used on the main thread. This has a manager of
/// its own: the true north needs one that also asks for the place, roughly.
@MainActor
private final class CompassController: NSObject, CLLocationManagerDelegate {
    static let shared = CompassController()

    private let manager = CLLocationManager()
    private var handler: (@Sendable (LuaSurroundingsReading) -> Void)?
    private var latest: LuaSurroundingsReading?
    private var timer: Timer?
    private var began = Date()

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        manager.headingFilter = kCLHeadingFilterNone
        manager.headingOrientation = .portrait
    }

    private var knowsPlace: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }

    func start(handler: @escaping @Sendable (LuaSurroundingsReading) -> Void) {
        self.handler = handler
        latest = nil
        began = Date()
        if knowsPlace { manager.startUpdatingLocation() }
        manager.startUpdatingHeading()
        // iOS sends nothing while the phone lies still.
        timer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let latest = self.latest else { return }
                self.handler?(latest)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        handler = nil
        manager.stopUpdatingHeading()
        manager.stopUpdatingLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading heading: CLHeading) {
        let north = heading.trueHeading >= 0 ? heading.trueHeading : nil
        // Negative when the compass must be calibrated: it may be wrong by
        // anything.
        let accuracy = heading.headingAccuracy >= 0 ? heading.headingAccuracy : 180
        let reading = LuaSurroundingsReading.compass(magnetic: heading.magneticHeading, north: north, accuracy: accuracy)
        MainActor.assumeIsolated {
            // The place takes a moment to find.
            if north == nil, knowsPlace, Date().timeIntervalSince(began) < 3 { return }
            latest = reading
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    /// iOS then asks to move the phone about.
    nonisolated func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { true }
}

@MainActor
private final class BatteryController {
    static let shared = BatteryController()

    private var observers: [NSObjectProtocol] = []
    private var handler: (@Sendable (LuaSurroundingsReading) -> Void)?

    func start(handler: @escaping @Sendable (LuaSurroundingsReading) -> Void) {
        stop()
        self.handler = handler
        UIDevice.current.isBatteryMonitoringEnabled = true
        observers = [UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification,
                     Notification.Name.NSProcessInfoPowerStateDidChange].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.send() }
            }
        }
        send()
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        handler = nil
        UIDevice.current.isBatteryMonitoringEnabled = false
    }

    private func send() {
        let device = UIDevice.current
        let state: LuaBatteryState = switch device.batteryState {
        case .unplugged: .unplugged
        case .charging: .charging
        case .full: .full
        default: .unknown
        }
        handler?(.battery(level: device.batteryLevel >= 0 ? Double(device.batteryLevel) * 100 : nil, state: state,
                          isLowPower: ProcessInfo.processInfo.isLowPowerModeEnabled))
    }
}

/// While this is on, iOS switches the screen off when something is close.
@MainActor
private final class ProximityController {
    static let shared = ProximityController()

    private var observer: NSObjectProtocol?
    private var handler: (@Sendable (LuaSurroundingsReading) -> Void)?

    func start(handler: @escaping @Sendable (LuaSurroundingsReading) -> Void) {
        stop()
        self.handler = handler
        UIDevice.current.isProximityMonitoringEnabled = true
        observer = NotificationCenter.default.addObserver(forName: UIDevice.proximityStateDidChangeNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.send() }
        }
        // The sensor says "far" until it has measured.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            MainActor.assumeIsolated { self?.send() }
        }
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        handler = nil
        UIDevice.current.isProximityMonitoringEnabled = false
    }

    private func send() { handler?(.proximity(isNear: UIDevice.current.proximityState)) }
}
#endif
