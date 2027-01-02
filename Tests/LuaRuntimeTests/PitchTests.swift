import CLua
import Foundation
import XCTest
@testable import LuaRuntime

/// Made-up tones.
enum Tone {
    static let rate = 48_000.0

    /// A sound whose pitch over time `pitch` gives (0 is silence), with
    /// overtones of these strengths, over some noise.
    static func make(_ seconds: Double, overtones: [Double] = [1], loudness: Double = 0.1, noise: Double = 0.001,
                     _ pitch: (Double) -> Double) -> [Float] {
        let hiss = Noise.make(seconds * rate / Noise.rate) { _ in noise }
        let scale = loudness / overtones.reduce(0, +)
        var phase = 0.0
        return (0..<Int(seconds * rate)).map { i in
            let frequency = pitch(Double(i) / rate)
            phase += 2 * .pi * frequency / rate
            var value = 0.0
            if frequency > 0 {
                for (n, strength) in overtones.enumerated() { value += strength * sin(phase * Double(n + 1)) }
            }
            return Float(value * scale) + hiss[i]
        }
    }

    /// As a voice has them.
    static let voice = [1, 0.7, 0.5, 0.35, 0.2, 0.1]

    static func chunks(_ samples: [Float], rate: Double = rate, size: Int = 4096) -> [LuaSoundChunk] {
        stride(from: 0, to: samples.count, by: size).map { start in
            LuaSoundChunk(time: 10 + Double(start) / rate, samples: Array(samples[start..<min(start + size, samples.count)]),
                          sampleRate: rate)
        }
    }
}

final class PitchTests: XCTestCase {
    private func readings(_ samples: [Float], rate: Double = 20, size: Int = 4096) -> [PitchFollower.Reading] {
        var follower = PitchFollower(rate: rate)
        return Tone.chunks(samples, size: size).flatMap { follower.add($0) }
    }

    private func whistles(_ samples: [Float], level: Double = -45, goesOn: Bool = false) -> [WhistleDetector.Whistle] {
        var detector = WhistleDetector(threshold: level, goesOn: goesOn)
        return Tone.chunks(samples).flatMap { detector.add($0) }
    }

    /// Within 2 cents, from a bass's lowest string to a whistle.
    func testPitches() throws {
        for frequency in [41.2, 82.41, 110, 196, 440, 987.77, 1567.98, 2637, 4186] {
            for overtones in [[1], Tone.voice, [0.3, 1, 0.8, 0.5]] where frequency < 2000 || overtones.count == 1 {
                let found = readings(Tone.make(0.5, overtones: overtones) { _ in frequency }).compactMap(\.pitch)
                XCTAssertGreaterThan(found.count, 5, "\(frequency) \(overtones)")
                for pitch in found {
                    XCTAssertEqual(1200 * log2(pitch.frequency / frequency), 0, accuracy: 2, "\(frequency) \(overtones)")
                }
            }
        }
    }

    func testWhatHasNoPitch() {
        XCTAssertEqual(readings(Noise.make(3) { _ in 0.2 }).compactMap(\.pitch), [])
        XCTAssertEqual(readings([Float](repeating: 0, count: 48_000)).compactMap(\.pitch), [])
        // The hum of a quiet room.
        let hum = readings(Tone.make(1, loudness: 0.0005, noise: 0) { _ in 50 })
        XCTAssertGreaterThan(hum.count, 10)
        XCTAssertEqual(hum.compactMap(\.pitch), [])
        XCTAssertEqual(hum[0].level, -69, accuracy: 0.3)
    }

    func testReadingsComeAtTheirRate() throws {
        for size in [480, 4096, 30_000] {
            let found = readings(Tone.make(3) { $0 < 1.5 ? 440 : 660 }, rate: 10, size: size)
            XCTAssertEqual(Double(found.count), 29, accuracy: 1, "\(size)")
            XCTAssertEqual(found[1].time - found[0].time, 0.1, accuracy: 0.001)
            XCTAssertEqual(try XCTUnwrap(found.first { $0.pitch?.note == "E5" }).time, 11.55, accuracy: 0.1)
        }
    }

    func testNotes() {
        let sharp = HeardPitch(frequency: 440 * pow(2, 0.2 / 12))
        XCTAssertEqual(sharp.note, "A4")
        XCTAssertEqual(sharp.cents, 20, accuracy: 0.001)
        let low = HeardPitch(frequency: 440 * pow(2, 2.7 / 12))
        XCTAssertEqual(low.note, "C5")
        XCTAssertEqual(low.cents, -30, accuracy: 0.001)
    }

