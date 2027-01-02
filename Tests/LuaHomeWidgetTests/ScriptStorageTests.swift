import Foundation
import LuaHomeWidget
import LuaRuntime
import XCTest

/// Which file has the values of which script.
final class ScriptStorageTests: XCTestCase {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ScriptStorage-\(UUID().uuidString)")
    private var scripts: URL { folder.appendingPathComponent("Scripts") }
    private var storage: ScriptStorage {
        ScriptStorage(directory: folder.appendingPathComponent("Storage"), shared: folder.appendingPathComponent("storage.json"))
    }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: scripts, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func write(_ names: String...) throws {
        for name in names {
            try Data("-- \(name)".utf8).write(to: scripts.appendingPathComponent(name), options: .atomic)
        }
    }

    private func move(_ name: String, to new: String) throws {
        try FileManager.default.moveItem(at: scripts.appendingPathComponent(name), to: scripts.appendingPathComponent(new))
    }

    private func url(_ name: String) -> URL { storage.url(for: name, in: scripts) }

    private func lua(_ name: String) throws -> LuaInterpreter {
        try LuaInterpreter(configuration: LuaConfiguration(storageURL: url(name), sharedStorageURL: storage.shared))
    }

    func testEachScriptHasItsFile() throws {
        try write("a.lua", "b.lua")
        XCTAssertNotEqual(url("a.lua"), url("b.lua"))
        XCTAssertEqual(url("a.lua"), url("a.lua"))
        XCTAssertEqual(url("a.lua"), storage.url(for: "a.lua", in: nil), "the widget extension finds it too")
        let before = url("a.lua")
        try write("a.lua")  // a save, which makes a new file
        XCTAssertEqual(url("a.lua"), before)
    }

    func testRenamesInTheApp() throws {
        try write("a.lua", "b.lua")
        let a = url("a.lua"), b = url("b.lua")
        storage.scriptsMoved([("a.lua", "games/a.lua")])
        XCTAssertEqual(storage.url(for: "games/a.lua", in: nil), a)
        XCTAssertEqual(url("b.lua"), b)
        XCTAssertNotEqual(storage.url(for: "a.lua", in: nil), a, "a new script with the old name")
    }

    func testRenamesInTheFilesApp() throws {
        try write("a.lua", "b.lua")
        let a = url("a.lua"), b = url("b.lua")
        try write("a.lua")
        storage.refresh(["a.lua", "b.lua"], in: scripts)
        // They change names, by way of a third.
        try move("a.lua", to: "c.lua")
        try move("b.lua", to: "a.lua")
        try move("c.lua", to: "b.lua")
        storage.refresh(["a.lua", "b.lua"], in: scripts)
        XCTAssertEqual(url("a.lua"), b)
        XCTAssertEqual(url("b.lua"), a)
        // Without a look at the folder in between.
        try move("a.lua", to: "d.lua")
        XCTAssertEqual(url("d.lua"), b)
        XCTAssertEqual(storage.url(for: "d.lua", in: nil), b)
    }

    func testNewScriptsStartWithoutValues() throws {
        try write("a.lua")
        try lua("a.lua").execute("storage.set({'x', value = 1})")
        try FileManager.default.removeItem(at: scripts.appendingPathComponent("a.lua"))
        storage.startAnew("a.lua")
        XCTAssertEqual(try LuaInterpreter(configuration: LuaConfiguration(storageURL: storage.url(for: "a.lua", in: nil)))
            .execute("return storage.get('x')"), [.nil])
        // The values of the one that is gone can still be found, and deleted.
        let gone = storage.places(of: ["a.lua"]).gone
        XCTAssertEqual(gone.map(\.script), ["a.lua"])
        XCTAssertEqual(try LuaStoredValues(url: gone[0].url).items().map(\.text), ["1"])
        storage.forget(gone[0])
        XCTAssertEqual(storage.places(of: ["a.lua"]).gone, [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: gone[0].url.path))
    }

    func testDeletingAScriptDeletesItsValues() throws {
        try write("a.lua", "b.lua", "c.lua")
        for name in ["a.lua", "b.lua"] {
            try lua(name).execute("storage.set({'x', value = 1}) storage.set({'y', value = 1, scope = 'shared'})")
        }
        _ = url("c.lua")
        XCTAssertEqual(storage.places(of: ["a.lua", "b.lua", "c.lua"]).present.map(\.script), ["a.lua", "b.lua"])
        let a = url("a.lua")
        storage.forget(scripts: ["a.lua"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: a.path))
        XCTAssertNotEqual(url("a.lua"), a)
        XCTAssertEqual(try lua("b.lua").execute("return storage.get('x'), storage.get({'y', scope = 'shared'})"), [1, 1])
    }

    func testDamagedRecordsAreSetAside() throws {
        _ = url("a.lua")
        try Data("?".utf8).write(to: folder.appendingPathComponent("Storage/scripts.json"))
        XCTAssertEqual(url("a.lua"), url("a.lua"))
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("Storage").path)
            .contains { $0.hasPrefix("damaged-") })
    }

    func testManyAtOnce() throws {
        let storage = storage, scripts = scripts
        DispatchQueue.concurrentPerform(iterations: 40) { _ = storage.url(for: "s\($0 % 20).lua", in: scripts) }
        XCTAssertEqual(Set((0..<20).map { url("s\($0).lua") }).count, 20)
        let known = (0..<20).map { url("s\($0).lua") }
        XCTAssertEqual((0..<20).map { url("s\($0).lua") }, known)
    }

    func testIdentifiers() throws {
        try write("a.lua", "b.lua")
        let a = try XCTUnwrap(storage.identifier(of: "a.lua", in: scripts))
        let b = try XCTUnwrap(storage.identifier(of: "b.lua", in: scripts))
        XCTAssertEqual(url("a.lua").lastPathComponent, a + ".json")
        var configuration = LuaConfiguration()
        configuration.separate("a.lua", by: storage, in: scripts)
        XCTAssertEqual(configuration.execution.identifier, a)
        XCTAssertEqual(configuration.storageURL, url("a.lua"))
        configuration.separate(nil, by: storage, in: scripts)
        XCTAssertEqual(configuration.execution.identifier, "run-lua-code")
        XCTAssertEqual(configuration.storageURL, storage.code)

        // Renamed in the Files app, and deleted there.
        try move("a.lua", to: "c.lua")
        try FileManager.default.removeItem(at: scripts.appendingPathComponent("b.lua"))
        storage.refresh(["c.lua"], in: scripts)
        XCTAssertEqual(storage.identifiers(ofScriptsNotIn: ["c.lua"]), [b])
        XCTAssertEqual(storage.forget(scripts: ["c.lua"]), [a])
    }
}
