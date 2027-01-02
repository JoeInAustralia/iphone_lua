import Foundation

/// Libraries that an interpreter opens: the Lua standard libraries and the
/// libraries bundled with the app. The base library is always opened.
public struct LuaLibraries: OptionSet, Hashable, Sendable {
    public let rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }

    public static let package = LuaLibraries(rawValue: 1 << 1)
    public static let coroutine = LuaLibraries(rawValue: 1 << 2)
    public static let table = LuaLibraries(rawValue: 1 << 3)
    public static let io = LuaLibraries(rawValue: 1 << 4)
    public static let os = LuaLibraries(rawValue: 1 << 5)
    public static let string = LuaLibraries(rawValue: 1 << 6)
    public static let math = LuaLibraries(rawValue: 1 << 7)
    public static let utf8 = LuaLibraries(rawValue: 1 << 8)
    public static let debug = LuaLibraries(rawValue: 1 << 9)

    /// JSON encoding and decoding.
    public static let json = LuaLibraries(rawValue: 1 << 10)
    /// Persistent key-value storage, kept in `storageURL` and `sharedStorageURL`.
    public static let storage = LuaLibraries(rawValue: 1 << 12)
    /// File operations, confined to `fileAccess` directories.
    public static let files = LuaLibraries(rawValue: 1 << 11)
    /// Regular expressions (ICU syntax).
    public static let regex = LuaLibraries(rawValue: 1 << 14)
    /// Dates and times: formatting, parsing and calendar arithmetic.
    public static let date = LuaLibraries(rawValue: 1 << 13)
    /// Hashes, HMAC, Base64 and hexadecimal encodings, random bytes and UUIDs.
    public static let crypto = LuaLibraries(rawValue: 1 << 15)
    /// Web requests, made by `LuaConfiguration.http`.
    public static let http = LuaLibraries(rawValue: 1 << 16)
    /// SQLite databases, in `fileAccess` directories or in memory.
    public static let sqlite = LuaLibraries(rawValue: 1 << 17)
    /// The clipboard's text, through `LuaConfiguration.clipboard`.
    public static let clipboard = LuaLibraries(rawValue: 1 << 18)
    /// Local notifications, through `LuaConfiguration.notifications`.
    public static let notifications = LuaLibraries(rawValue: 1 << 19)
    /// Native interface controls, drawn by `LuaConfiguration.interface`.
    public static let ui = LuaLibraries(rawValue: 1 << 20)
    /// The input from a shortcut (`LuaConfiguration.shortcutInput`) and
    /// running shortcuts, through `LuaConfiguration.shortcuts`.
    public static let shortcuts = LuaLibraries(rawValue: 1 << 21)
    /// Drawing: on a canvas shown by `LuaConfiguration.canvas`, and into
    /// images and PDF documents, by `LuaConfiguration.graphics`.
    public static let graphics = LuaLibraries(rawValue: 1 << 22)
    /// The accessories and scenes of the user's homes, through
    /// `LuaConfiguration.homes`.
    public static let homekit = LuaLibraries(rawValue: 1 << 23)
    /// What Home Screen widgets show, through `LuaConfiguration.widgets`.
    /// Its contents are made with `ui`.
    public static let widgets = LuaLibraries(rawValue: 1 << 24)
    /// The phone's motion and magnetic field, and triggers such as being
    /// picked up, through `LuaConfiguration.sensing`.
    public static let sensors = LuaLibraries(rawValue: 1 << 25)
    /// The microphone and playing sounds, through `LuaConfiguration.sensing`.
    public static let sound = LuaLibraries(rawValue: 1 << 26)
    /// Photos, videos and what the camera sees, through
    /// `LuaConfiguration.sensing`.
    public static let camera = LuaLibraries(rawValue: 1 << 27)
    /// Messages between scripts on phones near each other, through
    /// `LuaConfiguration.nearby`.
    public static let nearby = LuaLibraries(rawValue: 1 << 28)
    /// Functions that respond to triggers, whatever these are: something the
    /// `sensors`, `sound`, `camera` and `vision` libraries notice, or a signal from
    /// outside (`LuaSensing.signal(_:)`), through `LuaConfiguration.sensing`.
    public static let trigger = LuaLibraries(rawValue: 1 << 29)
    /// How the script was started (`LuaConfiguration.execution`).
    public static let app = LuaLibraries(rawValue: 1 << 30)
    /// Passwords and keys, kept by `LuaConfiguration.secrets`.
    public static let secrets = LuaLibraries(rawValue: 1 << 31)
    /// Taps and vibrations, through `LuaConfiguration.haptics`.
    public static let haptics = LuaLibraries(rawValue: 1 << 32)
    /// Tunes and songs, played through `LuaConfiguration.music` or saved.
    public static let music = LuaLibraries(rawValue: 1 << 43)
    /// Reading text aloud, through `LuaConfiguration.speech`.
    public static let speech = LuaLibraries(rawValue: 1 << 33)
    /// Where the phone is, through `LuaConfiguration.sensing`, and distances
    /// and directions.
    public static let location = LuaLibraries(rawValue: 1 << 34)
    /// Timers and alarms, through `LuaConfiguration.timers`.
    public static let timers = LuaLibraries(rawValue: 1 << 35)
    /// What is in pictures and in the camera's view: text, objects, faces,
    /// animals, bodies and hands, through `LuaConfiguration.sensing`.
    public static let vision = LuaLibraries(rawValue: 1 << 36)
    /// TCP connections and UDP messages, through
    /// `LuaConfiguration.networking`, as are the four below.
    public static let socket = LuaLibraries(rawValue: 1 << 37)
    /// WebSocket connections.
    public static let websocket = LuaLibraries(rawValue: 1 << 38)
    /// Messages through an MQTT broker.
    public static let mqtt = LuaLibraries(rawValue: 1 << 39)
    /// Web pages that the script makes.
    public static let webserver = LuaLibraries(rawValue: 1 << 40)
    /// Finding and announcing services on the network.
    public static let bonjour = LuaLibraries(rawValue: 1 << 41)
    /// Bluetooth Low Energy devices, through `LuaConfiguration.sensing`.
    public static let bluetooth = LuaLibraries(rawValue: 1 << 42)

    /// Dates in the Hebrew, Islamic, Chinese and other calendars.
    public static let calendar = LuaLibraries(rawValue: 1 << 44)

    /// Zip archives, in `fileAccess` directories.
    public static let zip = LuaLibraries(rawValue: 1 << 45)

    /// Smart home hubs that the app talks to itself, through
    /// `LuaConfiguration.smartHomes`.
    public static let smartHome = LuaLibraries(rawValue: 1 << 46)

    /// Every Lua standard library.
    public static let standard: LuaLibraries = [
        .package, .coroutine, .table, .io, .os, .string, .math, .utf8, .debug,
    ]
    /// Every library bundled with the app.
    public static let bundled: LuaLibraries = [
        .json, .crypto, .date, .calendar, .regex, .files, .zip, .storage, .http, .sqlite, .clipboard, .notifications, .ui,
        .shortcuts, .graphics, .homekit, .smartHome, .widgets, .sensors, .sound, .camera, .nearby, .trigger,
        .app, .secrets, .haptics, .music, .speech, .location, .timers, .vision,
        .socket, .websocket, .mqtt, .webserver, .bonjour, .bluetooth,
    ]
    /// Every library.
    public static let all: LuaLibraries = [.standard, .bundled]
    /// Libraries with no access to files or the system.
    public static let pure: LuaLibraries = [
        .coroutine, .table, .string, .math, .utf8, .json, .crypto, .date, .calendar, .regex,
    ]
}

