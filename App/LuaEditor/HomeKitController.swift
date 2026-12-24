import HomeKit
import LuaRuntime
import UIKit

/// Reads and controls the user's homes for the `homekit` library.
///
/// iOS lets an app reach accessories only while it is on screen: HomeKit
/// answers `missingEntitlement` ("Handler does not support background
/// access") otherwise. So scripts run by shortcuts, which run in the
/// background, get an error that says so.
@MainActor
final class HomeKitController: NSObject {
    static let shared = HomeKitController()

    nonisolated static let backgroundMessage =
        "HomeKit only works while the app is open on screen, not from a script a shortcut runs in the background"

    /// How long HomeKit may take to load the homes.
    private static let loadingTime: TimeInterval = 10

    /// Made when a script first needs it, since making it asks the user for
    /// access.
    private var manager: HMHomeManager?
    private var isLoaded = false

    private var isInBackground: Bool {
        UIApplication.shared.applicationState == .background
    }

    /// Asks for access if need be, and waits for the user's answer.
    func authorize() async throws -> Bool {
        let manager = self.manager ?? HMHomeManager()
        if self.manager == nil {
            manager.delegate = self
            self.manager = manager
        }
        // There is no limit on the user's time to answer; stopping the
        // script cancels the sleep.
        while !manager.authorizationStatus.contains(.determined) {
            if isInBackground { throw LuaServiceError(Self.backgroundMessage) }
            try await Task.sleep(for: .milliseconds(50))
        }
        return manager.authorizationStatus.contains(.authorized)
    }

