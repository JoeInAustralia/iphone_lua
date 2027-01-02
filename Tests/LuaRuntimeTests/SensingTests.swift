import Foundation
import XCTest
@testable import LuaRuntime

/// Motion sensors that tests move by hand, or that send samples by
/// themselves while started.
final class FakeMotion: LuaMotionSource, @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (@Sendable (LuaMotionSample) -> Void)?
    private var timer: DispatchSourceTimer?
    private var _rate: Double?
    private var _starts = 0
    var hasMagnetometer = true
    /// Makes the sample for a time since the start.
    var movement: (@Sendable (TimeInterval) -> LuaMotionSample)?

    var rate: Double? { lock.withLock { _rate } }
    var starts: Int { lock.withLock { _starts } }

    func isAvailable(_ sensor: LuaSensor) -> Bool { sensor != .magneticField || hasMagnetometer }

    func start(rate: Double, handler: @escaping @Sendable (LuaMotionSample) -> Void) throws {
        lock.withLock {
            timer?.cancel()
            self.handler = handler
            _rate = rate
            _starts += 1
            guard let movement else { return }
            let timer = DispatchSource.makeTimerSource()
            var count = 0.0
            timer.schedule(deadline: .now(), repeating: .milliseconds(2))
            timer.setEventHandler {  // faster than real time
                handler(movement(count / rate))
                count += 1
            }
            timer.resume()
            self.timer = timer
        }
    }

    func stop() {
        lock.withLock {
            timer?.cancel()
            timer = nil
            handler = nil
            _rate = nil
        }
    }

    func send(_ sample: LuaMotionSample) { lock.withLock { handler }?(sample) }
}

/// A microphone that hears what tests give it.
final class FakeMicrophone: LuaMicrophone, @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (@Sendable (LuaSoundChunk) -> Void)?
    private var _log: [String] = []
    var isAllowed = true
    /// Heard as soon as the microphone is on.
    var sound: [Float] = []

    var log: [String] { lock.withLock { _log } }
    var isOn: Bool { lock.withLock { handler != nil } }
    private func note(_ text: String) { lock.withLock { _log.append(text) } }

    func authorize() async -> Bool { isAllowed }

    func start(measures: Bool, handler: @escaping @Sendable (LuaSoundChunk) -> Void) throws {
        lock.withLock { self.handler = handler }
        note(measures ? "on to measure" : "on")
        let sound = sound
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) { [self] in hear(sound, from: 0) }
    }

    func stop() {
        lock.withLock { handler = nil }
        note("off")
    }

    private var recording: (url: URL, onEnd: @Sendable (Error?) -> Void)?

    func startRecording(to url: URL, onEnd: @escaping @Sendable (Error?) -> Void) throws {
        note("record .\(url.pathExtension)")
        lock.withLock { recording = (url, onEnd) }
        try Data("half".utf8).write(to: url)
    }

    func stopRecording() throws {
        note("recorded")
        guard let recording = lock.withLock({ recording }) else { throw LuaServiceError("not recording") }
        lock.withLock { self.recording = nil }
        try Data("all".utf8).write(to: recording.url)
    }

    /// As when a call comes.
    func loseMicrophone(_ error: Error? = nil) {
        guard let recording = lock.withLock({ recording }) else { return }
        lock.withLock { self.recording = nil }
        try? Data("until then".utf8).write(to: recording.url)
        recording.onEnd(error)
    }
    func play(_ url: URL, waits: Bool) async throws { note("play \(url.lastPathComponent) \(waits)") }
    func play(_ sound: Data, waits: Bool) async throws { note("sound \(sound.count) \(waits)") }
    func stopPlaying() { note("silence") }

    func hear(_ samples: [Float], from time: TimeInterval) {
        guard let handler = lock.withLock({ handler }) else { return }
        for start in stride(from: 0, to: samples.count, by: 700) {
            handler(LuaSoundChunk(time: time + Double(start) / Noise.rate,
                                  samples: Array(samples[start..<min(start + 700, samples.count)]),
                                  sampleRate: Noise.rate))
        }
    }
}