/// Settings for a `LuaInterpreter`.
public struct LuaConfiguration: Sendable {
    /// Standard libraries to open. Whatever is chosen, functions that cannot
    /// work inside an app (`os.exit`, `os.execute`, `io.popen`,
    /// `package.loadlib`, `debug.sethook`) raise "not supported" errors, and
    /// `load`, `loadfile`, `dofile` and `require` accept only source text.
    public var libraries: LuaLibraries

    /// Maximum memory the Lua state may hold, in bytes. `nil` for no limit.
    public var memoryLimit: Int?

    /// Maximum number of VM instructions for one execution (checked every
    /// 1,000 instructions). `nil` for no limit.
    public var instructionLimit: UInt64?

    /// Maximum duration of one execution, in seconds. `nil` for no limit.
    public var timeLimit: TimeInterval?

    /// Directories the `files` library may use. Relative paths start in
    /// `workingDirectory`. Without any, `files` functions fail with "file access is
    /// not available". (The standard `io` and `os` libraries are not
    /// confined; leave them out of `libraries` to confine file access.)
    public var fileAccess: [LuaFileAccess]

    /// Where relative paths start, with every library: the folder that the
    /// script is in. It gives no access by itself. `nil` for the first of
    /// `fileAccess`.
    public var workingDirectory: URL?