    func testWhistles() throws {
        // Steady, then gliding up and down as at a dog, then a short one.
        let found = whistles(Tone.make(5, noise: 0.01) { t in
            switch t {
            case 1..<1.6: return 1500
            case 2..<2.5: return 1200 + 2400 * (t - 2)
            case 2.5..<3: return 2400 - 2400 * (t - 2.5)
            case 4..<4.2: return 2500
            default: return 0
            }
        })
        XCTAssertEqual(found.count, 3)
        XCTAssertEqual(try XCTUnwrap(found.first).time, 11, accuracy: 0.03)
        XCTAssertEqual(try XCTUnwrap(found.first).pitch.frequency, 1500, accuracy: 5)
        XCTAssertEqual(try XCTUnwrap(found.last).time, 14, accuracy: 0.03)
    }

    func testAWhistleOverADeepHum() {
        let hum = Tone.make(2, overtones: Tone.voice, loudness: 0.2) { _ in 60 }
        let whistle = Tone.make(2) { $0 > 1 ? 1800 : 0 }
        XCTAssertEqual(whistles(zip(hum, whistle).map { $0 + $1 }).count, 1)
    }

    func testWhatIsNotAWhistle() {
        for frequency in [150.0, 300, 600, 900] {
            XCTAssertEqual(whistles(Tone.make(2, overtones: Tone.voice) { _ in frequency }), [], "\(frequency)")
        }
        XCTAssertEqual(whistles(Noise.make(3) { _ in 0.3 }), [])
        XCTAssertEqual(whistles(Tone.make(2) { _ in 200 }), [], "too low")
        XCTAssertEqual(whistles(Tone.make(2, loudness: 0.002, noise: 0) { _ in 1500 }), [], "too quiet")
        // Chirps, each too short.
        XCTAssertEqual(whistles(Tone.make(3) { $0.truncatingRemainder(dividingBy: 0.5) < 0.06 ? 3000 : 0 }), [])
        // Notes that jump, as an electronic game's.
        XCTAssertEqual(whistles(Tone.make(3) { Int($0 / 0.08) % 2 == 0 ? 1000 : 1500 }), [])
    }

    func testAWhistleThatGoesOnIsNotNew() {
        let sound = Tone.make(3) { $0 < 1 || $0 > 2 ? 1500 : 0 }
        XCTAssertEqual(whistles(sound).count, 2)
        XCTAssertEqual(whistles(sound, goesOn: true).count, 1)
    }

    /// At another sample rate, as with headphones.
    func testTheSampleRateChanges() {
        var follower = PitchFollower(rate: 10)
        var found = Tone.chunks(Tone.make(1) { _ in 440 }).flatMap { follower.add($0) }
        // The same samples, played more slowly.
        found += Tone.chunks(Tone.make(1) { _ in 440 }, rate: 24_000).flatMap { follower.add($0) }
        XCTAssertEqual(Set(found.compactMap { $0.pitch?.note }), ["A4", "A3"])
    }
}

/// Recognizes what tests tell it to.
final class FakeRecognizer: LuaSoundRecognizer, @unchecked Sendable {
    private let lock = NSLock()
    private var _streams = 0
    /// What is there, by the time of the sound.
    var sounds: @Sendable (TimeInterval) -> [LuaSoundGuess] = { _ in [] }
    var streams: Int { lock.withLock { _streams } }

    func names() async throws -> [String] { ["cat meow", "dog bark", "speech"] }

    func recognize(_ url: URL) async throws -> [[LuaSoundGuess]] {
        guard url.pathExtension == "wav" else { throw LuaServiceError("\(url.lastPathComponent): no sound", .invalidData) }
        return [sounds(0), sounds(0.5), sounds(1)]
    }

    func listen(_ handler: @escaping @Sendable (TimeInterval, [LuaSoundGuess]) -> Void) throws -> any LuaSoundStream {
        lock.withLock { _streams += 1 }
        return Stream(owner: self, handler: handler)
    }

    private final class Stream: LuaSoundStream, @unchecked Sendable {
        let owner: FakeRecognizer
        let handler: @Sendable (TimeInterval, [LuaSoundGuess]) -> Void
        private var next = 0.5

        init(owner: FakeRecognizer, handler: @escaping @Sendable (TimeInterval, [LuaSoundGuess]) -> Void) {
            self.owner = owner
            self.handler = handler
        }

        func hear(_ chunk: LuaSoundChunk) {
            while chunk.time + Double(chunk.samples.count) / chunk.sampleRate >= next + 0.5 {
                handler(next, owner.sounds(next))
                next += 0.5
            }
        }

