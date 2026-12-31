import Foundation
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif
#if canImport(Security)
import Security
#endif

/// What is known about a secret without reading it.
public struct LuaSecretInfo: Sendable, Equatable, Codable {
    /// The names of the scripts that may use it.
    public var scripts: [String]
    /// Whether the user confirms every use, with Face ID or the passcode.
    public var needsConfirmation: Bool

    public init(scripts: [String] = [], needsConfirmation: Bool = false) {
        self.scripts = scripts
        self.needsConfirmation = needsConfirmation
    }
}

/// Keeps the passwords and keys of the `secrets` library.
public protocol LuaSecretStore: Sendable {
    /// Returns `nil` when there is none with this name. For one that needs
    /// confirmation, asks the user first, giving the `reason`, and throws when
    /// they do not confirm. Not for the main thread.
    func secret(named name: String, reason: String) throws -> String?
    /// Keeps a secret, in place of any with the same name.
    func setSecret(_ value: String, named name: String, info: LuaSecretInfo) throws
    /// Changes who may use a secret that is there.
    func setScripts(_ scripts: [String], ofSecret name: String) throws
    /// Returns whether there was one.
    func removeSecret(named name: String) throws -> Bool
    /// All secrets, by their names.
    func secrets() throws -> [String: LuaSecretInfo]
}

extension LuaSecretStore {
    /// Renamed and moved scripts keep their secrets.
    public func scriptsMoved(_ moves: [(from: String, to: String)]) {
        let new = Dictionary(moves.map { ($0.from, $0.to) }, uniquingKeysWith: { $1 })
        let taken = Set(new.values)
        // A deleted script may have had one of the new names.
        changeScripts { scripts in scripts.compactMap { new[$0] ?? (taken.contains($0) ? nil : $0) } }
    }

    /// Later scripts with the names of these have to ask before they use a
    /// secret.
    public func forget(scripts forgotten: [String]) {
        changeScripts { scripts in scripts.filter { !forgotten.contains($0) } }
    }

    private func changeScripts(_ change: ([String]) -> [String]) {
        for (name, info) in (try? secrets()) ?? [:] {
            let changed = change(info.scripts)
            if changed != info.scripts { try? setScripts(changed, ofSecret: name) }
        }
    }
}

/// Secrets that are gone with the object, for tests.
public final class LuaMemorySecrets: LuaSecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: (value: String, info: LuaSecretInfo)] = [:]
    private let confirm: @Sendable (_ reason: String) -> Bool

    /// `confirm` stands for the user.
    public init(confirm: @escaping @Sendable (_ reason: String) -> Bool = { _ in true }) {
        self.confirm = confirm
    }

    public func secret(named name: String, reason: String) throws -> String? {
        guard let item = lock.withLock({ items[name] }) else { return nil }
        if item.info.needsConfirmation, !confirm(reason) { throw LuaServiceError.unconfirmed(name) }
        return item.value
    }

    public func setSecret(_ value: String, named name: String, info: LuaSecretInfo) {
        lock.withLock { items[name] = (value, info) }
    }

    public func setScripts(_ scripts: [String], ofSecret name: String) {
        lock.withLock { items[name]?.info.scripts = scripts }
    }

    public func removeSecret(named name: String) -> Bool { lock.withLock { items.removeValue(forKey: name) != nil } }
    public func secrets() -> [String: LuaSecretInfo] { lock.withLock { items.mapValues(\.info) } }
}

private extension LuaServiceError {
    static func unconfirmed(_ name: String) -> LuaServiceError {
        LuaServiceError("you did not confirm the use of the secret '\(name)'", .permissionDenied)
    }
}

#if canImport(Security)
/// Secrets in the keychain. They stay on this device, and can be read once
/// it has been unlocked after starting, so also by widgets and automations
/// while it is locked.
///
/// The value of a secret that needs confirmation is in an item of its own,
/// which iOS gives out only after Face ID, Touch ID or the passcode. What is
/// known about it stays with the others, to be read and changed freely.
public final class LuaKeychainSecrets: LuaSecretStore, @unchecked Sendable {
    private let service: String
    private let lock = NSLock()
    /// The app group whose apps and extensions share the secrets.
    private var group: String?

    /// `accessGroup` may be the name of an app group. It is not used when
    /// the app was signed without it.
    public init(service: String, accessGroup: String?) {
        self.service = service
        group = accessGroup
    }

    /// Where the values are that need confirmation.
    private var confirmedService: String { service + ".confirmed" }

    public func secret(named name: String, reason: String) throws -> String? {
        guard let item = try item(named: name) else { return nil }
        guard item.info.needsConfirmation else { return item.value }
        #if canImport(LocalAuthentication)
        let context = try confirm(name, reason: reason)
        defer { context.invalidate() }
        return try withQuery(service: confirmedService) { query in
            query[kSecAttrAccount] = name
            query[kSecReturnData] = true
            query[kSecUseAuthenticationContext] = context
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            return (status, (result as? Data).map { String(decoding: $0, as: UTF8.self) })
        }
        #else
        throw LuaServiceError.unconfirmed(name)
        #endif
    }

