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
