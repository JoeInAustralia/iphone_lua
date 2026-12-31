import CoreMotion
import Foundation
import LuaRuntime

/// Counts steps for the `sensors` library. The Simulator cannot, so there it
/// makes up someone who walks all the time.
final class AppPedometer: LuaPedometer, @unchecked Sendable {
    static let shared = AppPedometer()

    #if targetEnvironment(simulator)
    private static let stepsPerSecond = 2.0
    private let lock = NSLock()
    private var timer: DispatchSourceTimer?

    var isAvailable: Bool { true }

    func steps(from start: Date, to end: Date) async throws -> LuaSteps {
        let steps = Int(end.timeIntervalSince(start) * Self.stepsPerSecond / 24)
        return LuaSteps(steps: steps, distance: Double(steps) * 0.75, floorsUp: 2, floorsDown: 1)
    }

    func start(handler: @escaping @Sendable (Int) -> Void) {
        let began = Date()
        let timer = DispatchSource.makeTimerSource()
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { handler(Int(Date().timeIntervalSince(began) * Self.stepsPerSecond)) }
        timer.resume()
        lock.withLock {
            self.timer?.cancel()
            self.timer = timer
        }
        KeepAwake.set(.steps, true)
    }

    func stop() {
        lock.withLock {
            timer?.cancel()
            timer = nil
        }
        KeepAwake.set(.steps, false)
    }
    #else
    private let pedometer = CMPedometer()

    var isAvailable: Bool { CMPedometer.isStepCountingAvailable() }

    func steps(from start: Date, to end: Date) async throws -> LuaSteps {
        try await withCheckedThrowingContinuation { continuation in
            pedometer.queryPedometerData(from: start, to: end) { data, error in
                if let data {
                    continuation.resume(returning: LuaSteps(steps: data.numberOfSteps.intValue,
                                                            distance: data.distance?.doubleValue,
                                                            floorsUp: data.floorsAscended?.intValue,
                                                            floorsDown: data.floorsDescended?.intValue))
                } else {
                    continuation.resume(throwing: Self.explained(error))
                }
            }
        }
    }

    func start(handler: @escaping @Sendable (Int) -> Void) {
        KeepAwake.set(.steps, true)
        pedometer.startUpdates(from: Date()) { data, _ in
            if let data { handler(data.numberOfSteps.intValue) }
        }
    }

    func stop() {
        pedometer.stopUpdates()
        KeepAwake.set(.steps, false)
    }

    private static func explained(_ error: Error?) -> LuaServiceError {
        if CMPedometer.authorizationStatus() == .denied || CMPedometer.authorizationStatus() == .restricted {
            return LuaServiceError("this app may not count steps; allow it in Settings, under Privacy & Security > Motion & Fitness", .permissionDenied)
        }
        return LuaServiceError("the steps cannot be read now" + (error.map { ": \($0.localizedDescription)" } ?? ""), .failed)
    }
    #endif
}
