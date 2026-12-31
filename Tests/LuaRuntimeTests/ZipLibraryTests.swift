import XCTest
@testable import LuaRuntime

final class ZipLibraryTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("zip-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func interpreter(startingIn start: String? = nil) throws -> LuaInterpreter {
        try LuaInterpreter(configuration: LuaConfiguration(
            fileAccess: [LuaFileAccess(folder)],
            workingDirectory: start.map { folder.appendingPathComponent($0) }, protectsScripts: true))
    }

    private func write(_ name: String, _ text: String) throws {
        let url = folder.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path)
    }

    /// Files that archives leave behind when something goes wrong.
    private func leftovers() -> [String] {
        let all = FileManager.default.enumerator(atPath: folder.path)?.allObjects as? [String] ?? []
        return all.filter { $0.contains(".partial-") }
    }

    /// An archive made byte by byte, to be wrong in some way.
    private func archive(_ name: String, unixMode: Int = 0o100644, flags: Int = 0x0800, claimedSize: Int? = nil,
                         checksum: Int? = nil, twice: Bool = false) throws {
        func le(_ value: Int, _ count: Int) -> Data { Data((0..<count).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }) }
        let body = Data("hello".utf8)
        func joined(_ parts: Data...) -> Data { parts.reduce(Data(), +) }
        let nameBytes = Data(name.utf8)
        let common = joined(le(20, 2), le(flags, 2), le(0, 4), le(33, 2), le(checksum ?? 0x3610_A686, 4),
                            le(body.count, 4), le(claimedSize ?? body.count, 4), le(nameBytes.count, 2), le(0, 2))
        let file = joined(le(0x0403_4b50, 4), common, nameBytes, body)
        var list = joined(le(0x0201_4b50, 4), le(3 << 8 | 20, 2), common, le(0, 6), le(unixMode << 16, 4), le(0, 4), nameBytes)
        if twice { list += list }
        let count = twice ? 2 : 1
        let end = joined(le(0x0605_4b50, 4), le(0, 4), le(count, 2), le(count, 2), le(list.count, 4), le(file.count, 4), le(0, 2))
        try joined(file, list, end).write(to: folder.appendingPathComponent("made.zip"))
    }

    func testRoundTrip() throws {
        try write("photos/cat.jpg", String(repeating: "meow ", count: 100_000))
        try write("photos/old/שבת.txt", "")
        try write("notes.txt", "Milk")
        let lua = try interpreter()
        let result = try lua.execute("""
            files.mkdir("photos/empty")
            assert(zip.create({"backup.zip", files = {"./photos/", "notes.txt"}}) == "backup.zip")
            local lines = {}
            for _, e in ipairs(assert(zip.list("backup.zip"))) do
              lines[#lines + 1] = e.name .. " " .. e.type .. " " .. e.size
              assert(e.type == "directory" or e.modified > os.time() - 100 and e.modified < os.time() + 100)
            end
            assert(zip.list("backup.zip")[2].compressed_size < 5000)
            assert(zip.read({"backup.zip", file = "notes.txt"}) == "Milk")
            assert(zip.read({"backup.zip", file = "photos/old/שבת.txt"}) == "")
            assert(zip.extract({"backup.zip", to = "restored/here"}) == "restored/here")
            assert(files.read("restored/here/photos/cat.jpg") == files.read("photos/cat.jpg"))
            assert(files.info("restored/here/photos/empty").type == "directory")
            return table.concat(lines, "\\n")
            """)
        XCTAssertEqual(result, [.string("""
            photos directory 0
            photos/cat.jpg file 500000
            photos/empty directory 0
            photos/old directory 0
            photos/old/שבת.txt file 0
            notes.txt file 4
            """)])
        XCTAssertEqual(leftovers(), [])
    }

    func testNamesStayInsideAndArchiveLeavesItselfOut() throws {
        try write("a/x.txt", "x")
        try write("b/y.txt", "y")
        let lua = try interpreter(startingIn: "a")
        let names = """
            local names = {}
            for _, e in ipairs(assert(zip.list("all.zip"))) do names[#names + 1] = e.name end
            return table.concat(names, " ")
            """
        XCTAssertEqual(try lua.execute("assert(zip.create({'all.zip', files = {'.', '../b/y.txt'}}))" + names),
                       [.string("x.txt y.txt")])
        XCTAssertTrue(exists("a/all.zip"))
        XCTAssertEqual(try lua.execute("assert(zip.create({'all.zip', files = {'.'}, overwrite = true}))" + names),
                       [.string("x.txt")])
        XCTAssertThrowsError(try lua.execute("zip.create({'two.zip', files = {'x.txt', '../a/x.txt'}})"))
        XCTAssertThrowsError(try lua.execute("zip.create({'two.zip', files = {}})"))
        assertFailure(lua, "zip.create({'two.zip', files = {'no.txt'}})", .notFound, contains: "no.txt")
        assertFailure(lua, "zip.create({'two.zip', files = {'../../x'}})", .permissionDenied, contains: "outside")
        XCTAssertFalse(exists("a/two.zip"))
    }

    func testLinksAreLeftOut() throws {
        try write("a/x.txt", "x")
        try FileManager.default.createSymbolicLink(atPath: folder.appendingPathComponent("a/link").path,
                                                   withDestinationPath: "/etc")
        XCTAssertEqual(try interpreter().execute("zip.create({'a.zip', files = {'a'}}) return #zip.list('a.zip')"),
                       [.integer(2)])
    }

    func testNothingIsReplacedUnasked() throws {
        try write("a.txt", "new")
        try write("game.lua", "new")
        let lua = try interpreter()
        try lua.execute("""
            assert(zip.create({"a.zip", files = {"a.txt"}}))
            assert(zip.create({"game.zip", files = {"a.txt", "game.lua"}}))
            """)
        assertFailure(lua, "zip.create({'a.zip', files = {'a.txt'}})", .alreadyExists, contains: "a.zip")
        try write("out/a.txt", "old")
        try write("out/game.lua", "old")
        assertFailure(lua, "zip.extract({'a.zip', to = 'out'})", .alreadyExists, contains: "a.txt")
        // A script is never replaced, and then the rest is not either.
        assertFailure(lua, "zip.extract({'game.zip', to = 'out', overwrite = true})", .permissionDenied, contains: "game.lua")
        XCTAssertEqual(try lua.execute("return files.read('out/a.txt')"), [.string("old")])
        XCTAssertEqual(try lua.execute("zip.extract({'a.zip', to = 'out', overwrite = true}) return files.read('out/a.txt')"),
                       [.string("new")])
        // New scripts may be made, and the main folder used.
        XCTAssertEqual(try lua.execute("assert(zip.extract({'game.zip', to = 'fresh'})) return files.read('fresh/game.lua')"),
                       [.string("new")])
        XCTAssertEqual(try lua.execute("files.remove('a.txt') assert(zip.extract({'a.zip', to = '.'})) return files.read('a.txt')"),
                       [.string("new")])
        assertFailure(lua, "zip.extract({'a.zip', to = '../out'})", .permissionDenied, contains: "outside")
        XCTAssertEqual(leftovers(), [])
    }

    func testUnsafeAndDamagedArchives() throws {
        let lua = try interpreter()
        let extract = "zip.extract({'made.zip', to = 'out'})"
        for name in ["../evil.txt", "a/../../evil.txt", "/evil.txt"] {
            try archive(name)
            assertFailure(lua, extract, .invalidData, contains: "outside")
        }
        try archive("link", unixMode: 0o120777)
        assertFailure(lua, extract, .invalidData, contains: "link")
        try archive("a.txt", twice: true)
        assertFailure(lua, extract, .invalidData, contains: "twice")
        try archive("a.txt", claimedSize: 3 << 30)
        assertFailure(lua, extract, .unsupported, contains: "1 GB")
        try archive("a.txt", flags: 1)
        assertFailure(lua, extract, .unsupported, contains: "password")
        try archive("a.txt", checksum: 1)
        assertFailure(lua, extract, .invalidData, contains: "damaged")
        for size in [4, 6] {
            try archive("a.txt", claimedSize: size)
            assertFailure(lua, extract, .invalidData, contains: "damaged")
        }
        for text in ["", "not a zip archive, only some text"] {
            try write("made.zip", text)
            assertFailure(lua, "zip.list('made.zip')", .invalidData, contains: "not a zip archive")
        }
        assertFailure(lua, "zip.list('none.zip')", .notFound, contains: "none.zip")
        XCTAssertFalse(exists("out/a.txt"))
        XCTAssertFalse(exists("evil.txt"))
        XCTAssertEqual(leftovers(), [])

        try archive("./a.txt")
        XCTAssertEqual(try lua.execute("return zip.read({'made.zip', file = 'a.txt'})"), [.string("hello")])
        assertFailure(lua, "zip.read({'made.zip', file = 'b.txt'})", .notFound, contains: "b.txt")
    }

    /// Cut short anywhere, or with any byte changed, an archive may be
    /// refused but must not stop the app.
    func testBrokenBytes() throws {
        try write("a/b.txt", "some text, some text, some text")
        let url = folder.appendingPathComponent("a.zip")
        try LuaZipArchive.create(at: url, items: LuaZipArchive.items(in: folder.appendingPathComponent("a"), prefix: "a"))
        let whole = try Data(contentsOf: url)
        let broken = folder.appendingPathComponent("broken.zip")
        func open(_ data: Data) throws {
            try data.write(to: broken)
            guard let archive = try? LuaZipArchive(contentsOf: broken) else { return }
            for entry in archive.entries { _ = try? archive.data(of: entry) }
        }
        for count in 0..<whole.count { try open(whole.prefix(count)) }
        for index in whole.indices {
            for value: UInt8 in [0, 0x7F, 0xFF] {
                var data = whole
                data[index] = value
                try open(data)
            }
        }
    }

    /// Archives of another program, and reading ours with one.
    func testOtherPrograms() throws {
        // Made by Python's zipfile while streaming, which adds the sizes in
        // 64 bits after the file: zipfile.ZipFile(...).open("a.txt", "w", force_zip64=True)
        let made = Data(base64Encoded: Self.pythonArchive)!
        try made.write(to: folder.appendingPathComponent("python.zip"))
        XCTAssertEqual(try interpreter().execute("return zip.read({'python.zip', file = 'a.txt'}), zip.list('python.zip')[1].size"),
                       [.string("hello hello hello hello"), .integer(23)])
        #if os(Linux)
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/unzip") else { return }
        try write("a/b.txt", String(repeating: "text ", count: 50_000))
        try interpreter().execute("assert(zip.create({'a.zip', files = {'a'}}))")
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-tq", folder.appendingPathComponent("a.zip").path]
        try unzip.run()
        unzip.waitUntilExit()
        XCTAssertEqual(unzip.terminationStatus, 0)
        #endif
    }

    private static let pythonArchive = "UEsDBC0ACAAIAIIYIlwAAAAA//////////8FABQAYS50eHQBABAAAAAAAAAAAAAAAAAAAAAAAMtIzcnJV8hAJwFQSwcI41E9jQoAAAAAAAAAFwAAAAAAAABQSwECLQMtAAgACACCGCJc41E9jQoAAAAXAAAABQAAAAAAAAAAAAAAgAEAAAAAYS50eHRQSwUGAAAAAAEAAQAzAAAAWQAAAAAA"

    /// A script in a folder starts there, with every library.
    func testRelativePathsStartInTheScriptsFolder() throws {
        try write("game/images/a.txt", "game's")
        try write("images/a.txt", "main")
        let lua = try interpreter(startingIn: "game")
        XCTAssertEqual(try lua.execute("""
            files.write({"new.txt", data = "x"})
            local f = assert(io.open("images/a.txt"))
            local text = f:read("a")
            f:close()
            return files.read("images/a.txt"), text, files.read("../images/a.txt"), #files.list()
            """), [.string("game's"), .string("game's"), .string("main"), .integer(2)])
        XCTAssertTrue(exists("game/new.txt"))
        assertFailure(lua, "files.read('../../x')", .permissionDenied, contains: "outside")
    }
}
