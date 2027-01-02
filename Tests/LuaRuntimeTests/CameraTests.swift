import Foundation
import XCTest
@testable import LuaRuntime

/// A camera that sees what tests give it.
final class FakeCamera: LuaCameraSource, @unchecked Sendable {
    private var _onEnd: (@Sendable (Error?) -> Void)?
    private let lock = NSLock()
    private var handler: (@Sendable (LuaCameraFrame) -> Void)?
    private var timer: DispatchSourceTimer?
    private var _log: [String] = []
    private var _settings = LuaCameraSettings()
    var isAllowed = true
    /// Makes the picture for a time since the start, faster than real time.
    var scene: (@Sendable (TimeInterval) -> LuaCameraFrame)?

    var log: [String] { lock.withLock { _log } }
    var settings: LuaCameraSettings { lock.withLock { _settings } }
    var isOn: Bool { lock.withLock { handler != nil } }
    private func note(_ text: String) { lock.withLock { _log.append(text) } }

    func authorize() async -> Bool { isAllowed }

    func use(_ settings: LuaCameraSettings) throws {
        if settings.zoom > 10 { throw LuaServiceError("the zoom must be from 0.5 to 10", .unsupported) }
        lock.withLock { _settings = settings }
    }

    func start(handler: @escaping @Sendable (LuaCameraFrame) -> Void) throws {
        note("on")
        lock.withLock {
            self.handler = handler
            guard let scene else { return }
            let timer = DispatchSource.makeTimerSource()
            var count = 0.0
            timer.schedule(deadline: .now(), repeating: .milliseconds(5))
            timer.setEventHandler {
                handler(scene(count / 10))
                count += 1
            }
            timer.resume()
            self.timer = timer
        }
    }

    func stop() {
        note("off")
        endRecording()
        lock.withLock {
            timer?.cancel()
            timer = nil
            handler = nil
        }
    }

    func nextPicture(settled: Bool) async throws -> LuaPicture {
        guard isOn else { throw LuaServiceError("the camera is off") }
        note(settled ? "settled picture" : "picture")
        return .data(Data())
    }

    func takePhoto(to url: URL) async throws {
        note("photo \(url.lastPathComponent)")
        try Data([1]).write(to: url)
    }

    func startRecording(to url: URL, withSound: Bool, onEnd: @escaping @Sendable (Error?) -> Void) async throws {
        note("record .\(url.pathExtension) \(withSound)")
        try Data("video".utf8).write(to: url)
        lock.withLock { _onEnd = onEnd }
    }

    func stopRecording() async throws {
        note("recorded")
        lock.withLock { _onEnd = nil }
    }

    /// The recording ends without being asked to.
    func endRecording(_ error: Error? = nil) {
        let onEnd = lock.withLock {
            defer { _onEnd = nil }
            return _onEnd
        }
        onEnd?(error)
    }

    func saveToPhotos(_ url: URL) async throws { note("saved \(url.lastPathComponent)") }

    /// What `camera.depth` sees.
    var depth: LuaDepthMap?

    func measureDepth(_ position: LuaCameraSettings.Position, frames: Int) async throws -> LuaDepthMap {
        note("depth \(position.rawValue) \(frames)")
        guard let depth else { throw LuaServiceError("this iPhone has no LiDAR scanner", .unsupported) }
        return depth
    }

    /// Photos by name.
    var photos: [String: LuaPhotoLight] = [:]

    func readPhoto(_ url: URL, area: LuaPictureBox, size: Int) throws -> LuaPhotoLight {
        note("read \(size) \(area.left)")
        guard let photo = photos[url.lastPathComponent] else {
            throw LuaServiceError("not a picture that can be read", .invalidData)
        }
        return photo
    }

    func show(_ frame: LuaCameraFrame) { lock.withLock { handler }?(frame) }
}

