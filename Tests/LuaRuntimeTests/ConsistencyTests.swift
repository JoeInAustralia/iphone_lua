import CLua
import XCTest
@testable import LuaRuntime

/// What holds in every library: how they fail, and the names that they had.
final class ConsistencyTests: XCTestCase {
    private final class Console: @unchecked Sendable {
        private let lock = NSLock()
        private var _text = ""
        var text: String { lock.withLock { _text } }
        func add(_ more: String) { lock.withLock { _text += more } }
    }

    private func root() -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    func testCodesAreTheSameEverywhere() throws {
        var codes: [String] = []
        while let code = luart_failure_code(Int32(codes.count)) { codes.append(String(cString: code)) }
        XCTAssertEqual(codes.sorted(), LuaFailureCode.allCases.map(\.rawValue).sorted())

        // The libraries in Lua write theirs out.
        let folder = root().appendingPathComponent("Sources/CLua/libs")
        let pattern = try NSRegularExpression(pattern: #"fail\((?:[^\n]*,\n?\s*)"([a-z_]+)"\)"#)
        var found = 0
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        where file.pathExtension == "lua" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let code = String(text[Range(match.range(at: 1), in: text)!])
                XCTAssertTrue(codes.contains(code), "\(file.lastPathComponent): \(code)")
                found += 1
            }
        }
        XCTAssertGreaterThanOrEqual(found, 5)
    }

    /// A script that does not look at a failure hears of it, and goes on.
    func testFailuresThatNobodyLooksAt() throws {
        let console = Console()
        // iOS asks the user before it gives a script the real clipboard.
        let lua = try LuaInterpreter(configuration: LuaConfiguration(clipboard: nil), output: { _, text in console.add(text) })
        try lua.execute("""
            local _ = clipboard.get()
            clipboard.get()
            for i = 1, 3 do files.read("x") end
            print("still here")
            """, chunkName: "main")
        XCTAssertEqual(console.text, """
            main:2: the clipboard is not available (the script goes on)
            main:3: x: file access is not available (no permitted directories) (the script goes on)
            still here

            """)
        XCTAssertThrowsError(try lua.execute("assert(clipboard.get())", chunkName: "main")) {
            XCTAssertTrue(($0 as? LuaError)?.message.contains("the clipboard is not available") == true, "\($0)")
        }
    }

    func testOldNamesShowTheNewOnes() throws {
        let lua = try LuaInterpreter()
        for (old, new) in ["date.diff": "date.difference", "crypto.base64encode": "crypto.base64_encode",
                           "bonjour.find": "bonjour.services", "haptics.available": "haptics.is_available",
                           "graphics.set_colour": "graphics.set_color", "ui.textfield": "ui.text_field",
                           "app.context": "app.event().source", "widgets.action": "app.event().button",
                           "notifications.action": "app.event(), whose source is \"notification\"",
                           "timers.action": "app.event(), whose source is \"timer\""] {
            XCTAssertEqual(try outcomeOrError(lua, "\(old)()"), "main:1: \(old) is now \(new)")
        }
        XCTAssertEqual(try lua.execute("return date.nonsense"), [.nil])
        for name in try lua.execute("local t = {} for k in pairs(date) do t[#t + 1] = k end return table.concat(t, ' ')") {
            XCTAssertFalse(name.description.contains("diff "), "old names are not listed")
        }
    }

    private func outcomeOrError(_ lua: LuaInterpreter, _ code: String) throws -> String {
        do { return try outcome(lua, code) } catch let error as LuaError { return error.message }
    }

    func testElapsed() throws {
        let sensing = LuaSensing(motion: FakeMotion(), microphone: nil, started: ProcessInfo.processInfo.systemUptime - 100)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(sensing: sensing))
        guard case .number(let elapsed) = try lua.execute("return app.elapsed()")[0] else { return XCTFail("not a number") }
        XCTAssertEqual(elapsed, 100, accuracy: 5)
        XCTAssertEqual(try LuaInterpreter().execute("local a = app.elapsed() return a >= 0 and a < 5 and app.elapsed() >= a"),
                       [.boolean(true)])
    }

    /// The moment in readings is the same on both clocks.
    func testTimesOfReadings() throws {
        let started = ProcessInfo.processInfo.systemUptime
        let source = FakeSurroundings()
        source.first = [.pressure: .pressure(1000)]
        let sensing = LuaSensing(motion: nil, microphone: nil, surroundings: source, started: started)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(sensing: sensing))
        XCTAssertEqual(try lua.execute("""
            local r = sensors.read("pressure")
            return r.time, math.abs((date.now() - r.timestamp) - (app.elapsed() - r.elapsed)) < 0.05,
              math.abs(r.timestamp - date.now()) < 2
            """), [.nil, .boolean(true), .boolean(true)])
    }
}

