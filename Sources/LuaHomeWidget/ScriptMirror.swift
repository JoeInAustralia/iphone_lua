import Foundation

/// Copies the scripts folder to where the widget extension can read it.
///
/// Scripts live in the app's Documents folder, which the Files app shows but
/// the extension cannot reach. The copy is read-only, so that a script the
/// extension runs gets an error, not a lost change, when it writes a file.
public enum ScriptMirror {
    /// Files other than scripts are copied up to this size each...
    static let maximumFileSize = 1024 * 1024
    /// ...and this size in all.
    static let maximumTotalSize = 20 * 1024 * 1024

    private struct Item {
        var url: URL
        var size: Int
        var modified: Date
    }

    /// Brings `destination` up to date with `source`. Returns the names of
    /// the scripts, by their paths in the folder.
    @discardableResult
    public static func sync(from source: URL, to destination: URL) throws -> Set<String> {
        let manager = FileManager.default
        try manager.createDirectory(at: destination, withIntermediateDirectories: true)
        let wanted = items(in: source)
        let scripts = wanted.filter { isScript($0.key) }
        var chosen = scripts
        var total = 0
        for (path, item) in wanted.sorted(by: { $0.key < $1.key }) where !isScript(path) {
            guard item.size <= maximumFileSize, total + item.size <= maximumTotalSize else { continue }
            total += item.size
            chosen[path] = item
        }
        let present = items(in: destination)
        for path in present.keys where chosen[path] == nil {
            try? manager.removeItem(at: destination.appendingPathComponent(path))
        }
        for (path, item) in chosen {
            if let copy = present[path], copy.size == item.size,
               abs(copy.modified.timeIntervalSince(item.modified)) < 0.001 { continue }
            let target = destination.appendingPathComponent(path)
            let folder = target.deletingLastPathComponent()
            // A file may stand where a folder is needed, or the reverse.
            var isDirectory: ObjCBool = false
            if manager.fileExists(atPath: target.path) { try manager.removeItem(at: target) }
            if manager.fileExists(atPath: folder.path, isDirectory: &isDirectory), !isDirectory.boolValue {
                try manager.removeItem(at: folder)
            }
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            // Copied aside first: the extension may read it at any time.
            let partial = folder.appendingPathComponent(".partial-\(UUID().uuidString)")
            do {
                try manager.copyItem(at: item.url, to: partial)
                try manager.setAttributes([.modificationDate: item.modified, .posixPermissions: 0o444],
                                          ofItemAtPath: partial.path)
                try manager.moveItem(at: partial, to: target)
            } catch {
                try? manager.removeItem(at: partial)
                throw error
            }
        }
        return Set(scripts.keys)
    }

    /// The scripts in a folder, sorted by name.
    public static func scripts(in directory: URL) -> [String] {
        items(in: directory).keys.filter(isScript)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private static func isScript(_ path: String) -> Bool {
        path.lowercased().hasSuffix(".lua")
    }

    /// The files in a folder and those inside it, by path.
    private static func items(in directory: URL) -> [String: Item] {
        let root = directory.standardizedFileURL.resolvingSymlinksInPath()
        let prefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return [:] }
        var items: [String: Item] = [:]
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true,
                  let size = values.fileSize, let modified = values.contentModificationDate else { continue }
            let path = url.standardizedFileURL.resolvingSymlinksInPath().path
            guard path.hasPrefix(prefix) else { continue }
            items[String(path.dropFirst(prefix.count))] = Item(url: url, size: size, modified: modified)
        }
        return items
    }
}

/// Moves the values of the `storage` library to where the widget extension
/// can reach them.
public enum SharedStorage {
    /// Copies the values from `old` to `new` unless `new` has some already.
    /// The old file stays, as a backup.
    public static func adopt(from old: URL, to new: URL) throws {
        let manager = FileManager.default
        guard !manager.fileExists(atPath: new.path), manager.fileExists(atPath: old.path) else { return }
        try manager.createDirectory(at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
        let partial = new.deletingLastPathComponent().appendingPathComponent(".partial-\(UUID().uuidString)")
        defer { try? manager.removeItem(at: partial) }
        try manager.copyItem(at: old, to: partial)
        try manager.moveItem(at: partial, to: new)
    }
}