    private func loadedHomes() async throws -> [HMHome] {
        guard try await authorize(), let manager else {
            throw LuaServiceError("this app may not use HomeKit (allow it in Settings > Privacy & Security > HomeKit)")
        }
        let deadline = Date(timeIntervalSinceNow: Self.loadingTime)
        while !isLoaded, manager.homes.isEmpty {
            if Date() > deadline {
                throw LuaServiceError(isInBackground ? Self.backgroundMessage : "HomeKit did not answer")
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        return manager.homes
    }

    func homes() async throws -> [LuaHome] {
        try await loadedHomes().map(HomeKitNames.home)
    }

    private func characteristic(_ id: String) async throws -> HMCharacteristic {
        for home in try await loadedHomes() {
            for accessory in home.accessories {
                for service in accessory.services {
                    if let found = service.characteristics.first(where: { $0.uniqueIdentifier.uuidString == id }) {
                        return found
                    }
                }
            }
        }
        throw LuaHomeDeviceError("the accessory is no longer in the home")
    }

    func value(ofCharacteristic id: String) async throws -> LuaHomeValue? {
        let characteristic = try await characteristic(id)
        do {
            try await characteristic.readValue()
        } catch {
            throw scriptError(error)
        }
        return HomeKitNames.value(characteristic.value, format: HomeKitNames.format(of: characteristic))
    }

    func setValue(_ value: LuaHomeValue, ofCharacteristic id: String) async throws {
        let characteristic = try await characteristic(id)
        let new: Any
        switch value {
        case .bool(let value): new = value
        case .string(let value): new = value
        case .number(let value):
            // Accessories with whole-number values refuse fractions.
            new = HomeKitNames.format(of: characteristic) == .int ? NSNumber(value: Int(value.rounded())) : NSNumber(value: value)
        }
        do {
            try await characteristic.writeValue(new)
        } catch {
            throw scriptError(error)
        }
    }

    func runScene(id: String) async throws {
        for home in try await loadedHomes() {
            guard let scene = home.actionSets.first(where: { $0.uniqueIdentifier.uuidString == id }) else { continue }
            do {
                try await home.executeActionSet(scene)
            } catch {
                throw scriptError(error)
            }
            return
        }
        throw LuaHomeDeviceError("the scene is no longer in the home")
    }

    /// Losing access stops the script; trouble with one accessory does not.
    private func scriptError(_ error: Error) -> Error {
        guard let error = error as? HMError else { return error }
        switch error.code {
        case .missingEntitlement:
            return LuaServiceError(UIApplication.shared.applicationState == .active
                ? "this copy of the app was built without the HomeKit capability" : Self.backgroundMessage)
        case .homeAccessNotAuthorized:
            return LuaServiceError("this app may not use HomeKit (allow it in Settings > Privacy & Security > HomeKit)")
        default:
            return LuaHomeDeviceError(error.localizedDescription)
        }
    }
}

extension HomeKitController: HMHomeManagerDelegate {
    nonisolated func homeManagerDidUpdateHomes(_ manager: HMHomeManager) {
        Task { @MainActor in self.isLoaded = true }
    }
}

/// `homekit` for the app's scripts.
struct AppHomeController: LuaHomeController {
    func authorize() async throws -> Bool {
        try await HomeKitController.shared.authorize()
    }

    func homes() async throws -> [LuaHome] {
        try await HomeKitController.shared.homes()
    }

    func value(ofCharacteristic id: String) async throws -> LuaHomeValue? {
        try await HomeKitController.shared.value(ofCharacteristic: id)
    }

    func setValue(_ value: LuaHomeValue, ofCharacteristic id: String) async throws {
        try await HomeKitController.shared.setValue(value, ofCharacteristic: id)
    }

    func runScene(id: String) async throws {
        try await HomeKitController.shared.runScene(id: id)
    }
}

/// Turns HomeKit's objects into what the `homekit` library works with.
enum HomeKitNames {
    static func home(_ home: HMHome) -> LuaHome {
        LuaHome(id: home.uniqueIdentifier.uuidString,
                name: home.name,
                isPrimary: home.isPrimary,
                rooms: home.rooms.map(\.name),
                accessories: home.accessories.map(accessory),
                // HomeKit always has the built-in scenes (Good Morning...),
                // which the Home app hides until they do something.
                scenes: home.actionSets
                    .filter { $0.actionSetType == HMActionSetTypeUserDefined || !$0.actions.isEmpty }
                    .map { LuaHomeScene(id: $0.uniqueIdentifier.uuidString, name: $0.name) })
    }

    private static func accessory(_ accessory: HMAccessory) -> LuaHomeAccessory {
        let services = accessory.services
            .filter { $0.serviceType != HMServiceTypeAccessoryInformation }
            .map { (service: $0, rank: $0.isPrimaryService ? 0 : $0.isUserInteractive ? 1 : 2) }
            .enumerated()
            .sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }
            .map { service($0.element.service) }
            .filter { !$0.characteristics.isEmpty }
        return LuaHomeAccessory(id: accessory.uniqueIdentifier.uuidString,
                                name: accessory.name,
                                room: accessory.room?.name,
                                isReachable: accessory.isReachable,
                                manufacturer: accessory.manufacturer,
                                model: accessory.model,
                                services: services)
    }

    private static func service(_ service: HMService) -> LuaHomeService {
        LuaHomeService(id: service.uniqueIdentifier.uuidString,
                       name: service.name,
                       type: serviceTypes[service.serviceType] ?? service.serviceType.lowercased(),
                       characteristics: service.characteristics.compactMap(characteristic))
    }

    /// `nil` for what scripts have no use for: binary data and names.
    private static func characteristic(_ characteristic: HMCharacteristic) -> LuaHomeCharacteristic? {
        guard characteristic.characteristicType != HMCharacteristicTypeName,
              let format = format(of: characteristic) else { return nil }
        let isReadable = characteristic.properties.contains(HMCharacteristicPropertyReadable)
        let isWritable = characteristic.properties.contains(HMCharacteristicPropertyWritable)
        guard isReadable || isWritable else { return nil }
        let metadata = characteristic.metadata
        return LuaHomeCharacteristic(
            id: characteristic.uniqueIdentifier.uuidString,
            name: characteristicTypes[characteristic.characteristicType] ?? characteristic.characteristicType.lowercased(),
            format: format,
            isReadable: isReadable,
            isWritable: isWritable,
            minimum: metadata?.minimumValue?.doubleValue,
            maximum: metadata?.maximumValue?.doubleValue,
            step: metadata?.stepValue?.doubleValue,
            unit: metadata?.units.flatMap { units[$0] ?? $0 },
            validValues: metadata?.validValues?.map(\.intValue))
    }

    static func format(of characteristic: HMCharacteristic) -> LuaHomeCharacteristic.Format? {
        switch characteristic.metadata?.format {
        case HMCharacteristicMetadataFormatBool: return .bool
        case HMCharacteristicMetadataFormatFloat: return .float
        case HMCharacteristicMetadataFormatString: return .string
        case HMCharacteristicMetadataFormatInt, HMCharacteristicMetadataFormatUInt8,
             HMCharacteristicMetadataFormatUInt16, HMCharacteristicMetadataFormatUInt32,
             HMCharacteristicMetadataFormatUInt64: return .int
        default: return nil
        }
    }

    static func value(_ value: Any?, format: LuaHomeCharacteristic.Format?) -> LuaHomeValue? {
        if let text = value as? String { return .string(text) }
        guard let number = value as? NSNumber else { return nil }
        return format == .bool ? .bool(number.boolValue) : .number(number.doubleValue)
    }

    private static let units = [
        HMCharacteristicMetadataUnitsCelsius: "celsius",
        HMCharacteristicMetadataUnitsFahrenheit: "fahrenheit",
        HMCharacteristicMetadataUnitsPercentage: "percent",
        HMCharacteristicMetadataUnitsArcDegree: "degrees",
        HMCharacteristicMetadataUnitsSeconds: "seconds",
        HMCharacteristicMetadataUnitsLux: "lux",
        HMCharacteristicMetadataUnitsPartsPerMillion: "ppm",
        HMCharacteristicMetadataUnitsMicrogramsPerCubicMeter: "micrograms/m3",
    ]

    static let serviceTypes: [String: String] = {
        var types = commonServiceTypes
        if #available(iOS 18.0, *) {
            types[HMServiceTypeInputSource] = "input_source"
            types[HMServiceTypeTelevision] = "television"
        }
        return types
    }()

