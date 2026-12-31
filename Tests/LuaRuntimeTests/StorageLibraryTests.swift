import Foundation
import XCTest
import LuaRuntime

final class StorageLibraryTests: XCTestCase {
    private var directory: TemporaryDirectory!
    private var fileURL: URL { directory.url.appendingPathComponent("data/storage.json") }

    override func setUpWithError() throws {
        directory = try TemporaryDirectory()
    }

    private func interpreter() throws -> LuaInterpreter {
        try LuaInterpreter(configuration: LuaConfiguration(storageURL: fileURL))
    }

    func testSetAndGet() throws {
        let lua = try interpreter()
        try lua.execute("""
            storage.set({'name', value = 'Ada'})
            storage.set({'count', value = 3})
            storage.set({'ratio', value = 0.5})
            storage.set({'flags', value = {on = true, list = {1, 2}}})
            """)
        XCTAssertEqual(try lua.execute("""
            local f = storage.get('flags')
            return storage.get('name'), storage.get('count'), storage.get('ratio'), f.on, #f.list,
                   math.type(storage.get('count')), storage.get('missing'), storage.get({'missing', default = 'default'})
            """), ["Ada", 3, 0.5, true, 2, "integer", nil, "default"])
    }

    func testValuesPersistAcrossInterpreters() throws {
        try interpreter().execute("storage.set({'greeting', value = 'hello'}) storage.set({'n', value = 42})")
        let other = try interpreter()
        XCTAssertEqual(try other.execute("return storage.get('greeting'), storage.get('n')"), ["hello", 42])
        let text = try String(contentsOf: fileURL, encoding: .utf8)
        XCTAssertEqual(text, "{\n  \"greeting\": \"hello\",\n  \"n\": 42\n}\n")
    }

    func testChangesByOthersAreSeen() throws {
        let a = try interpreter()
        let b = try interpreter()
        try a.execute("storage.set({'x', value = 1})")
        XCTAssertEqual(try b.execute("return storage.get('x')"), [1])
        try b.execute("storage.set({'y', value = 2})")
        try a.execute("storage.set({'x', value = 10})")
        XCTAssertEqual(try b.execute("return storage.get('x'), storage.get('y')"), [10, 2])
        XCTAssertEqual(try a.execute("return table.concat(storage.keys(), ',')"), ["x,y"])
    }

    func testConcurrentWritersLoseNothing() throws {
        let interpreters = try (0..<4).map { _ in try interpreter() }
        DispatchQueue.concurrentPerform(iterations: 4) { i in
            do {
                try interpreters[i].execute("for k = 1, 25 do storage.set({'w\(i)_' .. k, value = k}) end")
            } catch {
                XCTFail("\(error)")
            }
        }
        XCTAssertEqual(try interpreter().execute("return #storage.keys()"), [100])
    }

    func testReturnedTablesAreCopies() throws {
        let lua = try interpreter()
        XCTAssertEqual(try lua.execute("""
            storage.set({'t', value = {a = 1}})
            local t = storage.get('t')
            t.a = 2
            return storage.get('t').a
            """), [1])
    }

    func testRemoveAndClear() throws {
        let lua = try interpreter()
        try lua.execute("storage.set({'a', value = 1}) storage.set({'b', value = 2}) storage.set({'c', value = 3})")
        try lua.execute("storage.remove('a') storage.remove('b') assert(not pcall(storage.set, {'c', value = nil}))")
        XCTAssertEqual(try lua.execute("return table.concat(storage.keys(), ',')"), ["c"])
        try lua.execute("storage.clear()")
        XCTAssertEqual(try lua.execute("return #storage.keys()"), [0])
        XCTAssertEqual(try String(contentsOf: fileURL, encoding: .utf8), "{}\n")
    }

    func testValuesThatJSONCannotHoldAreRefused() throws {
        let lua = try interpreter()
        XCTAssertThrowsError(try lua.execute("storage.set({'f', value = print})")) { error in
            XCTAssertTrue((error as? LuaError)?.message.contains("cannot encode a function") == true, "\(error)")
        }
        XCTAssertEqual(try lua.execute("return storage.get('f')"), [nil])
    }

    func testDamagedFileIsReported() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: fileURL)
        let lua = try interpreter()
        XCTAssertThrowsError(try lua.execute("return storage.get('x')")) { error in
            XCTAssertTrue((error as? LuaError)?.message.contains("is damaged") == true, "\(error)")
        }
    }

    func testInMemoryWithoutAFile() throws {
        let lua = try LuaInterpreter()
        try lua.execute("storage.set({'k', value = 'v'})")
        XCTAssertEqual(try lua.execute("return storage.get('k')"), ["v"])
        XCTAssertEqual(try LuaInterpreter().execute("return storage.get('k')"), [nil])
    }

    func testWorksWithoutTheJSONLibrary() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: [.storage], storageURL: fileURL))
        XCTAssertEqual(try lua.execute("return json"), [nil])
        try lua.execute("storage.set({'list', value = {1, 2, 3}})")
        XCTAssertEqual(try lua.execute("return #storage.get('list')"), [3])
    }
}
