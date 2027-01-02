import Foundation
import LuaRuntime

/// The Lua scripts in the app's Documents folder (which the Files app
/// shows), named by their paths in it, such as `main.lua` or
/// `tools/sunset.lua`.
enum ScriptLibrary {
    static var directory: URL { URL.documentsDirectory }

    /// Every `.lua` file in the folder and its subfolders, sorted by name.
    static func scripts() -> [String] { contents().scripts }

    /// The scripts, and the folders they can be in.
    static func contents() -> ScriptContents {
        let root = directory.standardizedFileURL.resolvingSymlinksInPath()
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return ScriptContents() }
        var contents = ScriptContents()
        for case let url as URL in enumerator {
            guard let path = path(of: url) else { continue }
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                contents.folders.append(path)
            } else if url.pathExtension.lowercased() == "lua" {
                contents.scripts.append(path)
            }
        }
        // iOS makes this folder for files that other apps send.
        if !contents.scripts.contains(where: { $0.hasPrefix(inbox + "/") }) {
            contents.folders.removeAll { $0 == inbox || $0.hasPrefix(inbox + "/") }
        }
        contents.scripts.sort { $0.localizedStandardCompare($1) == .orderedAscending }
        contents.folders.sort { $0.localizedStandardCompare($1) == .orderedAscending }
        return contents
    }

    static let inbox = "Inbox"

    /// The path in the folder of the file or folder at `url`, or `nil` when
    /// it is not in there.
    static func path(of url: URL) -> String? {
        let root = directory.standardizedFileURL.resolvingSymlinksInPath().path
        let prefix = root.hasSuffix("/") ? root : root + "/"
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : nil
    }

    /// The name now of the script that a shortcut or widget knows as `name`:
    /// it may have been renamed or moved since.
    static func current(_ name: String) -> String {
        SharedFolder.moves.current(name, in: directory)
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
        // One deleted in the Files app may have had the name.
        if !exists(name) {
            NearbyPhones.shared.forget(scripts: [name])
            startStorageAnew([name])
        }
        // Text that replaces a script may be from someone else.
        SharedFolder.secrets.forget(scripts: [name])
        try text.write(to: url, atomically: true, encoding: .utf8)
        try? SharedFolder.moves.forget(name)
    }

    /// Gives new scripts no stored values of ones that had their names. Those
    /// may have other names now, given in the Files app.
    private static func startStorageAnew(_ names: [String]) {
        SharedFolder.storage.refresh(scripts(), in: directory)
        for name in names { SharedFolder.storage.startAnew(name) }
    }

    /// Whether any of the scripts keeps anything with the `storage` library.
    static func hasStoredValues(_ names: [String]) -> Bool {
        SharedFolder.storage.places(of: names).present.contains {
            (try? LuaStoredValues(url: $0.url).items().isEmpty) != true
        }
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
        moved([(name, new)])
        return new
    }

    /// Moves the script `name` to a folder (`""` for none), and returns its
    /// new name.
    @discardableResult
    static func move(_ name: String, toFolder folder: String) throws -> String {
        try rename(name, to: folder + "/" + (name as NSString).lastPathComponent)
    }

    /// Lets shortcuts and widgets find scripts by their old names.
    private static func moved(_ moves: [(from: String, to: String)]) {
        try? SharedFolder.moves.record(moves)
        HomeWidgets.scriptsMoved(moves)
        NearbyPhones.shared.scriptsMoved(moves)
        SharedFolder.secrets.scriptsMoved(moves)
        SharedFolder.storage.scriptsMoved(moves)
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
        startStorageAnew([copy])
        try FileManager.default.copyItem(at: source, to: destination)
        try? SharedFolder.moves.forget(copy)
        NearbyPhones.shared.forget(scripts: [copy])
        SharedFolder.secrets.forget(scripts: [copy])
        return copy
    }

    /// `name` without `.lua`.
    static func displayName(_ name: String) -> String {
        name.lowercased().hasSuffix(".lua") ? String(name.dropLast(4)) : name
    }

    /// What to call the script `name` when talking to Siri, best first:
    /// `games/dont-wake.lua` is "don't wake" or "dont wake".
    static func spokenNames(_ name: String) -> [String] {
        let file = displayName((name as NSString).lastPathComponent)
        let words = file.split { $0 == "-" || $0 == "_" || $0.isWhitespace }.map(String.init)
        guard !words.isEmpty else { return [file] }
        let plain = words.joined(separator: " ")
        // Siri writes what it hears with apostrophes, which file names leave out.
        let spoken = words.map { word in
            negations.contains(word.lowercased()) ? "\(word.dropLast())'\(word.suffix(1))" : word
        }.joined(separator: " ")
        return spoken == plain ? [plain] : [spoken, plain]
    }

    private static let negations: Set = ["dont", "doesnt", "didnt", "cant", "couldnt", "wont", "wouldnt",
                                         "shouldnt", "isnt", "arent", "wasnt", "werent", "hasnt", "havent"]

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
        try? SharedFolder.moves.forget(deleted: [name])
        NearbyPhones.shared.forget(scripts: [name])
        SharedFolder.secrets.forget(scripts: [name])
        TappedScripts.cancelAll(of: SharedFolder.storage.forget(scripts: [name]))
    }

    // MARK: Folders

    /// The path for a new folder, from what the user typed. Throws when it is
    /// unusable or taken.
    static func newFolderName(_ typed: String) throws -> String {
        let name = try usableFolderName(typed)
        guard !exists(name) else { throw ScriptLibraryError("There is already something named \(name).") }
        return name
    }

    private static func usableFolderName(_ typed: String) throws -> String {
        let parts = typed.split(separator: "/").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let last = parts.last, !last.isEmpty else { throw ScriptLibraryError("Type a name for the folder.") }
        guard !parts.contains(where: { $0.isEmpty || $0.hasPrefix(".") }), parts != [inbox] else {
            throw ScriptLibraryError("\(typed) is not a usable name.")
        }
        return parts.joined(separator: "/")
    }

    /// Creates a folder, and any it is in.
    static func createFolder(_ name: String) throws {
        guard let url = url(for: name) else { throw ScriptLibraryError("\(name) is not a usable name.") }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// Renames a folder to what the user typed, which may move it into
    /// another, and returns its new path.
    @discardableResult
    static func renameFolder(_ name: String, to typed: String) throws -> String {
        var new = try usableFolderName(typed)
        guard new != name else { return name }
        if new.lowercased() != name.lowercased() { new = try newFolderName(typed) }
        guard !new.hasPrefix(name + "/") else { throw ScriptLibraryError("A folder cannot be inside itself.") }
        guard let source = url(for: name), let destination = url(for: new) else {
            throw ScriptLibraryError("\(typed) is not a usable name.")
        }
        let inside = scripts().filter { $0.hasPrefix(name + "/") }
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: source, to: destination)
        moved(inside.map { ($0, new + $0.dropFirst(name.count)) })
        return new
    }

    /// Deletes a folder with everything in it.
    static func deleteFolder(_ name: String) throws {
        guard let url = url(for: name) else { return }
        let inside = scripts().filter { $0.hasPrefix(name + "/") }
        try FileManager.default.removeItem(at: url)
        try? SharedFolder.moves.forget(deleted: inside)
        NearbyPhones.shared.forget(scripts: inside)
        SharedFolder.secrets.forget(scripts: inside)
        TappedScripts.cancelAll(of: SharedFolder.storage.forget(scripts: inside))
    }

    /// Whether there is a folder with this path.
    static func isFolder(_ name: String) -> Bool {
        guard let url = url(for: name) else { return false }
        return (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
    }

    /// Moves a folder that is ready elsewhere to `name`, in place of any that
    /// is there. `new` are the paths of the scripts in it.
    static func addFolder(_ name: String, from source: URL, scripts new: [String]) throws {
        guard let destination = url(for: name) else { throw ScriptLibraryError("\(name) is not a usable name.") }
        let manager = FileManager.default
        let old = Set(scripts().filter { $0.hasPrefix(name + "/") })
        let new = Set(new.map { name + "/" + $0 })
        let aside = source.deletingLastPathComponent().appending(path: "replaced")
        // One deleted in the Files app may have had a script's name.
        let added = Array(new.subtracting(old))
        startStorageAnew(added)
        if exists(name) { try manager.moveItem(at: destination, to: aside) }
        do {
            try manager.moveItem(at: source, to: destination)
        } catch {
            if manager.fileExists(atPath: aside.path) { try? manager.moveItem(at: aside, to: destination) }
            throw error
        }
        try? manager.removeItem(at: aside)
        // As for single scripts: those that are gone take what was theirs with
        // them, and those with another text keep their stored values but get no
        // secrets.
        let gone = Array(old.subtracting(new))
        try? SharedFolder.moves.forget(deleted: gone)
        for script in new { try? SharedFolder.moves.forget(script) }
        NearbyPhones.shared.forget(scripts: gone + added)
        SharedFolder.secrets.forget(scripts: gone + new)
        TappedScripts.cancelAll(of: SharedFolder.storage.forget(scripts: gone))
        // The scripts' files are other ones now.
        SharedFolder.storage.refresh(scripts(), in: directory)
    }

    /// How many files a folder holds, those in its folders included.
    static func fileCount(inFolder name: String) -> Int {
        guard let url = url(for: name), let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: [.isDirectoryKey]) else { return 0 }
        return enumerator.reduce(into: 0) { count, item in
            let values = try? (item as? URL)?.resourceValues(forKeys: [.isDirectoryKey])
            if values?.isDirectory != true { count += 1 }
        }
    }

    // MARK: Modules

    /// What the script `name` says about itself as a module.
    static func module(in name: String) -> LuaModuleInfo? {
        (try? source(of: name)).flatMap(LuaModuleInfo.init(source:))
    }

    /// The modules that each script names in `require` calls but that are not
    /// among the scripts.
    static func missingModules() -> [String: Set<String>] {
        let scripts = scripts()
        let files = Set(scripts)
        var missing: [String: Set<String>] = [:]
        for script in scripts {
            guard let source = try? source(of: script) else { continue }
            let folder = (script as NSString).deletingLastPathComponent
            for match in source.matches(of: #/\brequire\s*\(?\s*["']([^"'\n]+)["']/#) {
                let path = String(match.1).replacingOccurrences(of: ".", with: "/")
                let places = [path + ".lua", path + "/init.lua"]
                let isFound = places.contains(where: files.contains)
                    || (!folder.isEmpty && places.contains { files.contains(folder + "/" + $0) })
                    || LuaModuleInfo.otherPaths(of: String(match.1)).contains { place in
                        [place, folder + "/" + place].contains { files.contains($0) && module(in: $0)?.name == String(match.1) }
                    }
                if !isFound { missing[script, default: []].insert(String(match.1)) }
            }
        }
        return missing
    }
}

/// What the Documents folder holds, by paths in it.
struct ScriptContents: Equatable {
    var scripts: [String] = []
    var folders: [String] = []

    /// A line of the script list.
    struct Row: Identifiable, Equatable {
        var path: String
        var isFolder: Bool
        /// How many folders it is in.
        var depth: Int

        var id: String { isFolder ? path + "/" : path }
        var title: String { (path as NSString).lastPathComponent }
    }

    /// The lines of the list: the folders, with what is in the `open` ones
    /// below them, then the scripts outside folders.
    func rows(open: Set<String>) -> [Row] {
        func rows(in parent: String, depth: Int) -> [Row] {
            func isInside(_ path: String) -> Bool { (path as NSString).deletingLastPathComponent == parent }
            var result: [Row] = []
            for folder in folders where isInside(folder) {
                result.append(Row(path: folder, isFolder: true, depth: depth))
                if open.contains(folder) { result += rows(in: folder, depth: depth + 1) }
            }
            return result + scripts.filter(isInside).map { Row(path: $0, isFolder: false, depth: depth) }
        }
        return rows(in: "", depth: 0)
    }
}

struct ScriptLibraryError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
