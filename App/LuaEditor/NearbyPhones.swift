import Foundation
import LuaRuntime
import Security

/// What the `nearby` library remembers: this phone's name and secret key,
/// and the phones that the user has allowed in each script. All of it is in
/// the iPhone's keychain, out of the reach of scripts, and does not move to
/// another phone with a backup.
final class NearbyPhones: LuaNearbyMemory, @unchecked Sendable {
    static let shared = NearbyPhones()

    /// A phone allowed in a script.
    struct Allowed: Identifiable, Equatable {
        var script: String
        var phoneID: String
        var name: String
        var id: String { script + "\n" + phoneID }
    }

    private struct Records: Codable, Equatable {
        var phoneName: String?
        /// The names of the phones by their IDs, by script.
        var allowed: [String: [String: String]] = [:]
    }

    private enum Item: String {
        case key, records
    }

    private let service: String
    private let lock = NSLock()
    /// Read from the keychain the first time.
    private var _records: Records?
    private var key: Data?

    init(service: String = "nearby") {
        self.service = service
    }

    // MARK: This phone

    func identity() throws -> Data {
        lock.lock()
        defer { lock.unlock() }
        if let key { return key }
        if let saved = try read(.key) {
            key = saved
            return saved
        }
        let new = LuaNearby.makeIdentity()
        try write(new, to: .key)
        key = new
        return new
    }

    var phoneName: String? { records.phoneName }

    /// An empty name makes the next script ask for one.
    func setPhoneName(_ name: String) {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        change { $0.phoneName = name.isEmpty ? nil : name }
    }

    // MARK: Other phones

    func isAllowed(_ id: String, in script: String) -> Bool {
        records.allowed[script]?[id] != nil
    }

    func allow(_ id: String, name: String, in script: String) {
        change { $0.allowed[script, default: [:]][id] = name }
    }

    /// The phones allowed, sorted by script and name.
    var allowed: [Allowed] {
        records.allowed.flatMap { script, phones in
            phones.map { Allowed(script: script, phoneID: $0.key, name: $0.value) }
        }
        .sorted { ($0.script, $0.name, $0.phoneID) < ($1.script, $1.name, $1.phoneID) }
    }

    func forget(_ phone: Allowed) {
        change { records in
            records.allowed[phone.script]?[phone.phoneID] = nil
            if records.allowed[phone.script]?.isEmpty == true { records.allowed[phone.script] = nil }
        }
    }

    // MARK: Scripts

    /// Renamed and moved scripts keep their phones.
    func scriptsMoved(_ moves: [(from: String, to: String)]) {
        change { records in
            let phones = moves.map { records.allowed.removeValue(forKey: $0.from) }
            for (move, phones) in zip(moves, phones) { records.allowed[move.to] = phones }
        }
    }

    /// Later scripts with the names of deleted ones start without phones.
    func forget(scripts: [String]) {
        change { records in
            for script in scripts { records.allowed[script] = nil }
        }
    }

    // MARK: Keychain

    private var records: Records { lock.withLock { loadRecords() } }

    private func loadRecords() -> Records {
        if let _records { return _records }
        // Unreadable for now (the phone is locked): asks again later.
        guard let data = try? read(.records) else { return Records() }
        let records = (try? JSONDecoder().decode(Records.self, from: data)) ?? Records()
        _records = records
        return records
    }

    private func change(_ body: (inout Records) -> Void) {
        lock.withLock {
            let old = loadRecords()
            var records = old
            body(&records)
            guard records != old, let data = try? JSONEncoder().encode(records) else { return }
            // Kept for this run even when it cannot be saved.
            _records = records
            try? write(data, to: .records)
        }
    }

    private func query(_ item: Item) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: item.rawValue]
    }

    /// Returns `nil` when there is no such item; throws when it cannot be
    /// read, so that it is not taken for missing and replaced.
    private func read(_ item: Item) throws -> Data? {
        var query = query(item)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw Self.problem(status) }
        return data
    }

    private func write(_ data: Data, to item: Item) throws {
        var status = SecItemUpdate(query(item) as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            var new = query(item)
            new[kSecValueData] = data
            new[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(new as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Self.problem(status) }
    }

    /// For tests: removes everything.
    func erase() {
        lock.withLock {
            SecItemDelete(query(.key) as CFDictionary)
            SecItemDelete(query(.records) as CFDictionary)
            key = nil
            _records = nil
        }
    }

    private static func problem(_ status: OSStatus) -> LuaServiceError {
        let text = SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)"
        return LuaServiceError("the keychain cannot be used: \(text)", .failed)
    }
}
