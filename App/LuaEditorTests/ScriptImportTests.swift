import LuaRuntime
import UniformTypeIdentifiers
import XCTest
@testable import LuaEditor

/// Scripts from other apps, and folders.
@MainActor
final class ScriptImportTests: XCTestCase {
    private let folder = "ScriptImportTests-\(UUID().uuidString)"
    private lazy var outside = FileManager.default.temporaryDirectory.appending(path: folder)

    override func setUp() async throws {
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try ScriptLibrary.createFolder(folder)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: outside)
        for script in ScriptLibrary.scripts() where script.contains(folder) { try? ScriptLibrary.delete(script) }
        try? ScriptLibrary.deleteFolder(folder)
    }

    private func file(_ name: String, _ data: Data) throws -> URL {
        let url = outside.appending(path: name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        return url
    }

    func testAppIsRegisteredForLuaFiles() throws {
        XCTAssertEqual(UTType(filenameExtension: "lua"), .luaScript)
        let types = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleDocumentTypes") as? [[String: Any]])
        XCTAssertEqual(types.first?["LSItemContentTypes"] as? [String], [UTType.luaScript.identifier])
    }

    func testAppOpensArchives() throws {
        let types = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleDocumentTypes") as? [[String: Any]])
        XCTAssertTrue(types.contains { $0["LSItemContentTypes"] as? [String] == [UTType.zip.identifier] })
    }

    /// An archive of these files, outside the app's folder.
    private func archive(_ name: String, _ files: [String: String]) throws -> URL {
        let url = outside.appending(path: name)
        try? FileManager.default.removeItem(at: url)
        let items = try files.sorted { $0.key < $1.key }.map { path, text in
            LuaZipArchive.Item(name: path, file: try file("files/\(UUID().uuidString)", Data(text.utf8)))
        }
        try LuaZipArchive.create(at: url, items: items)
        return url
    }

    private func source(_ name: String) -> String? { try? ScriptLibrary.source(of: "\(folder)/\(name)") }

    func testImportingFolders() async throws {
        let first = try FolderImport(contentsOf: archive("some name.zip", [
            "game/main.lua": "return require('utils') .. files.read('data/a.txt')", "game/utils.lua": "return 'own '",
            "game/data/a.txt": "data", "game/.hidden": "x", "__MACOSX/game/._main.lua": "x",
        ]))
        XCTAssertEqual(first.name, "game")
        XCTAssertEqual(first.files.map(\.path), ["data/a.txt", "main.lua", "utils.lua"])
        XCTAssertFalse(first.isTaken || first.isPresent)
        first.discard()

        // Without a folder in it, the archive's name is the folder's.
        func offer(_ files: [String: String]) throws -> FolderImport {
            try FolderImport(contentsOf: archive("\(folder).zip", files))
        }
        try ScriptLibrary.deleteFolder(folder)
        let files = ["main.lua": "return require('utils') .. files.read('data/a.txt')", "utils.lua": "return 'own '",
                     "data/a.txt": "data"]
        let new = try offer(files)
        XCTAssertFalse(new.isTaken)
        XCTAssertEqual(try new.add(), folder)
        XCTAssertTrue(try offer(files).isPresent)

        // It works in its folder, also when that has another name.
        try ScriptLibrary.create("utils.lua", text: "return 'main '")
        defer { try? ScriptLibrary.delete("utils.lua") }
        let code = try XCTUnwrap(source("main.lua"))
        var result = try await ShortcutScriptRun.run(code, chunkName: "main.lua", input: nil, script: "\(folder)/main.lua")
        XCTAssertEqual(result, "own data")
        try ScriptLibrary.renameFolder(folder, to: "\(folder) new")
        result = try await ShortcutScriptRun.run(code, chunkName: "main.lua", input: nil, script: "\(folder) new/main.lua")
        XCTAssertEqual(result, "own data")

        // Shortcuts that knew the old name keep their script.
        XCTAssertEqual(try offer(files).add(), "\(folder) 2")
        XCTAssertEqual(ScriptLibrary.current("\(folder)/main.lua"), "\(folder) new/main.lua")
        try ScriptLibrary.deleteFolder("\(folder) 2")
        try ScriptLibrary.renameFolder("\(folder) new", to: folder)

        // Replacing leaves nothing of the old folder.
        try Data("score".utf8).write(to: XCTUnwrap(ScriptLibrary.url(for: "\(folder)/saved.txt")))
        let other = try offer(["main.lua": "return 2", "new.lua": ""])
        XCTAssertTrue(other.isTaken)
        XCTAssertEqual(try other.replace(), folder)
        XCTAssertEqual(ScriptLibrary.scripts().filter { $0.hasPrefix(folder + "/") }, ["\(folder)/main.lua", "\(folder)/new.lua"])
        XCTAssertEqual(ScriptLibrary.fileCount(inFolder: folder), 2)
        XCTAssertEqual(source("main.lua"), "return 2")
        XCTAssertEqual(try offer(files).add(), "\(folder) 2")
        try ScriptLibrary.deleteFolder("\(folder) 2")
    }

    /// Scripts that a new version of a folder still has keep their stored
    /// values. Others end or start without any.
    func testStoredValuesOfAReplacedFolder() throws {
        func url(_ name: String) -> URL { SharedFolder.storage.url(for: "\(folder)/\(name)", in: ScriptLibrary.directory) }
        func value(_ name: String) throws -> String? { try LuaStoredValues(url: url(name)).items().first?.text }
        for name in ["kept.lua", "gone.lua"] {
            try ScriptLibrary.create("\(folder)/\(name)", text: "return 1")
            try LuaInterpreter(configuration: LuaConfiguration(storageURL: url(name)))
                .execute("storage.set({'x', value = '\(name)'})")
        }
        let gone = url("gone.lua")
        let offer = try FolderImport(contentsOf: archive("\(folder).zip", ["kept.lua": "return 2", "new.lua": "return 2"]))
        XCTAssertEqual(try offer.replace(), folder)
        XCTAssertEqual(try value("kept.lua"), "kept.lua")
        XCTAssertNil(try value("new.lua"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: gone.path))

        // The copy beside it has none, and moves in the Files app are noticed.
        let copy = try FolderImport(contentsOf: archive("\(folder).zip", ["kept.lua": "return 3"])).add()
        defer { try? ScriptLibrary.deleteFolder(copy) }
        let other = SharedFolder.storage.url(for: "\(copy)/kept.lua", in: ScriptLibrary.directory)
        XCTAssertEqual(try LuaStoredValues(url: other).items(), [])
        try FileManager.default.moveItem(at: XCTUnwrap(ScriptLibrary.url(for: "\(folder)/kept.lua")),
                                         to: XCTUnwrap(ScriptLibrary.url(for: "\(folder)/moved.lua")))
        XCTAssertEqual(try value("moved.lua"), "kept.lua")
    }

    func testUnusableArchives() throws {
        XCTAssertThrowsError(try FolderImport(contentsOf: archive("a.zip", [:])))
        XCTAssertThrowsError(try FolderImport(contentsOf: archive("a.zip", [".hidden": "x"])))
        XCTAssertThrowsError(try FolderImport(contentsOf: archive("a.zip", ["../a.lua": "x"])))
        XCTAssertThrowsError(try FolderImport(contentsOf: file("b.zip", Data("no archive".utf8))))
        XCTAssertThrowsError(try FolderImport(contentsOf: outside.appending(path: "missing.zip")))
        XCTAssertEqual(try FolderImport(contentsOf: archive("Inbox.zip", ["a.lua": "x"])).name, "Imported")
    }

    func testSharingAFolder() throws {
        try ScriptLibrary.create("\(folder)/sub/a.lua", text: "return 'שבת'")
        try ScriptLibrary.create("\(folder)/b.lua", text: "")
        try ScriptLibrary.createFolder("\(folder)/empty")
        let shared = try SharedArchive(folder: folder)
        XCTAssertEqual(shared.url.lastPathComponent, folder + ".zip")
        XCTAssertEqual(Set(try LuaZipArchive(contentsOf: shared.url).entries.map(\.name)),
                       [folder, "\(folder)/b.lua", "\(folder)/empty", "\(folder)/sub", "\(folder)/sub/a.lua"])
        XCTAssertTrue(try FolderImport(contentsOf: shared.url).isPresent)
        try ScriptLibrary.create("\(folder)/b.lua", text: "changed")
        XCTAssertTrue(try FolderImport(contentsOf: shared.url).isTaken)
    }

    func testReadingFiles() throws {
        func text(_ data: Data) throws -> String { try ScriptImport(contentsOf: file("a.lua", data)).text }
        XCTAssertEqual(try text(Data("print('שבת')".utf8)), "print('שבת')")
        XCTAssertEqual(try text(Data([0xEF, 0xBB, 0xBF]) + Data("x = 1".utf8)), "x = 1")
        XCTAssertEqual(try text(XCTUnwrap("x = 1".data(using: .utf16))), "x = 1")
        XCTAssertEqual(try text(Data([0x63, 0x61, 0x66, 0xE9])), "café")
        XCTAssertThrowsError(try text(Data([0x1B, 0x4C, 0x75, 0x61, 0x54, 0x00])))
        XCTAssertThrowsError(try text(Data(repeating: 0x20, count: ScriptImport.maximumSize + 1)))
        XCTAssertThrowsError(try ScriptImport(contentsOf: file("a.txt", Data("x".utf8))))
        XCTAssertThrowsError(try ScriptImport(contentsOf: outside.appending(path: "missing.lua")))
        XCTAssertEqual(try ScriptImport(name: ".hidden.lua", data: Data()).name, "hidden.lua")
        XCTAssertThrowsError(try ScriptImport(name: ".lua", data: Data()))
    }

    func testOnlyInboxCopiesAreRemoved() throws {
        let other = try file("a.lua", Data("x".utf8))
        _ = try ScriptImport(contentsOf: other)
        XCTAssertTrue(FileManager.default.fileExists(atPath: other.path))
        let copy = try file("com.example-Inbox/a.lua", Data("x".utf8))
        _ = try ScriptImport(contentsOf: copy)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
    }

    func testAddingKeepsWhatIsThere() throws {
        let script = try ScriptImport(name: "\(folder).lua", data: Data("new".utf8))
        XCTAssertNil(script.existing)
        XCTAssertEqual(try script.add(), "\(folder).lua")
        XCTAssertEqual(script.existing, "\(folder).lua")
        XCTAssertEqual(try script.add(), "\(folder) 2.lua")

        // A script that was moved is still the one a new version is for, and
        // the shortcuts that use its old name do not run the new one.
        let moved = try ScriptLibrary.move("\(folder).lua", toFolder: folder)
        XCTAssertEqual(script.existing, moved)
        XCTAssertEqual(try script.add(), "\(folder) 3.lua")
        XCTAssertEqual(ScriptLibrary.current("\(folder).lua"), moved)
    }

    /// Modules with the same file name are versions of each other only when
    /// they say the same name.
    func testModules() throws {
        // A name part starts with a letter and has no capitals.
        let last = "m" + UUID().uuidString.lowercased(), file = last + ".lua"
        func module(_ author: String, _ version: String) throws -> ScriptImport {
            try ScriptImport(name: file, data: Data("""
                -- module: \(author).\(last)
                -- version: \(version)
                return {}
                """.utf8))
        }
        defer {
            for script in ScriptLibrary.scripts() where script.contains(last) { try? ScriptLibrary.delete(script) }
            for author in ["testann", "testjoe"] { try? ScriptLibrary.deleteFolder(author) }
        }
        XCTAssertEqual(try module("testjoe", "1.0").add(), file)
        XCTAssertEqual(ScriptLibrary.module(in: file)?.version, "1.0")
        XCTAssertEqual(try module("testjoe", "1.1").existing, file)

        let other = try module("testann", "2.0")
        XCTAssertNil(other.existing)
        XCTAssertEqual(try other.add(), "testann/\(file)")
        XCTAssertEqual(try module("testann", "2.1").existing, "testann/\(file)")
        XCTAssertEqual(try module("testjoe", "1.1").existing, file)

        let main = "\(folder)/main.lua"
        try ScriptLibrary.create(main, text: """
            require("testjoe.\(last)") require("testann.\(last)") require("testbob.\(last)")
            """)
        XCTAssertEqual(ScriptLibrary.missingModules()[main], ["testbob.\(last)"])
    }

    func testShortcutsFindMovedScripts() async throws {
        try ScriptLibrary.create("\(folder)/a.lua", text: "return require('b')")
        try ScriptLibrary.create("\(folder)/b.lua", text: "return 'found'")
        let query = LuaScriptQuery()
        let chosen = try await query.entities(for: ["\(folder)/a.lua"])
        try ScriptLibrary.renameFolder(folder, to: "\(folder) new")
        defer { try? ScriptLibrary.deleteFolder("\(folder) new") }
        let found = try await query.entities(for: ["\(folder)/a.lua"])
        XCTAssertEqual(found.map(\.id), chosen.map(\.id))

        let intent = RunLuaScriptIntent()
        intent.script = try XCTUnwrap(found.first)
        let result = try await intent.perform()
        XCTAssertEqual(result.value, "found")
    }

    func testFolders() throws {
        try ScriptLibrary.create("\(folder)/a.lua", text: "")
        try ScriptLibrary.createFolder("\(folder)/empty.lua")
        try ScriptLibrary.createFolder("\(folder)/sub")
        XCTAssertThrowsError(try ScriptLibrary.newFolderName("\(folder)/sub"))
        for typed in ["", " ", "/", ".hidden", "../a", "Inbox"] {
            XCTAssertThrowsError(try ScriptLibrary.newFolderName(typed), typed)
        }
        XCTAssertThrowsError(try ScriptLibrary.renameFolder(folder, to: "\(folder)/sub/inside"))
        XCTAssertEqual(try ScriptLibrary.move("\(folder)/a.lua", toFolder: "\(folder)/sub"), "\(folder)/sub/a.lua")
        let contents = ScriptLibrary.contents()
        XCTAssertEqual(contents.scripts.filter { $0.hasPrefix(folder) }, ["\(folder)/sub/a.lua"])
        XCTAssertEqual(contents.folders.filter { $0.hasPrefix(folder) },
                       [folder, "\(folder)/empty.lua", "\(folder)/sub"])
        XCTAssertEqual(ScriptLibrary.fileCount(inFolder: folder), 1)
    }

    func testRows() {
        let contents = ScriptContents(scripts: ["a.lua", "z/b.lua", "z/y/c.lua"], folders: ["z", "z/y"])
        XCTAssertEqual(contents.rows(open: []).map(\.path), ["z", "a.lua"])
        XCTAssertEqual(contents.rows(open: ["z/y"]).map(\.path), ["z", "a.lua"])
        let rows = contents.rows(open: ["z", "z/y"])
        XCTAssertEqual(rows.map(\.path), ["z", "z/y", "z/y/c.lua", "z/b.lua", "a.lua"])
        XCTAssertEqual(rows.map(\.depth), [0, 1, 2, 1, 0])
    }

    func testMissingModules() throws {
        let main = "\(folder)/main.lua"
        try ScriptLibrary.create(main, text: """
            local helper = require("helper")
            local deep = require '\(folder).sub.deep'
            require"json_missing"
            """)
        try ScriptLibrary.create("\(folder)/helper.lua", text: "")
        try ScriptLibrary.create("\(folder)/sub/deep.lua", text: "")
        XCTAssertEqual(ScriptLibrary.missingModules()[main], ["json_missing"])
        try ScriptLibrary.move("\(folder)/helper.lua", toFolder: "\(folder)/sub")
        XCTAssertEqual(ScriptLibrary.missingModules()[main], ["helper", "json_missing"])
    }
}
