import Foundation

/// Libraries that an interpreter opens: the Lua standard libraries and the
/// libraries bundled with the app. The base library is always opened.
public struct LuaLibraries: OptionSet, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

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
    /// Regular expressions (ICU syntax).
    public static let regex = LuaLibraries(rawValue: 1 << 14)
    /// Dates and times: formatting, parsing and calendar arithmetic.
    public static let date = LuaLibraries(rawValue: 1 << 13)
    /// Hashes, HMAC, Base64 and hexadecimal encodings, random bytes and UUIDs.
    public static let crypto = LuaLibraries(rawValue: 1 << 15)

    /// Every Lua standard library.
    public static let standard: LuaLibraries = [
        .package, .coroutine, .table, .io, .os, .string, .math, .utf8, .debug,
    ]
    /// Every library bundled with the app.
    public static let bundled: LuaLibraries = [.json, .crypto, .date, .regex]
    /// Every library.
    public static let all: LuaLibraries = [.standard, .bundled]
    /// Libraries with no access to files or the system.
    public static let pure: LuaLibraries = [.coroutine, .table, .string, .math, .utf8, .json, .crypto, .date, .regex]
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

    /// Directories searched by `require` for `name.lua` and
    /// `name/init.lua` (dots in module names become directory separators).
    public var moduleDirectories: [URL]

    public init(libraries: LuaLibraries = .all,
                memoryLimit: Int? = 256 * 1024 * 1024,
                instructionLimit: UInt64? = nil,
                timeLimit: TimeInterval? = nil,
                moduleDirectories: [URL] = []) {
        self.libraries = libraries
        self.memoryLimit = memoryLimit
        self.instructionLimit = instructionLimit
        self.timeLimit = timeLimit
        self.moduleDirectories = moduleDirectories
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

/// The stream a piece of output was written to.
public enum LuaOutputStream: Sendable, Equatable {
    case standardOutput
    case standardError
}