    /// Whether to keep the script from changing, replacing, moving or deleting
    /// `.lua` files that are there, with any library (`io` and `os` too), so
    /// that it cannot make another script do something else. It can still make
    /// new ones.
    public var protectsScripts: Bool

    /// The file where the `storage` library keeps the script's own values, as
    /// JSON. Its directory is created when needed. Interpreters (and
    /// processes) that name the same file share the values. `nil` keeps the
    /// values in memory for the life of the interpreter.
    public var storageURL: URL?

    /// The same for the values that all scripts share, which `storage` uses
    /// with `scope = "shared"`.
    public var sharedStorageURL: URL?

    /// Whether `storage` works with the values of modules too, by the keys
    /// that they have in the file.
    var showsAllStorage = false

    /// Makes the `http` library's requests. `nil` makes them fail with
    /// "not available".
    public var http: (any LuaHTTPClient)?

    /// The clipboard of the `clipboard` library: by default the system's,
    /// where there is one (not on Linux). `nil` makes its functions raise
    /// "not available".
    public var clipboard: (any LuaClipboard)?

    /// Schedules the `notifications` library's notifications: by default
    /// the system's, in an app on iOS or macOS. `nil` makes them fail with
    /// "not available".
    public var notifications: (any LuaNotificationScheduler)?

    /// Runs the timers of the `timers` library. `nil` (the default) makes
    /// them fail with "not available".
    public var timers: (any LuaTimerScheduler)?

    /// Draws the `ui` library's screens and dialogs. `nil` (the default)
    /// makes showing them fail with "not available".
    public var interface: (any LuaInterfaceHost)?

    /// The input a shortcut passed to the script, which `shortcuts.input`
    /// returns: text, with dictionaries and lists as JSON. `nil` when the
    /// script was not run by a shortcut.
    public var shortcutInput: String?

    /// Runs shortcuts for `shortcuts.run`. `nil` (the default) makes it fail
    /// with "not available".
    public var shortcuts: (any LuaShortcutRunner)?

    /// Makes the renderer that the `graphics` library draws with, one for
    /// each interpreter: by default Core Graphics, where there is one (not
    /// on Linux). `nil` makes drawing fail with "not available".
    public var graphics: LuaGraphicsFactory?

    /// Shows the `graphics` library's canvas. `nil` (the default) makes
    /// `graphics.show` fail with "not available"; images can still be made.
    public var canvas: (any LuaCanvasHost)?

    /// Reaches the homes of the `homekit` library. `nil` (the default) makes
    /// its functions fail with "not available".
    public var homes: (any LuaHomeController)?

    /// Reaches the hubs of the `smart_home` library. `nil` (the default) makes
    /// its functions fail with "not available".
    public var smartHomes: LuaSmartHomes?

    /// Takes what the `widgets` library shows on the Home Screen. `nil` (the
    /// default) makes it fail with "not available".
    public var widgets: (any LuaHomeWidgetHost)?

    /// Reads the sensors, the microphone, the camera and the location of the
    /// `sensors`, `sound`, `camera` and `location` libraries, looks at
    /// pictures for `vision`, and passes
    /// signals on to `trigger`.
    /// `nil` (the default) makes their functions fail with "not available".
    public var sensing: LuaSensing?

    /// Connects the `nearby` library to other phones. `nil` (the default)
    /// makes its functions fail with "not available".
    public var nearby: LuaNearby?

    /// Connects the `socket`, `websocket`, `mqtt`, `webserver` and `bonjour`
    /// libraries. `nil` (the default) makes their functions fail with "not
    /// available".
    public var networking: LuaNetworking?

    /// How the script was started, which the `app`, `notifications` and
    /// `timers` libraries tell it, and its name.
    public var execution: LuaExecution

    /// The passwords and keys that the `secrets` library gives the script. `nil` (the
    /// default) makes its functions fail with "not available".
    public var secrets: LuaSecrets?

    /// Makes the taps and vibrations of the `haptics` library. `nil` (the
    /// default) makes its functions fail with "not available".
    public var haptics: (any LuaHapticPlayer)?

    /// Plays the music of the `music` library. `nil` (the default) makes
    /// playing fail with "not available"; music can still be saved.
    public var music: (any LuaMusicPlayer)?