        func stop() { owner.lock.withLock { owner._streams -= 1 } }
    }
}

final class RecognizingLibraryTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("sounds-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func make(_ microphone: FakeMicrophone?, _ recognizer: FakeRecognizer? = FakeRecognizer(),
                      canvas: (any LuaCanvasHost)? = nil, renderer: RendererBox? = nil) throws -> (LuaInterpreter, LuaSensing) {
        let sensing = LuaSensing(motion: nil, microphone: microphone, sounds: recognizer, started: 0)
        var configuration = LuaConfiguration(libraries: .all, timeLimit: 20, fileAccess: [LuaFileAccess(directory)],
                                             sensing: sensing)
        if let renderer {
            configuration.graphics = { renderer.renderer }
            configuration.canvas = canvas
        }
        return (try LuaInterpreter(configuration: configuration), sensing)
    }

    private func message(_ lua: LuaInterpreter, _ code: String) -> String {
        do {
            return try outcome(lua, code)
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    /// The fake microphone's rate is a third of `Tone`'s: pitches too.
    private func tone(_ seconds: Double, _ pitch: (Double) -> Double) -> [Float] {
        Tone.make(seconds / 3) { pitch($0 * 3) * 3 }
    }

    func testPitch() throws {
        let microphone = FakeMicrophone()
        let (lua, sensing) = try make(microphone)
        microphone.sound = tone(2) { _ in 441 }
        XCTAssertEqual(try lua.execute("""
            local tone = sound.pitch()
            return tone.note, math.abs(tone.pitch - 441) < 0.5, math.abs(tone.cents - 3.9) < 2, tone.level < -20, tone.elapsed > 0
            """), ["A4", true, true, true, true])
        sensing.stop()
        microphone.sound = Noise.make(2) { _ in 0.1 }
        XCTAssertEqual(try lua.execute("return select('#', sound.pitch()), (sound.pitch())"), [.integer(1), .nil])
    }

    func testWatchesPitchesAndWhistles() throws {
        let microphone = FakeMicrophone()
        let (lua, sensing) = try make(microphone)
        sensing.onEvent = { event in try? lua.send(event) }
        try lua.execute("""
            notes, heard, all = {}, {}, 0
            watching = sound.watch_pitch({function(r) all = all + 1 notes[r.note or "none"] = true end, rate = 20})
            sound.on({"whistle", on_event = function(e) heard[#heard + 1] = e end})
            trigger.on(function(e) triggered = e end)
            trigger.use({"whistle", level = -40})
            """)
        microphone.hear(tone(2) { $0 > 1 ? 880 : 0 }, from: 0)
        XCTAssertEqual(try lua.execute("""
            watching:stop()
            local w = heard[1]
            return all > 30, notes.none, notes.A5, #heard, w.note, math.abs(w.elapsed - 1) < 0.05, w.level > -30,
              triggered.source, triggered.note
            """), [true, true, true, .integer(1), "A5", true, true, "whistle", "A5"])
        sensing.stop()
        XCTAssertFalse(microphone.isOn)
    }

    func testListensForSounds() throws {
        let microphone = FakeMicrophone(), recognizer = FakeRecognizer()
        recognizer.sounds = { t in
            [LuaSoundGuess(name: "speech", confidence: 0.4),
             LuaSoundGuess(name: "dog bark", confidence: t >= 1 && t < 3 || t >= 3.5 && t < 4 || t > 7 ? 0.9 : 0.1)]
        }
        let (lua, sensing) = try make(microphone, recognizer)
        sensing.onEvent = { event in try? lua.send(event) }
        try lua.execute("""
            barks, lists, triggered = {}, {}, 0
            a = sound.on({"sound", on_event = function(e) barks[#barks + 1] = e end, name = "Dog_Bark"})
            b = sound.watch_sounds({function(list) lists[#lists + 1] = list end})
            trigger.on(function(e) triggered = triggered + 1 name = e.name end)
            c = trigger.use({"sound", name = "dog bark", confidence = 0.95})
            d = trigger.use({"sound", name = "speech", confidence = 0.3, gap = 1})
            """)
        XCTAssertTrue(sensing.isListening)
        XCTAssertEqual(recognizer.streams, 1, "one for all")
        microphone.hear(Noise.make(9) { _ in 0.1 }, from: 0)
        XCTAssertEqual(try lua.execute("""
            return #barks, barks[1].name, barks[1].confidence, barks[1].elapsed, barks[2].elapsed, triggered, name,
              #lists, #lists[1], lists[1][1].name, #lists[2], lists[2][1].name
            """), [.integer(2), "dog bark", .number(0.9), .number(1), .number(7.5), .integer(1), "speech",
                   .integer(17), .integer(1), "speech", .integer(2), "dog bark"])
        try lua.execute("a:stop() b:stop() c:stop()")
        XCTAssertEqual(recognizer.streams, 1)
        try lua.execute("d:stop()")
        XCTAssertEqual(recognizer.streams, 0)
        XCTAssertFalse(sensing.isListening)
        try lua.execute("sound.watch_sounds(print)")
        sensing.stop()
        XCTAssertEqual(recognizer.streams, 0)
    }

    func testWaitsForSounds() throws {
        let microphone = FakeMicrophone(), recognizer = FakeRecognizer()
        recognizer.sounds = { [LuaSoundGuess(name: "dog bark", confidence: $0 > 1.2 ? 0.8 : 0)] }
        microphone.sound = Noise.make(4) { _ in 0.1 }
        let (lua, _) = try make(microphone, recognizer)
        XCTAssertEqual(try lua.execute("""
            return sound.wait_for({"sound", name = "dog bark"}).elapsed, sound.wait_for({"whistle", timeout = 0.2}),
              sound.wait_for({"sound", name = "cat meow", timeout = 0.2})
            """), [.number(1.5), .nil, .nil])
        XCTAssertEqual(recognizer.streams, 0)
    }

    func testClassifies() throws {
        let microphone = FakeMicrophone(), recognizer = FakeRecognizer()
        recognizer.sounds = { t in
            [LuaSoundGuess(name: "speech", confidence: 0.35), LuaSoundGuess(name: "dog bark", confidence: t == 0.5 ? 0.9 : 0.5),
             LuaSoundGuess(name: "cat meow", confidence: 0.2)]
        }
        microphone.sound = Noise.make(4) { _ in 0.1 }
        try Data([1]).write(to: directory.appendingPathComponent("a.wav"))
        try Data([1]).write(to: directory.appendingPathComponent("a.txt"))
        let (lua, _) = try make(microphone, recognizer)
        XCTAssertEqual(try lua.execute("""
            local function text(list)
              local words = {}
              for i, l in ipairs(list) do words[i] = l.name .. " " .. l.confidence end
              return table.concat(words, ", ")
            end
            return text(sound.classify()), text(sound.classify({"a.wav", confidence = 0.1})), #sound.classify({"a.wav", confidence = 1}),
              table.concat(sound.names(), ",")
            """), ["dog bark 0.9, speech 0.35", "dog bark 0.9, speech 0.35, cat meow 0.2", .integer(0),
                   "cat meow,dog bark,speech"])
        XCTAssertEqual(message(lua, "sound.classify('a.txt')"), "a.txt: no sound [invalid_data]")
        // Files need no microphone.
        let (deaf, _) = try make(nil, recognizer)
        XCTAssertEqual(try deaf.execute("return #sound.classify('a.wav')"), [.integer(2)])
        XCTAssertEqual(message(deaf, "sound.classify()"), "sound is not available here [unavailable]")
    }

    func testMistakes() throws {
        let (lua, _) = try make(FakeMicrophone())
        for (code, expected) in [
            "sound.on({'sound', on_event = print})": "the trigger 'sound' needs a 'name', such as \"dog bark\"",
            "sound.on({'sound', on_event = print, name = 'unicorn'})": "there is no sound 'unicorn'; sound.names lists those there are",
            "sound.on({'clap', on_event = print, name = 'dog bark'})": "'name' does not go with \"clap\"",
            "sound.wait_for({'sound', name = 'speech', level = -3})": "'level' does not go with \"sound\"",
            "sound.watch_pitch({print, rate = 50})": "'rate' must be from 0.1 to 30, not 50",
            "sound.classify({'a.wav', seconds = 3})": "'seconds' is for the microphone, not for a file",
            "sound.classify('a.wav')": "a.wav: no such file [not_found]",
            "sound.pitch(5)": "'level' must be from -120 to 0, not 5",
            "trigger.use({'whistle', name = 'x'})": "'name' does not go with \"whistle\"",
        ] {
            XCTAssertEqual(message(lua, "\n" + code), located("main:2: ", expected), code)
        }
        let (plain, _) = try make(FakeMicrophone(), nil)
        XCTAssertEqual(message(plain, "sound.names()"), "sounds cannot be recognized here [unavailable]")
        XCTAssertEqual(message(plain, "sound.watch_sounds(print)"), "sounds cannot be recognized here [unavailable]")
    }

    /// The examples run without errors, with and without something to hear.
    func testExamples() throws {
        let examples = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples")
        let microphone = FakeMicrophone(), recognizer = FakeRecognizer(), box = RendererBox()
        recognizer.sounds = { [LuaSoundGuess(name: "dog bark", confidence: $0 > 1 ? 0.9 : 0)] }
        let (tuner, sensing) = try make(microphone, recognizer, canvas: UnseenCanvas(), renderer: box)
        sensing.onEvent = { event in
            do { try tuner.send(event) } catch { XCTFail("\(error)") }
        }
        try tuner.execute(try String(contentsOf: examples.appendingPathComponent("tuner.lua"), encoding: .utf8))
        try tuner.send(.frame(time: 0))
        microphone.hear(tone(1) { _ in 443 }, from: 0)
        try tuner.send(.frame(time: 0.1))
        XCTAssertGreaterThan(box.renderer.batches, 1)
        sensing.stop()

        let (list, listening) = try make(microphone, recognizer)
        listening.onEvent = { event in
            do { try list.send(event) } catch { XCTFail("\(error)") }
        }
        // There is no interface to show it on here.
        try list.execute("ui.show = function() end\n"
            + String(contentsOf: examples.appendingPathComponent("what-was-that.lua"), encoding: .utf8))
        microphone.hear(tone(3) { $0 > 2 ? 800 : 0 }, from: 0)
        listening.stop()
    }
}

#if canImport(SoundAnalysis)
/// Apple's recognizer, on sounds made here.
final class SystemSoundTests: XCTestCase {
    private func run(_ code: String) throws -> [LuaValue] {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("sounds-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for (name, seconds) in [("whistle", 3.0), ("short", 0.4)] {
            let samples = Tone.make(seconds, loudness: 0.3) { 1500 + 300 * sin($0 * 8) }
            let writer = try LuaWaveWriter(directory.appendingPathComponent("\(name).wav"), sampleRate: 48_000, channels: 1)
            try writer.append(samples)
            try writer.finish()
        }
        try Data("no sound".utf8).write(to: directory.appendingPathComponent("text.wav"))
        let lua = try LuaInterpreter(configuration: LuaConfiguration(
            timeLimit: 100, fileAccess: [LuaFileAccess(directory)], sensing: LuaSensing(motion: nil, microphone: nil)),
            output: { _, text in print(text, terminator: "") })
        return try lua.execute(code)
    }

    /// The names in the documentation and the examples are real.
    func testNames() throws {
        XCTAssertEqual(try run("""
            local names, all = {}, sound.names()
            for _, name in ipairs(all) do names[name] = true end
            print("SOUNDS", table.concat(all, ", "))
            local missing = {}
            for _, name in ipairs{"dog bark", "door bell", "speech", "laughter", "rain", "siren", "music"} do
              if not names[name] then missing[#missing + 1] = name end
            end
            return #all > 250, table.concat(missing, ", ")
            """), [true, ""])
    }

    func testFiles() throws {
        XCTAssertEqual(try run("""
            local function show(name)
              local list = assert(sound.classify({name, confidence = 0.05}))
              for _, label in ipairs(list) do print("HEARD", name, label.name, label.confidence) end
              return #list > 0
            end
            local _, reason, code = sound.classify("text.wav")
            print("HEARD", reason)
            return show("whistle.wav"), show("short.wav"), code
            """), [true, true, "invalid_data"])
    }

    func testAStream() throws {
        let box = Heard()
        let stream = try XCTUnwrap(LuaSystemSounds.recognizer).listen { time, guesses in box.add(time, guesses) }
        for chunk in Tone.chunks(Tone.make(4, loudness: 0.3) { 1500 + 300 * sin($0 * 8) }) { stream.hear(chunk) }
        let deadline = Date().addingTimeInterval(60)
        while box.all.count < 5, Date() < deadline { usleep(50_000) }
        stream.stop()
        XCTAssertGreaterThanOrEqual(box.all.count, 5)
        XCTAssertEqual(box.all.first?.0 ?? 0, 10.5, accuracy: 0.05)
        XCTAssertEqual((box.all.dropFirst().first?.0 ?? 0) - (box.all.first?.0 ?? 0), 0.5, accuracy: 0.05)
        XCTAssertFalse(box.all.first?.1.isEmpty ?? true)
    }

    private final class Heard: @unchecked Sendable {
        private let lock = NSLock()
        private var parts: [(TimeInterval, [LuaSoundGuess])] = []
        var all: [(TimeInterval, [LuaSoundGuess])] { lock.withLock { parts } }
        func add(_ time: TimeInterval, _ guesses: [LuaSoundGuess]) { lock.withLock { parts.append((time, guesses)) } }
    }
}
#endif
