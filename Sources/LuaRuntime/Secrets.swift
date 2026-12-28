import Foundation
#if canImport(Security)
import Security
#endif

/// Keeps the passwords and keys of the `secrets` library.
public protocol LuaSecretStore: Sendable {
    /// `nil` when there is none with this name.
    func secret(named name: String) throws -> String?
    func setSecret(_ value: String, named name: String) throws
    /// Returns whether there was one.
    func removeSecret(named name: String) throws -> Bool
    func secretNames() throws -> [String]
}

/// Secrets that are gone with the object, for tests.
public final class LuaMemorySecrets: LuaSecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]

    public init() {}

    public func secret(named name: String) -> String? { lock.withLock { values[name] } }
    public func setSecret(_ value: String, named name: String) { lock.withLock { values[name] = value } }
    public func removeSecret(named name: String) -> Bool { lock.withLock { values.removeValue(forKey: name) != nil } }
    public func secretNames() -> [String] { lock.withLock { Array(values.keys) } }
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

    public func setSecret(_ value: String, named name: String) throws {
        let data = Data(value.utf8)
        _ = try withQuery { query -> (OSStatus, Void?) in
            query[kSecAttrAccount] = name
            var status = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
            if status == errSecItemNotFound {
                query[kSecValueData] = data
                query[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                status = SecItemAdd(query as CFDictionary, nil)
            }
            return (status, ())
        }
    }

    public func removeSecret(named name: String) throws -> Bool {
        try withQuery { query -> (OSStatus, Void?) in
            query[kSecAttrAccount] = name
            return (SecItemDelete(query as CFDictionary), ())
        } != nil
    }

    public func secretNames() throws -> [String] {
        try withQuery { query in
            query[kSecReturnAttributes] = true
            query[kSecMatchLimit] = kSecMatchLimitAll
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            let items = result as? [[CFString: Any]] ?? []
            return (status, items.compactMap { $0[kSecAttrAccount] as? String })
        } ?? []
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

extension HostBridge {
    static func secrets(_ call: String, _ request: [String: Any], store: any LuaSecretStore,
                        interface: (any LuaInterfaceHost)?, keepGoing: () -> Bool) throws -> Answer {
        let name = request["name"] as? String ?? ""
        switch call {
        case "get":
            return Answer(value: try store.secret(named: name))
        case "set":
            try store.setSecret(request["value"] as? String ?? "", named: name)
            return Answer()
        case "remove":
            return Answer(value: try store.removeSecret(named: name))
        case "names":
            return Answer(value: try store.secretNames().sorted())
        case "ask":
            if let saved = try store.secret(named: name) { return Answer(value: saved) }
            guard let interface else {
                return .failure("there is no secret '\(name)' yet, and it can only be asked for on screen; "
                                + "run the script in the app once")
            }
            let dialog = LuaDialog(kind: .prompt, title: name,
                                   message: request["message"] as? String ?? "The script keeps it in the keychain.",
                                   buttons: ["Cancel", "Save"], isSecret: true)
            let response = try wait(keepGoing: keepGoing) { await interface.present(dialog) }
            // Keys are pasted, often with a space or a line break.
            let text = (response.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard response.button == 2, !text.isEmpty else { return Answer() }
            try store.setSecret(text, named: name)
            return Answer(value: text)
        default:
            return .failure("unknown secrets call '\(call)'")
        }
    }
}