    /// A SoundFont with the instruments of the `music` library, by their
    /// General MIDI numbers. The default is the app's `Instruments.sf2`;
    /// without it, they are computed.
    public var instruments: URL?

    /// Reads text aloud for the `speech` library. `nil` (the default) makes
    /// its functions fail with "not available".
    public var speech: (any LuaSpeaker)?

    /// Knows what the phone at hand can do, for `app.capability`. The
    /// default knows the network and the notifications. With `nil`, what
    /// depends on the phone is reported as unknown.
    public var capabilities: (any LuaCapabilitySource)?

    /// Directories searched by `require` for `name.lua` and
    /// `name/init.lua` (dots in module names become directory separators).
    public var moduleDirectories: [URL]

    public init(libraries: LuaLibraries = .all,
                memoryLimit: Int? = 256 * 1024 * 1024,
                instructionLimit: UInt64? = nil,
                timeLimit: TimeInterval? = nil,
                moduleDirectories: [URL] = [],
                fileAccess: [LuaFileAccess] = [],
                workingDirectory: URL? = nil,
                protectsScripts: Bool = false,
                storageURL: URL? = nil,
                sharedStorageURL: URL? = nil,
                http: (any LuaHTTPClient)? = LuaURLSessionClient.shared,
                clipboard: (any LuaClipboard)? = LuaSystemClipboard.available,
                notifications: (any LuaNotificationScheduler)? = LuaSystemNotifications.available,
                interface: (any LuaInterfaceHost)? = nil,
                shortcutInput: String? = nil,
                shortcuts: (any LuaShortcutRunner)? = nil,
                graphics: LuaGraphicsFactory? = LuaSystemGraphics.factory,
                canvas: (any LuaCanvasHost)? = nil,
                homes: (any LuaHomeController)? = nil,
                smartHomes: LuaSmartHomes? = nil,
                widgets: (any LuaHomeWidgetHost)? = nil,
                sensing: LuaSensing? = nil,
                nearby: LuaNearby? = nil,
                networking: LuaNetworking? = nil,
                execution: LuaExecution = LuaExecution(),
                secrets: LuaSecrets? = nil,
                haptics: (any LuaHapticPlayer)? = nil,
                music: (any LuaMusicPlayer)? = nil,
                instruments: URL? = Bundle.main.url(forResource: "Instruments", withExtension: "sf2"),
                speech: (any LuaSpeaker)? = nil,
                timers: (any LuaTimerScheduler)? = nil,
                capabilities: (any LuaCapabilitySource)? = LuaSystemCapabilities()) {
        self.libraries = libraries
        self.memoryLimit = memoryLimit
        self.instructionLimit = instructionLimit
        self.timeLimit = timeLimit
        self.moduleDirectories = moduleDirectories
        self.fileAccess = fileAccess
        self.workingDirectory = workingDirectory
        self.protectsScripts = protectsScripts
        self.storageURL = storageURL
        self.sharedStorageURL = sharedStorageURL
        self.http = http
        self.clipboard = clipboard
        self.notifications = notifications
        self.interface = interface
        self.shortcutInput = shortcutInput
        self.shortcuts = shortcuts
        self.graphics = graphics
        self.canvas = canvas
        self.homes = homes
        self.smartHomes = smartHomes
        self.widgets = widgets
        self.sensing = sensing
        self.nearby = nearby
        self.networking = networking
        self.execution = execution
        self.secrets = secrets
        self.haptics = haptics
        self.music = music
        self.instruments = instruments
        self.speech = speech
        self.timers = timers
        self.capabilities = capabilities
    }

    /// The `package.path` for `moduleDirectories`.
    var packagePath: String {
        moduleDirectories.flatMap { url -> [String] in
            let dir = url.standardizedFileURL.path
            let prefix = dir.hasSuffix("/") ? dir : dir + "/"
            return [prefix + "?.lua", prefix + "?/init.lua"]
        }.joined(separator: ";")
    }
}

/// A directory that the `files` library may use, with everything in it.
public struct LuaFileAccess: Sendable, Equatable {
    public var directory: URL
    /// Whether scripts may create, change and delete files in it.
    public var isWritable: Bool

    public init(_ directory: URL, writable: Bool = true) {
        self.directory = directory
        self.isWritable = writable
    }
}

/// The stream a piece of output was written to.
public enum LuaOutputStream: Sendable, Equatable {
    case standardOutput
    case standardError
}
