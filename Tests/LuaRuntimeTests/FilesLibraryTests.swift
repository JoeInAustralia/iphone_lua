import Foundation
import XCTest
import LuaRuntime

final class FilesLibraryTests: XCTestCase {
    private var home: TemporaryDirectory!
    private var other: TemporaryDirectory!
    private var outside: TemporaryDirectory!
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        home = try TemporaryDirectory()
        other = try TemporaryDirectory()
        outside = try TemporaryDirectory()
        lua = try LuaInterpreter(configuration: LuaConfiguration(fileAccess: [
            LuaFileAccess(home.url), LuaFileAccess(other.url, writable: false),
        ]))
    }

    private func run(_ code: String) throws -> [LuaValue] {
        try lua.execute(code)
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    func testWriteReadAppend() throws {
        XCTAssertEqual(try run("return files.write({'notes.txt', data = 'one\\n'})"), [true])
        XCTAssertEqual(try run("return files.append({'notes.txt', data = 'two\\n'})"), [true])
        XCTAssertEqual(try run("return files.read('notes.txt')"), ["one\ntwo\n"])
        XCTAssertEqual(try String(contentsOf: home.url.appendingPathComponent("notes.txt"), encoding: .utf8), "one\ntwo\n")
        XCTAssertEqual(try run("return files.write({'notes.txt', data = 'x'})"), [true])
        XCTAssertEqual(try run("return files.read('notes.txt')"), ["x"])
    }

    func testScriptsCannotChangeScripts() throws {
        var configuration = LuaConfiguration(fileAccess: [LuaFileAccess(home.url)])
        configuration.protectsScripts = true
        lua = try LuaInterpreter(configuration: configuration)
        for name in ["a.lua", "B.LUA", "tools/deep/c.lua"] {
            try write("original", to: home.url.appendingPathComponent(name))
        }
        try write("text", to: home.url.appendingPathComponent("notes.txt"))
        try FileManager.default.createSymbolicLink(at: home.url.appendingPathComponent("link.txt"),
                                                   withDestinationURL: home.url.appendingPathComponent("a.lua"))
        let file = "a script cannot change, move or delete a script that is already there"
        let folder = "a script cannot move or delete a folder that holds scripts"
        for (call, problem) in [
            "files.write({'a.lua', data = ''})": "a.lua: " + file,
            "files.write({'./tools/../a.lua', data = ''})": "./tools/../a.lua: " + file,
            "files.write({'link.txt', data = ''})": "link.txt: " + file,
            "files.append({'B.LUA', data = ''})": "B.LUA: " + file,
            "files.copy({from = 'notes.txt', to = 'a.lua'})": "a.lua: " + file,
            "files.move({from = 'notes.txt', to = 'a.lua'})": "a.lua: " + file,
            "files.move({from = 'a.lua', to = 'z.lua'})": "a.lua: " + file,
            "files.move({from = 'tools', to = 'other'})": "tools: " + folder,
            "files.remove('a.lua')": "a.lua: " + file,
            "files.remove({'tools', recursive = true})": "tools: " + folder,
            "sqlite.open('a.lua')": "a.lua: " + file,
        ] {
            XCTAssertEqual(try run("return \(call)"), [.nil, .string(problem), "permission_denied"], call)
        }
        for (call, problem) in [
            "io.open('a.lua', 'w')": file, "io.open('a.lua', 'a')": file, "io.open('a.lua', 'r+b')": file,
            "io.open(files.roots()[1] .. '/tools/deep/c.lua', 'w')": file,
            "os.remove('a.lua')": file, "os.rename('a.lua', 'z')": file, "os.rename('notes.txt', 'a.lua')": file,
            "os.rename('tools', 'other')": folder, "os.rename(files.roots()[1], '/tmp/gone')": folder,
        ] {
            let values = try run("return \(call)")
            XCTAssertEqual(values.count, 3, call)
            XCTAssertTrue(values[1].description.hasSuffix(problem), "\(call): \(values)")
        }
        XCTAssertThrowsError(try run("io.output('a.lua')"))
        // Nor with a function that the guarded ones keep.
        _ = try run("""
            local function try(f, depth)
              if type(f) ~= "function" or depth > 4 then return end
              if f ~= io.lines and f ~= io.input then pcall(f, files.roots()[1] .. "/a.lua", "w") end
              for i = 1, 20 do
                local name, value = debug.getupvalue(f, i)
                if not name then break end
                try(value, depth + 1)
              end
            end
            local out = io.output()
            for _, f in ipairs{io.open, io.output, os.remove, os.rename} do try(f, 0) end
            io.output(out)
            """)
        for name in ["a.lua", "B.LUA", "tools/deep/c.lua"] {
            XCTAssertEqual(try String(contentsOf: home.url.appendingPathComponent(name), encoding: .utf8), "original")
        }
        // Reading them, making new ones and all other files are fine.
        XCTAssertEqual(try run("""
            assert(files.copy({from = 'a.lua', to = 'copy.lua'}))
            assert(files.write({'new.lua', data = 'return 1'}))
            local f = assert(io.open('newer.lua', 'w')) f:write('return 2') f:close()
            assert(files.mkdir('tools/more'))
            assert(files.mkdir('data/x') and files.write({'data/x/y.txt', data = ''}) and files.move({from = 'data', to = 'moved'}))
            assert(files.remove({'moved', recursive = true}) and os.rename('notes.txt', 'n.txt') and os.remove('n.txt'))
            local out = io.output()
            io.output('out.txt') io.write('x') io.close() io.output(out)
            return files.read('a.lua'), io.open('a.lua'):read('a'), dofile('new.lua') + dofile('newer.lua')
            """), ["original", "original", 3])
    }

    func testBinaryAndLargeFiles() throws {
        XCTAssertEqual(try run("""
            local data = string.rep('\\0\\1\\255', 100000)
            files.write({'blob', data = data})
            return files.read('blob') == data, files.info('blob').size
            """), [true, 300_000])
    }

    func testLines() throws {
        try write("a\r\nb\n\nc", to: home.url.appendingPathComponent("l.txt"))
        XCTAssertEqual(try run("""
            local out = {}
            for line in files.lines('l.txt') do out[#out + 1] = '[' .. line .. ']' end
            return table.concat(out)
            """), ["[a][b][][c]"])
        assertFailure(lua, "files.lines('missing.txt')", .notFound, contains: "missing.txt")
        XCTAssertThrowsError(try run("for l in assert(files.lines('missing.txt')) do end")) { error in
            XCTAssertTrue((error as? LuaError)?.message.contains("missing.txt") == true, "\(error)")
        }
    }

    func testMissingFilesReturnNilAndMessage() throws {
        let values = try run("return files.read('missing.txt')")
        XCTAssertEqual(values.first, .nil)
        XCTAssertEqual(values[1].description, "missing.txt: No such file or directory")
    }

    func testDirectories() throws {
        XCTAssertEqual(try run("return files.mkdir('a/b/c')"), [true])
        XCTAssertEqual(try run("return files.mkdir('a/b')"), [true])
        try write("1", to: home.url.appendingPathComponent("a/z.txt"))
        try write("2", to: home.url.appendingPathComponent("a/B.txt"))
        XCTAssertEqual(try run("return table.concat(files.list('a'), ',')"), ["B.txt,b,z.txt"])
        XCTAssertEqual(try run("return files.info('a').type, files.info('a/z.txt').type, files.info('a/z.txt').size"),
                       ["directory", "file", 1])
        XCTAssertEqual(try run("return files.exists('a/b/c'), files.exists('a/nope')"), [true, false])
        XCTAssertEqual(try run("return math.abs(files.info('a/z.txt').modified - os.time()) < 60"), [true])
        XCTAssertEqual(try run("return #files.list()"), [1])
        XCTAssertEqual(try run("return files.remove('a')").first, .nil)
        XCTAssertEqual(try run("return files.remove({'a', recursive = true})"), [true])
        XCTAssertEqual(try run("return files.exists('a')"), [false])
    }

    func testMoveAndCopy() throws {
        try write("data", to: home.url.appendingPathComponent("x.txt"))
        XCTAssertEqual(try run("return files.copy({from = 'x.txt', to = 'y.txt'}), files.move({from = 'x.txt', to = 'z.txt'})"), [true, true])
        XCTAssertEqual(try run("return files.exists('x.txt'), files.read('y.txt'), files.read('z.txt')"),
                       [false, "data", "data"])
    }

    func testPathsOutsideArePermittedDirectoriesAreRefused() throws {
        try write("secret", to: outside.url.appendingPathComponent("secret.txt"))
        let outsidePath = outside.url.appendingPathComponent("secret.txt").path
        for code in [
            "return files.read('\(outsidePath)')",
            "return files.read('../\(outside.url.lastPathComponent)/secret.txt')",
            "return files.read('a/../../\(outside.url.lastPathComponent)/secret.txt')",
            "return files.write({'/tmp/luart-escape.txt', data = 'x'})",
        ] {
            let values = try run(code)
            XCTAssertEqual(values.first, .nil, code)
            XCTAssertEqual(values.last, "permission_denied")
            XCTAssertTrue(values[1].description.hasSuffix("outside the permitted directories"), "\(code): \(values)")
        }
        XCTAssertEqual(try run("return files.exists('\(outsidePath)')"), [false])
        XCTAssertFalse(FileManager.default.fileExists(atPath: "/tmp/luart-escape.txt"))
    }

    func testSymbolicLinksCannotLeadOutside() throws {
        try write("secret", to: outside.url.appendingPathComponent("secret.txt"))
        try FileManager.default.createSymbolicLink(at: home.url.appendingPathComponent("link"),
                                                   withDestinationURL: outside.url)
        let values = try run("return files.read('link/secret.txt')")
        XCTAssertEqual(values.first, .nil)
        XCTAssertTrue(values[1].description.hasSuffix("outside the permitted directories"), "\(values)")
        XCTAssertEqual(try run("return files.write({'link/new.txt', data = 'x'})").first, .nil)
        XCTAssertFalse(FileManager.default.fileExists(atPath: outside.url.appendingPathComponent("new.txt").path))

        // A link that stays inside is followed.
        try write("ok", to: home.url.appendingPathComponent("real/file.txt"))
        try FileManager.default.createSymbolicLink(at: home.url.appendingPathComponent("alias"),
                                                   withDestinationURL: home.url.appendingPathComponent("real"))
        XCTAssertEqual(try run("return files.read('alias/file.txt')"), ["ok"])
    }

    func testReadOnlyDirectory() throws {
        try write("shared", to: other.url.appendingPathComponent("r.txt"))
        let path = other.url.appendingPathComponent("r.txt").path
        XCTAssertEqual(try run("return files.read('\(path)')"), ["shared"])
        for code in ["files.write({'\(path)', data = 'x'})", "files.remove('\(path)')", "files.mkdir('\(other.url.path)/d')",
                     "files.move({from = '\(path)', to = 'moved.txt'})", "files.copy({from = 'notes', to = '\(other.url.path)/c.txt'})"] {
            let values = try run("return " + code)
            XCTAssertEqual(values.first, .nil, code)
            XCTAssertTrue(values[1].description.hasSuffix("the directory is read-only"), "\(code): \(values)")
        }
        XCTAssertEqual(try String(contentsOf: other.url.appendingPathComponent("r.txt"), encoding: .utf8), "shared")
    }

    func testPermittedDirectoriesThemselvesCannotBeRemoved() throws {
        let values = try run("return files.remove({'.', recursive = true})")
        XCTAssertEqual(values.first, .nil)
        XCTAssertTrue(FileManager.default.fileExists(atPath: home.url.path))
    }

    func testRoots() throws {
        let values = try run("local r = files.roots() return #r, r[1], r[2]")
        XCTAssertEqual(values.first, 2)
        XCTAssertEqual(URL(fileURLWithPath: values[1].description).resolvingSymlinksInPath().path,
                       home.url.resolvingSymlinksInPath().path)
    }

    func testWithoutPermittedDirectories() throws {
        let lua = try LuaInterpreter()
        let values = try lua.execute("return files.read('x')")
        XCTAssertEqual(values.first, .nil)
        XCTAssertEqual(values[1], "x: file access is not available (no permitted directories)")
        XCTAssertEqual(try lua.execute("return files.join({'a', 'b'})"), ["a/b"])
    }

    func testPathNames() throws {
        XCTAssertEqual(try run("""
            return files.join({'a', 'b/', 'c.txt'}), files.join({'a', '/b'}), files.join({'', 'a'}),
                   files.basename('/x/y/z.txt'), files.basename('z/'), files.basename('/'),
                   files.dirname('/x/y/z.txt'), files.dirname('z.txt'), files.dirname('/z'),
                   files.extension('a/b.tar.gz'), files.extension('.profile'), files.extension('a.b/c'),
                   files.extension('notes.')
            """), ["a/b/c.txt", "/b", "a", "z.txt", "z", "/", "/x/y", ".", "/", "gz", "", "", ""])
    }

    func testConfigurationChangesApplyToNextExecution() throws {
        lua.configuration.fileAccess = []
        XCTAssertEqual(try run("return files.exists('.')"), [false])
        lua.configuration.fileAccess = [LuaFileAccess(outside.url)]
        XCTAssertEqual(try run("return files.write({'o.txt', data = '1'})"), [true])
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.url.appendingPathComponent("o.txt").path))
    }
}

