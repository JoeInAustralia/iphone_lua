import Foundation
import XCTest
@testable import LuaRuntime

/// Finds what tests say is there.
private final class FakeReader: LuaPictureReader, @unchecked Sendable {
    private let lock = NSLock()
    private var _seen: [LuaSight: [LuaSeen]] = [:]
    private var _log: [String] = []

    var log: [String] { lock.withLock { _log } }

    func show(_ sight: LuaSight, _ seen: [LuaSeen]) { lock.withLock { _seen[sight] = seen } }

    func look(for sight: LuaSight, in picture: LuaPicture, options: LuaSightOptions) async throws -> [LuaSeen] {
        var source = "other"
        if case .file(let url) = picture { source = url.lastPathComponent }
        if case .data(let data) = picture { source = "\(data.count) bytes" }
        if source == "bad.jpg" { throw LuaServiceError("bad.jpg: not a picture") }
        return lock.withLock {
            _log.append(([sight.rawValue, source] + options.languages + (options.isFast ? ["fast"] : []))
                .joined(separator: " "))
            return _seen[sight] ?? []
        }
    }

    func names() async throws -> [String] { ["cat", "wine glass"] }
    func languages() async throws -> [String] { ["en-US", "fr-FR"] }
}

final class VisionLibraryTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("vision-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in ["a.jpg", "bad.jpg"] { try Data([1]).write(to: directory.appendingPathComponent(name)) }
    }

    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    private func make(_ reader: FakeReader?, _ camera: FakeCamera? = nil,
                      listens: Bool = true) throws -> (LuaInterpreter, LuaSensing) {
        let sensing = LuaSensing(motion: nil, microphone: nil, camera: camera, vision: reader)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(
            timeLimit: 20, fileAccess: [LuaFileAccess(directory)], sensing: sensing))
        if listens { sensing.onEvent = { event in try? lua.send(event) } }
        return (lua, sensing)
    }

    private func message(_ lua: LuaInterpreter, _ code: String) -> String {
        do {
            try lua.execute(code, chunkName: "main")
            return "no error"
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    /// Waits until the script says that something has happened.
    private func waitUntil(_ lua: LuaInterpreter, _ condition: String, line: UInt = #line) throws {
        let deadline = Date().addingTimeInterval(10)
        while try lua.execute("return \(condition)") != [.boolean(true)] {
            guard Date() < deadline else { return XCTFail("never: \(condition)", line: line) }
            Thread.sleep(forTimeInterval: 0.02)
        }
    }

    private func line(_ text: String, top: Double = 0.25, height: Double = 0.125) -> LuaSeen {
        LuaSeen(confidence: 0.5, box: LuaPictureBox(left: 0.25, top: top, width: 0.5, height: height), text: text)
    }

    func testReadingText() throws {
        let reader = FakeReader(), camera = FakeCamera()
        reader.show(.text, [line("Shabbat"), line("shalom", top: 0.5)])
        let (lua, sensing) = try make(reader, camera)
        XCTAssertEqual(try lua.execute("""
            local text, lines = vision.text("a.jpg", {languages = {"fr", "en"}, fast = true})
            local l = lines[2]
            return text, #lines, l.text, l.confidence, l.x, l.y, l.left, l.top, l.width, l.height
            """), [.string("Shabbat\nshalom"), .integer(2), .string("shalom"), .number(0.5), .number(0.5),
                   .number(0.5625), .number(0.25), .number(0.5), .number(0.5), .number(0.125)])
        XCTAssertFalse(camera.isOn)
        reader.show(.text, [])
        XCTAssertEqual(try lua.execute("local text, lines = vision.text() return text, #lines"),
                       [.string(""), .integer(0)])
        XCTAssertTrue(camera.log.contains("settled picture"))
        try lua.execute("vision.text{fast = true}")
        XCTAssertEqual(reader.log, ["text a.jpg fr en fast", "text 0 bytes", "text 0 bytes fast"])
        sensing.stop()
        XCTAssertFalse(camera.isOn)
    }

    func testWhatIsFound() throws {
        let reader = FakeReader()
        let (lua, _) = try make(reader)
        reader.show(.classify, [LuaSeen(confidence: 0.9, name: "cat"), LuaSeen(confidence: 0.2, name: "sofa")])
        XCTAssertEqual(try lua.execute("""
            local few, all = vision.classify("a.jpg"), vision.classify("a.jpg", {confidence = 0.1})
            return #few, few[1].name, few[1].x, #all
            """), [.integer(1), .string("cat"), .nil, .integer(2)])
        let box = LuaPictureBox(left: 0, top: 0, width: 0.5, height: 0.5)
        reader.show(.faces, [LuaSeen(confidence: 1, box: box, points: ["nose": LuaPicturePoint(x: 0.25, y: 0.5)],
                                     eyes: [LuaPicturePoint(x: 0.125, y: 0.25), LuaPicturePoint(x: 0.375, y: 0.25)],
                                     head: .init(roll: 1, yaw: -20, pitch: 3))])
        XCTAssertEqual(try lua.execute("""
            local f = vision.faces("a.jpg")[1]
            return f.nose.y, #f.eyes, f.eyes[2].x, f.yaw == -20, f.mouth
            """), [.number(0.5), .integer(2), .number(0.375), .boolean(true), .nil])
        reader.show(.hands, [LuaSeen(confidence: 1, box: box, points: ["index_tip": LuaPicturePoint(x: 0.25, y: 0)],
                                     side: "left", fingers: 2)])
        XCTAssertEqual(try lua.execute("""
            local h = vision.hands("a.jpg")[1]
            return h.side, h.fingers == 2, h.joints.index_tip.x, h.joints.wrist, #vision.bodies("a.jpg")
            """), [.string("left"), .boolean(true), .number(0.25), .nil, .integer(0)])
        XCTAssertEqual(try lua.execute("return vision.names()[2], vision.languages()[1]"),
                       [.string("wine glass"), .string("en-US")])
    }

    func testTriggers() throws {
        let reader = FakeReader(), camera = FakeCamera()
        let (lua, sensing) = try make(reader, camera)
        try lua.execute("""
            any, door, two, low = {}, 0, 0, 0
            a = vision.on("text", function(e) any[#any + 1] = e.text; last = e end)
            b = vision.on("text", function(e) door = door + 1; found = e end, {text = "OPEN  sesame", gap = 0.5})
            c = vision.on("hand", function(e) two = two + 1; hand = e end, {count = 2, side = "right"})
            d = vision.on("face", function() low = low + 1 end, {area = {y = 0.5}})
            """)
        XCTAssertTrue(sensing.isListening)
        XCTAssertTrue(camera.isOn)
        let small = LuaPictureBox(left: 0, top: 0, width: 0.25, height: 0.25)
        let large = LuaPictureBox(left: 0.5, top: 0, width: 0.5, height: 0.5)
        reader.show(.faces, [LuaSeen(confidence: 1, box: small)])
        reader.show(.hands, [LuaSeen(confidence: 1, box: small, side: "right"),
                             LuaSeen(confidence: 1, box: large, side: "right"),
                             LuaSeen(confidence: 1, box: large, side: "left")])
        reader.show(.text, [line("Password:"), line("Open Sésame!", top: 0.5)])
        try waitUntil(lua, "door == 1 and two == 1 and #any == 1")
        XCTAssertEqual(try lua.execute("""
            return any[1], last.top, last.height, found.text, found.count == 1, hand.count == 2, hand.x, last.time > 0
            """), [.string("Password:\nOpen Sésame!"), .number(0.25), .number(0.375), .string("Open Sésame!"),
                   .boolean(true), .boolean(true), .number(0.75), .boolean(true)])
        // While it stays in view it is not new; later it is.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(try lua.execute("return door, low"), [.integer(1), .integer(0)])
        reader.show(.text, [])
        Thread.sleep(forTimeInterval: 1.2)
        reader.show(.text, [line("open sesame")])
        try waitUntil(lua, "door == 2")
        try lua.execute("a:stop() b:stop() c:stop() d:stop()")
        XCTAssertFalse(sensing.isListening)
    }

    func testTriggerLibraryTakesThem() throws {
        let reader = FakeReader()
        let (lua, sensing) = try make(reader, FakeCamera())
        try lua.execute("""
            seen = {}
            trigger.on(function(e) seen[e.source] = e.name or e.text end)
            trigger.use("object", {name = "Wine_Glass"})
            trigger.use("text")
            trigger.use("animal", {name = "dog"})
            """)
        reader.show(.classify, [LuaSeen(confidence: 0.6, name: "wine glass")])
        reader.show(.animals, [LuaSeen(confidence: 0.9, box: LuaPictureBox(left: 0, top: 0, width: 1, height: 1),
                                       name: "cat")])
        reader.show(.text, [line("hello")])
        try waitUntil(lua, "seen.object == 'wine glass' and seen.text == 'hello'")
        XCTAssertEqual(try lua.execute("return seen.animal"), [.nil])
        sensing.stop()
        XCTAssertFalse(sensing.isListening)
    }

    func testWatching() throws {
        let reader = FakeReader(), camera = FakeCamera()
        reader.show(.text, [line("one"), line("two")])
        let (lua, sensing) = try make(reader, camera)
        try lua.execute("""
            looks = 0
            w = vision.watch("text", function(lines) looks = looks + 1; count = #lines; second = lines[2] end, {rate = 30})
            """)
        try waitUntil(lua, "looks > 3")
        XCTAssertEqual(try lua.execute("return count, second.text"), [.integer(2), .string("two")])
        reader.show(.text, [])
        try waitUntil(lua, "count == 0")
        sensing.stop()
        XCTAssertFalse(camera.isOn)
    }

    func testWaiting() throws {
        let reader = FakeReader()
        let (lua, _) = try make(reader, FakeCamera())
        reader.show(.bodies, [LuaSeen(confidence: 1, box: LuaPictureBox(left: 0, top: 0, width: 1, height: 1),
                                      points: ["nose": LuaPicturePoint(x: 0.5, y: 0.25)])])
        XCTAssertEqual(try lua.execute("""
            local body = vision.wait_for("body", 10)
            -- One that stays in view is returned once.
            return body.joints.nose.y, vision.wait_for("body", 0.6), vision.wait_for("hand", 0.3)
            """), [.number(0.25), .nil, .nil])
    }

    func testOutOfSight() throws {
        let (lua, _) = try make(FakeReader(), listens: false)
        XCTAssertEqual(try lua.execute("return #vision.faces('a.jpg')"), [.integer(0)])
        XCTAssertEqual(message(lua, "vision.on('face', print)"), "main:1: vision.on only works in a script on screen")
        XCTAssertEqual(message(lua, "vision.faces()"), "main:1: the camera is not available here; give a picture")
    }

    func testErrorsNameTheLineOfTheScript() throws {
        let camera = FakeCamera()
        let (lua, _) = try make(FakeReader(), camera)
        for (code, expected) in [
            "vision.text(5)": "bad argument #1 to 'text' (path or image expected, got number)",
            "vision.text('none.jpg')": "none.jpg: no such file",
            "x = vision.faces('bad.jpg')": "bad.jpg: not a picture",
            "vision.text('/etc/a.jpg')": "/etc/a.jpg: outside the permitted directories",
            "vision.text('a.jpg', {speed = 1})": "vision.text has no option 'speed'",
            "vision.text('a.jpg', {languages = {5}})":
                "option 'languages' must hold strings, such as \"fr\", not number",
            "vision.classify{confidence = 5}": "option 'confidence' must be from 0 to 1, not 5",
            "vision.on('smile', print)": "there is no vision trigger 'smile' (use text, object, face, animal, body, hand)",
            "vision.on('text')": "bad argument #2 to 'on' (function expected, got no value)",
            "vision.on('object', print)": "the trigger 'object' needs a name, as in {name = \"cup\"}",
            "vision.on('object', print, {name = 'unicorn'})":
                "there is no object 'unicorn'; vision.names lists those there are",
            "vision.on('hand', print, {fingers = 1.5})": "option 'fingers' must be a whole number, not 1.5",
            "vision.on('hand', print, {fingers = 6})": "option 'fingers' must be from 0 to 5, not 6",
            "vision.on('animal', print, {name = 'cow'})": "there is no animal 'cow' (use cat, dog)",
            "vision.on('face', print, {area = {x = 2}})": "'x' of the area must be from 0 to 1, not 2",
            "vision.wait_for('text', 'long')": "bad argument #2 to 'wait_for' (number expected, got string)",
            "vision.watch('birds', print)":
                "there is no way to look: 'birds' (use text, classify, faces, animals, bodies, hands)",
            "vision.watch('text', print, {rate = 100})": "the rate must be from 0.1 to 30, not 100",
            "vision.watch('classify', print, {confidence = 2})": "option 'confidence' must be from 0 to 1, not 2",
            "trigger.use('hand', {fingers = 9})": "option 'fingers' must be from 0 to 5, not 9",
        ] {
            XCTAssertEqual(message(lua, "\n" + code), "main:2: " + expected, code)
        }
        camera.isAllowed = false
        XCTAssertTrue(message(lua, "vision.on('text', print)").hasPrefix("main:1: this app may not use the camera"))
        XCTAssertEqual(message(try LuaInterpreter(), "vision.text()"), "main:1: vision is not available here")
        let (blind, _) = try make(nil)
        XCTAssertEqual(message(blind, "vision.text('a.jpg')"), "main:1: vision is not available here")
    }

    /// The example scripts start without an error.
    func testExamplesAreValid() throws {
        let examples = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples")
        let (lua, _) = try make(FakeReader(), FakeCamera())
        for name in ["rock-paper-scissors", "look-around"] {
            let code = try String(contentsOf: examples.appendingPathComponent("\(name).lua"), encoding: .utf8)
            // There is no interface to show it on here.
            XCTAssertTrue(message(lua, "ui.show = print\n" + code) == "no error", name)
        }
    }
}

final class SightTests: XCTestCase {
    func testComingIntoView() {
        var tracker = SightTracker(gap: 2.5)
        let views: [(Double, Bool)] = [(0, false), (1, true), (2, true), (3, false), (4, true), (5, false), (8, true),
                                       (20, true)]
        XCTAssertEqual(views.filter { tracker.update($0.1, at: $0.0) }.map(\.0), [1, 8])
    }

    /// A hand with its wrist at the bottom, and its fingers up or bent.
    private func hand(_ up: Set<String>, turned: Bool = false) -> [String: LuaPicturePoint] {
        var joints = ["wrist": LuaPicturePoint(x: 0.5, y: 0.9)]
        for (i, finger) in ["index", "middle", "ring", "little"].enumerated() {
            let x = 0.4 + 0.07 * Double(i), tip = up.contains(finger) ? 0.2 : 0.62
            joints["\(finger)_base"] = LuaPicturePoint(x: x, y: 0.6)
            joints["\(finger)_lower"] = LuaPicturePoint(x: x, y: 0.45)
            joints["\(finger)_tip"] = LuaPicturePoint(x: x, y: tip)
        }
        joints["thumb_upper"] = LuaPicturePoint(x: 0.33, y: 0.65)
        joints["thumb_tip"] = LuaPicturePoint(x: up.contains("thumb") ? 0.22 : 0.45, y: 0.6)
        return turned ? joints.mapValues { LuaPicturePoint(x: 1 - $0.y, y: $0.x) } : joints
    }

    func testCountingFingers() {
        for turned in [false, true] {
            for fingers in [[], ["index", "middle"], ["thumb"], ["index", "middle", "ring", "little"], LuaHand.fingers] {
                XCTAssertEqual(LuaHand.stretchedFingers(hand(Set(fingers), turned: turned), aspect: 1), fingers.count)
            }
        }
        XCTAssertNil(LuaHand.stretchedFingers(["wrist": LuaPicturePoint(x: 0, y: 0)], aspect: 1))
        XCTAssertNil(LuaHand.stretchedFingers([:], aspect: 1))
    }
}

#if canImport(Vision)
/// What Apple's Vision framework makes of real pictures.
final class SystemVisionTests: XCTestCase {
    private func run(_ code: String, reader: (any LuaPictureReader)? = LuaSystemVision.reader) throws -> [LuaValue] {
        let pictures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Pictures")
        let directory = FileManager.default.temporaryDirectory
        let sensing = LuaSensing(motion: nil, microphone: nil, vision: reader)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(
            timeLimit: 120, fileAccess: [LuaFileAccess(pictures, writable: false), LuaFileAccess(directory)],
            sensing: sensing), output: { _, text in print(text, terminator: "") })
        return try lua.execute(code)
    }

    func testText() throws {
        XCTAssertEqual(try run("""
            local picture = graphics.new_image(600, 300)
            picture:draw(function()
              graphics.clear("white")
              graphics.set_font(48)
              graphics.text("Hello from Lua", 40, 30, "black")
              graphics.text("Platform 42", 40, 200, "black")
            end)
            local text, lines = vision.text(picture)
            print(text)
            local quick = vision.text(picture, {fast = true, languages = {"en"}})
            return text, #lines, lines[1].y < 0.4, lines[2].y > 0.6, lines[1].left < 0.15, quick:find("42") ~= nil
            """), [.string("Hello from Lua\nPlatform 42"), .integer(2), .boolean(true), .boolean(true),
                   .boolean(true), .boolean(true)])
    }

    /// iOS 27 gets an older way to read, which must do as well.
    func testTextAsOnNewerSystems() throws {
        XCTAssertEqual(try run("""
            local picture = graphics.new_image(600, 300)
            local function write(first, second)
              picture:draw(function()
                graphics.clear("white")
                graphics.set_font(48)
                graphics.text(first, 40, 30, "black")
                graphics.text(second, 40, 200, "black")
              end)
            end
            write("Hello from Lua", "Platform 42")
            local text, lines = vision.text(picture)
            print(text)
            write("Straße nach Köln", "Gleis 7")
            local german = vision.text(picture, {languages = {"de"}})
            print(german)
            write("", "")
            return text, #lines, german, vision.text(picture)
            """, reader: LuaSystemVision.readerForNewerSystems),
                       [.string("Hello from Lua\nPlatform 42"), .integer(2),
                        .string("Straße nach Köln\nGleis 7"), .string("")])
    }

    func testFace() throws {
        XCTAssertEqual(try run("""
            local faces = vision.faces("astronaut.jpg")
            local f = faces[1]
            print(f.x, f.y, f.width, f.yaw, f.pitch, f.roll, f.nose.x, f.mouth.y)
            return #faces, math.abs(f.x - 0.44) < 0.05, math.abs(f.y - 0.24) < 0.08, #f.eyes,
              f.eyes[1].x < f.eyes[2].x, f.eyes[1].y < f.nose.y, f.nose.y < f.mouth.y
            """), [.integer(1), .boolean(true), .boolean(true), .integer(2), .boolean(true), .boolean(true),
                   .boolean(true)])
    }

    func testCat() throws {
        XCTAssertEqual(try run("""
            local animals = vision.animals("chelsea.jpg")
            return #animals, animals[1] and animals[1].name, #vision.names() > 1000, #vision.faces("chelsea.jpg")
            """), [.integer(1), .string("cat"), .boolean(true), .integer(0)])
    }

    #if os(macOS)
    // Vision in the iOS Simulator finds no hands, refuses to look for bodies
    // and names things wrongly, whichever chip it is told to use.

    func testClassifying() throws {
        XCTAssertEqual(try run("""
            local names = {}
            for _, thing in ipairs(vision.classify("chelsea.jpg")) do
              print(thing.name, thing.confidence)
              names[thing.name] = true
            end
            return names.cat
            """), [.boolean(true)])
    }

    func testBody() throws {
        XCTAssertEqual(try run("""
            local j = vision.bodies("astronaut.jpg")[1].joints
            for name, at in pairs(j) do print(name, at.x, at.y) end
            return j.left_shoulder.x > j.right_shoulder.x, j.nose.y < j.neck.y
            """), [.boolean(true), .boolean(true)])
    }

    func testHands() throws {
        XCTAssertEqual(try run("""
            local counts = {}
            for i, name in ipairs{"fist", "pointing_up", "victory", "thumb_up"} do
              local hand = vision.hands(name .. ".jpg")[1]
              counts[i] = hand and hand.fingers or "none"
              print(name, counts[i], hand and hand.side)
            end
            return table.concat(counts, " ")
            """), [.string("0 1 2 1")])
    }
    #endif

    func testLanguages() throws {
        XCTAssertEqual(try run("""
            local all = table.concat(vision.languages(), " ")
            print(all)
            local ok, message = pcall(vision.text, "chelsea.jpg", {languages = {"tlh"}})
            return all:find("en-US", 1, true) ~= nil, ok, message
            """), [.boolean(true), .boolean(false),
                   .string("the language 'tlh' cannot be read; vision.languages lists those that can")])
    }
}
#endif
