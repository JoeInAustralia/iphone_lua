/// Something that the phone can do for a script, by the name that
/// `app.capability` takes.
///
/// What is written here about each is used twice: by the runtime, to answer
/// `app.capability`, and by the function catalog, to say what a function
/// needs. Whether the phone at hand has it is for a `LuaCapabilitySource` to
/// say. To add one, add a case and its details; the compiler and the tests
/// then tell what else is missing.
public enum LuaCapability: String, Sendable, CaseIterable {
    case activity, addresses
    case backDepth = "back_depth"
    case battery, bluetooth
    case bluetoothAdvertising = "bluetooth_advertising"
    case camera, clipboard, compass
    case faceID = "face_id"
    case fileWriting = "file_writing"
    case frontDepth = "front_depth"
    case haptics, head, homekit, interface, internet
    case liveSensors = "live_sensors"
    case liveSteps = "live_steps"
    case localNetwork = "local_network"
    case location
    case locationUpdates = "location_updates"
    case magneticField = "magnetic_field"
    case microphone, motion, nearby
    case nearbyDistance = "nearby_distance"
    case notifications
    case photoLibrary = "photo_library"
    case pressure, proximity, shortcuts
    case smartHome = "smart_home"
    case speaker
    case stepHistory = "step_history"
    case timers, torch, triggers, vision
    case webServer = "web_server"
    case widgets

    /// Where a script can run.
    public enum Place: Sendable, CaseIterable {
        /// In the open app.
        case screen
        /// Out of sight: for a shortcut, or the button of a widget, a
        /// notification or a timer.
        case background
        /// When iOS refreshes a widget.
        case widgetRefresh
    }

    /// Something that iOS asks the user about.
    public enum Permission: Sendable, CaseIterable {
        case bluetooth, camera, homekit, localNetwork, location, microphone, motion, nearbyInteraction
        case notifications, photos, timers

        /// What the user allows, after "may".
        public var purpose: String {
            switch self {
            case .bluetooth: return "use Bluetooth"
            case .camera: return "use the camera"
            case .homekit: return "use HomeKit"
            case .localNetwork: return "reach devices on your network"
            case .location: return "know your location"
            case .microphone: return "use the microphone"
            case .motion: return "know your motion and fitness"
            case .nearbyInteraction: return "measure distances to other phones"
            case .notifications: return "show notifications"
            case .photos: return "add to Photos"
            case .timers: return "set timers"
            }
        }

        /// Where to allow it after refusing.
        public var settings: String {
            switch self {
            case .bluetooth: return "Settings, under Privacy & Security > Bluetooth"
            case .camera: return "Settings, under Privacy & Security > Camera"
            case .homekit: return "Settings, under Privacy & Security > HomeKit"
            case .localNetwork: return "Settings, under Privacy & Security > Local Network"
            case .location: return "Settings, under Privacy & Security > Location Services"
            case .microphone: return "Settings, under Privacy & Security > Microphone"
            case .motion: return "Settings, under Privacy & Security > Motion & Fitness"
            case .nearbyInteraction: return "Settings, under Privacy & Security > Nearby Interactions"
            case .notifications: return "Settings, under Apps > Lua > Notifications"
            case .photos: return "Settings, under Privacy & Security > Photos"
            case .timers: return "Settings, under Apps > Lua > Alarms & Timers"
            }
        }
    }

    public struct Details: Sendable {
        /// What it is, for documentation: the start of a sentence.
        public var summary: String
        public var places: Set<Place>
        public var permission: Permission?
        /// What the device needs to have, if some do not have it.
        public var hardware: String?
        /// The first version of iOS that has it, if the app runs on older ones.
        public var version: Int?
        /// What the user has to do first.
        public var setup: String?

        init(_ summary: String, _ places: Set<Place>, permission: Permission? = nil, hardware: String? = nil,
             version: Int? = nil, setup: String? = nil) {
            self.summary = summary
            self.places = places
            self.permission = permission
            self.hardware = hardware
            self.version = version
            self.setup = setup
        }
    }

