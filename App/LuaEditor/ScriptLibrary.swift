import Foundation

/// The Lua scripts in the app's Documents folder (which the Files app
/// shows), named by their paths in it, such as `main.lua` or
/// `tools/sunset.lua`.
enum ScriptLibrary {
    static var directory: URL { URL.documentsDirectory }

    /// Every `.lua` file in the folder and its subfolders, sorted by name.
    static func scripts() -> [String] {
        let root = directory.standardizedFileURL.resolvingSymlinksInPath()
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var names: [String] = []
        let prefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        for case let url as URL in enumerator where url.pathExtension.lowercased() == "lua" {
            let path = url.standardizedFileURL.resolvingSymlinksInPath().path
            guard path.hasPrefix(prefix) else { continue }
            names.append(String(path.dropFirst(prefix.count)))
        }
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// The file of the script `name`, or `nil` when the name leads outside
    /// the folder.
    static func url(for name: String) -> URL? {
        let parts = name.split(separator: "/", omittingEmptySubsequences: true)
        guard !parts.isEmpty, !parts.contains(where: { $0 == ".." || $0 == "." }) else { return nil }
        return parts.reduce(directory) { $0.appending(path: String($1)) }
    }

    /// Whether the script `name` exists.
    static func exists(_ name: String) -> Bool {
        guard let url = url(for: name) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// Reads the script `name`.
    static func source(of name: String) throws -> String {
        guard let url = url(for: name), FileManager.default.fileExists(atPath: url.path) else {
            throw ScriptLibraryError("There is no script named \(name).")
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The script name for what the user typed: `.lua` is added when
    /// missing. Throws when the name is unusable or taken.
    static func newName(_ typed: String) throws -> String {
        var name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix("/") { name.removeFirst() }
        guard !name.isEmpty else { throw ScriptLibraryError("Type a name for the script.") }
        if name.lowercased().hasSuffix(".lua") == false { name += ".lua" }
        guard url(for: name) != nil else { throw ScriptLibraryError("\(name) is not a usable name.") }
        guard !exists(name) else { throw ScriptLibraryError("There is already a script named \(name).") }
        return name
    }

    /// Creates the script `name` with `text`, and any folders it needs.
    static func create(_ name: String, text: String) throws {
        guard let url = url(for: name) else { throw ScriptLibraryError("\(name) is not a usable name.") }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    static func delete(_ name: String) throws {
        guard let url = url(for: name) else { return }
        try FileManager.default.removeItem(at: url)
    }
}

struct ScriptLibraryError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
