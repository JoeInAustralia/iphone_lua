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
        let name = try usableName(typed)
        guard !exists(name) else { throw ScriptLibraryError("There is already a script named \(name).") }
        return name
    }

    private static func usableName(_ typed: String) throws -> String {
        let typed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { throw ScriptLibraryError("Type a name for the script.") }
        let full = typed.lowercased().hasSuffix(".lua") ? typed : typed + ".lua"
        let parts = full.split(separator: "/", omittingEmptySubsequences: true)
        // Names that start with a dot are hidden, so the script would seem lost.
        guard !parts.isEmpty, !parts.contains(where: { $0.hasPrefix(".") }) else {
            throw ScriptLibraryError("\(typed) is not a usable name.")
        }
        return parts.joined(separator: "/")
    }

    /// Creates the script `name` with `text`, and any folders it needs.
    static func create(_ name: String, text: String) throws {
        guard let url = url(for: name) else { throw ScriptLibraryError("\(name) is not a usable name.") }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Renames the script `name` to what the user typed, which may move it to
    /// another folder, and returns its new name.
    @discardableResult
    static func rename(_ name: String, to typed: String) throws -> String {
        var new = try usableName(typed)
        guard new != name else { return name }
        // Where capitals make no difference, the new name can be the same file.
        if new.lowercased() != name.lowercased() { new = try newName(typed) }
        guard let source = url(for: name), let destination = url(for: new) else {
            throw ScriptLibraryError("\(typed) is not a usable name.")
        }
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: source, to: destination)
        return new
    }

    /// Copies the script `name` beside itself, as `main copy.lua`, then
    /// `main copy 2.lua` and so on, and returns the copy's name.
    @discardableResult
    static func duplicate(_ name: String) throws -> String {
        let base = displayName(name) + " copy"
        var copy = base + ".lua"
        var number = 2
        while exists(copy) {
            copy = "\(base) \(number).lua"
            number += 1
        }
        guard let source = url(for: name), let destination = url(for: copy) else {
            throw ScriptLibraryError("\(name) is not a usable name.")
        }
        try FileManager.default.copyItem(at: source, to: destination)
        return copy
    }

    /// `name` without `.lua`.
    static func displayName(_ name: String) -> String {
        name.lowercased().hasSuffix(".lua") ? String(name.dropLast(4)) : name
    }

    /// Puts a sample `main.lua` in the folder the first time the app opens,
    /// unless there are scripts already.
    static func createSampleOnFirstLaunch(defaults: UserDefaults = .standard) {
        let key = "createdSampleScript"
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        guard scripts().isEmpty else { return }
        try? create("main.lua", text: EditorController.sampleProgram)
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