/// Made-up sounds.
enum Noise {
    static let rate = 16_000.0

    /// Random noise whose loudness over time `envelope` gives.
    static func make(_ seconds: Double, _ envelope: (Double) -> Double) -> [Float] {
        var state: UInt64 = 42
        return (0..<Int(seconds * rate)).map { i in
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let random = Double(state >> 40) / Double(1 << 24) * 2 - 1
            return Float(random * min(1, envelope(Double(i) / rate)))
        }
    }

    /// A clap that dies away `decay` seconds after it starts, over a quiet
    /// room.
    static func clap(at start: Double, loudness: Double = 0.5, decay: Double = 0.02) -> (Double) -> Double {
        { time in 0.002 + (time < start ? 0 : loudness * exp(-(time - start) / decay)) }
    }
}

final class MotionDetectorTests: XCTestCase {
    private static let g = 9.81
    private static let flat = LuaVector(0, 0, -g)

    /// Runs the detector over a movement, 50 samples a second.
    private func triggers(_ seconds: Double, _ movement: (Double) -> LuaMotionSample) -> [LuaMotionTrigger] {
        var detector = MotionDetector()
        return stride(from: 0, to: seconds, by: 0.02).flatMap { detector.process(movement($0)) }
    }

    /// In a hand: never quite still.
    private func held(_ t: Double, gravity: LuaVector) -> LuaMotionSample {
        LuaMotionSample(time: t, gravity: gravity, acceleration: LuaVector(0.3 * sin(t * 50), 0.2, 0),
                        rotation: LuaVector(6 + 3 * sin(t * 40), 0, 0))
    }

    private func lying(_ t: Double, _ gravity: LuaVector = flat) -> LuaMotionSample {
        LuaMotionSample(time: t, gravity: gravity, acceleration: LuaVector(0.02, 0, 0.03), rotation: LuaVector(0.2, 0, 0))
    }

    func testPickedUpAndPutDown() {
        let found = triggers(6) { t in
            if t < 2 || t > 4 { return self.lying(t) }
            let angle = min(1, t - 2) * 0.8
            var sample = self.held(t, gravity: LuaVector(0, -Self.g * sin(angle), -Self.g * cos(angle)))
            sample.rotation.x = 40
            return sample
        }
        XCTAssertEqual(found.filter { [.moved, .pickedUp, .putDown].contains($0) }, [.moved, .pickedUp, .putDown])
    }

    func testLiftedLevelIsPickedUpToo() {
        XCTAssertEqual(triggers(4) { $0 < 1.5 ? self.lying($0) : self.held($0, gravity: Self.flat).turned(12) },
                       [.moved, .pickedUp])
    }

    func testAKnockOnTheTableOnlyMoves() {
        let found = triggers(5) { t in
            var sample = self.lying(t)
            if t >= 2 && t < 2.1 { sample.acceleration.z = 3 }
            return sample
        }
        XCTAssertEqual(found, [.moved])
    }

    func testPutDownWhenItStartsInTheHand() {
        XCTAssertEqual(triggers(4) { $0 < 2 ? self.held($0, gravity: LuaVector(0, -7, -7)) : self.lying($0) },
                       [.faceUp, .putDown])
    }

    func testLyingStillFindsNothing() {
        XCTAssertEqual(triggers(20) { self.lying($0) }, [])
    }

    func testShaken() {
        let found = triggers(3) { t in
            LuaMotionSample(time: t, gravity: Self.flat,
                            acceleration: LuaVector(t > 1 && t < 1.9 ? 25 * sin((t - 1) * 2 * .pi * 4) : 1, 0, 0),
                            rotation: LuaVector(20, 0, 0))
        }
        XCTAssertEqual(found, [.shaken])
    }

    func testWalkingIsNotShaking() {
        let found = triggers(10) { t in
            LuaMotionSample(time: t, gravity: Self.flat, acceleration: LuaVector(0, 0, 5 * sin(t * 2 * .pi * 2)),
                            rotation: LuaVector(20, 0, 0))
        }
        XCTAssertFalse(found.contains(.shaken))
    }