/// Made-up pictures: 48 by 64 cells with a pattern and a little noise.
enum Scene {
    static func frame(_ time: TimeInterval, light: Int = 0, codes: [String] = [],
                      object: (x: Int, y: Int, size: Int)? = nil) -> LuaCameraFrame {
        var state = UInt64(time * 1000) &+ 7
        var cells = [UInt8]()
        for y in 0..<64 {
            for x in 0..<48 {
                state = state &* 6364136223846793005 &+ 1442695040888963407
                var value = 90 + (x * 3 + y * 2) % 40 + Int(state >> 40) % 4 + light
                if let object, x >= object.x, x < object.x + object.size, y >= object.y, y < object.y + object.size {
                    value = 230
                }
                cells.append(UInt8(min(max(value, 0), 255)))
            }
        }
        return LuaCameraFrame(time: time, width: 48, height: 64, brightness: cells,
                              barcodes: codes.map { LuaBarcode(text: $0, kind: "qr", x: 0.5, y: 0.25) })
    }
}

final class CameraDetectorTests: XCTestCase {
    private func movements(_ seconds: Double, sensitivity: Double = 0.5, area: LuaCameraArea = .all,
                           _ scene: (Double) -> LuaCameraFrame) -> [(time: Double, MovementDetector.Movement)] {
        var detector = MovementDetector(sensitivity: sensitivity, area: area)
        return stride(from: 0, to: seconds, by: 0.1).compactMap { t in detector.process(scene(t)).map { (t, $0) } }
    }

    /// Crosses the picture from left to right between two times.
    private func passing(_ t: Double, from start: Double, to end: Double, size: Int = 12) -> (Int, Int, Int)? {
        guard t >= start, t < end else { return nil }
        return (Int((t - start) / (end - start) * 48), 20, size)
    }

    func testSomethingPassingIsOneMovement() throws {
        let found = movements(12) { Scene.frame($0, object: self.passing($0, from: 2, to: 5)) }
        XCTAssertEqual(found.count, 1)
        let first = try XCTUnwrap(found.first)
        XCTAssertEqual(first.time, 2.1, accuracy: 0.15)
        XCTAssertEqual(first.1.x, 0.14, accuracy: 0.06)
        XCTAssertEqual(first.1.y, 26 / 64.0, accuracy: 0.02)
        XCTAssertEqual(first.1.amount, 144 / 3072.0, accuracy: 0.01)
    }

    func testMovingAgainAfterAPauseIsAnother() {
        let found = movements(15) {
            Scene.frame($0, object: self.passing($0, from: 2, to: 4) ?? self.passing($0, from: 10, to: 12))
        }
        XCTAssertEqual(found.count, 2)
    }

    func testAStillSceneAndSlowLight() {
        XCTAssertTrue(movements(20, sensitivity: 1) { Scene.frame($0) }.isEmpty)
        // Clouds, and the camera's exposure adapting.
        XCTAssertTrue(movements(20) { Scene.frame($0, light: Int(20 * sin($0))) }.isEmpty)
        XCTAssertTrue(movements(10) { Scene.frame($0, light: $0 > 5 ? 20 : 0) }.isEmpty)
    }

    func testSensitivity() {
        let small: (Double) -> LuaCameraFrame = { Scene.frame($0, object: self.passing($0, from: 2, to: 5, size: 4)) }
        XCTAssertEqual(movements(8, small).count, 0)
        XCTAssertEqual(movements(8, sensitivity: 0.9, small).count, 1)
        XCTAssertEqual(movements(8, sensitivity: 0) { Scene.frame($0, object: self.passing($0, from: 2, to: 5)) }.count, 0)
        XCTAssertEqual(movements(8, sensitivity: 0) {
            Scene.frame($0, object: self.passing($0, from: 2, to: 5, size: 40))
        }.count, 1)
    }

    func testOnlyTheAreaCounts() {
        let scene: (Double) -> LuaCameraFrame = { Scene.frame($0, object: self.passing($0, from: 2, to: 5)) }
        XCTAssertEqual(movements(8, area: LuaCameraArea(x: 0, y: 0.6, width: 1, height: 0.4), scene).count, 0)
        XCTAssertEqual(movements(8, area: LuaCameraArea(x: 0.5, y: 0.3, width: 0.1, height: 0.1), scene).count, 1)
        // Beyond the edges, and thinner than a cell.
        XCTAssertEqual(movements(8, area: LuaCameraArea(x: 1, y: 1, width: 0.001, height: 1), scene).count, 0)
    }