    private static let commonServiceTypes = [
        HMServiceTypeAirPurifier: "air_purifier",
        HMServiceTypeAirQualitySensor: "air_quality_sensor",
        HMServiceTypeBattery: "battery",
        HMServiceTypeCameraControl: "camera_control",
        HMServiceTypeCameraRTPStreamManagement: "camera_stream",
        HMServiceTypeCarbonDioxideSensor: "carbon_dioxide_sensor",
        HMServiceTypeCarbonMonoxideSensor: "carbon_monoxide_sensor",
        HMServiceTypeContactSensor: "contact_sensor",
        HMServiceTypeDoor: "door",
        HMServiceTypeDoorbell: "doorbell",
        HMServiceTypeFan: "fan",
        HMServiceTypeFaucet: "faucet",
        HMServiceTypeFilterMaintenance: "filter",
        HMServiceTypeGarageDoorOpener: "garage_door",
        HMServiceTypeHeaterCooler: "heater_cooler",
        HMServiceTypeHumidifierDehumidifier: "humidifier",
        HMServiceTypeHumiditySensor: "humidity_sensor",
        HMServiceTypeIrrigationSystem: "irrigation",
        HMServiceTypeLabel: "label",
        HMServiceTypeLeakSensor: "leak_sensor",
        HMServiceTypeLightSensor: "light_sensor",
        HMServiceTypeLightbulb: "lightbulb",
        HMServiceTypeLockManagement: "lock_management",
        HMServiceTypeLockMechanism: "lock",
        HMServiceTypeMicrophone: "microphone",
        HMServiceTypeMotionSensor: "motion_sensor",
        HMServiceTypeOccupancySensor: "occupancy_sensor",
        HMServiceTypeOutlet: "outlet",
        HMServiceTypeSecuritySystem: "security_system",
        HMServiceTypeSlats: "slats",
        HMServiceTypeSmokeSensor: "smoke_sensor",
        HMServiceTypeSpeaker: "speaker",
        HMServiceTypeStatefulProgrammableSwitch: "stateful_button",
        HMServiceTypeStatelessProgrammableSwitch: "button",
        HMServiceTypeSwitch: "switch",
        HMServiceTypeTemperatureSensor: "temperature_sensor",
        HMServiceTypeThermostat: "thermostat",
        HMServiceTypeValve: "valve",
        HMServiceTypeVentilationFan: "ventilation_fan",
        HMServiceTypeWindow: "window",
        HMServiceTypeWindowCovering: "blind",
    ]

