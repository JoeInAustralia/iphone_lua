import CLua
import Foundation
import XCTest
@testable import LuaRuntime

/// Plays without a loudspeaker, by the clock.
private final class FakeMusicPlayer: LuaMusicPlayer, @unchecked Sendable {
    let log = PhoneLog()
    private let lock = NSLock()
    private var playing: [String: (music: LuaRenderedMusic, started: Date)] = [:]
    private(set) var played: [LuaRenderedMusic] = []

    func play(_ music: LuaRenderedMusic, id: String) async throws {
        log.note("play")
        lock.withLock {
            playing[id] = (music, Date())
            played.append(music)
        }
    }
    func position(of id: String) -> TimeInterval? {
        lock.withLock {
            guard let (music, started) = playing[id] else { return nil }
            let position = Date().timeIntervalSince(started)
            return music.loop != nil || position < music.seconds + 0.5 ? position : nil
        }
    }
    func stop(_ id: String) {
        log.note("stop")
        lock.withLock { playing[id] = nil }
    }
    func stopAll() {
        log.note("stop all")
        lock.withLock { playing.removeAll() }
    }
}

/// Makes a SoundFont small, without most of its sound.
private enum LuaSoundFontCutter {
    static func cut(_ data: Data) -> Data {
        guard let place = data.range(of: Data("smpl".utf8)), let tables = data.range(of: Data("pdta".utf8)) else { return data }
        func bytes(_ value: Int) -> Data { Data((0..<4).map { UInt8((value >> ($0 * 8)) & 255) }) }
        let sound = min(500_000, tables.lowerBound - 8 - place.upperBound - 4)
        let before = data[12..<place.lowerBound - 12]
        let list = Data("LIST".utf8) + bytes(sound + 12) + Data("sdtasmpl".utf8) + bytes(sound)
            + data[place.upperBound + 4..<place.upperBound + 4 + sound]
        let body = Data("sfbk".utf8) + before + list + data[(tables.lowerBound - 8)...]
        return Data(Data("RIFF".utf8) + bytes(body.count) + body)
    }
}

final class MusicTests: XCTestCase {
    private func song(_ tune: String, _ options: [String: Any] = [:], song: [String: Any] = [:]) throws -> LuaSong {
        var track = options
        track["items"] = [tune]
        var request = song
        request["tracks"] = [track]
        return try LuaSong(request)
    }

    /// The numbers, starts and beats of the notes.
    private func notes(_ song: LuaSong, track: Int = 0) -> [[Double]] {
        song.tracks[track].notes.map { note in
            if case .note(_, let number) = note.sound { return [number, note.start, note.beats] }
            return [-1, note.start, note.beats]
        }
    }

    private static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    /// The app's instruments.
    private let recorded = MusicTests.repository.appendingPathComponent("App/LuaEditor/Instruments/Instruments.sf2")

    /// The samples of a WAV file, on the left, in the middle or on the right.
    private func samples(_ wav: Data, _ place: Int = 0) -> [Float] {
        let bytes = [UInt8](wav.dropFirst(44))
        func value(_ at: Int) -> Float { Float(Int16(bitPattern: UInt16(bytes[at]) | UInt16(bytes[at + 1]) << 8)) / 32_767 }
        return stride(from: 0, to: bytes.count - 3, by: 4).map {
            place < 0 ? value($0) : place > 0 ? value($0 + 2) : (value($0) + value($0 + 2)) / 2
        }
    }

    /// A WAV file of one channel.
    private func wav(_ samples: [Float], rate: Int = 22_050, extra: [UInt8] = []) -> Data {
        func number(_ value: Int, _ bytes: Int) -> [UInt8] { (0..<bytes).map { UInt8((value >> ($0 * 8)) & 255) } }
        let body = samples.flatMap { number(Int(UInt16(bitPattern: Int16($0 * 32_767))), 2) }
        var file = Array("WAVEfmt ".utf8) + number(16, 4) + number(1, 2) + number(1, 2) + number(rate, 4)
        file += number(rate * 2, 4) + number(2, 2) + number(16, 2) + extra + Array("data".utf8) + number(body.count, 4) + body
        return Data(Array("RIFF".utf8) + number(file.count, 4) + file)
    }

