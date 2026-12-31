import Foundation
import XCTest
import LuaRuntime

final class StorageLibraryTests: XCTestCase {
    private var directory: TemporaryDirectory!
    private var fileURL: URL { directory.url.appendingPathComponent("data/storage.json") }

    override func setUpWithError() throws {
        directory = try TemporaryDirectory()
    }

    private var sharedURL: URL { directory.url.appendingPathComponent("shared.json") }

    /// Runs a script with the values in `file`, or in `fileURL`.
    private func interpreter(_ file: URL? = nil, output: LuaInterpreter.OutputHandler? = nil) throws -> LuaInterpreter {
        try LuaInterpreter(configuration: LuaConfiguration(storageURL: file ?? fileURL, sharedStorageURL: sharedURL),
                           output: output)
    }

    private func message(_ lua: LuaInterpreter, _ code: String) -> String {
        do {
            return "no error: \(try lua.execute(code, chunkName: "main"))"
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var _text = ""
        private var _count = 0
        var text: String { lock.withLock { _text } }
        /// Adds text, and returns how often it did before.
        @discardableResult
        func add(_ more: String) -> Int {
            lock.withLock {
                _text += more
                _count += 1
                return _count - 1
            }
        }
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
        assertFailure(lua, "storage.get('x')", .invalidData, contains: "is damaged")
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

    // MARK: Scopes

    func testScriptsHaveTheirOwnValues() throws {
        let a = try interpreter()
        let b = try interpreter(directory.url.appendingPathComponent("other.json"))
        try a.execute("storage.set({'score', value = 100}) storage.set({'score', value = 'all', scope = 'shared'})")
        try b.execute("storage.set({'score', value = 5, scope = 'script'})")
        let read = "return storage.get('score'), storage.get({'score', scope = 'shared'})"
        XCTAssertEqual(try a.execute(read), [100, "all"])
        XCTAssertEqual(try b.execute(read), [5, "all"])

        try b.execute("storage.clear()")
        XCTAssertEqual(try b.execute("return #storage.keys(), #storage.keys({scope = 'shared'})"), [0, 1])
        XCTAssertEqual(try a.execute(read), [100, "all"])
        try b.execute("storage.set({'more', value = 1, scope = 'shared'}) storage.remove({'score', scope = 'shared'})")
        XCTAssertEqual(try a.execute("return table.concat(storage.keys({scope = 'shared'}), ',')"), ["more"])
        try b.execute("storage.clear({scope = 'shared'})")
        XCTAssertEqual(try a.execute(read), [100, nil])
    }

    func testScopesWithoutFiles() throws {
        let lua = try LuaInterpreter()
        try lua.execute("storage.set({'k', value = 1}) storage.set({'k', value = 2, scope = 'shared'})")
        XCTAssertEqual(try lua.execute("return storage.get('k'), storage.get({'k', scope = 'shared'})"), [1, 2])
    }

    func testUnknownScope() throws {
        let lua = try interpreter()
        for call in ["get({'k', ", "set({'k', value = 1, ", "remove({'k', ", "keys({", "clear({",
                     "update({'k', change = tostring, "] {
            let name = call.prefix { $0 != "(" }
            XCTAssertEqual(message(lua, "storage.\(call)scope = 'all'})"),
                           "main:1: storage.\(name): 'scope' must be \"script\" or \"shared\"")
        }
    }

    /// Values from before scripts had their own are shared.
    func testMissingValuesThatAreSharedAreNoted() throws {
        let console = Counter()
        let lua = try interpreter { _, text in console.add(text) }
        try lua.execute("storage.set({'tasks', value = 1, scope = 'shared'})")
        XCTAssertEqual(try lua.execute("""
            local a
            for i = 1, 2 do a = storage.get({"tasks", default = "none"}) end
            storage.get("nowhere")
            return a, storage.get({"tasks", scope = "shared"})
            """, chunkName: "main"), ["none", 1])
        XCTAssertEqual(console.text, """
            main:2: this script has no value "tasks" of its own, but shared storage has one: \
            storage.get({"tasks", scope = "shared"})

            """)
    }

    // MARK: Update

    func testUpdate() throws {
        let lua = try interpreter()
        XCTAssertEqual(try lua.execute("""
            local function add(n) return (n or 0) + 1 end
            local a = storage.update({"count", change = add})
            local b = storage.update({"count", change = add})
            local c = storage.update({"count", change = add, scope = "shared"})
            local list = storage.update({"list", change = function(t) t = t or {} t[#t + 1] = "x" return t end})
            list[2] = "not stored"
            local off = storage.update({"flag", change = function(f) return not not f end})
            return a, b, c, storage.get("count"), #storage.get("list"), off
            """), [1, 2, 1, 2, 1, false])
    }

    func testMistakesInUpdateChangeNothing() throws {
        let lua = try interpreter()
        try lua.execute("storage.set({'n', value = 7})")
        for (change, expected) in [
            ("function() error('boom') end", "main:1: boom"),
            ("function() end", "main:1: storage.update: 'change' must return the new value, not nil"),
            ("function() return print end", "cannot encode a function"),
            ("function(n) storage.set({'n', value = 0}) return n end", "main:1: the function given to storage.update cannot change"),
            ("function(n) storage.remove('n') return n end", "cannot change storage itself"),
            ("function(n) storage.clear({scope = 'shared'}) return n end", "cannot change storage itself"),
            ("function(n) return storage.update({'m', change = tostring}) end", "cannot change storage itself"),
            ("coroutine.yield", "attempt to yield"),
            ("5", "'change'"),
        ] {
            // In a coroutine, where yielding could be possible.
            let found = message(lua, "assert(coroutine.resume(coroutine.create(function() storage.update({'n', change = \(change)}) end)))")
            XCTAssertTrue(found.contains(expected), "\(change): \(found)")
            XCTAssertEqual(try lua.execute("return storage.get('n'), #storage.keys()"), [7, 1], change)
        }
        // Storage can be changed again afterwards, and read meanwhile.
        XCTAssertEqual(try lua.execute("""
            storage.set({'step', value = 3})
            return storage.update({'n', change = function(n) return n + storage.get('step') end})
            """), [10])
    }

    /// The function sees a change that was made while it ran.
    func testUpdateStartsAgainAfterAChange() throws {
        let other = try interpreter()
        try other.execute("storage.set({'n', value = 1})")
        let calls = Counter()
        let lua = try interpreter { _, text in
            if calls.add(text) == 0 { _ = try? other.execute("storage.set({'n', value = 100})") }
        }
        XCTAssertEqual(try lua.execute("""
            return storage.update({'n', change = function(n) io.write(n, ";") return n + 1 end})
            """), [101])
        XCTAssertEqual(calls.text.filter { $0 == ";" }.count, 2)
        XCTAssertTrue(calls.text.contains("100"))
        XCTAssertEqual(try other.execute("return storage.get('n')"), [101])
    }

    func testSimultaneousIncrementsAreAllCounted() throws {
        let interpreters = try (0..<6).map { _ in try interpreter() }
        DispatchQueue.concurrentPerform(iterations: 6) { i in
            do {
                try interpreters[i].execute("""
                    local function add(n) return (n or 0) + 1 end
                    for _ = 1, 50 do
                      storage.update({'mine', change = add})
                      storage.update({'ours', change = add, scope = 'shared'})
                    end
                    """)
            } catch {
                XCTFail("\(error)")
            }
        }
        XCTAssertEqual(try interpreter().execute("return storage.get('mine'), storage.get({'ours', scope = 'shared'})"),
                       [300, 300])
    }

    func testUpdateReportsAFileItCannotWrite() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: fileURL)
        assertFailure(try interpreter(), "storage.update({'x', change = function() return 1 end})", .invalidData,
                      contains: "is damaged")
        // A folder in place of the file: what ScriptStorage gives when it
        // cannot tell which file is the script's.
        assertFailure(try interpreter(directory.url), "storage.get('x')", .readFailed, contains: "cannot read storage")
        assertFailure(try interpreter(directory.url), "storage.set({'x', value = 1})", .readFailed, contains: "cannot read storage")
    }

    // MARK: For the app

    func testStoredValues() throws {
        let values = LuaStoredValues(url: fileURL)
        XCTAssertEqual(try values.items(), [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path), "looking makes no file")
        try interpreter().execute("""
            storage.set({"name", value = "Ada"}) storage.set({"n", value = 3}) storage.set({"list", value = {1}})
            """)
        XCTAssertEqual(try values.items().map(\.key), ["list", "n", "name"])
        XCTAssertEqual(try values.items().map(\.text), ["[\n  1\n]", "3", "Ada"])
        try values.remove("n")
        XCTAssertEqual(try values.items().map(\.key), ["list", "name"])
        try values.removeAll()
        XCTAssertEqual(try values.items(), [])
    }
}
