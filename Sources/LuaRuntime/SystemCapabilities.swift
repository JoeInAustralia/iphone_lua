import Foundation
#if canImport(Network)
import Network
#endif
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif
#if canImport(UserNotifications)
import UserNotifications
#endif

/// What can be found out about the phone without the app's help: its network,
/// its passcode and whether it may show notifications.
public struct LuaSystemCapabilities: LuaCapabilitySource {
    public init() {}

    public func state(of capability: LuaCapability) async -> LuaCapabilityState {
        switch capability {
        case .internet: return await Self.network(isLocal: false)
        case .localNetwork, .webServer, .smartHome: return await Self.network(isLocal: true)
        case .nearby:
            return LuaCapabilityState(
                problem: NearbyChannel.isSupported ? nil
                    : .init("nearby is not available on this system", .version, code: .unsupported),
                note: "Wi-Fi has to be on")
        case .faceID: return Self.confirmation
        case .notifications: return LuaCapabilityState(permission: await Self.notifications())
        default: return LuaCapabilityState()
        }
    }

    private static var confirmation: LuaCapabilityState {
        #if canImport(LocalAuthentication)
        if !LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) {
            return LuaCapabilityState(problem: .init("this needs a phone with a passcode", .setup))
        }
        #endif
        return LuaCapabilityState()
    }

    private static func notifications() async -> LuaPermissionStatus? {
        #if canImport(UserNotifications) && !os(watchOS) && !os(tvOS)
        // There is no notification center in a process that is not an app.
        guard LuaSystemNotifications.available != nil else { return nil }
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        default: return .granted
        }
        #else
        return nil
        #endif
    }

    // MARK: The network

    private static func network(isLocal: Bool) async -> LuaCapabilityState {
        #if canImport(Network)
        let path = await currentPath()
        guard path.status == .unsatisfied else {
            let isNear = path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)
            return LuaCapabilityState(note: isLocal && !isNear
                ? "the phone is not on Wi-Fi, so only devices that use its hotspot can be reached" : nil)
        }
        let reason: String
        switch path.unsatisfiedReason {
        case .cellularDenied: reason = "mobile data is off for this app, and the phone is not on Wi-Fi"
        case .wifiDenied: reason = "this app may not use Wi-Fi"
        default: reason = "the phone is not connected to a network"
        }
        return LuaCapabilityState(problem: .init(reason, .temporary, code: isLocal ? .unavailable : .connectionFailed))
        #else
        return LuaCapabilityState()
        #endif
    }

    #if canImport(Network)
    /// The system tells a new monitor about the network at once.
    private static func currentPath() async -> NWPath {
        let monitor = NWPathMonitor()
        let paths = AsyncStream<NWPath> { continuation in
            monitor.pathUpdateHandler = { continuation.yield($0) }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "LuaSystemCapabilities"))
        }
        for await path in paths { return path }
        return monitor.currentPath  // the script was stopped
    }
    #endif
}
