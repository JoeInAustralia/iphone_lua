import Foundation
@_exported import LuaCapabilities

// `app.capability`: whether the phone can do something for the script now,
// found out without doing it and without asking the user anything. What goes
// for every phone is in LuaCapabilities; a `LuaCapabilitySource` knows the
// phone at hand, and this puts the two together.

/// Whether the user has allowed something.
public enum LuaPermissionStatus: String, Sendable, CaseIterable {
    case granted, denied
    case notDetermined = "not_determined"
    /// Not for the user to decide, as with Screen Time or a work phone.
    case restricted
    /// iOS does not tell.
    case unknown
}

/// What kind of thing is in the way. Failure codes do not tell a missing
/// sensor from an old iOS, or Bluetooth that is off from a script that runs
/// out of sight.
public enum LuaLimitation: String, Sendable, CaseIterable {
    case hardware
    case version = "ios_version"
    case permission
    /// Where the script runs.
    case context
    /// Something the user has to do once, such as pairing.
    case setup
    /// It may be different in a moment.
    case temporary
}

/// What the phone says about a capability.
public struct LuaCapabilityState: Sendable, Equatable {
    public struct Problem: Sendable, Equatable {
        public var reason: String
        public var limitation: LuaLimitation
        public var code: LuaFailureCode

        public init(_ reason: String, _ limitation: LuaLimitation = .temporary, code: LuaFailureCode = .unavailable) {
            self.reason = reason
            self.limitation = limitation
            self.code = code
        }
    }

    /// Whether the device has the hardware; `nil` when that is not known.
    public var hasHardware: Bool?
    /// `nil` when it is not known.
    public var permission: LuaPermissionStatus?
    /// What is in the way although the device has it and it is allowed.
    public var problem: Problem?
    /// What makes it uncertain that it will work.
    public var note: String?

    public init(hasHardware: Bool? = nil, permission: LuaPermissionStatus? = nil, problem: Problem? = nil,
                note: String? = nil) {
        self.hasHardware = hasHardware
        self.permission = permission
        self.problem = problem
        self.note = note
    }
}

/// Knows what the phone at hand can do. It must not ask the user anything,
/// nor switch anything on.
public protocol LuaCapabilitySource: Sendable {
    func state(of capability: LuaCapability) async -> LuaCapabilityState
    /// Whether the system is at least this version of iOS.
    func hasVersion(_ version: Int) -> Bool
}

extension LuaCapabilitySource {
    public func hasVersion(_ version: Int) -> Bool {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: version, minorVersion: 0, patchVersion: 0))
    }
}

extension LuaExecution {
    var place: LuaCapability.Place {
        if isOnScreen { return .screen }
        return widgetAction == .refresh ? .widgetRefresh : .background
    }
}

/// The result of `app.capability`.
struct CapabilityReport: Equatable {
    var available = true
    var supported: Bool?
    /// `nil` when none is required.
    var permission: LuaPermissionStatus?
    var reason: String?
    var limitation: LuaLimitation?
    var code: LuaFailureCode?

    var fields: [String: Any] {
        var fields: [String: Any] = ["available": available, "permission": permission?.rawValue ?? "not_required"]
        fields["supported"] = supported
        fields["reason"] = reason
        fields["limitation"] = limitation?.rawValue
        fields["code"] = code?.rawValue
        return fields
    }

    private mutating func prevent(_ reason: String, _ limitation: LuaLimitation, _ code: LuaFailureCode) {
        guard available else { return }  // the first is what matters most
        available = false
        self.reason = reason
        self.limitation = limitation
        self.code = code
    }