    /// Names for the kinds of value. homekit.lua says what the numbers of
    /// those that are states mean, by these names.
    static let characteristicTypes = [
        HMCharacteristicTypeActive: "active",
        HMCharacteristicTypeAirParticulateDensity: "particulate_density",
        HMCharacteristicTypeAirQuality: "air_quality",
        HMCharacteristicTypeBatteryLevel: "battery_level",
        HMCharacteristicTypeBrightness: "brightness",
        HMCharacteristicTypeCarbonDioxideDetected: "carbon_dioxide_detected",
        HMCharacteristicTypeCarbonDioxideLevel: "carbon_dioxide_level",
        HMCharacteristicTypeCarbonMonoxideDetected: "carbon_monoxide_detected",
        HMCharacteristicTypeCarbonMonoxideLevel: "carbon_monoxide_level",
        HMCharacteristicTypeChargingState: "charging_state",
        HMCharacteristicTypeColorTemperature: "colour_temperature",
        HMCharacteristicTypeContactState: "contact",
        HMCharacteristicTypeCoolingThreshold: "cooling_threshold",
        HMCharacteristicTypeCurrentAirPurifierState: "current_air_purifier",
        HMCharacteristicTypeCurrentDoorState: "current_door",
        HMCharacteristicTypeCurrentFanState: "current_fan",
        HMCharacteristicTypeCurrentHeaterCoolerState: "current_heater_cooler",
        HMCharacteristicTypeCurrentHeatingCooling: "current_heating_cooling",
        HMCharacteristicTypeCurrentHorizontalTilt: "current_horizontal_tilt",
        HMCharacteristicTypeCurrentHumidifierDehumidifierState: "current_humidifier",
        HMCharacteristicTypeCurrentLightLevel: "light_level",
        HMCharacteristicTypeCurrentLockMechanismState: "current_lock",
        HMCharacteristicTypeCurrentPosition: "current_position",
        HMCharacteristicTypeCurrentRelativeHumidity: "humidity",
        HMCharacteristicTypeCurrentSecuritySystemState: "current_security",
        HMCharacteristicTypeCurrentTemperature: "temperature",
        HMCharacteristicTypeCurrentTilt: "current_tilt",
        HMCharacteristicTypeCurrentVerticalTilt: "current_vertical_tilt",
        HMCharacteristicTypeDehumidifierThreshold: "dehumidifier_threshold",
        HMCharacteristicTypeFilterChangeIndication: "filter_change",
        HMCharacteristicTypeFilterLifeLevel: "filter_life",
        HMCharacteristicTypeHeatingThreshold: "heating_threshold",
        HMCharacteristicTypeHoldPosition: "hold_position",
        HMCharacteristicTypeHue: "hue",
        HMCharacteristicTypeHumidifierThreshold: "humidifier_threshold",
        HMCharacteristicTypeInUse: "in_use",
        HMCharacteristicTypeLeakDetected: "leak",
        HMCharacteristicTypeLockPhysicalControls: "lock_controls",
        HMCharacteristicTypeMotionDetected: "motion",
        HMCharacteristicTypeMute: "mute",
        HMCharacteristicTypeNitrogenDioxideDensity: "nitrogen_dioxide_density",
        HMCharacteristicTypeObstructionDetected: "obstruction",
        HMCharacteristicTypeOccupancyDetected: "occupancy",
        HMCharacteristicTypeOutletInUse: "outlet_in_use",
        HMCharacteristicTypeOzoneDensity: "ozone_density",
        HMCharacteristicTypePM10Density: "pm10_density",
        HMCharacteristicTypePM2_5Density: "pm2_5_density",
        HMCharacteristicTypePositionState: "position_state",
        HMCharacteristicTypePowerState: "on",
        HMCharacteristicTypeRemainingDuration: "remaining_duration",
        HMCharacteristicTypeRotationDirection: "rotation_direction",
        HMCharacteristicTypeRotationSpeed: "rotation_speed",
        HMCharacteristicTypeSaturation: "saturation",
        HMCharacteristicTypeSetDuration: "set_duration",
        HMCharacteristicTypeSmokeDetected: "smoke",
        HMCharacteristicTypeStatusActive: "status_active",
        HMCharacteristicTypeStatusFault: "fault",
        HMCharacteristicTypeStatusLowBattery: "low_battery",
        HMCharacteristicTypeStatusTampered: "tampered",
        HMCharacteristicTypeSulphurDioxideDensity: "sulphur_dioxide_density",
        HMCharacteristicTypeSwingMode: "swing",
        HMCharacteristicTypeTargetAirPurifierState: "target_air_purifier",
        HMCharacteristicTypeTargetDoorState: "target_door",
        HMCharacteristicTypeTargetFanState: "target_fan",
        HMCharacteristicTypeTargetHeaterCoolerState: "target_heater_cooler",
        HMCharacteristicTypeTargetHeatingCooling: "target_heating_cooling",
        HMCharacteristicTypeTargetHorizontalTilt: "target_horizontal_tilt",
        HMCharacteristicTypeTargetHumidifierDehumidifierState: "target_humidifier",
        HMCharacteristicTypeTargetLockMechanismState: "target_lock",
        HMCharacteristicTypeTargetPosition: "target_position",
        HMCharacteristicTypeTargetRelativeHumidity: "target_humidity",
        HMCharacteristicTypeTargetSecuritySystemState: "target_security",
        HMCharacteristicTypeTargetTemperature: "target_temperature",
        HMCharacteristicTypeTargetTilt: "target_tilt",
        HMCharacteristicTypeTargetVerticalTilt: "target_vertical_tilt",
        HMCharacteristicTypeTemperatureUnits: "temperature_units",
        HMCharacteristicTypeVolatileOrganicCompoundDensity: "organic_compound_density",
        HMCharacteristicTypeVolume: "volume",
        HMCharacteristicTypeWaterLevel: "water_level",
    ]
}
