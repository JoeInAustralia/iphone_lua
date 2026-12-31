import LuaRuntime
import Runestone
import XCTest
@testable import LuaEditor

/// Renaming, duplicating and deleting scripts, and saving the open one.
@MainActor
final class ScriptLibraryTests: XCTestCase {
    private let folder = "ScriptLibraryTests-\(UUID().uuidString)"

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: ScriptLibrary.directory.appending(path: folder))
    }

    private func script(_ name: String, _ text: String = "return 1") throws -> String {
        try ScriptLibrary.create("\(folder)/\(name)", text: text)
        return "\(folder)/\(name)"
    }

    /// Longer than autosave waits.
    private func waitForAutosave() {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1.5))
    }

    private func type(_ text: String, in editor: EditorController) {
        editor.textView.replace(NSRange(location: 0, length: 0), withText: text)
    }

    /// The Files app only shows the app's folder when the built app has both keys.
    func testFilesAppShowsScripts() {
        for key in ["UIFileSharingEnabled", "LSSupportsOpeningDocumentsInPlace"] {
            XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: key) as? Bool, true, key)
        }
    }

    func testRename() throws {
        let old = try script("old.lua")
        let new = try ScriptLibrary.rename(old, to: "\(folder)/sub/new")
        XCTAssertEqual(new, "\(folder)/sub/new.lua")
        XCTAssertFalse(ScriptLibrary.exists(old))
        XCTAssertEqual(try ScriptLibrary.source(of: new), "return 1")
        XCTAssertEqual(try ScriptLibrary.rename(new, to: new), new)
    }

    func testRenameKeepsOtherScripts() throws {
        let first = try script("first.lua", "return 'first'")
        let second = try script("second.lua", "return 'second'")
        XCTAssertThrowsError(try ScriptLibrary.rename(first, to: second))
        XCTAssertEqual(try ScriptLibrary.source(of: first), "return 'first'")
        XCTAssertEqual(try ScriptLibrary.source(of: second), "return 'second'")
    }

    func testUnusableNames() throws {
        let name = try script("a.lua")
        for typed in ["", "  ", "/", "\(folder)/", ".lua", ".hidden", "../a", "\(folder)/../../a"] {
            XCTAssertThrowsError(try ScriptLibrary.newName(typed), typed)
            XCTAssertThrowsError(try ScriptLibrary.rename(name, to: typed), typed)
        }
        XCTAssertTrue(ScriptLibrary.exists(name))
        XCTAssertEqual(try ScriptLibrary.newName("/\(folder)//b"), "\(folder)/b.lua")
    }

    func testDuplicate() throws {
        let name = try script("a.lua", "return 'a'")
        XCTAssertEqual(try ScriptLibrary.duplicate(name), "\(folder)/a copy.lua")
        XCTAssertEqual(try ScriptLibrary.duplicate(name), "\(folder)/a copy 2.lua")
        XCTAssertEqual(try ScriptLibrary.source(of: "\(folder)/a copy 2.lua"), "return 'a'")
    }

    func testAutosave() throws {
        let name = try script("a.lua")
        let editor = try EditorController(opening: name)
        type("-- new\n", in: editor)
        waitForAutosave()
        XCTAssertEqual(try ScriptLibrary.source(of: name), "-- new\nreturn 1")
    }

    func testClosingSaves() throws {
        let name = try script("a.lua")
        let editor = try EditorController(opening: name)
        type("-- new\n", in: editor)
        editor.close()
        XCTAssertEqual(try ScriptLibrary.source(of: name), "-- new\nreturn 1")
    }

    func testAutosaveDoesNotBringScriptsBack() throws {
        let deleted = try script("deleted.lua")
        let renamed = try script("renamed.lua")
        let editors = try [deleted, renamed].map { try EditorController(opening: $0) }
        for editor in editors {
            type("-- new\n", in: editor)
            editor.close()
        }
        try ScriptLibrary.delete(deleted)
        let new = try ScriptLibrary.rename(renamed, to: "\(folder)/other")
        // Even a late change to a closed editor is not saved.
        for editor in editors {
            type("-- late\n", in: editor)
            editor.save()
        }
        waitForAutosave()
        XCTAssertFalse(ScriptLibrary.exists(deleted))
        XCTAssertFalse(ScriptLibrary.exists(renamed))
        XCTAssertEqual(try ScriptLibrary.source(of: new), "-- new\nreturn 1")
    }

    func testClosingUnchangedScriptLeavesItsFileAlone() throws {
        let name = try script("a.lua")
        let editor = try EditorController(opening: name)
        try ScriptLibrary.create(name, text: "changed elsewhere")
        editor.close()
        XCTAssertEqual(try ScriptLibrary.source(of: name), "changed elsewhere")
    }

    /// Stored values go where the script goes, and end with it.
    func testStoredValues() throws {
        func url(_ name: String) -> URL { SharedFolder.storage.url(for: name, in: ScriptLibrary.directory) }
        func value(_ name: String) throws -> String? { try LuaStoredValues(url: url(name)).items().first?.text }
        let name = try script("a.lua")
        try LuaInterpreter(configuration: LuaConfiguration(storageURL: url(name))).execute("storage.set({'x', value = 'kept'})")
        XCTAssertTrue(ScriptLibrary.hasStoredValues([name]))

        let copy = try ScriptLibrary.duplicate(name)
        XCTAssertNil(try value(copy))
        try ScriptLibrary.create(name, text: "return 2")  // as an import that replaces it
        let renamed = try ScriptLibrary.rename(name, to: "\(folder)/sub/b")
        XCTAssertEqual(try value(renamed), "kept")
        XCTAssertNil(try value(name))
        let new = try ScriptLibrary.renameFolder("\(folder)/sub", to: "\(folder)/other") + "/b.lua"
        XCTAssertEqual(try value(new), "kept")

        // Renamed in the Files app, which tells the app nothing.
        let moved = "\(folder)/moved.lua"
        try FileManager.default.moveItem(at: XCTUnwrap(ScriptLibrary.url(for: new)),
                                         to: XCTUnwrap(ScriptLibrary.url(for: moved)))
        XCTAssertEqual(try value(moved), "kept")

        let file = url(moved)
        try ScriptLibrary.delete(moved)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }
}