    #if canImport(LocalAuthentication)
    /// Asks for Face ID, Touch ID or the passcode, and waits.
    private func confirm(_ name: String, reason: String) throws -> LAContext {
        let context = LAContext()
        try Self.checkPasscode(context)
        let outcome = Outcome()
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { isConfirmed, _ in
            outcome.isConfirmed = isConfirmed
            outcome.isKnown.signal()
        }
        outcome.isKnown.wait()
        guard outcome.isConfirmed else { throw LuaServiceError.unconfirmed(name) }
        return context
    }

    /// Written before the signal and read after it.
    private final class Outcome: @unchecked Sendable {
        let isKnown = DispatchSemaphore(value: 0)
        var isConfirmed = false
    }

    private static func checkPasscode(_ context: LAContext) throws {
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            throw LuaServiceError("secrets that need your confirmation work only on a phone with a passcode", .unavailable)
        }
    }
    #endif

    private func item(named name: String) throws -> (value: String, info: LuaSecretInfo)? {
        try withQuery { query in
            query[kSecAttrAccount] = name
            query[kSecReturnData] = true
            query[kSecReturnAttributes] = true
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            let item = result as? [CFString: Any]
            let value = String(decoding: item?[kSecValueData] as? Data ?? Data(), as: UTF8.self)
            return (status, (value, Self.info(item?[kSecAttrGeneric])))
        }
    }

    public func setSecret(_ value: String, named name: String, info: LuaSecretInfo) throws {
        // Made anew, as changing one would need confirmation.
        try remove(name, service: confirmedService)
        var open = value
        if info.needsConfirmation {
            #if canImport(LocalAuthentication)
            try Self.checkPasscode(LAContext())
            #endif
            guard let control = SecAccessControlCreateWithFlags(
                nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .userPresence, nil) else {
                throw LuaServiceError("the keychain cannot be used", .failed)
            }
            _ = try withQuery(service: confirmedService) { query -> (OSStatus, Void?) in
                query[kSecAttrAccount] = name
                query[kSecValueData] = Data(value.utf8)
                query[kSecAttrAccessControl] = control
                return (SecItemAdd(query as CFDictionary, nil), ())
            }
            open = ""
        }
        let new: [CFString: Any] = [kSecValueData: Data(open.utf8), kSecAttrGeneric: Self.data(info)]
        _ = try withQuery { query -> (OSStatus, Void?) in
            query[kSecAttrAccount] = name
            var status = SecItemUpdate(query as CFDictionary, new as CFDictionary)
            if status == errSecItemNotFound {
                query.merge(new) { $1 }
                query[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                status = SecItemAdd(query as CFDictionary, nil)
            }
            return (status, ())
        }
    }

    public func setScripts(_ scripts: [String], ofSecret name: String) throws {
        guard var info = try item(named: name)?.info else { return }
        info.scripts = scripts
        _ = try withQuery { query -> (OSStatus, Void?) in
            query[kSecAttrAccount] = name
            return (SecItemUpdate(query as CFDictionary, [kSecAttrGeneric: Self.data(info)] as CFDictionary), ())
        }
    }

    public func removeSecret(named name: String) throws -> Bool {
        try remove(name, service: confirmedService)
        return try remove(name, service: service)
    }

    @discardableResult
    private func remove(_ name: String, service: String) throws -> Bool {
        try withQuery(service: service) { query -> (OSStatus, Void?) in
            query[kSecAttrAccount] = name
            return (SecItemDelete(query as CFDictionary), ())
        } != nil
    }

    public func secrets() throws -> [String: LuaSecretInfo] {
        let items: [[CFString: Any]] = try withQuery { query in
            query[kSecReturnAttributes] = true
            query[kSecMatchLimit] = kSecMatchLimitAll
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            return (status, result as? [[CFString: Any]])
        } ?? []
        return items.reduce(into: [:]) { secrets, item in
            guard let name = item[kSecAttrAccount] as? String else { return }
            secrets[name] = Self.info(item[kSecAttrGeneric])
        }
    }

    /// Kept in the item's `kSecAttrGeneric`, which is for the app's own use.
    private static func data(_ info: LuaSecretInfo) -> Data { (try? JSONEncoder().encode(info)) ?? Data() }

    /// Secrets from before scripts had to ask have none.
    private static func info(_ data: Any?) -> LuaSecretInfo {
        (data as? Data).flatMap { try? JSONDecoder().decode(LuaSecretInfo.self, from: $0) } ?? LuaSecretInfo()
    }

    /// Returns `nil` when there is no such item.
    private func withQuery<T>(service: String? = nil, _ body: (inout [CFString: Any]) -> (OSStatus, T?)) throws -> T? {
        try lock.withLock {
            while true {
                var query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service ?? self.service]
                if let group { query[kSecAttrAccessGroup] = group }
                let (status, value) = body(&query)
                switch status {
                case errSecSuccess:
                    return value
                case errSecMissingEntitlement where group != nil:
                    group = nil  // and again, in the app's own keychain
                case errSecItemNotFound:
                    return nil
                case errSecInteractionNotAllowed:
                    throw LuaServiceError("the secrets cannot be read until the phone has been unlocked once", .unavailable)
                default:
                    let text = SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)"
                    throw LuaServiceError("the keychain cannot be used: \(text)", .failed)
                }
            }
        }
    }
}
#endif