    func testDropped() {
        func fall(_ seconds: Double) -> [LuaMotionTrigger] {
            triggers(3) { t in
                var sample = self.held(t, gravity: Self.flat)
                // Weightless: the acceleration cancels gravity.
                if t >= 1.5 && t < 1.5 + seconds { sample.acceleration = LuaVector(0, 0, Self.g) }
                return sample
            }
        }
        XCTAssertEqual(fall(0.3), [.dropped])
        XCTAssertEqual(fall(0.08), [])
    }

    func testFaceDownAndUp() {
        let found = triggers(6) { t in
            self.held(t, gravity: t < 2 || t > 4 ? Self.flat : LuaVector(0, 0, Self.g))
        }
        XCTAssertEqual(found, [.faceDown, .faceUp])
    }

    func testMagnetButNotTurningInTheEarthsField() {
        func found(_ field: @escaping (Double) -> LuaVector) -> [LuaMotionTrigger] {
            triggers(8) { t in
                var sample = self.lying(t)
                sample.rawMagneticField = field(t)
                return sample
            }
        }
        XCTAssertEqual(found { t in LuaVector(200 + 50 * sin(t), 50 * cos(t), -300) }, [])
        XCTAssertEqual(found { t in LuaVector(200, t > 3 && t < 3.5 || t > 5 ? 600 : 0, -300) }, [.magnet, .magnet])
    }
}

private extension LuaMotionSample {
    func turned(_ speed: Double) -> LuaMotionSample {
        var copy = self
        copy.rotation = LuaVector(speed, 0, 0)
        return copy
    }
}

final class SoundDetectorTests: XCTestCase {
    private func heard(_ trigger: LuaSoundTrigger, level: Double, _ sound: [Float]) -> [HeardSound] {
        var blocks = SoundBlocks()
        var detector = SoundDetector(trigger, threshold: level)
        return blocks.add(LuaSoundChunk(time: 10, samples: sound, sampleRate: Noise.rate))
            .compactMap { detector.process($0) }
    }

    func testClapsAndWhen() throws {
        let first = Noise.clap(at: 1), second = Noise.clap(at: 1.3)
        let claps = heard(.clap, level: -30, Noise.make(2.5) { first($0) + second($0) })
        XCTAssertEqual(claps.count, 2)
        XCTAssertEqual(try XCTUnwrap(claps.first).time, 11, accuracy: 0.011)
        XCTAssertEqual(try XCTUnwrap(claps.last).time, 11.3, accuracy: 0.011)
    }

    func testAClapInAnEchoingRoom() {
        // 60 dB in half a second.
        XCTAssertEqual(heard(.clap, level: -30, Noise.make(2, Noise.clap(at: 1, decay: 0.07))).count, 1)
    }

    func testWhatIsNotAClap() {
        // A noise that starts at once but stays.
        XCTAssertEqual(heard(.clap, level: -30, Noise.make(3) { $0 < 1 ? 0.002 : 0.4 }), [])
        // Syllables: 0.2 s each, swelling and fading.
        XCTAssertEqual(heard(.clap, level: -30, Noise.make(4) { t in
            0.002 + (t < 1 ? 0 : 0.3 * max(0, sin(t * .pi / 0.25)))
        }), [])
        // Too quiet.
        XCTAssertEqual(heard(.clap, level: -30, Noise.make(2, Noise.clap(at: 1, loudness: 0.02))), [])
        XCTAssertEqual(heard(.clap, level: -30, Noise.make(5) { _ in 0.05 }), [])
    }

    func testLoudIsReportedOnce() throws {
        let sounds = heard(.loud, level: -20, Noise.make(6) { t in t > 1 && t < 2 || t > 4 && t < 5 ? 0.6 : 0.01 })
        XCTAssertEqual(sounds.count, 2)
        XCTAssertEqual(try XCTUnwrap(sounds.first).time, 11, accuracy: 0.06)
    }

