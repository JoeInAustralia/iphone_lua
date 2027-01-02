import Foundation
import LuaRuntime

/// Where the values of the `storage` library are: a file for each script, and
/// one for the values that all scripts share.
///
/// The files are named by identifiers that scripts get when they first run,
/// so that values stay with a script whose name changes. The app tells of
/// renames and moves made in it. For those made in the Files app this also
/// remembers the number that the file system gives each script's file.
public struct ScriptStorage: Sendable {
    /// Whose values a file holds.
    public struct Place: Sendable, Equatable, Identifiable {
        /// The script's name, the last known one if it is gone.
        public var script: String
        public var url: URL
        public var id: String { url.lastPathComponent }
    }

    private struct Record: Codable, Equatable {
        var name: String
        /// The number of the script's file, once known.
        var file: UInt64?
        /// The script was deleted elsewhere, and another has its name now.
        var isDetached = false
    }

    private typealias Records = [String: Record]

    private let directory: URL
    /// The values that all scripts share.
    public let shared: URL

    public init(directory: URL, shared: URL) {
        self.directory = directory
        self.shared = shared
    }

    /// The values of code that is in no script: that of Run Lua Code.
    public var code: URL { directory.appendingPathComponent("run-lua-code.json") }

    private func values(_ id: String) -> URL { directory.appendingPathComponent("\(id).json") }

    /// The file with the values of `script`. `scripts` is the folder it is in,
    /// or `nil` in the widget extension, which only has copies.
    public func url(for script: String, in scripts: URL?) -> URL {
        // Without its identifier the script must not seem to have no values.
        // Reading a folder fails, so `storage` tells the script.
        identifier(of: script, in: scripts).map(values) ?? directory
    }

    /// What `script` is known by, whatever its name is later; `nil` when that
    /// cannot be read.
    public func identifier(of script: String, in scripts: URL?) -> String? {
        let file = scripts.flatMap { Self.fileNumber(of: script, in: $0) }
        return try? change { records -> String in
            if let id = Self.find(script, file: file, in: &records) { return id }
            let id = UUID().uuidString
            records[id] = Record(name: script, file: file)
            return id
        }
    }

    /// The identifiers of scripts that are not among `names`. Call `refresh`
    /// first, which knows scripts that got another name.
    public func identifiers(ofScriptsNotIn names: [String]) -> [String] {
        let names = Set(names)
        return ((try? change { $0 }) ?? [:]).filter { $0.value.isDetached || !names.contains($0.value.name) }.map(\.key)
    }

    /// Notes which files the scripts are in now, to know them again when the
    /// Files app renames or moves them.
    public func refresh(_ names: [String], in scripts: URL) {
        let files = names.map { ($0, Self.fileNumber(of: $0, in: scripts)) }
        try? change { records in
            let known = Set(records.values.compactMap(\.file))
            // Those that moved first: others may have their old names.
            for (name, file) in files where file.map(known.contains) == true {
                _ = Self.find(name, file: file, in: &records)
            }
            for (name, file) in files { _ = Self.find(name, file: file, in: &records) }
        }
    }

    /// Notes that scripts got new names.
    public func scriptsMoved(_ moves: [(from: String, to: String)]) {
        let new = Dictionary(moves.map { ($0.from, $0.to) }, uniquingKeysWith: { $1 })
        let taken = Set(new.values)
        try? change { records in
            for (id, record) in records where !record.isDetached {
                if let name = new[record.name] {
                    records[id]?.name = name
                } else if taken.contains(record.name) {
                    records[id]?.isDetached = true
                }
            }
        }
    }

    /// Notes that `script` is a new one. A script deleted in the Files app may
    /// have had its name.
    public func startAnew(_ script: String) {
        try? change { records in
            Self.detach(script, in: &records)
        }
    }

    /// Deletes the values of deleted scripts, and returns their identifiers.
    @discardableResult
    public func forget(scripts: [String]) -> [String] {
        let ids = try? change { records -> [String] in
            let ids = records.filter { !$0.value.isDetached && scripts.contains($0.value.name) }.map(\.key)
            for id in ids { records[id] = nil }
            return ids
        }
        for id in ids ?? [] { delete(values(id)) }
        return ids ?? []
    }