    func testSkippingTheFlash() {
        var detector = MovementDetector(sensitivity: 0.5)
        var found = 0
        for i in 0..<60 {
            if i == 30 { detector.skip(0.5) }
            let frame = Scene.frame(Double(i) / 10, light: (30..<34).contains(i) ? 120 : 0)
            if detector.process(frame) != nil { found += 1 }
        }
        XCTAssertEqual(found, 0)
    }

    func testBarcodesAreReportedOnceWhileInView() {
        var tracker = BarcodeTracker(gap: 2)
        var reported: [Double] = []
        for i in 0..<120 {
            let t = Double(i) / 10
            // In view, with a gap too short to count, then gone and back.
            let isVisible = t < 3 || t > 4 && t < 5 || t > 9
            let frame = Scene.frame(t, codes: isVisible ? ["A"] : [])
            tracker.update(frame)
            for code in frame.barcodes where tracker.take(code) { reported.append(t) }
        }
        XCTAssertEqual(reported.count, 2)
        XCTAssertEqual(reported.last ?? 0, 9.1, accuracy: 0.05)
    }

    private func light(_ time: Double, value: UInt8, shutter: Double = 1 / 60, iso: Double = 100,
                       isSettled: Bool = true) -> LuaCameraFrame {
        LuaCameraFrame(time: time, width: 4, height: 4, brightness: [UInt8](repeating: value, count: 16),
                       exposure: LuaCameraExposure(aperture: 2, shutter: shutter, iso: iso), isSettled: isSettled)
    }

    func testBrightness() throws {
        func lux(_ frame: LuaCameraFrame, _ area: LuaCameraArea = .all) -> Double? {
            BrightnessMeter.lux(of: frame, in: area)
        }
        // 118 is medium gray. At f/2, 1/60 s and ISO 100 that takes 600 lux.
        XCTAssertEqual(try XCTUnwrap(lux(light(0, value: 118))), 600, accuracy: 10)
        // The same light, whatever the camera makes of it.
        XCTAssertEqual(try XCTUnwrap(lux(light(0, value: 118, shutter: 1 / 30, iso: 50))), 600, accuracy: 10)
        // Twice as long makes 18% gray 36%.
        XCTAssertEqual(try XCTUnwrap(lux(light(0, value: 162, shutter: 1 / 30))), 600, accuracy: 10)
        XCTAssertEqual(lux(light(0, value: 0)), 0)
        XCTAssertNil(lux(light(0, value: 118, isSettled: false)))
        XCTAssertNil(lux(light(0, value: 118, shutter: 0)))
        XCTAssertNil(lux(Scene.frame(0)), "no exposure known")
        // A part of the picture, also of one that was turned.
        var frame = light(0, value: 0)
        for i in 0..<4 { frame.brightness[i] = 118 }
        XCTAssertEqual(try XCTUnwrap(lux(frame, LuaCameraArea(x: 0, y: 0, width: 1, height: 0.25))), 600, accuracy: 10)
        XCTAssertEqual(lux(frame, LuaCameraArea(x: 0, y: 0.5, width: 1, height: 0.5)), 0)
        XCTAssertEqual(try XCTUnwrap(lux(frame.rotated(by: 90), LuaCameraArea(x: 0.75, y: 0, width: 0.25, height: 1))),
                       600, accuracy: 10)
        XCTAssertEqual([123_456, 1234.5, 99.96, 0.01234, 0].map(BrightnessMeter.rounded), [123_000, 1230, 100, 0.0123, 0])
    }

    func testReadingsAreAverages() {
        var meter = BrightnessMeter(interval: 0.5)
        var readings: [Double] = []
        for i in 0...20 {
            // A lamp that flickers between black and medium gray.
            if let lux = meter.process(light(Double(i) / 10, value: i % 2 == 0 ? 118 : 0)) { readings.append(lux) }
        }
        XCTAssertEqual(readings.count, 4)
        for reading in readings { XCTAssertEqual(reading, 300, accuracy: 70) }
    }