    func testLevels() throws {
        var blocks = SoundBlocks()
        // A full-scale square wave is 0 dB.
        let square = (0..<1600).map { Float($0 % 2 == 0 ? 1 : -1) }
        let found = blocks.add(LuaSoundChunk(time: 0, samples: square, sampleRate: Noise.rate))
        XCTAssertEqual(found.count, 20)
        XCTAssertEqual(found[0].level, 0, accuracy: 0.001)
        XCTAssertEqual(found[2].time, 0.01, accuracy: 0.0001)
    }
}

final class SensingLibraryTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("sensing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func make(_ motion: FakeMotion? = FakeMotion(), _ microphone: FakeMicrophone? = FakeMicrophone(),
                      timeLimit: TimeInterval = 20) throws -> (LuaInterpreter, LuaSensing) {
        let sensing = LuaSensing(motion: motion, microphone: microphone, started: 0)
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

    private static let swinging: @Sendable (TimeInterval) -> LuaMotionSample = { t in
        LuaMotionSample(time: 5 + t, gravity: LuaVector(0, 0, -9.81), acceleration: LuaVector(3, 0, 4),
                        rotation: LuaVector(1, 2, 2), pitch: 10, roll: 20, yaw: 30,
                        rawMagneticField: LuaVector(0, 30, 40))
    }

    func testReadsEverySensor() throws {
        let motion = FakeMotion()
        motion.movement = Self.swinging
        let (lua, sensing) = try make(motion)
        let result = try lua.execute("""
            local a, r = sensors.read("acceleration"), sensors.read("accelerometer")
            local t, m = sensors.read("tilt"), sensors.read("magnetic_field")
            assert(a.x == 3 and a.z == 4 and a.total == 5 and a.elapsed >= 5)
            assert(r.z == -5.81)
            assert(sensors.read("gravity").total == 9.81 and sensors.read("rotation").total == 3)
            assert(t.pitch == 10 and t.roll == 20 and t.yaw == 0 and t.x == nil)
            assert(m.total == 50 and m.accuracy == "uncalibrated")
            return sensors.is_available("tilt")
            """)
        XCTAssertEqual(result, [.boolean(true)])
        XCTAssertFalse(sensing.isListening)
        XCTAssertEqual(motion.starts, 1, "switched off and on between readings")
        sensing.stop()
        XCTAssertNil(motion.rate)
    }

    func testRecordsAndSaves() throws {
        let motion = FakeMotion()
        motion.movement = Self.swinging
        let (lua, _) = try make(motion)
        try lua.execute("""
            local list = sensors.record({"acceleration", seconds = 1, rate = 20, save = "swing.csv"})
            assert(#list == 21, #list)
            assert(list[1].time == 0 and math.abs(list[21].time - 1) < 0.001)
            sensors.record({"tilt", seconds = 0.1, save = "tilt.csv"})
            """)
        let text = try String(contentsOf: directory.appendingPathComponent("swing.csv"), encoding: .utf8)
        let lines = text.split(separator: "\n")
        XCTAssertEqual(lines.count, 22)
        XCTAssertEqual(lines[0], "time,x,y,z,total")
        XCTAssertTrue(lines[2].hasPrefix("0.05,3"), String(lines[2]))
        let tilt = try String(contentsOf: directory.appendingPathComponent("tilt.csv"), encoding: .utf8)
        XCTAssertTrue(tilt.hasPrefix("time,pitch,roll,yaw\n0"))
    }

    func testWatchingSlowerThanTheSensor() throws {
        let motion = FakeMotion()
        let (lua, sensing) = try make(motion)
        sensing.onEvent = { event in try? lua.send(event) }
        try lua.execute("""
            slow, fast, moved = 0, 0, 0
            a = sensors.watch({"acceleration", on_event = function() slow = slow + 1 end})
            b = sensors.watch({"tilt", on_event = function(r) fast = fast + 1; last = r end, rate = 100})
            c = sensors.on({"moved", on_event = function(e) moved = moved + 1; when = e.elapsed end})
            """)
        XCTAssertTrue(sensing.isListening)
        XCTAssertEqual(motion.rate, 100)
        for i in 0..<200 {
            var sample = LuaMotionSample(time: Double(i) / 100, gravity: LuaVector(0, 0, -9.81), pitch: Double(i))
            if i == 150 { sample.acceleration = LuaVector(0, 0, 3) }
            motion.send(sample)
        }
        XCTAssertEqual(try lua.execute("return slow, fast, moved, when, last.pitch"),
                       [.integer(20), .integer(200), .integer(1), .number(1.5), .integer(199)])
        try lua.execute("b:stop() b:stop()")
        XCTAssertEqual(motion.rate, 50)
        try lua.execute("a:stop() c:stop()")
        XCTAssertFalse(sensing.isListening)
        motion.send(LuaMotionSample(time: 9, gravity: LuaVector(0, 0, -9.81)))
        XCTAssertEqual(try lua.execute("return slow"), [.integer(20)])
    }

    func testWaitsForTriggers() throws {
        let motion = FakeMotion()
        motion.movement = { t in
            LuaMotionSample(time: t, gravity: LuaVector(0, 0, t < 2 ? -9.81 : 9.81))
        }
        let microphone = FakeMicrophone()
        microphone.sound = Noise.make(2, Noise.clap(at: 1))
        let (lua, _) = try make(motion, microphone)
        let result = try lua.execute("""
            return sensors.wait_for("face_down").elapsed > 2, sensors.wait_for({"shaken", timeout = 0.2}),
              math.abs(sound.wait_for("clap").elapsed - 1) < 0.02
            """)
        XCTAssertEqual(result, [.boolean(true), .nil, .boolean(true)])
    }

    func testStoppingEndsAWait() throws {
        let (lua, _) = try make(timeLimit: 0.3)
        XCTAssertThrowsError(try lua.execute("pcall(sensors.wait_for, 'shaken') return 1")) {
            XCTAssertEqual(($0 as? LuaError)?.kind, .timeLimit)
        }
    }

    func testListensToSound() throws {
        let microphone = FakeMicrophone()
        let (lua, sensing) = try make(nil, microphone)
        sensing.onEvent = { event in try? lua.send(event) }
        try lua.execute("""
            claps, levels = 0, {}
            sound.on({"clap", on_event = function(e) claps = claps + 1; level = e.level end})
            sound.watch({function(r) levels[#levels + 1] = r end, rate = 20})
            """)
        XCTAssertTrue(sensing.isListening)
        microphone.hear(Noise.make(2, Noise.clap(at: 1)), from: 0)
        XCTAssertEqual(try lua.execute("""
            local r = levels[21]
            return claps, level > -20 and level < 0, #levels, r.level > levels[5].level + 20, r.peak > r.level, r.elapsed
            """), [.integer(1), .boolean(true), .integer(40), .boolean(true), .boolean(true), .number(1.045)])
        sensing.stop()
        XCTAssertFalse(microphone.isOn)
        XCTAssertFalse(sensing.isListening)
    }

    func testRecordsAndPlays() throws {
        let microphone = FakeMicrophone()
        let (lua, _) = try make(nil, microphone)
        try Data([1]).write(to: directory.appendingPathComponent("a.m4a"))
        let result = try lua.execute("""
            sound.play((sound.record({"new.m4a", seconds = 0.1})))
            sound.start_recording("b.WAV")
            local _, busy, code = sound.start_recording("c.wav")
            sound.play({"a.m4a", wait = false})
            return sound.stop_recording(), busy, code
            """)
        XCTAssertEqual(result, [.string("b.WAV"), .string("already recording"), .string("busy")])
        XCTAssertEqual(microphone.log, ["on", "record .m4a", "recorded", "off", "play new.m4a true", "on", "record .wav",
                                        "play a.m4a false", "recorded"])
    }

    /// iOS plays quietly while the microphone is on, so it goes off first,
    /// unless something still listens.
    func testMicrophoneMakesWayForTheLoudspeaker() throws {
        let microphone = FakeMicrophone()
        microphone.sound = Noise.make(1) { _ in 0.1 }
        let (lua, _) = try make(nil, microphone)
        try Data([1]).write(to: directory.appendingPathComponent("a.m4a"))
        try lua.execute("""
            sound.level()
            sound.play("a.m4a")
            sound.level()
            sound.record({"b.wav", seconds = 0.1})
            sound.level()
            listener = sound.watch(function() end)
            sound.record({"c.wav", seconds = 0.1})
            sound.play("a.m4a")
            """)
        XCTAssertEqual(microphone.log, [
            "on to measure", "off", "play a.m4a true",
            "on to measure", "off", "on", "record .wav", "recorded", "off",
            "on to measure", "record .wav", "recorded", "play a.m4a true",
        ])
    }

    func testErrorsNameTheLineOfTheScript() throws {
        let motion = FakeMotion()
        motion.hasMagnetometer = false
        let microphone = FakeMicrophone()
        let (lua, _) = try make(motion, microphone)
        let cases = [
            "sensors.read('heat')": "there is no sensor 'heat' (use acceleration, accelerometer, gravity, rotation, tilt, magnetic_field, compass, pressure, height, battery, proximity, activity, head)",
            "sensors.read('magnetic_field')": "this device cannot measure 'magnetic_field' [unsupported]",
            "sensors.on({'magnet', on_event = print})": "this device cannot feel 'magnet' [unsupported]",
            "sensors.on({'jumped', on_event = print})": "there is no trigger 'jumped' (use moved, picked_up, put_down, shaken, dropped, face_down, face_up, magnet, steps, covered, uncovered, plugged_in, unplugged, activity, nod, head_shake)",
            "sensors.watch('tilt')": "sensors.watch: 'on_event' is missing",
            "sensors.watch({'tilt', on_event = print, rate = 1000})": "'rate' must be from 0.1 to 100, not 1000",
            "sensors.record({'tilt', second = 1})": "sensors.record: unknown argument 'second'. Did you mean 'seconds'?",
            "sensors.record({seconds = 1})": "sensors.record: 'sensor' is missing",
            "sensors.record({'tilt', save = '/etc/x.csv'})": "/etc/x.csv: outside the permitted directories [permission_denied]",
            "sound.on({'clap', on_event = print, level = 5})": "'level' must be from -120 to 0, not 5",
            "sound.on({'bark', on_event = print})": "there is no sound trigger 'bark' (use clap, loud, whistle, sound)",
            "sound.record('a.mp3')": "a.mp3: the name must end in .m4a, .wav or .caf",
            "sound.play('none.wav')": "none.wav: no such file [not_found]",
            "sensors.graph('tilt')": "the canvas is not available here; draw into an image instead [unavailable]",
            "sensors.graph('magnetic_field')": "this device cannot measure 'magnetic_field' [unsupported]",
        ]
        for (code, expected) in cases {
            XCTAssertEqual(message(lua, "\n" + code), located("main:2: ", expected), code)
        }
        microphone.isAllowed = false
        XCTAssertTrue(message(lua, "sound.level()").hasPrefix("this app may not use the microphone"))
        XCTAssertEqual(try lua.execute("return sound.authorize()"), [.boolean(false)])
        let bare = try LuaInterpreter()
        XCTAssertEqual(message(bare, "sensors.read('tilt')"), "the sensors are not available here [unavailable]")
        XCTAssertEqual(message(bare, "sound.level()"), "sound is not available here [unavailable]")
    }

    func testCallbackErrorsReachTheHost() throws {
        let motion = FakeMotion()
        let (lua, sensing) = try make(motion)
        let failed = expectation(description: "error")
        sensing.onEvent = { event in
            do { try lua.send(event) } catch {
                XCTAssertEqual((error as? LuaError)?.message, "main:1: boom")
                failed.fulfill()
            }
        }
        try lua.execute("sensors.watch({'tilt', on_event = function() error('boom') end})")
        motion.send(LuaMotionSample(time: 1, gravity: LuaVector(0, 0, -9.81)))
        wait(for: [failed], timeout: 5)
    }
}