    /// Deletes the values of a script that is gone.
    public func forget(_ place: Place) {
        try? change { records in
            records[place.url.deletingPathExtension().lastPathComponent] = nil
        }
        delete(place.url)
    }

    /// The scripts that have stored something, sorted by name: those among
    /// `names`, and those that are gone.
    public func places(of names: [String]) -> (present: [Place], gone: [Place]) {
        let names = Set(names)
        let kept = ((try? change { $0 }) ?? [:]).filter { FileManager.default.fileExists(atPath: values($0.key).path) }
        func places(_ isPresent: Bool) -> [Place] {
            kept.filter { (!$0.value.isDetached && names.contains($0.value.name)) == isPresent }
                .map { Place(script: $0.value.name, url: values($0.key)) }
                .sorted { $0.script.localizedStandardCompare($1.script) == .orderedAscending }
        }
        return (places(true), places(false))
    }

    // MARK: Records

    /// The identifier of the script `name`, whose record is brought up to date.
    private static func find(_ name: String, file: UInt64?, in records: inout Records) -> String? {
        // The same file is the same script, whatever its name was. Its name
        // decides when the file is a new one, as after each save.
        if let file, let id = records.first(where: { $0.value.file == file })?.key {
            if records[id]?.name != name || records[id]?.isDetached == true { detach(name, in: &records) }
            records[id] = Record(name: name, file: file)
            return id
        }
        guard let id = records.first(where: { $0.value.name == name && !$0.value.isDetached })?.key else { return nil }
        if let file { records[id]?.file = file }
        return id
    }

    private static func detach(_ name: String, in records: inout Records) {
        for (id, record) in records where record.name == name { records[id]?.isDetached = true }
    }

    private static func fileNumber(of script: String, in scripts: URL) -> UInt64? {
        guard let url = HomeWidgetHost.file(script, in: scripts) else { return nil }
        let number = try? FileManager.default.attributesOfItem(atPath: url.path)[.systemFileNumber]
        return (number as? NSNumber)?.uint64Value
    }

    private func delete(_ values: URL) {
        for url in [values, URL(fileURLWithPath: values.path + ".lock")] {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Reads the records and saves them if `body` changed them, while no other
    /// thread or process does.
    private func change<T>(_ body: (inout Records) throws -> T) throws -> T {
        let file = directory.appendingPathComponent("scripts.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lock = open(file.path + ".lock", O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
        guard lock >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { close(lock) }  // which unlocks it
        while flock(lock, LOCK_EX) != 0 {
            guard errno == EINTR else { throw CocoaError(.fileLocking) }
        }
        var records: Records = [:]
        if FileManager.default.fileExists(atPath: file.path) {
            // Unreadable is not the same as empty: that would lose them all.
            let data = try Data(contentsOf: file)
            do {
                records = try JSONDecoder().decode(Records.self, from: data)
            } catch {
                try FileManager.default.moveItem(
                    at: file, to: directory.appendingPathComponent("damaged-\(UUID().uuidString).json"))
            }
        }
        let before = records
        let result = try body(&records)
        if records != before { try JSONEncoder().encode(records).write(to: file, options: .atomic) }
        return result
    }
}

extension LuaConfiguration {
    /// Gives a script its own stored values, and its own ids for notifications
    /// and timers; `nil` is for code that is in no script. `scripts` is as for
    /// `ScriptStorage.url(for:in:)`. Call it after setting `execution`.
    public mutating func separate(_ script: String?, by storage: ScriptStorage, in scripts: URL?) {
        guard let script else {
            storageURL = storage.code
            execution.identifier = storage.code.deletingPathExtension().lastPathComponent
            return
        }
        storageURL = storage.url(for: script, in: scripts)
        execution.identifier = storage.identifier(of: script, in: scripts)
    }
}
