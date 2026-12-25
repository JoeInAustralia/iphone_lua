import Foundation
import LuaRuntime

/// What a script's Home Screen widgets show, and when to run it again.
public struct HomeWidgetRecord: Sendable, Equatable, Codable {
    /// The script's name in the scripts folder, such as `tools/sunset.lua`.
    public var script: String
    /// When the script last said what to show.
    public var updated: Date
    /// When the script should run again.
    public var nextRefresh: Date
    /// The contents, in the order they show. Empty when the script has never
    /// given any.
    public var entries: [LuaHomeWidgetEntry]
    /// Why the last run failed, if it did.
    public var problem: String?
    /// Whether the widget shows the problem even though it has contents: the
    /// person tapped a button and would otherwise see nothing happen.
    public var showsProblem = false

    /// The entries still to show at `now`, each with the time it starts. The
    /// first is the one that shows at `now`.
    public func timeline(from now: Date) -> [(date: Date, entry: LuaHomeWidgetEntry)] {
        let dated = entries.map { (date: $0.at.map { Date(timeIntervalSince1970: $0) } ?? .distantPast, entry: $0) }
        let current = dated.lastIndex { $0.date <= now } ?? 0
        return dated[min(current, dated.count)...].enumerated().map { index, item in
            (index == 0 ? now : item.date, item.entry)
        }
    }
}

/// Keeps the records, one file for each script, in a folder that the app and
/// its widget extension share.
public struct HomeWidgetStore: Sendable {
    public let directory: URL

    /// How long until a script runs again when it does not say.
    public static let defaultRefresh: TimeInterval = 6 * 3600
    /// iOS updates a widget some 40 to 70 times a day at most.
    public static let minimumRefresh: TimeInterval = 15 * 60
    /// How long until a script that failed runs again.
    public static let retryDelay: TimeInterval = 3600
    /// The largest record, images included: the widget extension has little
    /// memory.
    static let maximumSize = 4 * 1024 * 1024

    public init(directory: URL) {
        self.directory = directory
    }

    private func url(for script: String) -> URL? {
        guard let name = script.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        return directory.appendingPathComponent(name + ".json")
    }

    public func record(for script: String) -> HomeWidgetRecord? {
        guard let url = url(for: script), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(HomeWidgetRecord.self, from: data)
    }

    /// Every record, the last updated first.
    public func records() -> [HomeWidgetRecord] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(HomeWidgetRecord.self, from: Data(contentsOf: $0)) }
            .sorted { $0.updated > $1.updated }
    }

    /// Keeps what `script` gave to show.
    public func save(_ update: LuaHomeWidgetUpdate, for script: String, now: Date = Date()) throws {
        let refresh = max(update.refresh ?? Self.defaultRefresh, Self.minimumRefresh)
        // Entries come in any order; those with the same time stay in theirs.
        let entries = update.entries.enumerated().sorted {
            let (a, b) = ($0.element.at ?? -.infinity, $1.element.at ?? -.infinity)
            return a == b ? $0.offset < $1.offset : a < b
        }.map(\.element)
        try write(HomeWidgetRecord(script: script, updated: now, nextRefresh: now.addingTimeInterval(refresh),
                                   entries: entries))
    }

    /// Notes that running `script` failed. Its contents stay; the widget
    /// shows the problem instead only when `shown` or without contents.
    public func recordProblem(_ message: String, for script: String, shown: Bool = false, now: Date = Date()) {
        var record = record(for: script)
            ?? HomeWidgetRecord(script: script, updated: .distantPast, nextRefresh: now, entries: [])
        record.problem = message
        record.showsProblem = shown
        record.nextRefresh = now.addingTimeInterval(Self.retryDelay)
        try? write(record)
    }

    /// Keeps what the widgets of the script `old` show for its new name.
    public func move(_ old: String, to new: String) {
        guard var record = record(for: old), let url = url(for: old) else { return }
        try? FileManager.default.removeItem(at: url)
        record.script = new
        try? write(record)
    }

    /// Removes the records of scripts that are no longer in `directory`. It
    /// looks for each script now, not in a list made earlier: one created
    /// since then may have filled its widget already.
    public func removeRecords(ofScriptsMissingFrom directory: URL) {
        for record in records()
        where !FileManager.default.fileExists(atPath: directory.appendingPathComponent(record.script).path) {
            if let url = url(for: record.script) { try? FileManager.default.removeItem(at: url) }
        }
    }

    private func write(_ record: HomeWidgetRecord) throws {
        guard let url = url(for: record.script) else { throw LuaServiceError("\(record.script) is not a usable name") }
        let data = try JSONEncoder().encode(record)
        guard data.count <= Self.maximumSize else {
            throw LuaServiceError("the widget's contents are too large (\(data.count / 1024) KB; at most "
                                  + "\(Self.maximumSize / 1024) KB): use fewer or smaller images")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