    /// `isOffered` says whether the app gives the script the library's other
    /// half, without which its functions fail.
    init(_ capability: LuaCapability, state: LuaCapabilityState, hasVersion: Bool, isOffered: Bool,
         place: LuaCapability.Place) {
        let details = capability.details
        let hasHardware = details.hardware == nil ? true : state.hasHardware
        supported = hasVersion && state.problem?.code != .unsupported ? hasHardware : false
        if details.permission != nil { permission = state.permission ?? .unknown }

        if !hasVersion { prevent("this needs iOS \(details.version ?? 0) or later", .version, .unsupported) }
        if hasHardware == false { prevent("this device does not have \(details.hardware ?? "it")", .hardware, .unsupported) }
        if !details.places.contains(place) {
            prevent(place == .widgetRefresh && details.places.contains(.background)
                ? "this does not work when iOS refreshes a widget"
                : "this only works in a script on screen", .context, .unavailable)
        }
        if !isOffered { prevent("this is not available here", .context, .unavailable) }
        if let purpose = details.permission?.purpose, let settings = details.permission?.settings {
            switch permission {
            case .denied?:
                prevent("this app may not \(purpose); allow it in \(settings)", .permission, .permissionDenied)
            case .restricted?:
                prevent("Screen Time, or who manages this device, does not let the app \(purpose)",
                        .permission, .permissionDenied)
            case .notDetermined? where place != .screen && details.permission == .location:
                prevent("iOS asks whether this app may \(purpose) only on screen; run the script in the app once",
                        .permission, .unavailable)
            default: break
            }
        }
        if let problem = state.problem { prevent(problem.reason, problem.limitation, problem.code) }
        guard available else { return }

        var notes: [String] = []
        if let purpose = details.permission?.purpose {
            switch permission {
            case .notDetermined?:
                notes.append("iOS will ask whether this app may \(purpose)"
                    + (place == .screen ? "" : ", perhaps only on screen; run the script in the app once"))
            case .unknown?:
                notes.append("iOS does not say in advance whether this app may \(purpose)")
            default: break
            }
        }
        if let note = state.note { notes.append(note) }
        if !notes.isEmpty { reason = notes.joined(separator: "; ") }
    }
}

extension HostServices {
    func capability(_ request: [String: Any], keepGoing: () -> Bool) throws -> Answer {
        let name = request["name"] as? String ?? ""
        guard let capability = LuaCapability(rawValue: name) else {
            let names = LuaCapability.allCases.map(\.rawValue)
            let similar = names.filter { Self.isSimilar($0, name) }
            return .failure("there is no capability '\(name)' " + (similar.isEmpty
                ? "(use \(names.joined(separator: ", ")))"
                : "(did you mean \(similar.map { "'\($0)'" }.joined(separator: " or "))?)"))
        }
        let source = capabilities
        var state = try HostBridge.wait(keepGoing: keepGoing) { await source?.state(of: capability) ?? LuaCapabilityState() }
        let version = capability.details.version
        if state.problem == nil, let problem = problem(of: capability) { state.problem = problem }
        let report = CapabilityReport(capability, state: state,
                                      hasVersion: version.map { source?.hasVersion($0) ?? true } ?? true,
                                      isOffered: offers(capability), place: execution.place)
        return Answer(value: report.fields)
    }

    /// Whether one is part of the other, or they differ by two letters.
    private static func isSimilar(_ a: String, _ b: String) -> Bool {
        let b = b.lowercased().replacingOccurrences(of: " ", with: "_")
        guard b.count > 2 else { return false }
        if a.contains(b) || b.contains(a) { return true }
        let a = Array(a), b2 = Array(b)
        var row = Array(0...b2.count)
        for i in a.indices {
            var last = row[0]
            row[0] = i + 1
            for j in b2.indices {
                let cost = a[i] == b2[j] ? last : 1 + min(last, row[j], row[j + 1])
                last = row[j + 1]
                row[j + 1] = cost
            }
        }
        return row[b2.count] <= 2
    }

    /// What the runtime knows itself.
    private func problem(of capability: LuaCapability) -> LuaCapabilityState.Problem? {
        switch capability {
        case .smartHome where smartHomes?.paired.isEmpty == true:
            return .init("no smart home hub is paired with this app yet; run smart_home.pair in the app once",
                         .setup, code: .notFound)
        case .widgets where execution.script == nil:
            return .init("only a script with a name can have a widget", .context)
        default:
            return nil
        }
    }

    /// Whether the app gives the script what the functions need.
    private func offers(_ capability: LuaCapability) -> Bool {
        switch capability {
        case .activity, .battery, .compass, .head, .pressure, .proximity, .motion, .magneticField, .liveSensors,
             .liveSteps, .stepHistory, .addresses, .location, .locationUpdates, .bluetooth, .bluetoothAdvertising,
             .camera, .torch, .frontDepth, .backDepth, .photoLibrary, .microphone, .vision, .triggers:
            return sensing?.offers(capability) == true
        case .speaker: return sensing?.offers(.microphone) == true || music != nil || speech != nil
        case .clipboard: return clipboard != nil
        case .faceID: return secrets != nil
        case .fileWriting: return canWriteFiles
        case .haptics: return haptics != nil
        case .homekit: return homes != nil
        case .interface: return interface != nil
        case .internet: return http != nil
        case .localNetwork: return networking != nil || http != nil
        case .webServer: return networking != nil
        case .nearby, .nearbyDistance: return nearby != nil
        case .notifications: return notifications != nil
        case .shortcuts: return shortcuts != nil
        case .smartHome: return smartHomes != nil
        case .timers: return timers != nil
        case .widgets: return widgets != nil
        }
    }
}