    private func tone(_ frequency: Double, seconds: Double, rate: Int = 22_050) -> [Float] {
        (0..<Int(seconds * Double(rate))).map { Float(0.5 * sin(2 * Double.pi * frequency * Double($0) / Double(rate))) }
    }

    private func folder() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("music-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory
    }

    /// How much there is of a frequency.
    private func strength(_ samples: ArraySlice<Float>, at frequency: Double, rate: Double = 44_100) -> Double {
        var x = 0.0, y = 0.0
        for (i, sample) in samples.enumerated() {
            let angle = 2 * Double.pi * frequency * Double(i) / rate
            x += Double(sample) * cos(angle)
            y += Double(sample) * sin(angle)
        }
        return (x * x + y * y).squareRoot() / Double(samples.count)
    }

    private func message(_ lua: LuaInterpreter, _ code: String) -> String {
        do {
            return try outcome(lua, code)
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    // MARK: Notes

    func testNoteNames() {
        for (name, number) in ["C4": 60, "A4": 69, "a": 69, "F#3": 54, "Bb3": 58, "B#3": 60, "Cb5": 71, "C0": 12, "G9": 127] {
            XCTAssertEqual(LuaNote.number(of: name), number, name)
        }
        for name in ["", "H4", "C44", "C-1", "4", "C#x", "kick"] { XCTAssertNil(LuaNote.number(of: name), name) }
        for number in 12...127 { XCTAssertEqual(LuaNote.number(of: LuaNote.name(of: number)), number) }
        XCTAssertEqual(LuaTone.frequency(ofNote: "A5"), 880)
    }

    func testChordsAndScales() throws {
        let chords = ["C": "C4 E4 G4", "Am": "A4 C5 E5", "F#m": "F#4 A4 C#5", "Bb7": "Bb4 D5 F5 Ab5",
                      "Bdim": "B4 D5 F5", "Ebmaj7": "Eb4 G4 Bb4 D5", "Dsus4": "D4 G4 A4", "Gadd9": "G4 B4 D5 A5",
                      "Bdim7": "B4 D5 F5 Ab5", "Cm7b5": "C4 Eb4 Gb4 Bb4"]
        for (name, notes) in chords {
            XCTAssertEqual(try LuaNote.chord(name, octave: 4).joined(separator: " "), notes, name)
        }
        // A letter with two flats goes by another name.
        XCTAssertEqual(try LuaNote.chord("Cdim7", octave: 4), ["C4", "Eb4", "Gb4", "A4"])
        let scales = [("C4", "major", "C4 D4 E4 F4 G4 A4 B4 C5"), ("E3", "minor", "E3 F#3 G3 A3 B3 C4 D4 E4"),
                      ("Eb", "major", "Eb4 F4 G4 Ab4 Bb4 C5 D5 Eb5"), ("A3", "minor_pentatonic", "A3 C4 D4 E4 G4 A4"),
                      ("D4", "dorian", "D4 E4 F4 G4 A4 B4 C5 D5"), ("A4", "harmonic_minor", "A4 B4 C5 D5 E5 F5 G#5 A5")]
        for (root, kind, notes) in scales {
            XCTAssertEqual(try LuaNote.scale(root, kind: kind, octaves: 1).joined(separator: " "), notes, "\(root) \(kind)")
        }
        for scale in LuaNote.scales {
            let notes = try LuaNote.scale("C2", kind: scale.name, octaves: 3).map { LuaNote.number(of: $0)! }
            XCTAssertEqual(notes, notes.sorted(), scale.name)
            XCTAssertEqual(notes.last, 36 + 36, scale.name)
            XCTAssertEqual(Set(notes).count, notes.count, scale.name)
        }
        XCTAssertThrowsError(try LuaNote.scale("C8", kind: "major", octaves: 3))
        XCTAssertThrowsError(try LuaNote.chord("Hm", octave: 4))
    }

    // MARK: Tunes

    func testTunes() throws {
        let tune = try song("C4 D4:2 | - E4+G4:1/2 F:1.5", ["octave": 5, "transpose": 12])
        XCTAssertEqual(notes(tune), [[72, 0, 1], [74, 1, 2], [76, 4, 0.5], [79, 4, 0.5], [89, 4.5, 1.5]])
        XCTAssertEqual(tune.beats, 6)
        XCTAssertEqual(tune.seconds, 3)
        XCTAssertEqual(notes(try song("(Am):2 C", ["length": 0.25])), [[69, 0, 2], [72, 0, 2], [76, 0, 2], [60, 2, 0.25]])
        XCTAssertEqual(notes(try song("C C3", ["instrument": "bass"])), [[36, 0, 1], [48, 1, 1]])
        let drums = try song("kick snare", ["start": 1.0, "repeats": 2.0], song: ["repeats": 2.0])
        XCTAssertEqual(drums.tracks[0].notes.map(\.start), [1, 2, 3, 4, 6, 7, 8, 9])
        XCTAssertEqual(drums.beats, 10)
    }

    func testMistakesInTunes() throws {
        let lua = try LuaInterpreter()
        let mistakes = [
            "music.length('C4 X4')": "there is no note 'X4' (use a letter from A to G",
            "music.length('C4:0')": "'C4:0': the beats must be a number such as 2, 1.5 or 1/2",
            "music.length('C4:1/0')": "'C4:1/0': the beats",
            "music.length('C4:')": "'C4:': the beats",
            "music.length(':2')": "':2' is not a note",
            "music.length('C4+')": "there is no note ''",
            "music.length('(Xm)')": "there is no chord 'Xm'",
            "music.length('| |')": "the tune has no notes",
            "music.length({tune = {}})": "the tune has no notes",
            "music.length({})": "music.length: 'tune' is missing",
            "music.length({'C4', speed = 2})": "music.length: unknown argument 'speed'",
            "music.length({'C4', instrument = 'tuba'})": "there is no instrument 'tuba' (use piano, guitar",
            "music.length({'C4', tempo = 0})": "'tempo' must be from 10 to 500, not 0",
            "music.length({'C4', instrument = 'drums'})": "'C4' is not a drum (use kick, snare",
            "music.length({'G9', transpose = 1})": "the note 'G9' is too high when transposed",
            "music.length({tune = {5}})": "the note '5.0' is too low",
            "music.length({tune = {{'C4', beats = 'x'}}})": "'beats' must be a number, not a string",
            "music.length({tune = {{'C4', lenght = 2}}})": "a note has no field 'lenght' (use note, beats and volume)",
            "music.length({tune = {true}})": "a note must be a name such as \"C4\" or a number such as 60, not a boolean",
            "music.length({tracks = {}})": "'tracks' must be a list of tracks",
            "music.length({tracks = {{tune = 'C', tempo = 3}}})": "a track has no field 'tempo'",
            "music.length({tracks = {{tune = 'C'}}, name = 'x'})": "music.length: unknown argument 'name'",
            "music.length({tracks = {{tune = 'C'}}, instrument = 'flute'})": "'instrument' goes in each of a song's tracks",
            "music.length({'C4', repeats = 1e4})": "the music would last 83 minutes; the longest is 10",
            "music.length({'C4', repeats = 1.5})": "music.length: 'repeats' must be a whole number",
            "music.save({'C4', path = 'a.mp3'})": "-a.mp3: file access is not available",
            "music.save({'C4', path = 'a.wav', loop = true})": "music.save: unknown argument 'loop'",
            "music.scale({'C4', type = 'happy'})": "there is no scale 'happy' (use major, minor",
            "music.play('C4')": "-playing music is not available here [unavailable]",
        ]
        for (code, expected) in mistakes {
            let message = message(lua, code)
            XCTAssertTrue(message.hasPrefix(expected.hasPrefix("-") ? String(expected.dropFirst()) : "main:1: " + expected), "\(code): \(message)")
        }
    }

    func testListsAndSongs() throws {
        let lua = try LuaInterpreter()
        XCTAssertEqual(try lua.execute("""
            return music.length({tune = {60, "C4 D4", {"E4", 2}, {"C4", "E4"}, {note = {60, 64}, beats = 0.5, volume = 0.2},
                                {music.chord("Am"), 2}, music.chord("C"), {"-", 1.5}}}),
                   music.length({tempo = 60, tracks = {{tune = "C4", start = 3}, {tune = {60}, repeats = 2}}}),
                   music.length({tune = {tempo = 60, tracks = {{tune = "C4"}}}, tempo = 120, repeats = 4})
            """), [.number(5.5), .integer(4), .integer(2)])
    }

    /// The library does without the others.
    func testWithoutOtherLibraries() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: .music))
        XCTAssertEqual(try lua.execute("return music.length({'C4 D4', tempo = 60})"), [.integer(2)])
    }

    // MARK: Sound

    /// Every instrument plays in tune, over its whole range.
    func testInstrumentsAreInTune() throws {
        for (instrument, font) in LuaInstrument.allCases.flatMap({ [($0, nil), ($0, recorded)] }) where instrument != .drums {
            for name in ["E2", "C4", "A5"] {
                // Recorded bells are too high for that.
                if font != nil, name == "E2", instrument == .bells || instrument == .musicBox { continue }
                let wav = try song("\(name):2", ["instrument": instrument.rawValue]).render(instruments: font).start
                let sound = samples(wav)[4410..<26_460]
                let frequency = LuaTone.frequency(ofNote: name)!
                let right = strength(sound, at: frequency)
                XCTAssertGreaterThan(right, 0.002, "\(instrument) \(name)")
                // The note a semitone away is much weaker.
                for wrong in [frequency * 1.0595, frequency / 1.0595] {
                    XCTAssertGreaterThan(right, 3 * strength(sound, at: wrong), "\(instrument) \(name)")
                }
            }
        }
    }

    /// The note itself is the loudest part of a computed sound. When the fifth above
    /// its octave was, chords clashed.
    func testChordsDoNotClash() throws {
        for instrument in LuaInstrument.allCases where instrument != .drums {
            for name in ["G2", "C3", "E3", "B3", "G4", "E5"] {
                let sound = samples(try song("\(name):2", ["instrument": instrument.rawValue]).render(instruments: nil).start)[4410..<26_460]
                let frequency = LuaTone.frequency(ofNote: name)!
                let note = strength(sound, at: frequency)
                for partial in [3.0, 5, 6, 7] {
                    // The echo of the room changes each a little.
                    XCTAssertGreaterThan(note, 1.3 * strength(sound, at: frequency * partial),
                                         "\(instrument) \(name), partial \(partial)")
                }
            }
        }
    }

    func testEveryDrumAndExtremeNoteSounds() throws {
        for font in [nil, recorded] {
            for drum in LuaDrum.allCases {
                let sound = samples(try song(drum.rawValue).render(instruments: font).start)
                XCTAssertGreaterThan(sound.map(abs).max()!, 0.1, "\(drum) \(font == nil)")
            }
        }
        for (instrument, font) in LuaInstrument.allCases.flatMap({ [($0, nil), ($0, recorded)] }) where instrument != .drums {
            for tune in ["C0", "G9", "C4:1/100"] {
                // A string takes longer to start.
                if font != nil, tune == "C4:1/100" { continue }
                let sound = samples(try song(tune, ["instrument": instrument.rawValue], song: ["tempo": 500.0])
                    .render(instruments: font).start)
                XCTAssertGreaterThan(sound.map(abs).max()!, font == nil ? 0.05 : 0.004, "\(instrument) \(tune) \(font == nil)")
                XCTAssertEqual(sound.last!, 0, accuracy: 0.01)
            }
        }
    }

    func testTimingAndLoudness() throws {
        let tempo: [String: Any] = ["tempo": 60.0]
        // A second of silence, then a second of sound.
        let sound = samples(try song("- C4", ["instrument": "organ"], song: tempo).render(instruments: recorded).start)
        XCTAssertEqual(sound[..<44_100].map(abs).max(), 0)
        XCTAssertGreaterThan(sound[46_000..<80_000].map(abs).max()!, 0.2)
        // And the echo of the room.
        XCTAssertLessThan(sound.count, Int(3.7 * 44_100))
        // Many notes at once are not distorted.
        let many = Array(repeating: "C4+E4+G4+C5", count: 6).joined(separator: "+")
        let loud = try song(many, song: tempo).render().start
        XCTAssertEqual(max(samples(loud, -1).map(abs).max()!, samples(loud, 1).map(abs).max()!), 0.95, accuracy: 0.01)
        let quiet = samples(try song("C4", song: ["volume": 0.1]).render().start).map(abs).max()!
        XCTAssertEqual(quiet, samples(try song("C4").render().start).map(abs).max()! / 10, accuracy: 0.01)
    }

    /// Going round sounds the same as playing the tune again and again.
    func testLoops() throws {
        for (tune, instrument, font) in [("C4 E4", "bells", nil), ("C4 E4 G4 -", "organ", recorded),
                                         ("kick hat:1/3", "drums", recorded)] {
            let options = ["instrument": instrument]
            let music = try song(tune, options, song: ["loop": true, "tempo": 240.0, "volume": 0.2]).render(instruments: font)
            let start = samples(music.start), loop = samples(try XCTUnwrap(music.loop))
            let length = Int(music.seconds * 44_100 + 0.5)
            XCTAssertEqual(loop.count, length)
            XCTAssertEqual(start.count % length, 0)
            let played = start + loop + loop
            let again = samples(try song(tune, options, song: ["repeats": 20.0, "tempo": 240.0, "volume": 0.2])
                .render(instruments: font).start)
            // Both leave the same room for loud places.
            let ratio = again[..<length].map(abs).max()! / played[..<length].map(abs).max()!
            var difference: Float = 0
            for i in played.indices { difference = max(difference, abs(played[i] * ratio - again[i])) }
            XCTAssertLessThan(difference, 0.001, tune)
        }
        // Shorter than what rings on.
        XCTAssertNotNil(try song("C4:1/8", ["instrument": "bells"], song: ["loop": true, "tempo": 500.0]).render().loop)
    }

    func testRenderingStops() throws {
        XCTAssertThrowsError(try song("C4 D4").render(keepGoing: { false })) { XCTAssertTrue($0 is Stopped) }
    }

    /// Three minutes of a band take a moment, not minutes.
    func testLongSongsAreQuick() throws {
        let start = Date()
        let tune: [String: Any] = ["items": [Array(repeating: "C4 E4 G4 B4 A4 F4 D4 G4", count: 45).joined(separator: " ")]]
        let request: [String: Any] = ["tracks": ["piano", "strings", "guitar"].map { tune.merging(["instrument": $0]) { $1 } }]
        let music = try LuaSong(request).render(instruments: recorded)
        XCTAssertEqual(music.seconds, 180)
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
    }

    // MARK: Instruments of a script

    /// The app's own font, read as one of a script.
    func testSoundFonts() throws {
        let directory = try folder()
        try FileManager.default.copyItem(at: recorded, to: directory.appendingPathComponent("band.sf2"))
        let lua = try LuaInterpreter(configuration: LuaConfiguration(fileAccess: [LuaFileAccess(directory)]))
        XCTAssertEqual(try lua.execute("""
            local names = music.instruments("band.sf2")
            local flute = music.instrument({"band.sf2", name = "flute"})
            local first = music.instrument("band.sf2")
            local kit = music.instrument({"band.sf2", bank = 128})
            music.save({tempo = 120, tracks = {{tune = "A5:2", instrument = flute}}, path = "a.wav"})
            music.save({"A5:2", path = "a.mid", instrument = flute})
            music.save({"kick C2", path = "b.wav", instrument = kit})
            return #names, flute.name, first.name, kit.name
            """), [.integer(11), .string("Flute"), .string("Piano"), .string("Drums")])
        // The same as the flute of the app.
        let own = try song("A5:2", ["instrument": "flute"]).render(instruments: recorded).start
        XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent("a.wav")), own)
        XCTAssertTrue(try Data(contentsOf: directory.appendingPathComponent("a.mid")).contains(73))
        XCTAssertGreaterThan(samples(try Data(contentsOf: directory.appendingPathComponent("b.wav"))).map(abs).max()!, 0.1)
        let mistakes = [
            "music.instrument({'band.sf2', name = 'tuba'})": "-band.sf2 has no such instrument (music.instruments(\"band.sf2\")",
            "music.instrument('no.sf2')": "-no.sf2: cannot be read",
            "music.instruments('a.wav')": "'a.wav' is not a SoundFont (.sf2) file",
            "music.instrument({'band.sf2', note = 'C4'})": "music.instrument: 'note' is only for recordings",
            "music.instrument('../band.sf2')": "-../band.sf2: ",
        ]
        for (code, expected) in mistakes {
            let message = message(lua, code)
            XCTAssertTrue(message.hasPrefix(expected.hasPrefix("-") ? String(expected.dropFirst()) : "main:1: " + expected), "\(code): \(message)")
        }
    }

    /// Whatever is in a file, reading it ends well.
    func testDamagedSoundFonts() throws {
        let file = try folder().appendingPathComponent("a.sf2")
        // The end of the file has the tables.
        let whole = try Data(contentsOf: recorded)
        let small = LuaSoundFontCutter.cut(whole)
        var state = UInt32(5)
        func random(_ below: Int) -> Int {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Int(state >> 8) % below
        }
        var played = 0
        for turn in 0..<300 {
            var data = small
            if turn % 10 == 9 { data = data.prefix(random(data.count)) } else if turn > 0 {
                for _ in 0..<(1 + random(30)) { data[data.count - 1 - random(12_000)] = UInt8(random(256)) }
            }
            try Data(data).write(to: file)
            guard let font = try? LuaSoundFont(contentsOf: file) else { continue }
            for preset in font.presets.prefix(2) {
                guard let instrument = try? font.instrument(bank: preset.bank, program: preset.program) else { continue }
                for zone in instrument.zones(for: 28, velocity: 100).prefix(3) {
                    var sound = zone.sound(for: 28)
                    let step = zone.step(for: 28, rate: 44_100)
                    let count = min(luart_sampler_length(&sound, step, 0.1, 44_100), 20_000)
                    var out = [Float](repeating: 0, count: count)
                    zone.data.withUnsafeBytes {
                        luart_sampler_note(&sound, $0.bindMemory(to: UInt8.self).baseAddress! + zone.offset, step, 0.1,
                                           44_100, &out, count)
                    }
                    played += 1
                }
            }
        }
        XCTAssertGreaterThan(played, 50)
    }

    func testOwnRecordings() throws {
        let directory = try folder()
        // An A, a third of a second long, and a deep one.
        try wav(tone(440, seconds: 0.35)).write(to: directory.appendingPathComponent("high.wav"))
        try wav(tone(110, seconds: 1)).write(to: directory.appendingPathComponent("low.wav"))
        // This one says itself that it is an A4, and what to repeat.
        var hints = [UInt8](repeating: 0, count: 60)
        hints[12] = 69
        hints[28] = 1
        (hints[44], hints[45], hints[48], hints[49]) = (0x88, 0x13, 0x57, 0x1B)  // 5000 to 6999
        try wav(tone(441, seconds: 0.4), extra: Array("smpl".utf8) + [60, 0, 0, 0] + hints)
            .write(to: directory.appendingPathComponent("hints.wav"))
        let lua = try LuaInterpreter(configuration: LuaConfiguration(fileAccess: [LuaFileAccess(directory)]))
        try lua.execute("""
            local high = music.instrument({"high.wav", note = "A4"})
            music.save({"E5:4", path = "short.wav", instrument = high})
            local long = music.instrument({"high.wav", note = 69, loop = true, release = 0.1})
            music.save({"E5:4", path = "long.wav", instrument = long})
            local both = music.instrument({recordings = {A4 = "high.wav", A2 = "low.wav", kick = "low.wav"}, loop = {0.1, 0.3}})
            music.save({"E3:2 A4:2", path = "both.wav", instrument = both})
            music.save({"kick", path = "kick.wav", instrument = both})
            music.save({"A4:4", path = "hints2.wav", instrument = music.instrument("hints.wav")})
            """)
        func saved(_ name: String) throws -> [Float] {
            samples(try Data(contentsOf: directory.appendingPathComponent(name)))
        }
        func pitch(_ sound: ArraySlice<Float>, _ note: String) -> Double {
            let right = LuaTone.frequency(ofNote: note)!
            return strength(sound, at: right) / max(strength(sound, at: right * 1.0595), strength(sound, at: right / 1.0595))
        }
        let short = try saved("short.wav"), long = try saved("long.wav")
        XCTAssertGreaterThan(pitch(short[..<9000], "E5"), 3)
        XCTAssertLessThan(short[44_100..<66_150].map(abs).max()!, 0.03, "it is over")
        XCTAssertGreaterThan(pitch(long[44_100..<66_150], "E5"), 3)
        XCTAssertGreaterThan(long[44_100..<66_150].map(abs).max()!, 0.2)
        // Whoever records does not start at once.
        try wav([Float](repeating: 0.001, count: 11_025) + tone(440, seconds: 0.5)).write(to: directory.appendingPathComponent("late.wav"))
        try lua.execute("music.save({'A4', path = 'late2.wav', instrument = music.instrument({'late.wav', note = 'A4'})})")
        XCTAssertGreaterThan(try saved("late2.wav")[..<2000].map(abs).max()!, 0.1)
        let both = try saved("both.wav")
        XCTAssertGreaterThan(pitch(both[10_000..<40_000], "E3"), 3)
        XCTAssertGreaterThan(pitch(both[50_000..<80_000], "A4"), 3)
        XCTAssertGreaterThan(pitch(try saved("kick.wav")[..<30_000], "A2"), 3)
        XCTAssertGreaterThan(pitch(try saved("hints2.wav")[44_100..<66_150], "A4"), 3)

        try Data("no sound".utf8).write(to: directory.appendingPathComponent("text.wav"))
        let mistakes = [
            "music.instrument()": "music.instrument needs a 'path' or 'recordings'",
            "music.instrument('no.wav')": "-no.wav: ",
            "music.instrument('text.wav')": "-text.wav: it is not a",
            "music.instrument({recordings = {H4 = 'high.wav'}})": "there is no note 'H4'",
            "music.instrument({recordings = {'high.wav'}})": "'note' must be from 12 to 127, not 1",
            "music.instrument({recordings = {}})": "there are no recordings",
            "music.instrument({'high.wav', loop = {0.3, 0.1}})": "'loop' must start before it ends",
            "music.instrument({'high.wav', loop = {0.1, 9}})": "high.wav: the loop must be within the 0.35 seconds",
            "music.instrument({'high.wav', speed = 1})": "music.instrument: unknown argument 'speed'",
            "music.length({'C4', instrument = 5})": "there is no instrument '5'",
            "music.length({'C4', instrument = {}})": "music.length: 'instrument' must be a string or an instrument, not a table",
            "music.length({'C4', instrument = music.instrument({recordings = {kick = 'low.wav'}})})": "'C4' is not a drum",
        ]
        for (code, expected) in mistakes {
            let message = message(lua, code)
            XCTAssertTrue(message.hasPrefix(expected.hasPrefix("-") ? String(expected.dropFirst()) : "main:1: " + expected), "\(code): \(message)")
        }
    }

    /// 8 to 32 bits, whole and decimal, one and two channels.
    func testKindsOfWAV() throws {
        let directory = try folder()
        func bytes(_ value: Int, _ count: Int) -> [UInt8] { (0..<count).map { UInt8((value >> ($0 * 8)) & 255) } }
        for (kind, bits, channels) in [(1, 8, 1), (1, 16, 2), (1, 24, 2), (1, 32, 1), (3, 32, 2), (3, 64, 1)] {
            var body: [UInt8] = []
            for value in tone(440, seconds: 0.5) {
                let one: [UInt8]
                if kind == 3 {
                    one = bits == 32 ? bytes(Int(value.bitPattern), 4) : bytes(Int(bitPattern: UInt(Double(value).bitPattern)), 8)
                } else if bits == 8 {
                    one = [UInt8(128 + (value * 127).rounded())]
                } else {
                    one = bytes(Int(Double(value) * pow(2, Double(bits - 1))), bits / 8)
                }
                for _ in 0..<channels { body += one }
            }
            let format = bytes(kind, 2) + bytes(channels, 2) + bytes(22_050, 4) + bytes(0, 4) + bytes(0, 2) + bytes(bits, 2)
            let file = Array("RIFF".utf8) + bytes(0, 4) + Array("WAVEfmt ".utf8) + bytes(16, 4) + format
                + Array("data".utf8) + bytes(body.count, 4) + body
            let url = directory.appendingPathComponent("a.wav")
            try Data(file).write(to: url)
            let recording = try LuaRecording(contentsOf: url)
            XCTAssertEqual(recording.count, 11_025)
            let values = (0..<recording.count).map {
                Float(Int16(bitPattern: UInt16(recording.data[2 * $0]) | UInt16(recording.data[2 * $0 + 1]) << 8)) / 32_767
            }
            for (value, expected) in zip(values, tone(440, seconds: 0.5)) {
                guard abs(value - expected * 1.4) < 0.02 else { return XCTFail("\(kind) \(bits) \(channels)") }
            }
        }
    }

    // MARK: Files

    func testSaving() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("music-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let lua = try LuaInterpreter(configuration: LuaConfiguration(fileAccess: [LuaFileAccess(directory)]))
        XCTAssertEqual(try lua.execute("return music.save({'C4', path = 'a.wav'}), music.save({'C4', path = 'a.mid'})"),
                       [.string("a.wav"), .string("a.mid")])
        let wav = try Data(contentsOf: directory.appendingPathComponent("a.wav"))
        XCTAssertEqual(wav.prefix(4), Data("RIFF".utf8))
        XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent("a.mid")).prefix(4), Data("MThd".utf8))
        XCTAssertEqual(message(lua, "music.save({'C4', path = 'a.mp3'})"), "main:1: a.mp3: the name must end in .wav or .mid")
        XCTAssertTrue(message(lua, "music.save({'C4', path = '../a.wav'})").hasPrefix("../a.wav: "))
    }

    func testMIDI() throws {
        let request: [String: Any] = ["tempo": 60.0, "tracks": [
            ["items": ["C4 C4"], "instrument": "flute"], ["items": ["kick:2"], "instrument": "drums"],
        ] as [[String: Any]]]
        let header: [UInt8] = [0x4D, 0x54, 0x68, 0x64, 0, 0, 0, 6, 0, 1, 0, 3, 1, 224]
        let name: [UInt8] = [0x4D, 0x54, 0x72, 0x6B]
        let tempo: [UInt8] = [0, 0, 0, 11, 0, 255, 81, 3, 15, 66, 64, 0, 255, 47, 0]
        let note: [UInt8] = [0, 0x90, 60, 100, 0x83, 0x60, 0x80, 60, 0]
        let flute: [UInt8] = [0, 0, 0, 25, 0, 0xC0, 73] + note + note + [0, 255, 47, 0]
        let drums: [UInt8] = [0, 0, 0, 13, 0, 0x99, 36, 100, 0x87, 0x40, 0x89, 36, 0, 0, 255, 47, 0]
        let expected: [UInt8] = header + name + tempo + name + flute + name + drums
        XCTAssertEqual([UInt8](try LuaSong(request).midi()), expected)
    }

    // MARK: Playing

    func testPlaying() throws {
        let player = FakeMusicPlayer()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(music: player))
        let started = Date()
        XCTAssertEqual(try lua.execute("""
            local done = music.play({"C4 D4", tempo = 500})
            assert(not done:is_playing() and done:beat() == nil)
            local first = music.play({"C4:8", wait = false})
            local endless = music.play({"kick", loop = true, wait = false})
            assert(first:is_playing() and endless:is_playing())
            assert(first:beat() < 4 and endless:beat() < 1)
            first:stop()
            first:stop()
            local result = {first:is_playing(), endless:is_playing()}
            music.stop()
            return result[1], result[2], endless:is_playing()
            """), [.boolean(false), .boolean(true), .boolean(false)])
        XCTAssertGreaterThan(Date().timeIntervalSince(started), 0.24)
        XCTAssertEqual(player.log.all, ["play", "play", "play", "stop", "stop", "stop all"])
        XCTAssertEqual(player.played.map { $0.loop != nil }, [false, false, true])
        XCTAssertTrue(message(lua, "music.play({'C4', wait = false}).stop()").hasPrefix("main:1: bad self to 'stop'"))
    }

    /// Examples/ode-to-joy.lua: all its parts are equally long.
    func testExampleSong() throws {
        let player = FakeMusicPlayer()
        let source = try String(contentsOf: Self.repository.appendingPathComponent("Examples/ode-to-joy.lua"), encoding: .utf8)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(music: player))
        try lua.execute(source.replacingOccurrences(of: "music.play(song)", with: """
            for i, track in ipairs(song.tracks) do
              assert(music.length({tempo = 60, tracks = {track}}) == 64, "track " .. i)
            end
            music.play({song, wait = false})
            """))
        XCTAssertEqual(player.played.first!.seconds, 64 * 60 / 125, accuracy: 0.001)
    }

    func testStoppingAScriptThatPlays() throws {
        let player = FakeMusicPlayer()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(timeLimit: 0.5, music: player))
        XCTAssertThrowsError(try lua.execute("music.play({'C4', loop = true})"))
        XCTAssertEqual(player.log.all, ["play", "stop"])
    }
}
