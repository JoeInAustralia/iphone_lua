import Foundation
import LuaRuntime

/// A folder of scripts and their files from a zip archive, which is not among
/// the user's scripts yet. It is unpacked outside the scripts folder, so that
/// the user can see what is in it first. Nothing here runs it.
struct FolderImport: Identifiable, Sendable {
    /// A file in the folder.
    struct File: Identifiable, Sendable, Equatable {
        var path: String
        var size: Int
        var id: String { path }
        var isScript: Bool { path.lowercased().hasSuffix(".lua") }
    }

    let id: UUID
    /// The folder's name, such as `game`.
    let name: String
    let files: [File]
    /// Whether the user has a folder with this name and these very files.
    let isPresent: Bool
    /// Whether the user has another folder with this name.
    let isTaken: Bool
    /// The unpacked files, until they are added.
    private let unpacked: URL

    static func isArchive(_ url: URL) -> Bool { url.pathExtension.lowercased() == "zip" }

    /// Unpacks an archive that another app or the file picker gives. A copy
    /// that iOS put in the app's own folder for this is removed.
    init(contentsOf url: URL) throws {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        defer { if ScriptImport.isInboxCopy(url) { try? FileManager.default.removeItem(at: url) } }
        // The coordinator fetches the file first when it is only in iCloud.
        var coordinatorError: NSError?
        var result: Result<FolderImport, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, error: &coordinatorError) { file in
            result = Result { try FolderImport(archive: file, named: url.deletingPathExtension().lastPathComponent) }
        }
        if let coordinatorError { throw coordinatorError }
        guard let folder = try result?.get() else {
            throw ScriptLibraryError("\(url.lastPathComponent) could not be read.")
        }
        self = folder
    }

    private init(archive url: URL, named archiveName: String) throws {
        let archive = try LuaZipArchive(contentsOf: url)
        // Hidden files, and those that Macs add, would only take up space.
        func isWanted(_ entry: LuaZipArchive.Entry) -> Bool {
            !entry.name.split(separator: "/").contains { $0.hasPrefix(".") || $0 == "__MACOSX" }
        }
        let entries = archive.entries.filter(isWanted)
        guard entries.contains(where: { !$0.isDirectory }) else {
            throw ScriptLibraryError("\(url.lastPathComponent) holds no files.")
        }
        // Most archives hold one folder with everything in it.
        let tops = Set(entries.map { $0.name.prefix { $0 != "/" } })
        let isOneFolder = tops.count == 1 && !entries.contains { !$0.isDirectory && !$0.name.contains("/") }
        let top = isOneFolder ? tops.first.map(String.init) : nil
        let name = Self.usableName(top ?? archiveName)
        let unpacked = try TemporaryFolder.make().appending(path: "contents")
        do {
            try FileManager.default.createDirectory(at: unpacked, withIntermediateDirectories: true)
            try archive.extract(to: unpacked, place: { entry in
                guard isWanted(entry) else { return nil }
                guard let top else { return entry.name }
                return entry.name == top ? nil : String(entry.name.dropFirst(top.count + 1))
            })
            let paths = try Self.paths(in: unpacked)
            for path in paths where path.lowercased().hasSuffix(".lua") {
                try Self.useUnicode(unpacked.appending(path: path))
            }
            files = try paths.map { path in
                let values = try FileManager.default.attributesOfItem(atPath: unpacked.appending(path: path).path)
                return File(path: path, size: (values[.size] as? NSNumber)?.intValue ?? 0)
            }
            isPresent = Self.isSame(unpacked, paths, as: name)
            isTaken = !isPresent && ScriptLibrary.isFolder(name)
        } catch {
            try? FileManager.default.removeItem(at: unpacked.deletingLastPathComponent())
            throw error
        }
        id = UUID()
        self.name = name
        self.unpacked = unpacked
    }

    /// Names that start with a dot are hidden, and iOS uses Inbox.
    private static func usableName(_ name: String) -> String {
        let name = name.drop { $0 == "." }.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
        return name.isEmpty || name == ScriptLibrary.inbox ? "Imported" : name
    }

    /// Scripts in other encodings become UTF-8, as when they come alone.
    private static func useUnicode(_ url: URL) throws {
        let data = try Data(contentsOf: url)
        guard data.count <= ScriptImport.maximumSize, let text = ScriptImport.text(from: data),
              Data(text.utf8) != data else { return }
        try Data(text.utf8).write(to: url)
    }

    /// The files in a folder and its folders, sorted.
    private static func paths(in folder: URL) throws -> [String] {
        try LuaZipArchive.items(in: folder, prefix: "").filter { $0.file != nil }.map(\.name)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private static func isSame(_ folder: URL, _ files: [String], as name: String) -> Bool {
        guard let own = ScriptLibrary.url(for: name), let present = try? paths(in: own), present == files else { return false }
        return files.allSatisfy {
            FileManager.default.contentsEqual(atPath: folder.appending(path: $0).path, andPath: own.appending(path: $0).path)
        }
    }

    private var scripts: [String] { files.filter(\.isScript).map(\.path) }

    /// Adds the folder under its own name or, when that is taken, the first
    /// free one of `game 2`, `game 3` and so on. Returns the name.
    func add() throws -> String {
        var free = name
        var number = 2
        // Shortcuts and widgets use former names too: they must not start
        // running these scripts instead.
        while ScriptLibrary.exists(free) || scripts.contains(where: {
            ScriptLibrary.current("\(free)/\($0)") != "\(free)/\($0)"
        }) {
            free = "\(name) \(number)"
            number += 1
        }
        try ScriptLibrary.addFolder(free, from: unpacked, scripts: scripts)
        return free
    }

    /// Puts it in place of the user's folder with its name.
    func replace() throws -> String {
        try ScriptLibrary.addFolder(name, from: unpacked, scripts: scripts)
        return name
    }

    /// Deletes the unpacked files, if they were not added.
    func discard() {
        try? FileManager.default.removeItem(at: unpacked.deletingLastPathComponent())
    }
}

/// A folder of the user's as a zip archive, to share.
struct SharedArchive: Identifiable, Sendable {
    let id = UUID()
    let url: URL

    /// Zips the folder with everything in it but hidden files.
    init(folder name: String) throws {
        guard let folder = ScriptLibrary.url(for: name) else { throw ScriptLibraryError("\(name) is not a usable name.") }
        let title = folder.lastPathComponent
        url = try TemporaryFolder.make().appending(path: title + ".zip")
        try LuaZipArchive.create(at: url, items: LuaZipArchive.items(in: folder, prefix: title))
    }
}

/// Folders for files that are not needed for long.
private enum TemporaryFolder {
    private static let all: URL = {
        let url = FileManager.default.temporaryDirectory.appending(path: "Archives")
        // What the app left behind the last time.
        try? FileManager.default.removeItem(at: url)
        return url
    }()

    static func make() throws -> URL {
        let url = all.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
