import Foundation
import XCTest
@testable import LuaRuntime

/// Modules with names of their own: their globals, values, ids and folders.
final class ModulesTests: XCTestCase {
    private var folder: URL!
    private let output = Output()

    private final class Output: @unchecked Sendable {
        private let lock = NSLock()
        private var stored = ""
        var text: String { lock.withLock { stored } }
        func add(_ text: String) { lock.withLock { stored += text } }
    }

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func write(_ files: [String: String]) throws {
        for (name, text) in files {
            let url = folder.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func make(notifications: FakeNotifications? = nil, storage: String = "storage.json",
                      interface: (any LuaInterfaceHost)? = nil) throws -> LuaInterpreter {
        let output = output
        return try LuaInterpreter(configuration: LuaConfiguration(
            moduleDirectories: [folder], fileAccess: [LuaFileAccess(folder)],
            storageURL: folder.appendingPathComponent(storage),
            sharedStorageURL: folder.appendingPathComponent("shared.json"), notifications: notifications,
            interface: interface, execution: LuaExecution(script: "main.lua")), output: { output.add($1) })
    }

    private func message(_ lua: LuaInterpreter, _ code: String) -> String {
        do {
            _ = try lua.execute(code)
            return "no error"
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    // MARK: What a file says

    func testHeader() {
        func info(_ source: String) -> String {
            LuaModuleInfo(source: source).map { "\($0.name) \($0.version ?? "-")" } ?? "none"
        }
        for (source, expected) in [
            "-- module: joe.tides\n-- version: 1.2": "joe.tides 1.2",
            "#!/usr/bin/lua\n\n--- Tides\n--  module:joe.tides  \r\nreturn 1": "joe.tides -",
            "\u{FEFF}--[[ module: a.b-c_2.d ]]\n-- version: 10": "a.b-c_2.d 10",
            "--[[\n  Tides\n  module: joe.tides\n  version: 1\n]]\n-- version: 2": "joe.tides 1",
            "local x\n-- module: joe.tides": "none",
            "--[[ x ]]\nlocal x\n-- module: joe.tides": "none",
            "-- module: tides": "none", "-- module: Joe.tides": "none", "-- module: joe.": "none",
            "-- module: joe..tides": "none", "-- module: ../joe.tides": "none", "-- module: joe.1": "none",
            "-- module: joe.tides\n-- version: 1.": "joe.tides -", "-- version: 1": "none", "": "none",
            "-- module: joe." + String(repeating: "x", count: 56): "joe." + String(repeating: "x", count: 56) + " -",
            "-- module: joe." + String(repeating: "x", count: 57): "none",
        ] {
            XCTAssertEqual(info(source), expected, source)
        }
        XCTAssertEqual(LuaModuleInfo(source: "-- module: joe.sea.tides")?.path, "joe/sea/tides.lua")
        XCTAssertEqual(LuaModuleInfo.otherPaths(of: "joe.tides"), ["tides.lua", "tides/init.lua"])
        XCTAssertEqual(LuaModuleInfo.otherPaths(of: "tides"), [])
    }

    func testNotesAboutNames() throws {
        try write(["a.lua": "-- module: Tides\nshared = 1", "b.lua": "-- module: does things\nshared = 2",
                   "c.lua": "-- module: joe.c\n-- version: new\nshared = 3"])
        XCTAssertEqual(try make().execute("require('a') local a = shared require('b') require('c') return a, shared"), [1, 2])
        XCTAssertTrue(output.text.contains("a.lua: the name after \"module:\" must be like joe.tides"), output.text)
        XCTAssertFalse(output.text.contains("b.lua"), output.text)
        XCTAssertTrue(output.text.contains("c.lua: the version must be numbers"), output.text)
    }

    // MARK: Globals

    func testGlobals() throws {
        try write([
            "joe/leaky.lua": """
                -- module: joe.leaky
                count = 10
                _G.other = "module"
                load("loaded = true")()
                function print() end
                return {
                  read = function() return count, other, loaded, secret, _G == _ENV, tostring(1) end,
                  package = package,
                }
                """,
            "plain.lua": "plain = 'shared'",
        ])
        let lua = try make()
        XCTAssertEqual(try lua.execute("""
            count, secret = 1, "script"
            tostring = function() return "changed" end
            local leaky = require("joe.leaky")
            require("plain")
            print("still works")
            return count, other, loaded, plain, package.loaded["joe.leaky"] == leaky, leaky.package ~= package
            """), [1, nil, nil, "shared", true, true])
        XCTAssertEqual(try lua.execute("return require('joe.leaky').read()"), [10, "module", true, nil, true, "1"])
        XCTAssertEqual(output.text, "still works\n")
    }

    /// Everything that loads code in a module keeps it there.
    func testLoadingInModules() throws {
        try write([
            "joe/init.lua": "", "joe/big/init.lua": """
                -- module: joe.big
                -- version: 2
                local part = require("part")
                dofile("run.lua")
                assert(loadfile("run.lua"))()
                local env = {}
                load("inside = 1", "x", "t", env)()
                package.preload.made = function(name, where) return name .. where end
                return {part = part, ran = ran, name = ..., inside = env.inside, made = require("made"),
                        string = require("string") == string, self = function() return require("joe.big") end}
                """,
            "joe/big/part.lua": "-- module: joe.big\ncommon = 'yes'\nreturn {common = function() return common end}",
            "joe/big/run.lua": "ran = (ran or 0) + 1",
            "part.lua": "return 'the part of the script'",
        ])
        XCTAssertEqual(try make().execute("""
            local big = require("joe.big")
            return big.part.common(), big.ran, big.name, big.inside, big.made, big.string, common, ran,
                   require("part"), big.self() == big
            """), ["yes", 2, "joe.big", 1, "made:preload:", true, nil, nil, "the part of the script", true])
    }

    // MARK: Finding

    func testFindingByName() throws {
        try write([
            "tides.lua": "-- module: joe.tides\nloads = (loads or 0) + 1\nreturn {who = 'joe', loads = loads}",
            "ann/tides.lua": "-- module: ann.tides\nreturn {who = 'ann'}",
            "sea/init.lua": "-- module: joe.sea\nreturn {tides = require('joe.tides')}",
        ])
        let lua = try make()
        XCTAssertEqual(try lua.execute("""
            local joe, ann, sea = require("joe.tides"), require("ann.tides"), require("joe.sea")
            return joe.who, ann.who, sea.tides == joe, require("tides") == joe, joe.loads
            """), ["joe", "ann", true, true, 1])
        let missing = message(lua, "\nrequire('bob.tides')")
        XCTAssertTrue(missing.hasPrefix("main:2: module 'bob.tides' not found:"), missing)
        XCTAssertTrue(missing.contains("no tides.lua that says \"-- module: bob.tides\""), missing)
    }

    func testErrors() throws {
        try write([
            "joe/bad.lua": "-- module: joe.bad\nreturn =",
            "joe/fails.lua": "-- module: joe.fails\nlocal n = tries.count + 1\ntries.count = n\nif n == 1 then error('first') end\nreturn n",
            "joe/a.lua": "-- module: joe.a\nreturn require('joe.b')", "joe/b.lua": "-- module: joe.b\nreturn require('joe.a')",
            "joe/lost.lua": "-- module: joe.lost\nlocal x\nrequire('nowhere')",
            "joe/no.lua": "-- module: joe.no\nreturn false", "joe/old.lua": "-- module: joe.old\npackage.loaded[...] = 'old way'",
        ])
        let lua = try make()
        let bad = message(lua, "require('joe.bad')")
        XCTAssertTrue(bad.hasPrefix("error loading module 'joe.bad' from file '"), bad)
        XCTAssertTrue(bad.contains("bad.lua:2:"), bad)
        // The libraries are the same tables for all.
        XCTAssertEqual(try lua.execute("""
            string.tries = {count = 0}
            local f = io.open("joe/fails.lua") local text = f:read("a") f:close()
            package.preload.x = nil
            return #text > 0
            """), [true])
        try write(["joe/fails.lua": "-- module: joe.fails\nlocal t = string.tries\nt.count = t.count + 1\nif t.count == 1 then error('first') end\nreturn t.count"])
        XCTAssertTrue(message(lua, "require('joe.fails')").contains("first"))
        XCTAssertEqual(try lua.execute("return require('joe.fails'), (require('joe.no')), (require('joe.old'))"), [2, false, "old way"])
        XCTAssertTrue(message(lua, "require('joe.a')").contains("needs itself"), message(lua, "require('joe.a')"))
        let lost = message(lua, "require('joe.lost')")
        XCTAssertTrue(lost.contains("lost.lua:3: module 'nowhere' not found:"), lost)
    }

    func testVersions() throws {
        try write(["joe/tides.lua": "-- module: joe.tides\n-- version: 1.10\nreturn {}", "plain.lua": "return {}",
                   "joe/user.lua": "-- module: joe.user\nreturn function(v) return require('joe.tides', {version = v}) end"])
        let lua = try make()
        XCTAssertEqual(try lua.execute("""
            local tides = require("joe.tides", {version = "1.9"})
            return tides == require("joe.tides", {version = "1.10.0"}), require("joe.user")("1") == tides
            """), [true, true])
        XCTAssertEqual(message(lua, "\nrequire('joe.tides', {version = '1.11'})"),
                       "main:2: module 'joe.tides' is version 1.10, but 1.11 or later is needed")
        XCTAssertTrue(message(lua, "require('joe.user')('2')").hasSuffix("user.lua:2: module 'joe.tides' is version 1.10, but 2 or later is needed"))
        XCTAssertEqual(message(lua, "require('plain', {version = '1'})"),
                       "main:1: module 'plain' does not say which version it is, but 1 or later is needed")
        for options in ["'1.2'", "{version = 1.2}", "{version = 'x'}", "{'1.2'}", "{versoin = '1'}"] {
            XCTAssertEqual(message(lua, "require('joe.tides', \(options))"),
                           "main:1: the second argument of 'require' must be like {version = \"1.2\"}", options)
        }
    }

    // MARK: Storage

    private let counter = """
        -- module: joe.counter
        local counter = {}
        function counter.add(key)
          return storage.update({key, change = function(n) return (n or 0) + 1 end})
        end
        function counter.keys(scope) return table.concat(storage.keys({scope = scope}), ",") end
        function counter.clear() return storage.clear() end
        function counter.share(value) return storage.set({"n", value = value, scope = "shared"}) end
        function counter.call(f) return f() end
        function counter.code(text) return load(text)() end
        function counter.co() return coroutine.wrap(function() return storage.get("n") end)() end
        counter.get = storage.get
        return counter
        """

    func testStorage() throws {
        try write(["joe/counter.lua": counter])
        let lua = try make()
        XCTAssertEqual(try lua.execute("""
            storage.set({"n", value = 100})
            counter = require("joe.counter")
            counter.add("n") counter.add("n") counter.add("m")
            return storage.get("n"), counter.keys(), table.concat(storage.keys(), ","), counter.co(),
                   counter.code("return storage.get('n')")
            """), [100, "m,n", "n", 2, 2])
        // A function works with the values of whoever wrote it.
        XCTAssertEqual(try lua.execute("""
            return counter.call(function() return storage.get("n") end), counter.get("n"),
                   counter.share("all"), storage.get({"n", scope = "shared"}), counter.keys("shared")
            """), [100, 100, true, "all", "n"])
        // Another run, and another script.
        XCTAssertEqual(try make().execute("return require('joe.counter').add('n')"), [3])
        XCTAssertEqual(try make(storage: "other.json").execute("return require('joe.counter').add('n')"), [1])
        XCTAssertEqual(try lua.execute("""
            storage.clear()
            local before = counter.keys()
            storage.set({"n", value = 5})
            counter.clear()
            return before, counter.keys(), storage.get("n")
            """), ["m,n", "", 5])
        XCTAssertTrue(message(lua, "storage.set({'\\31x\\31y', value = 1})").contains("must not start with the character 31"))
    }

    func testStoredValuesOfModules() throws {
        try write(["joe/counter.lua": counter])
        try make().execute("storage.set({'z', value = 'text'}) require('joe.counter').add('n')")
        let values = LuaStoredValues(url: folder.appendingPathComponent("storage.json"))
        let items = try values.items()
        XCTAssertEqual(items.map(\.name), ["z", "n"])
        XCTAssertEqual(items.map(\.module), [nil, "joe.counter"])
        XCTAssertEqual(items.map(\.text), ["text", "1"])
        try values.remove(items[1].key)
        XCTAssertEqual(try values.items().map(\.name), ["z"])
        try make().execute("require('joe.counter').add('n')")
        try values.removeAll()
        XCTAssertEqual(try values.items(), [])
    }

    // MARK: Files

    func testFiles() throws {
        try write([
            "joe/pictures/init.lua": """
                -- module: joe.pictures
                return {
                  name = function() return files.read("name.txt") end,
                  with_io = function() local f <close> = io.open("name.txt") return f:read("a") end,
                  read = function(path) return files.read(path) end,
                  image = function() return ui.image({file = "a.png"}) end,
                  change = function(image) return image:set({file = "b.png"}) end,
                }
                """,
            "joe/pictures/name.txt": "module", "name.txt": "script",
        ])
        XCTAssertEqual(try make().execute("""
            local pictures = require("joe.pictures")
            return pictures.name(), pictures.with_io(), files.read("name.txt"), pictures.read(...),
                   ui.image({file = "a.png"}).file
            """.replacingOccurrences(of: "...", with: "'\(folder.path)/name.txt'")), ["module", "module", "script", "script", "a.png"])
        for (call, name) in ["image()": "a.png", "change(ui.image({file = 'x'}))": "b.png"] {
            guard case .string(let path)? = try make().execute("return require('joe.pictures').\(call).file").first else { return XCTFail() }
            XCTAssertTrue(path.hasPrefix("/") && path.hasSuffix("joe/pictures/" + name), path)
        }
    }

    // MARK: Notifications

    func testNotifications() throws {
        try write(["joe/alarm.lua": """
            -- module: joe.alarm
            return {
              set = function() return notifications.schedule({id = "tea", title = "Module", delay = 60, buttons = {"Done"}}) end,
              count = function() return #notifications.pending() end,
              clear = function() return notifications.cancel_all() end,
            }
            """])
        let scheduler = FakeNotifications()
        XCTAssertEqual(try make(notifications: scheduler).execute("""
            local alarm = require("joe.alarm")
            notifications.schedule({id = "tea", title = "Script", delay = 60})
            local id, count = alarm.set(), alarm.count()
            local pending = notifications.pending()
            notifications.cancel_all()
            return id, count, #pending, pending[1].title, pending[1].id, alarm.count()
            """), ["tea", 1, 1, "Script", "tea", 1])
        let action = LuaAction(.notification, id: try XCTUnwrap(scheduler.pendingList.first).id, button: "Done")
        XCTAssertEqual(action.fields, ["action": "button", "button": "Done", "id": "tea", "module": "joe.alarm"])
        try make(notifications: scheduler).execute("require('joe.alarm').clear()")
        XCTAssertEqual(scheduler.pendingList, [])
    }

    /// `timers` is written in Lua, and a tail call must not hide the module.
    func testTailCallsOfLibrariesInLua() throws {
        try write(["joe/egg.lua": "-- module: joe.egg\nreturn {start = function() return timers.start({seconds = 60, id = 'egg'}) end}"])
        let timers = FakeTimers()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(
            moduleDirectories: [folder], execution: LuaExecution(script: "main.lua"), timers: timers))
        XCTAssertEqual(try lua.execute("""
            local id = require("joe.egg").start()
            local co = coroutine.wrap(function() return timers.start({seconds = 5, id = "co"}) end)
            return id, co()
            """), ["egg", "co"])
        XCTAssertEqual(timers.timers.map(\.id), ["lua:own/main.lua/joe.egg/egg", "lua:own/main.lua//co"])
        XCTAssertEqual(message(lua, "\nreturn timers.start({seconds = 0})"), "main:2: 'seconds' must be from 1 to 604800, not 0")
    }

    func testProvidedModules() throws {
        let lua = try make()
        lua.moduleProvider = { $0 == "joe.open" ? "-- module: joe.open\nx = 1\nreturn {x = function() return x end}" : nil }
        XCTAssertEqual(try lua.execute("return require('joe.open').x(), x, files.exists('.')"), [1, nil, true])
    }
}

/// Whose ids notifications and timers have.
final class ScopedIDTests: XCTestCase {
    func testText() {
        for (id, text) in [
            LuaScopedID("a/b", scope: .script("X", module: nil)): "lua:own/X//a/b",
            LuaScopedID("", scope: .script("X", module: "joe.tides")): "lua:own/X/joe.tides/",
            LuaScopedID("tea", scope: .shared): "lua:shared/tea", LuaScopedID("tea", scope: .old): "tea",
        ] {
            XCTAssertEqual(id.text, text)
            XCTAssertEqual(LuaScopedID(text: text), id)
        }
        XCTAssertEqual(LuaAction(.timer, id: "lua:shared/tea", button: "A").fields,
                       ["action": "button", "button": "A", "id": "tea", "scope": "shared"])
    }

    private func lua(_ script: String, _ scheduler: FakeNotifications, identifier: String? = nil) throws -> LuaInterpreter {
        var execution = LuaExecution(script: script)
        execution.identifier = identifier
        return try LuaInterpreter(configuration: LuaConfiguration(notifications: scheduler, execution: execution))
    }

    func testScripts() throws {
        let scheduler = FakeNotifications()
        let a = try lua("games/a.lua", scheduler), b = try lua("b.lua", scheduler)
        for lua in [a, b] {
            try lua.execute("""
                assert(notifications.schedule({id = "tea", title = "Own", delay = 60}))
                assert(notifications.schedule({id = "tea", title = "Shared", delay = 60, scope = "shared"}))
                """)
        }
        XCTAssertEqual(scheduler.pendingList.count, 3)
        XCTAssertEqual(try a.execute("""
            notifications.cancel({"tea", scope = "shared"})
            return #notifications.pending(), #notifications.pending({scope = "shared"})
            """), [1, 0])
        XCTAssertEqual(try b.execute("""
            notifications.cancel_all({scope = "shared"})
            return #notifications.pending(), notifications.pending()[1].id
            """), [1, "tea"])
        XCTAssertThrowsError(try b.execute("notifications.pending({scope = 'all'})"))
        XCTAssertThrowsError(try b.execute("notifications.schedule({title = 'x', scope = 'all'})"))
    }

    /// The identifier, not the name, decides.
    func testRenamed() throws {
        let scheduler = FakeNotifications()
        try lua("a.lua", scheduler, identifier: "1").execute("notifications.schedule({id = 'tea', title = 'x', delay = 60})")
        XCTAssertEqual(try lua("a.lua", scheduler, identifier: "2").execute("return #notifications.pending()"), [0])
        XCTAssertEqual(try lua("b.lua", scheduler, identifier: "1").execute("return #notifications.pending()"), [1])
    }

    /// Those that were there before scripts had their own ids.
    func testOldOnes() async throws {
        let scheduler = FakeNotifications()
        for id in ["tea", "eggs", "bread"] { try await scheduler.schedule(LuaNotification(id: id, title: "Old")) }
        let lua = try lua("a.lua", scheduler)
        let counts = try await lua.execute("return #notifications.pending(), #notifications.pending({scope = 'shared'})")
        XCTAssertEqual(counts, [0, 3])
        try await lua.execute("notifications.schedule({id = 'tea', title = 'New', delay = 60}) notifications.cancel('eggs')")
        XCTAssertEqual(scheduler.pendingList.map(\.title), ["Old", "New"])
        try await lua.execute("notifications.cancel_all({scope = 'shared'})")
        XCTAssertEqual(scheduler.pendingList.map(\.title), ["New"])
    }

    func testDeletedScripts() async throws {
        let scheduler = FakeNotifications()
        for identifier in ["1", "2"] {
            try await lua("a.lua", scheduler, identifier: identifier).execute("notifications.schedule({id = 'tea', title = 'x', delay = 60})")
        }
        try await scheduler.schedule(LuaNotification(id: LuaScopedID("tea", scope: .shared).text))
        await LuaScopedID.cancelAll(of: ["1"], notifications: scheduler, timers: nil)
        XCTAssertEqual(scheduler.pendingList.map(\.id), ["lua:own/2//tea", "lua:shared/tea"])
    }
}