/// `sound` and `camera` record alike.
final class RecordingTests: XCTestCase {
    private var directory: URL!
    private var recordings: LuaRecordings!
    private var growing: URL { directory.appendingPathComponent("growing") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("recordings-\(UUID().uuidString)")
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: scripts, withIntermediateDirectories: true)
        recordings = LuaRecordings(folder: growing, root: scripts)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    private var scripts: URL { directory.appendingPathComponent("scripts") }

    private func make(_ microphone: FakeMicrophone = FakeMicrophone(),
                      _ camera: FakeCamera? = nil) throws -> (LuaInterpreter, LuaSensing) {
        let sensing = LuaSensing(
            motion: nil, microphone: microphone,
            camera: camera, recordings: recordings, started: 0)
        return (try LuaInterpreter(configuration: LuaConfiguration(fileAccess: [LuaFileAccess(scripts)], sensing: sensing)), sensing)
    }

    private func text(_ name: String) -> String? {
        (try? Data(contentsOf: scripts.appendingPathComponent(name))).map { String(decoding: $0, as: UTF8.self) }
    }

    private func leftOver() -> Int { ((try? FileManager.default.contentsOfDirectory(atPath: growing.path)) ?? []).count }

    func testNames() throws {
        for library in ["sound", "camera"] {
            let (lua, _) = try make(FakeMicrophone(), FakeCamera())
            let result = try lua.execute("""
                local lib = \(library)
                assert(lib.recording() == nil and lib.stop_recording() == nil)
                local first = lib.start_recording()
                assert(not files.exists(first), "only when it is complete")
                local again, reason, code = lib.start_recording()
                assert(again == nil and code == "busy", reason)
                assert(lib.recording().path == first)
                assert(lib.stop_recording() == first and files.exists(first))
                assert(lib.recording() == nil and lib.stop_recording() == nil)
                local second = lib.start_recording()
                assert(second ~= first)
                assert(lib.stop_recording() == second)
                local _, there, exists = lib.start_recording(first)
                assert(exists == "already_exists", exists)
                assert(lib.recording() == nil)
                assert(lib.start_recording({first, overwrite = true}) == first)
                assert(assert(lib.stop_recording()) == first)
                assert(select(3, lib.record({first, seconds = 0.5})) == "already_exists")
                return #files.list(".")
                """)
            XCTAssertEqual(result, [.integer(library == "sound" ? 2 : 4)], library)
        }
        XCTAssertEqual(leftOver(), 0)
    }

    func testAFileThatAppearsMeanwhileIsKept() throws {
        let (lua, _) = try make()
        XCTAssertEqual(try lua.execute("""
            sound.start_recording("a.wav")
            files.write({"a.wav", data = "mine"})
            return sound.stop_recording(), files.read("a.wav"), files.read("a 2.wav")
            """), [.string("a 2.wav"), .string("mine"), .string("all")])
    }

    /// A call comes: what there is stays, and `stop_recording` tells where.
    func testLosingTheMicrophone() throws {
        let microphone = FakeMicrophone()
        let (lua, _) = try make(microphone)
        try lua.execute("sound.start_recording('a.m4a')")
        microphone.loseMicrophone()
        XCTAssertEqual(text("a.m4a"), "until then")
        XCTAssertEqual(try lua.execute("return sound.recording(), sound.stop_recording(), sound.stop_recording()"),
                       [.nil, .string("a.m4a"), .nil])

        let camera = FakeCamera()
        let (other, _) = try make(microphone, camera)
        try other.execute("camera.start_recording('a.mov')")
        camera.endRecording()
        XCTAssertEqual(text("a.mov"), "video")
        XCTAssertEqual(try other.execute("return camera.recording(), camera.stop_recording(), camera.stop_recording()"),
                       [.nil, .string("a.mov"), .nil])
    }

