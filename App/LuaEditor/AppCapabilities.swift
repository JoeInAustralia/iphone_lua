import AVFoundation
import CoreBluetooth
import CoreHaptics
import CoreLocation
import CoreMotion
import LuaRuntime
import NearbyInteraction
import Photos
#if canImport(AlarmKit)
import AlarmKit
#endif

/// What this phone can do and what the user has allowed, for
/// `app.capability`. Nothing here may make iOS ask a question.
struct AppCapabilities: LuaCapabilitySource {
    private let system = LuaSystemCapabilities()

    func state(of capability: LuaCapability) async -> LuaCapabilityState {
        #if targetEnvironment(simulator)
        if Self.simulated.contains(capability) { return LuaCapabilityState(hasHardware: true, permission: .granted) }
        #endif
        switch capability {
        case .camera:
            return camera(AVCaptureDevice.default(for: .video))
        case .frontDepth:
            return camera(AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front))
        case .backDepth:
            return camera(AVCaptureDevice.default(.builtInLiDARDepthCamera, for: .video, position: .back))
        case .torch:
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            var state = camera(device?.hasTorch == true ? device : nil)
            if device?.hasTorch == true, device?.isTorchAvailable == false {
                state.problem = .init("the light cannot be used now; the phone may be too warm")
            }
            return state
        case .photoLibrary:
            return LuaCapabilityState(permission: Self.photos)
        case .microphone:
            return LuaCapabilityState(permission: Self.microphone)
        case .haptics:
            return LuaCapabilityState(hasHardware: AppHaptics.isSupported)

        case .motion:
            return LuaCapabilityState(hasHardware: AppMotionSource.shared.isAvailable(.acceleration))
        case .magneticField:
            return LuaCapabilityState(hasHardware: AppMotionSource.shared.isAvailable(.magneticField))
        case .compass:
            return LuaCapabilityState(hasHardware: AppSurroundings.shared.isAvailable(.compass))
        case .proximity:
            return LuaCapabilityState(hasHardware: AppSurroundings.shared.isAvailable(.proximity))
        case .pressure:
            return motion(AppSurroundings.shared.isAvailable(.pressure))
        case .activity:
            return motion(AppSurroundings.shared.isAvailable(.activity))
        case .head:
            var state = motion(AppSurroundings.shared.isAvailable(.head))
            state.note = "it takes AirPods that can follow your head, connected to this device"
            return state
        case .stepHistory, .liveSteps:
            return motion(AppPedometer.shared.isAvailable)

        case .location, .locationUpdates:
            // Apple warns against asking this on the main thread.
            guard CLLocationManager.locationServicesEnabled() else {
                return LuaCapabilityState(permission: await LocationController.shared.permission, problem: .init(
                    "Location Services are off; turn them on in Settings, under Privacy & Security"))
            }
            return LuaCapabilityState(permission: await LocationController.shared.permission)
        case .bluetooth, .bluetoothAdvertising:
            return await bluetooth()
        case .homekit:
            return LuaCapabilityState(permission: await HomeKitController.shared.permission)
        case .nearbyDistance:
            return LuaCapabilityState(hasHardware: NearbyRanger.shared.isSupported)
        case .timers:
            return timers()

        case .addresses:
            var state = await system.state(of: .internet)
            state.problem?.code = .connectionFailed
            return state
        case .battery, .clipboard, .faceID, .fileWriting, .interface, .internet, .liveSensors, .localNetwork,
             .nearby, .notifications, .shortcuts, .smartHome, .speaker, .triggers, .vision, .webServer, .widgets:
            return await system.state(of: capability)
        }
    }

    #if targetEnvironment(simulator)
    /// What the app makes up in the Simulator.
    private static let simulated: Set<LuaCapability> = [
        .camera, .frontDepth, .backDepth, .torch, .motion, .magneticField, .compass, .proximity, .pressure, .activity,
        .head, .stepHistory, .liveSteps, .bluetooth, .bluetoothAdvertising, .nearbyDistance,
    ]
    #endif

    // MARK: Permissions

    private func camera(_ device: AVCaptureDevice?) -> LuaCapabilityState {
        LuaCapabilityState(hasHardware: device != nil,
                           permission: LuaPermissionStatus(AVCaptureDevice.authorizationStatus(for: .video)))
    }

    private func motion(_ hasHardware: Bool) -> LuaCapabilityState {
        // One permission is for all that need it.
        LuaCapabilityState(hasHardware: hasHardware,
                           permission: LuaPermissionStatus(CMMotionActivityManager.authorizationStatus()))
    }

    private static var microphone: LuaPermissionStatus {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return .granted
        case .denied: return .denied
        case .undetermined: return .notDetermined
        @unknown default: return .unknown
        }
    }

    private static var photos: LuaPermissionStatus {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited: return .granted
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .unknown
        }
    }

    private func timers() -> LuaCapabilityState {
        #if canImport(AlarmKit)
        guard #available(iOS 26.0, *) else { return LuaCapabilityState() }
        switch AlarmManager.shared.authorizationState {
        case .authorized: return LuaCapabilityState(permission: .granted)
        case .denied: return LuaCapabilityState(permission: .denied)
        case .notDetermined: return LuaCapabilityState(permission: .notDetermined)
        @unknown default: return LuaCapabilityState()
        }
        #else
        return LuaCapabilityState(problem: .init("timers need an app built with Xcode 26 or later", .version,
                                                 code: .unsupported))
        #endif
    }

    private func bluetooth() async -> LuaCapabilityState {
        let permission: LuaPermissionStatus
        switch CBManager.authorization {
        case .allowedAlways: permission = .granted
        case .denied: permission = .denied
        case .restricted: permission = .restricted
        case .notDetermined: permission = .notDetermined
        @unknown default: permission = .unknown
        }
        // Looking further would make iOS ask.
        guard permission == .granted else { return LuaCapabilityState(permission: permission) }
        switch await BluetoothSwitch.shared.state() {
        case .poweredOn: return LuaCapabilityState(hasHardware: true, permission: permission)
        case .unsupported: return LuaCapabilityState(hasHardware: false, permission: permission)
        case .poweredOff:
            return LuaCapabilityState(hasHardware: true, permission: permission,
                                      problem: .init("Bluetooth is off (turn it on in Settings)"))
        default:
            return LuaCapabilityState(permission: permission, note: "Bluetooth is not ready yet")
        }
    }
}