final class RelativeStandardPathTests: XCTestCase {
    func testIOAndOSPathsStartInTheFirstPermittedDirectory() throws {
        let home = try TemporaryDirectory()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(fileAccess: [LuaFileAccess(home.url)]))
        XCTAssertEqual(try lua.execute("""
            local f = assert(io.open('a.txt', 'w')) f:write('one\\ntwo\\n') f:close()
            local lines = {}
            for line in io.lines('a.txt') do lines[#lines + 1] = line end
            assert(os.rename('a.txt', 'b.txt'))
            local seen = files.read('b.txt')
            local old = io.output() io.output('c.txt') io.output():write('x') io.close() io.output(old)
            local f2 = assert(io.open('mod.lua', 'w')) f2:write('return 7') f2:close()
            local loaded = loadfile('mod.lua')() + dofile('mod.lua')
            assert(os.remove('b.txt'))
            return table.concat(lines, ','), seen, files.read('c.txt'), loaded, files.exists('b.txt')
            """), ["one,two", "one\ntwo\n", "x", 14, false])
        XCTAssertTrue(FileManager.default.fileExists(atPath: home.url.appendingPathComponent("c.txt").path))
        // Absolute paths are unchanged.
        let other = try TemporaryDirectory()
        let path = other.url.appendingPathComponent("abs.txt").path
        try lua.execute("local f = assert(io.open('\(path)', 'w')) f:write('a') f:close()")
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
    }

    func testWithoutPermittedDirectoriesPathsAreUnchanged() throws {
        let lua = try LuaInterpreter()
        XCTAssertEqual(try lua.execute("local _, message = io.open('no-such-file.txt') return message"),
                       ["no-such-file.txt: No such file or directory"])
    }
}