    public var details: Details {
        let onScreen: Set<Place> = [.screen], inApp: Set<Place> = [.screen, .background]
        let anywhere = Set(Place.allCases)
        switch self {
        case .activity:
            return Details("Whether you walk, run, cycle or drive.", inApp, permission: .motion,
                           hardware: "a motion coprocessor")
        case .addresses:
            return Details("Finding addresses and places on the map.", inApp)
        case .backDepth:
            return Details("Measuring shapes with the LiDAR scanner.", onScreen, permission: .camera,
                           hardware: "a LiDAR scanner, which Pro iPhones have")
        case .battery:
            return Details("How full the battery is.", inApp)
        case .bluetooth:
            return Details("Finding and using Bluetooth devices.", onScreen, permission: .bluetooth,
                           hardware: "Bluetooth Low Energy")
        case .bluetoothAdvertising:
            return Details("Letting other devices find this one by Bluetooth.", onScreen, permission: .bluetooth,
                           hardware: "Bluetooth Low Energy")
        case .camera:
            return Details("Photos, videos and what the camera sees.", onScreen, permission: .camera,
                           hardware: "a camera")
        case .clipboard:
            return Details("Reading and changing the clipboard.", inApp)
        case .compass:
            return Details("Which way the phone points.", onScreen, hardware: "a compass")
        case .faceID:
            return Details("Secrets that need Face ID, Touch ID or the passcode.", onScreen, setup: "a passcode")
        case .fileWriting:
            return Details("Creating and changing files.", inApp)
        case .frontDepth:
            return Details("Measuring shapes with the Face ID camera.", onScreen, permission: .camera,
                           hardware: "a Face ID camera")
        case .haptics:
            return Details("Taps and vibrations.", onScreen, hardware: "a vibration motor")
        case .head:
            return Details("How you move your head, by your AirPods.", onScreen, permission: .motion,
                           hardware: "iOS's support for head tracking")
        case .homekit:
            return Details("The accessories and scenes of the Home app.", onScreen, permission: .homekit)
        case .interface:
            return Details("Showing screens, dialogs and a canvas.", onScreen)
        case .internet:
            return Details("A connection to the internet.", anywhere)
        case .liveSensors:
            return Details("Following sensors as they change, and their triggers.", onScreen)
        case .liveSteps:
            return Details("The trigger \"steps\", while you walk.", onScreen, permission: .motion,
                           hardware: "a step counter")
        case .localNetwork:
            return Details("Reaching devices on your own network.", anywhere, permission: .localNetwork)
        case .location:
            return Details("Where the phone is now.", inApp, permission: .location)
        case .locationUpdates:
            return Details("Following where the phone goes.", onScreen, permission: .location)
        case .magneticField:
            return Details("The magnetic field.", onScreen, hardware: "a magnetometer")
        case .microphone:
            return Details("Listening and recording.", onScreen, permission: .microphone)
        case .motion:
            return Details("Acceleration, gravity, rotation and tilt.", onScreen, hardware: "motion sensors")
        case .nearby:
            return Details("Messages between phones near each other.", onScreen, permission: .localNetwork)
        case .nearbyDistance:
            return Details("How far away another phone is.", onScreen, permission: .nearbyInteraction,
                           hardware: "an Ultra Wideband chip, which iPhone 11 and later have, except some such as the SE")
        case .notifications:
            return Details("Showing notifications, now or later.", inApp, permission: .notifications)
        case .photoLibrary:
            return Details("Adding photos and videos to the Photos app.", onScreen, permission: .photos)
        case .pressure:
            return Details("Air pressure and changes of height.", inApp, permission: .motion, hardware: "a barometer")
        case .proximity:
            return Details("Whether something is close to the screen.", onScreen,
                           hardware: "a proximity sensor, which iPads do not have")
        case .shortcuts:
            return Details("Running shortcuts from a script.", onScreen)
        case .smartHome:
            return Details("Devices of a smart home hub.", anywhere, permission: .localNetwork,
                           setup: "a hub paired with smart_home.pair")
        case .speaker:
            return Details("Playing sounds and music, and speaking.", onScreen)
        case .stepHistory:
            return Details("The steps of the last seven days.", inApp, permission: .motion, hardware: "a step counter")
        case .timers:
            return Details("Timers and alarms that ring when the phone is silent.", inApp, permission: .timers, version: 26)
        case .torch:
            return Details("The light beside the back camera.", onScreen, permission: .camera,
                           hardware: "a light beside the camera")
        case .triggers:
            return Details("Responding to Siri, taps, and changes at home.", onScreen)
        case .vision:
            return Details("Finding text, objects and faces in pictures.", inApp)
        case .webServer:
            return Details("Web pages that the script serves.", onScreen, permission: .localNetwork)
        case .widgets:
            return Details("Showing things in Home Screen widgets.", anywhere)
        }
    }

    public static let notInWidgetRefresh = "Does not work when iOS refreshes a widget."

    /// What it takes, in sentences, for documentation.
    public var restrictions: [String] {
        let details = details
        var list: [String] = []
        if details.places == [.screen] {
            list.append("Works only while the script runs on screen.")
        } else if !details.places.contains(.widgetRefresh) {
            list.append(Self.notInWidgetRefresh)
        }
        if let version = details.version { list.append("Needs iOS \(version) or later.") }
        if let hardware = details.hardware { list.append("Needs \(hardware).") }
        if let setup = details.setup { list.append("Needs \(setup).") }
        if let permission = details.permission { list.append("iOS asks whether the app may \(permission.purpose).") }
        return list
    }
}