    func testGettingBrightAndDark() {
        func changes(_ change: LightDetector.Change, level: Double, _ lux: (Double) -> Double) -> [Double] {
            var detector = LightDetector(change, level: level)
            return stride(from: 0, to: 20, by: 0.1).filter { t in
                // Medium gray at f/2 and ISO 100, by the shutter.
                detector.process(light(t, value: 118, shutter: 10 / lux(t))) != nil
            }
        }
        let lamp: (Double) -> Double = { $0 > 5 && $0 < 10 || $0 > 15 ? 200 : 5 }
        for (found, expected) in [(changes(.bright, level: 100, lamp), [5.4, 15.4]),
                                  (changes(.dark, level: 10, lamp), [0.3, 10.3])] {
            XCTAssertEqual(found.count, 2)
            for (a, b) in zip(found, expected) { XCTAssertEqual(a, b, accuracy: 0.15) }
        }
        // Light around the level counts once, and a flash does not.
        XCTAssertEqual(changes(.bright, level: 100) { 100 + 10 * sin($0 * 3) }.count, 1)
        XCTAssertEqual(changes(.bright, level: 100) { $0 > 5 && $0 < 5.2 ? 500 : 50 }.count, 0)
    }

    func testTurningTheGrid() {
        let frame = LuaCameraFrame(time: 0, width: 3, height: 2, brightness: [1, 2, 3, 4, 5, 6],
                                   barcodes: [LuaBarcode(text: "a", kind: "qr", x: 0.25, y: 0.125)])
        let turned = frame.rotated(by: 90)
        XCTAssertEqual([turned.width, turned.height], [2, 3])
        XCTAssertEqual(turned.brightness, [4, 1, 5, 2, 6, 3])
        XCTAssertEqual(turned.barcodes, [LuaBarcode(text: "a", kind: "qr", x: 0.875, y: 0.25)])
        XCTAssertEqual(frame.rotated(by: 180).brightness, [6, 5, 4, 3, 2, 1])
        XCTAssertEqual(frame.rotated(by: 360), frame)
        XCTAssertEqual(turned.rotated(by: -90), frame)
    }
}