/// The `secrets` library for one script. A script uses the secrets that it
/// saved itself; for those of other scripts it needs the user's permission,
/// which is asked for once.
public final class LuaSecrets: @unchecked Sendable {
    /// Who typed the code, when it is not a script and so has no name that
    /// permission could be given to.
    public static let shortcutCode = "Run Lua Code"

    private let script: String
    private let store: any LuaSecretStore
    private let lock = NSLock()
    /// Secrets that the user refused: not asked about again in this run.
    private var refused: Set<String> = []

    /// `script` is the script's name, or `shortcutCode`.
    public init(script: String, store: any LuaSecretStore) {
        self.script = script
        self.store = store
    }

    func handle(_ call: String, _ request: [String: Any], interface: (any LuaInterfaceHost)?,
                keepGoing: () -> Bool) throws -> Answer {
        let name = request["name"] as? String ?? ""
        let all = try store.secrets()
        if call == "names" { return Answer(value: all.filter { $0.value.scripts.contains(script) }.keys.sorted()) }

        let saved = all[name]
        var info = saved ?? LuaSecretInfo()
        if saved != nil, !info.scripts.contains(script) {
            if let problem = try askToUse(name, of: info.scripts, interface: interface, keepGoing: keepGoing) {
                return .failure(problem)
            }
            info.scripts.append(script)
            try store.setScripts(info.scripts, ofSecret: name)
        }
        if info.scripts.isEmpty { info.scripts = [script] }

        // Changing and removing one that needs confirmation needs it too.
        var value: String?
        if saved != nil, call == "get" || call == "ask" || info.needsConfirmation {
            if info.needsConfirmation, interface == nil {
                return .failure("the secret '\(name)' needs your confirmation, which works only on screen", .unavailable)
            }
            value = try store.secret(named: name, reason: "\(script) wants to use the secret “\(name)”.")
        }
        let wasConfirmed = info.needsConfirmation
        if request["confirm"] as? Bool == true { info.needsConfirmation = true }

        switch call {
        case "get":
            return Answer(value: value)
        case "set":
            try store.setSecret(request["value"] as? String ?? "", named: name, info: info)
            return Answer()
        case "remove":
            return Answer(value: try store.removeSecret(named: name))
        case "ask":
            if let value {
                if info.needsConfirmation, !wasConfirmed { try store.setSecret(value, named: name, info: info) }
                return Answer(value: value)
            }
            guard let interface else {
                return .failure("there is no secret '\(name)' yet, and it can only be asked for on screen; "
                                + "run the script in the app once", .unavailable)
            }
            let dialog = LuaDialog(kind: .prompt, title: name,
                                   message: request["message"] as? String ?? "The script keeps it in the keychain.",
                                   buttons: ["Cancel", "Save"], isSecret: true)
            let response = try HostBridge.wait(keepGoing: keepGoing) { await interface.present(dialog) }
            // Keys are pasted, often with a space or a line break.
            let text = (response.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard response.button == 2, !text.isEmpty else { return Answer() }
            try store.setSecret(text, named: name, info: info)
            return Answer(value: text)
        default:
            return .failure("unknown secrets call '\(call)'")
        }
    }

    /// Asks whether the script may use a secret of the scripts `owners`.
    /// Returns what to tell the script when it may not.
    private func askToUse(_ name: String, of owners: [String], interface: (any LuaInterfaceHost)?,
                          keepGoing: () -> Bool) throws -> LuaServiceError? {
        let refusal = LuaServiceError("you did not allow \(script) to use the secret '\(name)'", .permissionDenied)
        if lock.withLock({ refused.contains(name) }) { return refusal }
        guard let interface else {
            return LuaServiceError("the secret '\(name)' belongs to another script; "
                + (script == Self.shortcutCode
                    ? "to use it, save this code as a script, and run that in the app once to allow it"
                    : "run \(script) in the app once to allow it"), .permissionDenied)
        }
        let users = owners.isEmpty ? "No script uses it now." : "It is used by \(owners.joined(separator: ", "))."
        let dialog = LuaDialog(kind: .confirm, title: "Let \(script) use the secret “\(name)”?",
                               message: users + " Allow this only if you trust \(script).",
                               buttons: ["Don’t Allow", "Allow"])
        let response = try HostBridge.wait(keepGoing: keepGoing) { await interface.present(dialog) }
        if response.button == 2 { return nil }
        lock.withLock { _ = refused.insert(name) }
        return refusal
    }
}
