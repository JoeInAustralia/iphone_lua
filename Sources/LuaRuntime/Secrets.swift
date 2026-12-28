import Foundation
#if canImport(Security)
import Security
#endif

/// Keeps the passwords and keys of the `secrets` library, each with the
/// names of the scripts that may use it.
public protocol LuaSecretStore: Sendable {
    /// `nil` when there is none with this name.
    func secret(named name: String) throws -> String?
    /// Keeps a secret, in place of any with the same name.
    func setSecret(_ value: String, named name: String, scripts: [String]) throws
    /// Changes who may use a secret that is there.
    func setScripts(_ scripts: [String], ofSecret name: String) throws
    /// Returns whether there was one.
    func removeSecret(named name: String) throws -> Bool
    /// The scripts that may use each secret, by the secrets' names.
    func scriptsBySecret() throws -> [String: [String]]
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
        for (name, scripts) in (try? scriptsBySecret()) ?? [:] {
            let changed = change(scripts)
            if changed != scripts { try? setScripts(changed, ofSecret: name) }
        }
    }
}

/// Secrets that are gone with the object, for tests.
public final class LuaMemorySecrets: LuaSecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var secrets: [String: (value: String, scripts: [String])] = [:]

    public init() {}

    public func secret(named name: String) -> String? { lock.withLock { secrets[name]?.value } }
    public func setSecret(_ value: String, named name: String, scripts: [String]) {
        lock.withLock { secrets[name] = (value, scripts) }
    }
    public func setScripts(_ scripts: [String], ofSecret name: String) {
        lock.withLock { secrets[name]?.scripts = scripts }
    }
    public func removeSecret(named name: String) -> Bool { lock.withLock { secrets.removeValue(forKey: name) != nil } }
    public func scriptsBySecret() -> [String: [String]] { lock.withLock { secrets.mapValues(\.scripts) } }
}

#if canImport(Security)
/// Secrets in the keychain. They stay on this device, and can be read once
/// it has been unlocked after starting, so also by widgets and automations
/// while it is locked.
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

    public func secret(named name: String) throws -> String? {
        try withQuery { query in
            query[kSecAttrAccount] = name
            query[kSecReturnData] = true
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            return (status, (result as? Data).map { String(decoding: $0, as: UTF8.self) })
        }
    }

    public func setSecret(_ value: String, named name: String, scripts: [String]) throws {
        let new: [CFString: Any] = [kSecValueData: Data(value.utf8), kSecAttrGeneric: Self.data(scripts)]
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
        _ = try withQuery { query -> (OSStatus, Void?) in
            query[kSecAttrAccount] = name
            return (SecItemUpdate(query as CFDictionary, [kSecAttrGeneric: Self.data(scripts)] as CFDictionary), ())
        }
    }

    public func removeSecret(named name: String) throws -> Bool {
        try withQuery { query -> (OSStatus, Void?) in
            query[kSecAttrAccount] = name
            return (SecItemDelete(query as CFDictionary), ())
        } != nil
    }

    public func scriptsBySecret() throws -> [String: [String]] {
        let items = try withQuery { query in
            query[kSecReturnAttributes] = true
            query[kSecMatchLimit] = kSecMatchLimitAll
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            return (status, result as? [[CFString: Any]])
        } ?? []
        return items.reduce(into: [:]) { secrets, item in
            guard let name = item[kSecAttrAccount] as? String else { return }
            secrets[name] = Self.scripts(item[kSecAttrGeneric] as? Data)
        }
    }

    /// The scripts are kept in the item's `kSecAttrGeneric`, which is for the
    /// app's own use.
    private static func data(_ scripts: [String]) -> Data { (try? JSONEncoder().encode(scripts)) ?? Data() }

    /// None for secrets from before scripts had to ask.
    private static func scripts(_ data: Data?) -> [String] {
        data.flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
    }

    /// Returns `nil` when there is no such item.
    private func withQuery<T>(_ body: (inout [CFString: Any]) -> (OSStatus, T?)) throws -> T? {
        try lock.withLock {
            while true {
                var query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service]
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
                    throw LuaServiceError("the secrets cannot be read until the phone has been unlocked once")
                default:
                    let text = SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)"
                    throw LuaServiceError("the keychain cannot be used: \(text)")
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
        let all = try store.scriptsBySecret()
        if call == "names" { return Answer(value: all.filter { $0.value.contains(script) }.keys.sorted()) }
        var scripts = all[name] ?? []
        if all[name] != nil, !scripts.contains(script) {
            if let problem = try askToUse(name, of: scripts, interface: interface, keepGoing: keepGoing) {
                return .failure(problem)
            }
            scripts.append(script)
            try store.setScripts(scripts, ofSecret: name)
        }
        if scripts.isEmpty { scripts = [script] }
        switch call {
        case "get":
            return Answer(value: try store.secret(named: name))
        case "set":
            try store.setSecret(request["value"] as? String ?? "", named: name, scripts: scripts)
            return Answer()
        case "remove":
            return Answer(value: try store.removeSecret(named: name))
        case "ask":
            if let saved = try store.secret(named: name) { return Answer(value: saved) }
            guard let interface else {
                return .failure("there is no secret '\(name)' yet, and it can only be asked for on screen; "
                                + "run the script in the app once")
            }
            let dialog = LuaDialog(kind: .prompt, title: name,
                                   message: request["message"] as? String ?? "The script keeps it in the keychain.",
                                   buttons: ["Cancel", "Save"], isSecret: true)
            let response = try HostBridge.wait(keepGoing: keepGoing) { await interface.present(dialog) }
            // Keys are pasted, often with a space or a line break.
            let text = (response.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard response.button == 2, !text.isEmpty else { return Answer() }
            try store.setSecret(text, named: name, scripts: scripts)
            return Answer(value: text)
        default:
            return .failure("unknown secrets call '\(call)'")
        }
    }

    /// Asks whether the script may use a secret of the scripts `owners`.
    /// Returns what to tell the script when it may not.
    private func askToUse(_ name: String, of owners: [String], interface: (any LuaInterfaceHost)?,
                          keepGoing: () -> Bool) throws -> String? {
        let refusal = "you did not allow \(script) to use the secret '\(name)'"
        if lock.withLock({ refused.contains(name) }) { return refusal }
        guard let interface else {
            return "the secret '\(name)' belongs to another script; "
                + (script == Self.shortcutCode
                    ? "to use it, save this code as a script, and run that in the app once to allow it"
                    : "run \(script) in the app once to allow it")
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