final class CameraLibraryTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("camera-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func make(_ camera: FakeCamera, _ microphone: FakeMicrophone? = FakeMicrophone(),
                      timeLimit: TimeInterval = 20) throws -> (LuaInterpreter, LuaSensing) {
        let sensing = LuaSensing(motion: nil, microphone: microphone, camera: camera, started: 0)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(
            timeLimit: timeLimit, fileAccess: [LuaFileAccess(directory)], sensing: sensing))
        return (lua, sensing)
    }

    private func message(_ lua: LuaInterpreter, _ code: String) -> String {
        do {
            return try outcome(lua, code)
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    func testPhotos() throws {
        let camera = FakeCamera()
        let (lua, sensing) = try make(camera)
        let result = try lua.execute("""
            local a, b = camera.take_photo(), camera.take_photo()
            local start = date.now()
            local c = camera.take_photo({"group.jpg", delay = 0.3})
            assert(date.now() - start > 0.28)
            assert(files.exists(a) and files.exists(b) and a ~= b)
            assert(a:find("^Photo %d%d%d%d%-%d%d%-%d%d at .*%.jpg$"), a)
            camera.save_to_photos(c)
            return c, camera.take_photo({delay = 0}):sub(1, 5)
            """)
        XCTAssertEqual(result, [.string("group.jpg"), .string("Photo")])
        XCTAssertEqual(camera.log.filter { $0 == "on" }.count, 1, "switched off and on between photos")
        XCTAssertTrue(camera.log.contains("saved group.jpg"))
        XCTAssertFalse(sensing.isListening)
        sensing.stop()
        XCTAssertFalse(camera.isOn)
    }

    func testVideos() throws {
        let camera = FakeCamera()
        let (lua, _) = try make(camera)
        let result = try lua.execute("""
            local name = camera.record({"a.mov", seconds = 0.5})
            local other = camera.start_recording({sound = false})
            local _, busy, code = camera.start_recording("c.mov")
            local _, fixed, fixed_code = camera.set({camera = "front"})
            local now = camera.recording()
            assert(now.path == other and now.elapsed >= 0)
            camera.set({zoom = 2})
            camera.take_photo("still.jpg")
            return name, other:sub(1, 5), camera.stop_recording() == other, busy, code, fixed, fixed_code, camera.recording()
            """)
        XCTAssertEqual(result, [.string("a.mov"), .string("Video"), .boolean(true), .string("already recording"), .string("busy"),
                                .string("this cannot be changed while recording"), .string("busy"), .nil])
        XCTAssertEqual(camera.log.filter { $0.hasPrefix("record") }.count, 4)
        XCTAssertEqual(camera.log.first { $0.hasPrefix("record ") }, "record .mov true")
    }

    /// A place in the picture goes back to where the sensor sees it, the way
    /// barcodes came.
    func testPlacesBeforeRotation() {
        for angle in [0, 90, 180, 270] {
            let code = LuaBarcode(text: "", kind: "qr", x: 0.2, y: 0.7)
            let frame = LuaCameraFrame(time: 0, width: 1, height: 1, brightness: [0], barcodes: [code])
            let seen = frame.rotated(by: angle).barcodes[0]
            let point = LuaPicturePoint(x: seen.x, y: seen.y).beforeRotation(by: angle)
            XCTAssertEqual(point.x, 0.2, accuracy: 1e-9)
            XCTAssertEqual(point.y, 0.7, accuracy: 1e-9)
        }
    }

    func testSettings() throws {
        let camera = FakeCamera()
        let (lua, sensing) = try make(camera)
        try lua.execute("""
            camera.set({zoom = 2, flash = "off", torch = true, focus = 0.5, iso = 100, shutter = 1/50, exposure = -1})
            """)
        XCTAssertFalse(camera.isOn)
        XCTAssertEqual(camera.settings.zoom, 2)
        XCTAssertEqual(camera.settings.torch, 1)
        XCTAssertTrue(camera.settings.isManual)
        try lua.execute("camera.set({focus = 'auto', iso = 'auto', shutter = 'auto', torch = false})")
        XCTAssertFalse(camera.settings.isManual)
        XCTAssertEqual(camera.settings.exposure, -1)
        try lua.execute("camera.set({focus = {x = 0.25, y = 1}})")
        XCTAssertEqual(camera.settings.focusPoint, LuaPicturePoint(x: 0.25, y: 1))
        XCTAssertFalse(camera.settings.isManual)
        try lua.execute("camera.set({zoom = 3})")
        XCTAssertNotNil(camera.settings.focusPoint)
        try lua.execute("camera.set({focus = 0.5})")
        XCTAssertNil(camera.settings.focusPoint)
        try lua.execute("camera.set({focus = {x = 0, y = 0}}) camera.set({focus = 'auto'})")
        XCTAssertNil(camera.settings.focusPoint)
        XCTAssertNil(camera.settings.focus)
        XCTAssertEqual(message(lua, "camera.set({focus = {x = 0.5}})"),
                       "main:1: a place to focus on must be a point such as {0.5, 0.2}, as fractions from the top left")
        XCTAssertEqual(message(lua, "camera.set({focus = {x = 0.5, y = 2}})"),
                       "main:1: 'y' of 'focus' must be from 0 to 1, not 2")
        // The other camera starts afresh, but for the flash.
        try lua.execute("camera.set({camera = 'front', white_balance = 5000})")
        XCTAssertEqual(camera.settings.position, .front)
        XCTAssertEqual(camera.settings.zoom, 1)
        XCTAssertEqual(camera.settings.whiteBalance, 5000)
        XCTAssertEqual(camera.settings.flash, .off)
        XCTAssertEqual(message(lua, "camera.set({zoom = 50})"), "the zoom must be from 0.5 to 10 [unsupported]")
        XCTAssertEqual(camera.settings.zoom, 1)
        sensing.stop()
        XCTAssertEqual(camera.settings, LuaCameraSettings())
    }

    func testTriggers() throws {
        let camera = FakeCamera()
        let (lua, sensing) = try make(camera)
        sensing.onEvent = { event in try? lua.send(event) }
        try lua.execute("""
            moved, codes, mine = 0, {}, 0
            a = camera.on({"movement", on_event = function(e) moved = moved + 1; where = e end})
            b = camera.on({"barcode", on_event = function(e) codes[#codes + 1] = e.text; kind = e.type end})
            c = camera.on({"barcode", on_event = function() mine = mine + 1 end, text = "door", gap = 1})
            d = camera.on({"barcode", on_event = function() error("not here") end, area = {y = 0.5}})
            """)
        XCTAssertTrue(sensing.isListening)
        for i in 0..<100 {
            let t = Double(i) / 10
            camera.show(Scene.frame(t, codes: t < 3 ? ["door", "milk"] : t > 4.5 ? ["door"] : [],
                                    object: t > 6 && t < 7 ? (i % 40, 10, 14) : nil))
        }
        XCTAssertEqual(try lua.execute("return moved, table.concat(codes, ' '), kind, mine, where.x > 0"),
                       [.integer(1), .string("door milk"), .string("qr"), .integer(2), .boolean(true)])
        try lua.execute("a:stop() b:stop() c:stop() d:stop()")
        XCTAssertFalse(sensing.isListening)
    }

    func testWaits() throws {
        let camera = FakeCamera()
        camera.scene = { t in
            Scene.frame(t, codes: t < 20 ? ["one"] : ["one", "two"], object: t > 3 && t < 6 ? (Int(t * 5), 10, 14) : nil)
        }
        let (lua, _) = try make(camera)
        // A code that stays in view is not returned by the next wait.
        let result = try lua.execute("""
            local first, moved = camera.wait_for("barcode"), camera.wait_for("movement")
            local second = camera.wait_for({"barcode", timeout = 10})
            return first.text, moved.elapsed > 3, second.text, camera.wait_for({"barcode", timeout = 0.2})
            """)
        XCTAssertEqual(result, [.string("one"), .boolean(true), .string("two"), .nil])
    }

    /// Medium gray in 600 lux, or in 6 when the light is out.
    private static func gray(_ time: Double, isDark: Bool = false, isSettled: Bool = true) -> LuaCameraFrame {
        LuaCameraFrame(time: time, width: 4, height: 4, brightness: [UInt8](repeating: 118, count: 16),
                       exposure: LuaCameraExposure(aperture: 2, shutter: isDark ? 1 / 6 : 1 / 60, iso: isDark ? 1000 : 100),
                       isSettled: isSettled)
    }

    func testLightMeter() throws {
        let camera = FakeCamera()
        camera.scene = { Self.gray($0, isDark: $0 >= 30, isSettled: $0 >= 1) }
        let (lua, sensing) = try make(camera)
        let result = try lua.execute("""
            local lux = camera.brightness()
            local part = camera.brightness({area = {y = 0.5}})
            local bright = camera.wait_for("bright")
            local dark = camera.wait_for({"dark", timeout = 10})
            return math.abs(lux - 600) < 10, part == lux, bright.brightness == lux, bright.timestamp > 0,
                   math.abs(dark.brightness - 6) < 0.1, dark.elapsed >= 30,
                   camera.wait_for({"bright", timeout = 0.2, level = 50})
            """)
        XCTAssertEqual(result, [true, true, true, true, true, true, nil])
        XCTAssertFalse(sensing.isListening)
    }

    func testWatchingTheLight() throws {
        let camera = FakeCamera()
        let (lua, sensing) = try make(camera)
        sensing.onEvent = { event in try? lua.send(event) }
        try lua.execute("""
            count, sources = 0, {}
            a = camera.watch_brightness({function(r) count = count + 1; last = r end, rate = 2})
            trigger.on(function(e) sources[#sources + 1] = e.source .. (e.brightness > 100 and "+" or "-") end)
            b = trigger.use({"bright", level = 300})
            c = trigger.use("dark")
            """)
        for i in 0...100 { camera.show(Self.gray(Double(i) / 10, isDark: i > 50)) }
        XCTAssertEqual(try lua.execute("return count, math.abs(last.brightness - 6) < 0.1, last.elapsed, table.concat(sources, ' ')"),
                       [.integer(20), true, .number(10), "bright+ dark-"])
        try lua.execute("a:stop() b:stop() c:stop()")
        XCTAssertFalse(sensing.isListening)
    }

    /// The example starts without an error.
    func testLightMeterExample() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/light-meter.lua")
        let camera = FakeCamera()
        camera.scene = { Self.gray($0) }
        let (lua, _) = try make(camera)
        // There is no interface to show it on here.
        XCTAssertEqual(message(lua, "ui.show = print\n" + (try String(contentsOf: url, encoding: .utf8))), "no error")
    }

    func testPreviewKeepsTheCameraOn() async throws {
        let camera = FakeCamera()
        let (_, sensing) = try make(camera)
        let id = try await sensing.openCameraPreview()
        XCTAssertTrue(camera.isOn)
        sensing.closeCameraPreview(id)
        sensing.closeCameraPreview(id)
        sensing.stop()
        XCTAssertFalse(camera.isOn)
        camera.isAllowed = false
        do {
            _ = try await sensing.openCameraPreview()
            XCTFail("no error")
        } catch {}
    }

    func testStoppingEndsAWait() throws {
        let (lua, _) = try make(FakeCamera(), timeLimit: 0.3)
        XCTAssertThrowsError(try lua.execute("camera.take_photo({'a.jpg', delay = 100})")) {
            XCTAssertEqual(($0 as? LuaError)?.kind, .timeLimit)
        }
    }

    func testErrorsNameTheLineOfTheScript() throws {
        let camera = FakeCamera()
        let microphone = FakeMicrophone()
        let (lua, _) = try make(camera, microphone)
        let cases = [
            "camera.take_photo('a.png')": "a.png: the name must end in .jpg or .heic",
            "camera.take_photo('/etc/a.jpg')": "/etc/a.jpg: outside the permitted directories [permission_denied]",
            "camera.take_photo(5)": "5: the name must end in .jpg or .heic",
            "camera.take_photo({dely = 1})": "camera.take_photo: unknown argument 'dely'. Did you mean 'delay'?",
            "camera.record('a.mp4')": "a.mp4: the name must end in .mov",
            "camera.record({'a.mov', seconds = 0})": "'seconds' must be from 0.5 to 3600, not 0",
            "camera.on({'smile', on_event = print})": "there is no camera trigger 'smile' (use movement, barcode, bright, dark)",
            "camera.on('movement')": "camera.on: 'on_event' is missing",
            "camera.on({'movement', on_event = print, text = 'a'})": "'text' does not go with \"movement\"",
            "camera.on({'movement', on_event = print, sensitivity = 5})": "'sensitivity' must be from 0 to 1, not 5",
            "camera.wait_for({'movement', timeout = 1, area = {x = 2}})": "'x' of 'area' must be from 0 to 1, not 2",
            "camera.wait_for({'movement', timeout = 1, area = {x = 1}})": "the area is empty",
            "camera.on({'dark', on_event = print, gap = 3})": "'gap' does not go with \"dark\"",
            "camera.on({'bright', on_event = print, level = -5})": "'level' must be from 0.01 to 100000, not -5",
            "camera.brightness({area = {x = 2}})": "'x' of 'area' must be from 0 to 1, not 2",
            "camera.watch_brightness({print, rate = 50})": "'rate' must be from 0.1 to 10, not 50",
            "camera.graph_brightness({seconds = 0})": "'seconds' must be from 1 to 60, not 0",
            "camera.set({speed = 1})": "camera.set: unknown argument 'speed' (it takes camera, zoom, flash, torch, exposure, focus, shutter, iso and white_balance)",
            "camera.set({flash = 'maybe'})": "there is no value for 'flash': 'maybe' (use auto, on, off)",
            "camera.set({zoom = 'far'})": "camera.set: 'zoom' must be a number, not a string",
            "camera.set({focus = 7})": "'focus' must be from 0 to 1, not 7",
            "camera.save_to_photos('none.jpg')": "none.jpg: no such file [not_found]",
            "camera.show()": "the interface is not available here [unavailable]",
        ]
        for (code, expected) in cases {
            XCTAssertEqual(message(lua, "\n" + code), located("main:2: ", expected), code)
        }
        microphone.isAllowed = false
        XCTAssertTrue(message(lua, "camera.record('a.mov')").hasPrefix("this app may not use the microphone"))
        camera.isAllowed = false
        XCTAssertTrue(message(lua, "camera.take_photo()").hasPrefix("this app may not use the camera"))
        XCTAssertEqual(try lua.execute("return camera.authorize()"), [.boolean(false)])
        let bare = try LuaInterpreter(configuration: LuaConfiguration(fileAccess: [LuaFileAccess(directory)]))
        XCTAssertEqual(message(bare, "camera.take_photo()"), "the camera is not available here [unavailable]")
    }
}