    /// The end of a script, however it comes, ends its recordings.
    func testTheEndOfTheScript() throws {
        let (lua, sensing) = try make(FakeMicrophone(), FakeCamera())
        XCTAssertThrowsError(try lua.execute("sound.start_recording('a.wav') camera.start_recording('b.mov') error('oops')"))
        sensing.stop()
        XCTAssertEqual(text("a.wav"), "all")
        let deadline = Date().addingTimeInterval(5)
        while text("b.mov") == nil, Date() < deadline { usleep(10_000) }
        XCTAssertEqual(text("b.mov"), "video")
        XCTAssertEqual(leftOver(), 0)
    }

    // MARK: After the app has ended

    /// A recording that the app left behind, as if by an earlier launch.
    private func leave(_ name: String, overwrites: Bool = false, _ fill: (LuaRecordings.Draft) throws -> Void) throws {
        let draft = try recordings.begin(scripts.appendingPathComponent(name), overwrites: overwrites)
        try fill(draft)
        recordings.release(draft)
    }

    private func recover(from root: URL? = nil, plays: Bool = true) async -> [String] {
        let recordings = LuaRecordings(folder: growing, root: root ?? scripts)
        return await recordings.recover(convert: { from, to in
            try (Data("converted ".utf8) + Data(contentsOf: from).suffix(4)).write(to: to)
        }, isPlayable: { _ in plays }).map(\.lastPathComponent).sorted()
    }

    func testRecovery() async throws {
        try leave("video.mov") { try Data("fragments".utf8).write(to: $0.file) }
        try leave("sound.m4a") {
            try Data("broken".utf8).write(to: $0.file)
            // Without its end.
            let wav = try LuaWaveWriter($0.folder.appendingPathComponent(LuaRecordings.safetyCopy), sampleRate: 8000, channels: 1)
            try wav.append([1, -1])
        }
        try leave("empty.mov") { _ in }
        try leave("silent.wav") { _ = try LuaWaveWriter($0.file, sampleRate: 8000, channels: 1) }
        try Data("mine".utf8).write(to: scripts.appendingPathComponent("video.mov"))
        // One that still runs.
        let current = try recordings.begin(scripts.appendingPathComponent("now.wav"))

        let first = await recover(plays: false)
        XCTAssertEqual(first, [], "nothing is given up")
        // iOS moves the app's folders with an update.
        let moved = directory.appendingPathComponent("moved")
        try FileManager.default.moveItem(at: scripts, to: moved)
        let saved = await recover(from: moved)
        XCTAssertEqual(saved, ["sound.m4a", "video 2.mov"])
        XCTAssertEqual(try Data(contentsOf: moved.appendingPathComponent("sound.m4a")), Data("converted ".utf8) + Data([0xFF, 0x7F, 0x01, 0x80]))
        XCTAssertEqual(try Data(contentsOf: moved.appendingPathComponent("video.mov")), Data("mine".utf8))
        XCTAssertEqual(leftOver(), 1)
        recordings.discard(current)
        let again = await recover(from: moved)
        XCTAssertEqual(again, [])
    }

    func testRepairingAWAVFile() throws {
        let url = directory.appendingPathComponent("a.wav")
        let writer = try LuaWaveWriter(url, sampleRate: 44_100, channels: 2)
        try writer.append([0, 0.5, -0.5, 2])
        // The app ended in the middle of a sample.
        var data = try Data(contentsOf: url)
        XCTAssertEqual(data.count, 52)
        data.append(contentsOf: [1, 2, 3])
        try data.write(to: url)
        XCTAssertTrue(try LuaWaveWriter.repair(url))
        data = try Data(contentsOf: url)
        XCTAssertEqual(data.count, 52)
        XCTAssertEqual([UInt8](data[4..<8]), [44, 0, 0, 0])
        XCTAssertEqual([UInt8](data[40..<44]), [8, 0, 0, 0])
        XCTAssertEqual([UInt8](data[44...]), [0, 0, 0, 0x40, 0, 0xC0, 0xFF, 0x7F])
    }
}
