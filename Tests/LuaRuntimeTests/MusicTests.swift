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

    /// The samples of a WAV file.
    private func samples(_ wav: Data) -> [Float] {
        let bytes = [UInt8](wav.dropFirst(44))
        return stride(from: 0, to: bytes.count - 1, by: 2).map {
            Float(Int16(bitPattern: UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8)) / 32_767
        }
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
            _ = try lua.execute(code, chunkName: "main")
            return "no error"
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
            "music.length{}": "the tune has no notes",
            "music.length(nil)": "a tune must be a string such as \"C4 E4 G4\" or a list of notes, not nil",
            "music.length('C4', {speed = 2})": "music.length has no option 'speed'",
            "music.length('C4', {instrument = 'tuba'})": "there is no instrument 'tuba' (use piano, guitar",
            "music.length('C4', {tempo = 0})": "'tempo' must be from 10 to 500, not 0",
            "music.length('C4', {instrument = 'drums'})": "'C4' is not a drum (use kick, snare",
            "music.length('G9', {transpose = 1})": "the note 'G9' is too high when transposed",
            "music.length{5}": "the note '5.0' is too low",
            "music.length{{'C4', beats = 'x'}}": "'beats' must be a number, not a string",
            "music.length{{'C4', lenght = 2}}": "a note has no field 'lenght' (use note, beats and volume)",
            "music.length{true}": "a note must be a name such as \"C4\" or a number such as 60, not a boolean",
            "music.length{tracks = {}}": "'tracks' must be a list of tracks",
            "music.length{tracks = {{tune = 'C', tempo = 3}}}": "a track has no field 'tempo'",
            "music.length({tracks = {{tune = 'C'}}, name = 'x'})": "a song has no field 'name'",
            "music.length({tracks = {{tune = 'C'}}}, {instrument = 'flute'})": "music.length has no option 'instrument'",
            "music.length('C4', {repeats = 1e4})": "the music would last 83 minutes; the longest is 10",
            "music.length('C4', {repeats = 1.5})": "'repeats' must be a whole number",
            "music.save('C4', 'a.mp3')": "",
            "music.save('C4', 'a.wav', {loop = true})": "music that never ends cannot be saved; use 'repeats'",
            "music.scale('C4', 'happy')": "there is no scale 'happy' (use major, minor",
            "music.play('C4')": "playing music is not available here",
        ]
        for (code, expected) in mistakes {
            let message = message(lua, code)
            XCTAssertTrue(message.hasPrefix("main:1: " + expected), "\(code): \(message)")
        }
    }

    func testListsAndSongs() throws {
        let lua = try LuaInterpreter()
        XCTAssertEqual(try lua.execute("""
            return music.length{60, "C4 D4", {"E4", 2}, {"C4", "E4"}, {note = {60, 64}, beats = 0.5, volume = 0.2},
                                {music.chord("Am"), 2}, music.chord("C"), {"-", 1.5}},
                   music.length({tempo = 60, tracks = {{tune = "C4", start = 3}, {tune = {60}, repeats = 2}}}),
                   music.length({tempo = 60, tracks = {{tune = "C4"}}}, {tempo = 120, repeats = 4})
            """), [.number(5.5), .integer(4), .integer(2)])
    }

    /// The library does without the others.
    func testWithoutOtherLibraries() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: .music))
        XCTAssertEqual(try lua.execute("return music.length('C4 D4', {tempo = 60})"), [.integer(2)])
    }

    // MARK: Sound

    /// Every instrument plays in tune, over its whole range.
    func testInstrumentsAreInTune() throws {
        for instrument in LuaInstrument.allCases where instrument != .drums {
            for name in ["E2", "C4", "A5"] {
                let wav = try song("\(name):2", ["instrument": instrument.rawValue]).render().start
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

    /// The note itself is the loudest part of its sound. When the fifth above
    /// its octave was, chords clashed.
    func testChordsDoNotClash() throws {
        for instrument in LuaInstrument.allCases where instrument != .drums {
            for name in ["G2", "C3", "E3", "B3", "G4", "E5"] {
                let sound = samples(try song("\(name):2", ["instrument": instrument.rawValue]).render().start)[4410..<26_460]
                let frequency = LuaTone.frequency(ofNote: name)!
                let note = strength(sound, at: frequency)
                for partial in [3.0, 5, 6, 7] {
                    XCTAssertGreaterThan(note, 1.8 * strength(sound, at: frequency * partial),
                                         "\(instrument) \(name), partial \(partial)")
                }
            }
        }
    }

    func testEveryDrumAndExtremeNoteSounds() throws {
        for drum in LuaDrum.allCases {
            let sound = samples(try song(drum.rawValue).render().start)
            XCTAssertGreaterThan(sound.map(abs).max()!, 0.2, drum.rawValue)
        }
        for instrument in LuaInstrument.allCases where instrument != .drums {
            for tune in ["C0", "G9", "C4:1/100"] {
                let sound = samples(try song(tune, ["instrument": instrument.rawValue], song: ["tempo": 500.0]).render().start)
                XCTAssertGreaterThan(sound.map(abs).max()!, 0.05, "\(instrument) \(tune)")
                XCTAssertEqual(sound.last!, 0, accuracy: 0.01)
            }
        }
    }

    func testTimingAndLoudness() throws {
        let tempo: [String: Any] = ["tempo": 60.0]
        // A second of silence, then a second of sound.
        let sound = samples(try song("- C4", ["instrument": "organ"], song: tempo).render().start)
        XCTAssertEqual(sound[..<44_100].map(abs).max(), 0)
        XCTAssertGreaterThan(sound[46_000..<80_000].map(abs).max()!, 0.2)
        XCTAssertLessThan(sound.count, Int(2.2 * 44_100))
        // Many notes at once are not distorted.
        let many = Array(repeating: "C4+E4+G4+C5", count: 6).joined(separator: "+")
        XCTAssertEqual(samples(try song(many, song: tempo).render().start).map(abs).max()!, 0.95, accuracy: 0.01)
        let quiet = samples(try song("C4", song: ["volume": 0.1]).render().start).map(abs).max()!
        XCTAssertEqual(quiet, samples(try song("C4").render().start).map(abs).max()! / 10, accuracy: 0.01)
    }

    /// Going round sounds the same as playing the tune again and again.
    func testLoops() throws {
        for (tune, instrument) in [("C4 E4", "bells"), ("C4 E4 G4 -", "organ"), ("kick hat:1/3", "drums")] {
            let options = ["instrument": instrument]
            let music = try song(tune, options, song: ["loop": true, "tempo": 240.0, "volume": 0.2]).render()
            let start = samples(music.start), loop = samples(try XCTUnwrap(music.loop))
            let length = Int(music.seconds * 44_100 + 0.5)
            XCTAssertEqual(loop.count, length)
            XCTAssertEqual(start.count % length, 0)
            let played = start + loop + loop
            let again = samples(try song(tune, options, song: ["repeats": 20.0, "tempo": 240.0, "volume": 0.2])
                .render().start)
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
        let music = try LuaSong(request).render()
        XCTAssertEqual(music.seconds, 180)
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
    }

    // MARK: Files

    func testSaving() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("music-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let lua = try LuaInterpreter(configuration: LuaConfiguration(fileAccess: [LuaFileAccess(directory)]))
        XCTAssertEqual(try lua.execute("return music.save('C4', 'a.wav'), music.save('C4', 'a.mid')"),
                       [.string("a.wav"), .string("a.mid")])
        let wav = try Data(contentsOf: directory.appendingPathComponent("a.wav"))
        XCTAssertEqual(wav.prefix(4), Data("RIFF".utf8))
        XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent("a.mid")).prefix(4), Data("MThd".utf8))
        XCTAssertEqual(message(lua, "music.save('C4', 'a.mp3')"), "main:1: a.mp3: the name must end in .wav or .mid")
        XCTAssertTrue(message(lua, "music.save('C4', '../a.wav')").hasPrefix("main:1: ../a.wav: "))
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
            local done = music.play("C4 D4", {tempo = 500})
            assert(not done:playing() and done:beat() == nil)
            local first = music.play("C4:8", {wait = false})
            local endless = music.play("kick", {loop = true, wait = false})
            assert(first:playing() and endless:playing())
            assert(first:beat() < 4 and endless:beat() < 1)
            first:stop()
            first:stop()
            local result = {first:playing(), endless:playing()}
            music.stop()
            return result[1], result[2], endless:playing()
            """), [.boolean(false), .boolean(true), .boolean(false)])
        XCTAssertGreaterThan(Date().timeIntervalSince(started), 0.24)
        XCTAssertEqual(player.log.all, ["play", "play", "play", "stop", "stop", "stop all"])
        XCTAssertEqual(player.played.map { $0.loop != nil }, [false, false, true])
        XCTAssertTrue(message(lua, "music.play('C4', {wait = false}).stop()").hasPrefix("main:1: bad self to 'stop'"))
    }

    /// Examples/ode-to-joy.lua: all its parts are equally long.
    func testExampleSong() throws {
        let player = FakeMusicPlayer()
        let source = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Examples/ode-to-joy.lua"),
            encoding: .utf8)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(music: player))
        try lua.execute(source.replacingOccurrences(of: "music.play(song)", with: """
            for i, track in ipairs(song.tracks) do
              assert(music.length{tempo = 60, tracks = {track}} == 64, "track " .. i)
            end
            music.play(song, {wait = false})
            """))
        XCTAssertEqual(player.played.first!.seconds, 64 * 60 / 132, accuracy: 0.001)
    }

    func testStoppingAScriptThatPlays() throws {
        let player = FakeMusicPlayer()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(timeLimit: 0.5, music: player))
        XCTAssertThrowsError(try lua.execute("music.play('C4', {loop = true})"))
        XCTAssertEqual(player.log.all, ["play", "stop"])
    }
}
