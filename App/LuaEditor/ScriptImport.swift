import Foundation
import LuaRuntime
import UniformTypeIdentifiers

extension UTType {
    /// Lua source files (Info.plist, UTImportedTypeDeclarations).
    static let luaScript = UTType(importedAs: "org.lua.lua", conformingTo: .sourceCode)
}

/// A script from another app, such as one attached to a message, that is not
/// among the user's scripts yet. Nothing here runs it.
struct ScriptImport: Equatable {
    /// The file's name, such as `sunset.lua`.
    let name: String
    let text: String

    /// The editor is not made for more, and no script needs it.
    static let maximumSize = 4 * 1024 * 1024

    init(name: String, data: Data) throws {
        guard (name as NSString).pathExtension.lowercased() == "lua" else {
            throw ScriptLibraryError("\(name) is not a Lua script: its name does not end in .lua.")
        }
        guard data.count <= Self.maximumSize else { throw ScriptLibraryError("\(name) is too large for a script.") }
        guard let text = Self.text(from: data) else { throw ScriptLibraryError("\(name) does not hold text.") }
        // Names that start with a dot are hidden, so the script would seem lost.
        self.name = String(name.drop(while: { $0 == "." }))
        guard self.name.lowercased() != "lua" else { throw ScriptLibraryError("\(name) is not a usable name.") }
        self.text = text
    }

    /// Reads a file that another app or the file picker gives. A copy that
    /// iOS put in the app's own folder for this is removed.
    init(contentsOf url: URL) throws {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        defer { if Self.isInboxCopy(url) { try? FileManager.default.removeItem(at: url) } }
        // The coordinator fetches the file first when it is only in iCloud.
        var coordinatorError: NSError?
        var result: Result<Data, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, error: &coordinatorError) { url in
            result = Result {
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= Self.maximumSize else {
                    throw ScriptLibraryError("\(url.lastPathComponent) is too large for a script.")
                }
                return try Data(contentsOf: url)
            }
        }
        if let coordinatorError { throw coordinatorError }
        guard let data = try result?.get() else {
            throw ScriptLibraryError("\(url.lastPathComponent) could not be read.")
        }
        try self.init(name: url.lastPathComponent, data: data)
    }

    /// Whether `url` is a copy made for this app, in `Documents/Inbox` or
    /// `tmp/...-Inbox`, and not somebody's file.
    static func isInboxCopy(_ url: URL) -> Bool {
        if let path = ScriptLibrary.path(of: url) { return path.hasPrefix(ScriptLibrary.inbox + "/") }
        let temporary = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath().path
        let folder = url.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
        return folder.path.hasPrefix(temporary) && folder.lastPathComponent.hasSuffix("Inbox")
    }

    static func text(from data: Data) -> String? {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            return String(data: data, encoding: .utf16)
        }
        // Compiled Lua, pictures and the like.
        guard !data.contains(0) else { return nil }
        let data = data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252)
            ?? String(data: data, encoding: .isoLatin1)
    }

    /// The user's script that this one may be a version of: the one with its
    /// name, or that had it before it was renamed or moved. A module is a
    /// version of the one that says the same name, and of no other module.
    var existing: String? {
        let same = ScriptLibrary.current(name)
        guard let module else { return ScriptLibrary.exists(same) ? same : nil }
        for path in [same, module.path] + module.otherPaths where ScriptLibrary.exists(path) {
            let other = ScriptLibrary.module(in: path)
            if other?.name == module.name || (path == same && other == nil) { return path }
        }
        return nil
    }

    /// What the script says about itself as a module.
    var module: LuaModuleInfo? { LuaModuleInfo(source: text) }

    /// Adds the script under its own name or, when that is taken, the first
    /// free one of `sunset 2.lua`, `sunset 3.lua` and so on. Returns the name.
    func add() throws -> String {
        // A module whose name is taken by another's file, say a second
        // `tides.lua`, goes where `require` looks for it first.
        var free = module.map { ScriptLibrary.exists(name) && !ScriptLibrary.exists($0.path) ? $0.path : name } ?? name
        var number = 2
        // Shortcuts and widgets use former names too: they must not start
        // running this script instead.
        while ScriptLibrary.exists(ScriptLibrary.current(free)) {
            free = "\(ScriptLibrary.displayName(name)) \(number).lua"
            number += 1
        }
        try ScriptLibrary.create(free, text: text)
        return free
    }
}