/// Whether Bluetooth is on. The manager of `BluetoothController` cannot say,
/// as making that shows an alert when Bluetooth is off.
@MainActor
private final class BluetoothSwitch: NSObject, CBCentralManagerDelegate {
    static let shared = BluetoothSwitch()
    private var manager: CBCentralManager?

    func state() async -> CBManagerState {
        let manager = self.manager ?? CBCentralManager(delegate: self, queue: .main,
                                                       options: [CBCentralManagerOptionShowPowerAlertKey: false])
        self.manager = manager
        // It takes a moment to find out.
        let deadline = Date(timeIntervalSinceNow: 2)
        while manager.state == .unknown || manager.state == .resetting, Date() < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return manager.state
    }

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {}
}

extension LuaPermissionStatus {
    init(_ status: AVAuthorizationStatus) {
        switch status {
        case .authorized: self = .granted
        case .denied: self = .denied
        case .restricted: self = .restricted
        case .notDetermined: self = .notDetermined
        @unknown default: self = .unknown
        }
    }

    init(_ status: CMAuthorizationStatus) {
        switch status {
        case .authorized: self = .granted
        case .denied: self = .denied
        case .restricted: self = .restricted
        case .notDetermined: self = .notDetermined
        @unknown default: self = .unknown
        }
    }

    init(_ status: CLAuthorizationStatus) {
        switch status {
        case .authorizedWhenInUse, .authorizedAlways: self = .granted
        case .denied: self = .denied
        case .restricted: self = .restricted
        case .notDetermined: self = .notDetermined
        @unknown default: self = .unknown
        }
    }
}
