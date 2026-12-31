import CLua
import Foundation

/// An instrument that the `music` library has.
enum LuaInstrument: String, CaseIterable {
    case piano, guitar, bass, organ, strings, flute, brass, bells
    case musicBox = "music_box"
    case marimba, synth
    case drums

    /// `nil` for the drums, which are not one instrument.
    var synth: luart_instrument? {
        switch self {
        case .piano: return LUART_PIANO
        case .guitar: return LUART_GUITAR
        case .bass: return LUART_BASS
        case .organ: return LUART_ORGAN
        case .strings: return LUART_STRINGS
        case .flute: return LUART_FLUTE
        case .brass: return LUART_BRASS
        case .bells: return LUART_BELLS
        case .musicBox: return LUART_MUSIC_BOX
        case .marimba: return LUART_MARIMBA
        case .synth: return LUART_SYNTH
        case .drums: return nil
        }
    }

    /// The nearest of the General MIDI sounds, from 0.
    var program: UInt8 {
        switch self {
        case .piano, .drums: return 0
        case .guitar: return 24
        case .bass: return 32
        case .organ: return 19
        case .strings: return 48
        case .flute: return 73
        case .brass: return 61
        case .bells: return 9
        case .musicBox: return 10
        case .marimba: return 12
        case .synth: return 81
        }
    }

    /// Of notes without one.
    var octave: Int { self == .bass ? 2 : 4 }
}

enum LuaDrum: String, CaseIterable {
    case kick, snare, hat
    case openHat = "open_hat"
    case clap
    case highTom = "high_tom"
    case tom
    case lowTom = "low_tom"
    case crash, ride, cowbell, rim, shaker

    var synth: luart_drum {
        switch self {
        case .kick: return LUART_KICK
        case .snare: return LUART_SNARE
        case .hat: return LUART_HAT
        case .openHat: return LUART_OPEN_HAT
        case .clap: return LUART_CLAP
        case .highTom: return LUART_HIGH_TOM
        case .tom: return LUART_TOM
        case .lowTom: return LUART_LOW_TOM
        case .crash: return LUART_CRASH
        case .ride: return LUART_RIDE
        case .cowbell: return LUART_COWBELL
        case .rim: return LUART_RIM
        case .shaker: return LUART_SHAKER
        }
    }

    /// In General MIDI.
    var key: UInt8 {
        switch self {
        case .kick: return 36
        case .snare: return 38
        case .hat: return 42
        case .openHat: return 46
        case .clap: return 39
        case .highTom: return 50
        case .tom: return 47
        case .lowTom: return 45
        case .crash: return 49
        case .ride: return 51
        case .cowbell: return 56
        case .rim: return 37
        case .shaker: return 82
        }
    }
}

/// What a script wants to hear: the notes of every instrument, with times in
/// beats.
struct LuaSong {
    /// What plays a track.
    enum Instrument: Hashable {
        case own(LuaInstrument)
        case script(LuaInstrumentRequest)

        /// Of notes without one.
        var octave: Int {
            if case .own(let instrument) = self { return instrument.octave }
            return 4
        }
    }

    enum Sound: Hashable {
        /// By number; see `LuaNote`.
        case note(Instrument, Double)
        /// With the instrument of its track, which may have its own drums.
        case drum(LuaDrum, Instrument)
    }

    struct Note {
        var sound: Sound
        var start: Double
        var beats: Double
        var volume: Double
        /// Nobody plays exactly in time, or each note as loudly.
        var delay = 0.0
        var accent = 1.0
    }

    struct Track {
        var instrument: Instrument
        var notes: [Note] = []
        /// Its length, with the wait at the start.
        var beats = 0.0
    }

    var tracks: [Track] = []
    /// Beats a minute.
    var tempo = 120.0
    var volume = 1.0
    /// Whether it goes on until stopped.
    var loops = false
    var beats = 0.0

    var seconds: Double { beats * 60 / tempo }

    static let longest = 600.0
    private static let mostNotes = 50_000
    /// MIDI has 16 channels, of which one is for drums.
    private static let mostTracks = 15

    init(_ request: [String: Any]) throws {
        tempo = HostBridge.number(request["tempo"]) ?? tempo
        volume = HostBridge.number(request["volume"]) ?? volume
        loops = request["loop"] as? Bool ?? false
        let requests = request["tracks"] as? [[String: Any]] ?? []
        guard requests.count <= Self.mostTracks else {
            throw LuaServiceError("a song can have \(Self.mostTracks) tracks, not \(requests.count)")
        }
        tracks = try requests.map { try Track($0, tempo: tempo) }
        beats = tracks.map(\.beats).max() ?? 0
        // Again from the start, all together.
        let repeats = HostBridge.number(request["repeats"]) ?? 1
        try Self.check(seconds: beats * repeats * 60 / tempo,
                       notes: Double(tracks.reduce(0) { $0 + $1.notes.count }) * repeats)
        for i in tracks.indices { tracks[i].play(like: UInt32(i)) }
        for i in tracks.indices { tracks[i].notes = tracks[i].notes.repeated(Int(repeats), every: beats) }
        beats *= repeats
        guard beats > 0 else { throw LuaServiceError("the tune has no notes") }
    }

    fileprivate static func check(seconds: Double, notes: Double) throws {
        guard seconds <= longest else {
            throw LuaServiceError("the music would last \(Int(min(seconds, 1e9) / 60)) minutes; the longest is \(Int(longest / 60))")
        }
        guard notes <= Double(mostNotes) else { throw LuaServiceError("the music has more than \(mostNotes) notes") }
    }
}

private extension [LuaSong.Note] {
    func repeated(_ times: Int, every beats: Double) -> [LuaSong.Note] {
        guard times > 1 else { return self }
        return (0..<times).flatMap { turn in
            map { note in
                var note = note
                note.start += Double(turn) * beats
                return note
            }
        }
    }
}

extension LuaSong.Track {
    fileprivate init(_ request: [String: Any], tempo: Double) throws {
        let instrument: LuaSong.Instrument = try (request["instrument"] as? [String: Any])
            .map { .script(try LuaInstrumentRequest($0)) }
            ?? .own((request["instrument"] as? String).flatMap(LuaInstrument.init) ?? .piano)
        self.instrument = instrument
        let hasNotes: Bool
        switch instrument {
        case .own(let own): hasNotes = own != .drums
        case .script(let made): hasNotes = made.preset != nil || made.recordings.contains { $0.drum == nil }
        }
        let octave = HostBridge.number(request["octave"]).map { Int($0) } ?? instrument.octave
        let length = HostBridge.number(request["length"]) ?? 1
        let volume = HostBridge.number(request["volume"]) ?? 1
        let transpose = HostBridge.number(request["transpose"]) ?? 0
        var time = 0.0

        /// Adds notes that sound together; none is a rest.
        func add(_ sounds: [LuaSong.Sound], beats: Double?, volume own: Double = 1) {
            let beats = beats ?? length
            for sound in sounds {
                notes.append(LuaSong.Note(sound: sound, start: time, beats: beats, volume: volume * own))
            }
            time += beats
        }
        func note(_ number: Double, _ name: String) throws -> LuaSong.Sound {
            if !hasNotes {
                throw LuaServiceError("'\(name)' is not a drum (use \(LuaDrum.allCases.map(\.rawValue).joined(separator: ", ")))")
            }
            guard LuaNote.range.contains(number + transpose) else {
                throw LuaServiceError("the note '\(name)' is too \(number + transpose < 60 ? "low" : "high")"
                                      + (transpose == 0 ? "" : " when transposed"))
            }
            return .note(instrument, number + transpose)
        }
        /// What a name stands for: a note, a chord in brackets, a drum, or
        /// "-" for a rest.
        func sounds(_ name: Substring) throws -> [LuaSong.Sound] {
            if name == "-" { return [] }
            if let drum = LuaDrum(rawValue: String(name)) { return [.drum(drum, instrument)] }
            if name.hasPrefix("("), name.hasSuffix(")") {
                return try LuaNote.chord(name.dropFirst().dropLast(), octave: octave).map {
                    try note(Double(LuaNote.number(of: $0)!), String(name))
                }
            }
            guard let number = LuaNote.number(of: name, octave: octave) else {
                if !hasNotes { return [try note(0, String(name))] }
                throw LuaNote.unknown(name)
            }
            return [try note(Double(number), String(name))]
        }
        /// One word of a tune: notes joined by +, and their beats after a
        /// colon.
        func word(_ word: Substring) throws -> (sounds: [LuaSong.Sound], beats: Double?) {
            let parts = word.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count <= 2, !parts[0].isEmpty else { throw LuaServiceError("'\(word)' is not a note") }
            let all = try parts[0].split(separator: "+", omittingEmptySubsequences: false).flatMap(sounds)
            guard parts.count == 2 else { return (all, nil) }
            let numbers = parts[1].split(separator: "/", omittingEmptySubsequences: false).map { Double($0) }
            var beats = numbers[0] ?? 0
            if numbers.count == 2 { beats /= numbers[1] ?? 0 }
            guard numbers.count <= 2, beats.isFinite, (0.01...1000).contains(beats) else {
                throw LuaServiceError("'\(word)': the beats must be a number such as 2, 1.5 or 1/2")
            }
            return (all, beats)
        }

        for item in request["items"] as? [Any] ?? [] {
            if let text = item as? String {
                // Bar lines are for the reader.
                for part in text.split(whereSeparator: \.isWhitespace) where part != "|" {
                    let (sounds, beats) = try word(part)
                    add(sounds, beats: beats)
                }
            } else if let number = HostBridge.number(item) {
                add([try note(number, "\(number)")], beats: nil)
            } else if let fields = item as? [String: Any] {
                var together: [LuaSong.Sound] = []
                var beats = HostBridge.number(fields["beats"])
                for one in fields["notes"] as? [Any] ?? [] {
                    if let text = one as? String {
                        let (sounds, own) = try word(Substring(text))
                        together += sounds
                        beats = beats ?? own
                    } else if let number = HostBridge.number(one) {
                        together.append(try note(number, "\(number)"))
                    }
                }
                add(together, beats: beats, volume: HostBridge.number(fields["volume"]) ?? 1)
            }
        }

        let repeats = HostBridge.number(request["repeats"]) ?? 1
        let start = HostBridge.number(request["start"]) ?? 0
        try LuaSong.check(seconds: (start + time * repeats) * 60 / tempo, notes: Double(notes.count) * repeats)
        notes = notes.repeated(Int(repeats), every: time)
        for i in notes.indices { notes[i].start += start }
        beats = start + time * repeats
    }
}

extension LuaSong.Track {
    /// Makes small differences between the notes, the same each time.
    fileprivate mutating func play(like player: UInt32) {
        var state = player &* 7919 &+ 17
        /// From 0 to 1.
        func chance() -> Double {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Double(state >> 8) / 16_777_216
        }
        let isGuitar = instrument == .own(.guitar)
        var string = 0
        for i in notes.indices {
            let isChord = i > 0 && notes[i - 1].start == notes[i].start
            string = isChord ? string + 1 : 0
            notes[i].accent = 0.86 + 0.14 * chance()
            switch notes[i].sound {
            case .drum: notes[i].delay = 0.004 * chance()
            // A hand goes over the strings.
            case .note where isGuitar && isChord: notes[i].delay = notes[i - string].delay + 0.013 * Double(string)
            case .note: notes[i].delay = 0.01 * chance()
            }
        }
    }
}

// MARK: - Sound

/// Music as WAV files.
public struct LuaRenderedMusic: Sendable {
    /// Everything; for music that goes on until stopped, the first time or
    /// times round.
    public var start: Data
    /// What to repeat after `start`, without a gap. It differs from the first
    /// time as the last notes still ring when the first ones sound again.
    /// `nil` for music that ends.
    public var loop: Data?
    /// How long it lasts, once through and without the ringing of the last notes.
    public var seconds: TimeInterval
}

/// Plays music, for the `music` library.
public protocol LuaMusicPlayer: Sendable {
    /// Plays over the music that is playing already; returns once it has
    /// started. The id is a new one each time.
    func play(_ music: LuaRenderedMusic, id: String) async throws
    /// The seconds since the start; `nil` once it has ended, and the last
    /// notes too.
    func position(of id: String) -> TimeInterval?
    func stop(_ id: String)
    /// Stops all music, apart from last notes that are dying away. Called for
    /// `music.stop`, and by the app when a script ends.
    func stopAll()
}

/// Samples in memory outside Swift's arrays, which are slow in debug builds.
private final class Samples {
    let count: Int
    let values: UnsafeMutablePointer<Float>

    init(_ count: Int) throws {
        guard let memory = calloc(max(count, 1), MemoryLayout<Float>.stride) else {
            throw LuaServiceError("there is not enough memory for the music", .failed)
        }
        self.count = count
        values = memory.bindMemory(to: Float.self, capacity: max(count, 1))
    }

    deinit { free(values) }
}

/// Two channels.
private struct Mix {
    let left: Samples
    let right: Samples
    var count: Int { left.count }

    init(_ count: Int) throws {
        left = try Samples(count)
        right = try Samples(count)
    }

    var peak: Float { max(luart_synth_peak(left.values, count), luart_synth_peak(right.values, count)) }

    func add(_ other: Mix, from: Int = 0, count: Int, at place: Int) {
        luart_synth_add(left.values + place, other.left.values + from, count, 1)
        luart_synth_add(right.values + place, other.right.values + from, count, 1)
    }

    func wav(from start: Int = 0, count: Int, rate: Double, gain: Float) -> Data {
        var data = Data(count: luart_synth_wav_size(count))
        data.withUnsafeMutableBytes {
            luart_synth_wav(left.values + start, right.values + start, count, UInt32(rate), gain,
                            $0.bindMemory(to: UInt8.self).baseAddress)
        }
        return data
    }
}

extension LuaSong {
    private struct Key: Hashable {
        var sound: Sound
        /// Of the note, without what rings on.
        var frames: Int
        var velocity: Int
    }

    private struct Use {
        var at: Int
        var volume: Double
        var pan: Double
    }

    /// A sound of one channel, and where it comes from.
    private struct Part {
        var samples: Samples
        var pan = 0.0
        /// The computed instruments are louder than the recorded ones.
        var volume = 0.4
    }

    /// Recordings of the instruments, from the SoundFont of the app and the
    /// files of the script.
    private final class Players {
        private let font: LuaSoundFont?
        private var known: [Instrument: LuaSampledInstrument?] = [:]

        init(_ builtIn: URL?) { font = builtIn.flatMap { try? LuaSoundFont.open($0, isBuiltIn: true) } }

        /// `nil` when it has to be computed.
        func recordings(of instrument: Instrument) throws -> LuaSampledInstrument? {
            if let found = known[instrument] { return found }
            let found: LuaSampledInstrument?
            switch instrument {
            case .own(.synth): found = nil
            case .own(let own): found = try font?.instrument(bank: own == .drums ? 128 : 0, program: Int(own.program))
            case .script(let request): found = try request.load()
            }
            known[instrument] = .some(found)
            return found
        }
    }

    /// Where the players of a band sit, from left to right; drums and bass in
    /// the middle.
    private var seats: [Double] {
        let free = [0, -0.35, 0.35, -0.18, 0.18, -0.5, 0.5]
        var next = 0
        return tracks.map { track in
            if track.instrument == .own(.drums) || track.instrument == .own(.bass) { return 0 }
            defer { next += 1 }
            return free[next % free.count]
        }
    }

    /// Makes one note or stroke.
    private func parts(of key: Key, rate: Double, players: Players) throws -> [Part] {
        let seconds = Double(key.frames) / rate
        func computed(_ count: Int, _ make: (Samples) -> Int32) throws -> [Part] {
            let samples = try Samples(count)
            guard make(samples) != 0 else { throw LuaServiceError("there is not enough memory for the music", .failed) }
            return [Part(samples: samples)]
        }
        func recorded(_ zones: [LuaZone], note: Double, seconds: Double) throws -> [Part] {
            try zones.map { zone in
                var sound = zone.sound(for: note)
                let step = zone.step(for: note, rate: rate)
                let samples = try Samples(luart_sampler_length(&sound, step, seconds, rate))
                zone.data.withUnsafeBytes {
                    luart_sampler_note(&sound, $0.bindMemory(to: UInt8.self).baseAddress! + zone.offset, step, seconds,
                                       rate, samples.values, samples.count)
                }
                return Part(samples: samples, pan: zone.pan, volume: 1)
            }
        }
        switch key.sound {
        case .note(let instrument, let number):
            if let recordings = try players.recordings(of: instrument) {
                return try recorded(recordings.zones(for: number, velocity: key.velocity), note: number, seconds: seconds)
            }
            guard case .own(let own) = instrument, let synth = own.synth else { return [] }
            return try computed(key.frames + Int(luart_synth_tail(synth) * rate)) {
                luart_synth_note(synth, LuaNote.frequency(of: number), seconds, rate, $0.values, $0.count)
            }
        case .drum(let drum, let instrument):
            // Drums ring out, however short the beat; those that go round do not.
            func stroke(_ zones: [LuaZone], _ note: Double) throws -> [Part] {
                try zones.flatMap { try recorded([$0], note: note, seconds: $0.sound.loop_end > 0 ? seconds : 8) }
            }
            if case .script(let request) = instrument, request.isKit || request.drums.contains(drum),
               let recordings = try players.recordings(of: instrument) {
                if let own = recordings.drums[drum] { return try stroke([own], own.root) }
                return try stroke(recordings.zones(for: Double(drum.key), velocity: key.velocity), Double(drum.key))
            }
            if let kit = try players.recordings(of: .own(.drums)) {
                return try stroke(kit.zones(for: Double(drum.key), velocity: key.velocity), Double(drum.key))
            }
            return try computed(Int(luart_synth_drum_length(drum.synth) * rate)) {
                luart_synth_drum(drum.synth, rate, $0.values, $0.count)
            }
        }
    }

    /// Makes the sound. `instruments` is the SoundFont of the app's own
    /// instruments. Asks `keepGoing` now and then whether to go on.
    func render(rate: Double = 44_100, instruments: URL? = LuaSoundFont.builtIn,
                keepGoing: () -> Bool = { true }) throws -> LuaRenderedMusic {
        let perBeat = 60 / tempo * rate
        let length = max(1, Int((beats * perBeat).rounded()))
        // Each sound is made once, however often it occurs.
        var uses: [Key: [Use]] = [:]
        for (track, seat) in zip(tracks, seats) {
            for note in track.notes where note.volume > 0 {
                // Those who recorded several strengths made volume the square
                // of the velocity.
                let key = Key(sound: note.sound, frames: Int((note.beats * perBeat).rounded()),
                              velocity: max(1, Int((100 * note.volume.squareRoot()).rounded())))
                uses[key, default: []].append(Use(at: Int((note.start * perBeat + note.delay * rate).rounded()),
                                                  volume: note.volume * note.accent, pan: seat))
            }
        }
        let players = Players(instruments)
        // The notes, and the room's echo after them.
        var mix = try Mix(length)
        var last = length
        for (key, places) in uses {
            guard keepGoing() else { throw Stopped() }
            for part in try parts(of: key, rate: rate, players: players) {
                let count = part.samples.count
                let end = places.map(\.at).max()! + count
                if end > mix.count {
                    // Room for more to come, as it has to be copied.
                    let larger = try Mix(end + Int(rate))
                    larger.add(mix, count: mix.count, at: 0)
                    mix = larger
                }
                last = max(last, end)
                for place in places {
                    // The same loudness from everywhere.
                    let angle = (max(-1, min(1, part.pan + place.pan)) + 1) * Double.pi / 4
                    let volume = part.volume * place.volume * 2.0.squareRoot()
                    luart_synth_add(mix.left.values + place.at, part.samples.values, count, Float(volume * cos(angle)))
                    luart_synth_add(mix.right.values + place.at, part.samples.values, count, Float(volume * sin(angle)))
                }
            }
        }
        guard keepGoing() else { throw Stopped() }
        let end = last + Int(luart_sampler_room_tail() * rate)
        if end > mix.count {
            let larger = try Mix(end)
            larger.add(mix, count: last, at: 0)
            mix = larger
        }
        guard luart_sampler_room(mix.left.values, mix.right.values, end, rate, Self.echo) != 0 else {
            throw LuaServiceError("there is not enough memory for the music", .failed)
        }
        guard keepGoing() else { throw Stopped() }
        let seconds = Double(length) / rate
        // A single note is not as loud as a band, which must not be distorted.
        func gain(_ peak: Float) -> Float { Float(volume * min(1.8, peak > 0 ? 0.95 / Double(peak) : 1)) }
        guard loops else {
            return LuaRenderedMusic(start: mix.wav(count: end, rate: rate, gain: gain(mix.peak)), loop: nil, seconds: seconds)
        }
        // Each time round, what still rings from the earlier ones comes on
        // top, until it is always the same.
        let rounds = (end + length - 1) / length
        let all = try Mix(rounds * length)
        for round in 0..<rounds {
            let from = round * length
            if round > 0 { all.add(all, from: from - length, count: length, at: from) }
            all.add(mix, from: from, count: min(length, end - from), at: from)
        }
        let same = (rounds - 1) * length
        let level = gain(all.peak)
        return LuaRenderedMusic(start: all.wav(count: max(same, length), rate: rate, gain: level),
                                loop: all.wav(from: same, count: length, rate: rate, gain: level), seconds: seconds)
    }

    /// How much there is of the room.
    private static let echo: Float = 0.4

    /// A MIDI file, which music apps can open.
    func midi() -> Data {
        let ticks = 480.0
        func number(_ value: Int, bytes: Int) -> [UInt8] {
            (0..<bytes).reversed().map { UInt8((value >> ($0 * 8)) & 255) }
        }
        func chunk(_ name: String, _ body: [UInt8]) -> [UInt8] { Array(name.utf8) + number(body.count, bytes: 4) + body }
        /// Seven bits a byte, with the top bit set in all but the last.
        func delta(_ value: Int) -> [UInt8] {
            var bytes = [UInt8(value & 127)]
            var rest = value >> 7
            while rest > 0 {
                bytes.insert(UInt8(rest & 127) | 128, at: 0)
                rest >>= 7
            }
            return bytes
        }
        let end = Int((beats * ticks).rounded())
        let mode = [0, 255, 81, 3].map(UInt8.init) + number(Int((60_000_000 / tempo).rounded()), bytes: 3)
        var file = chunk("MThd", number(1, bytes: 2) + number(tracks.count + 1, bytes: 2) + number(Int(ticks), bytes: 2))
        file += chunk("MTrk", mode + delta(0) + [255, 47, 0])
        for (index, track) in tracks.enumerated() {
            var channel = UInt8(index < 9 ? index : index + 1)
            var program = UInt8(0)
            switch track.instrument {
            case .own(let own): program = own.program
            case .script(let made) where made.isKit: channel = 9
            case .script(let made): program = UInt8(max(0, min(127, made.preset?.program ?? 0)))
            }
            var events: [(tick: Int, order: Int, bytes: [UInt8])] = []
            if channel != 9, track.instrument != .own(.drums) { events.append((0, 0, [0xC0 | channel, program])) }
            for note in track.notes {
                let on = Int((note.start * ticks).rounded())
                let off = max(on + 1, Int(((note.start + note.beats) * ticks).rounded()))
                let strength = UInt8(min(127, (note.volume * volume * 100).rounded()))
                guard strength > 0 else { continue }
                let (place, key): (UInt8, UInt8)
                switch note.sound {
                case .note(_, let number): (place, key) = (channel, UInt8(min(127, number.rounded())))
                case .drum(let drum, _): (place, key) = (9, drum.key)
                }
                // Notes end before the same ones sound again.
                events.append((on, 2, [0x90 | place, key, strength]))
                events.append((off, 1, [0x80 | place, key, 0]))
            }
            events.sort { ($0.tick, $0.order) < ($1.tick, $1.order) }
            var body: [UInt8] = []
            var now = 0
            for event in events {
                body += delta(event.tick - now) + event.bytes
                now = event.tick
            }
            file += chunk("MTrk", body + delta(max(0, end - now)) + [255, 47, 0])
        }
        return Data(file)
    }
}

// MARK: - Requests

extension HostBridge {
    /// Finds the instrument in a SoundFont that a script asks for, or checks
    /// that its recordings can be played. Answers with the name.
    private static func instrument(_ request: [String: Any]) throws -> [String: Any] {
        guard let path = request["font"] as? String else {
            _ = try LuaInstrumentRequest(request).load()
            return [:]
        }
        let file = request["file"] as? String ?? ""
        let font = try LuaInstrumentRequest.font(path, file: file)
        let bank = number(request["bank"]).map { Int($0) }, program = number(request["program"]).map { Int($0) }
        var found = font.presets.filter { (bank ?? $0.bank) == $0.bank && (program ?? $0.program) == $0.program }
        if let name = (request["name"] as? String)?.lowercased() {
            // Better the whole name than a part of it.
            let named = found.filter { $0.name.lowercased() == name }
            found = named.isEmpty ? found.filter { $0.name.lowercased().contains(name) } : named
        }
        guard let preset = found.first else {
            throw LuaServiceError("\(file) has no such instrument (music.instruments(\"\(file)\") lists them)", .notFound)
        }
        var made = request
        made["bank"] = preset.bank
        made["program"] = preset.program
        _ = try LuaInstrumentRequest(made).load()
        return ["name": preset.name, "bank": preset.bank, "program": preset.program]
    }

    static func music(_ call: String, _ request: [String: Any], player: (any LuaMusicPlayer)?, instruments: URL?,
                      keepGoing: () -> Bool) throws -> Answer {
        let name = request["name"] as? String ?? ""
        switch call {
        case "chord":
            return Answer(value: try LuaNote.chord(name, octave: Int(number(request["octave"]) ?? 4)))
        case "scale":
            return Answer(value: try LuaNote.scale(name, kind: request["type"] as? String ?? "major",
                                                   octaves: Int(number(request["octaves"]) ?? 1)))
        case "number":
            guard let note = LuaNote.number(of: name) else { throw LuaNote.unknown(name) }
            return Answer(value: note)
        case "name":
            return Answer(value: LuaNote.name(of: Int((number(request["number"]) ?? 60).rounded())))
        case "pitch":
            if let note = request["note"] as? String {
                guard let number = LuaNote.number(of: note) else { throw LuaNote.unknown(note) }
                return Answer(value: LuaNote.frequency(of: Double(number)))
            }
            return Answer(value: LuaNote.frequency(of: number(request["note"]) ?? 69))
        case "length":
            return Answer(value: try LuaSong(request).seconds)
        case "is_font":
            return Answer(value: ["sf2", "sf3"].contains(URL(fileURLWithPath: name).pathExtension.lowercased()))
        case "presets":
            let font = try LuaInstrumentRequest.font(request["path"] as? String ?? "", file: name)
            return Answer(value: font.presets.map(\.name))
        case "instrument":
            return Answer(value: try instrument(request))
        case "save":
            let url = URL(fileURLWithPath: request["path"] as? String ?? "")
            let song = try LuaSong(request)
            let data: Data
            switch url.pathExtension.lowercased() {
            case "wav": data = try song.render(instruments: instruments, keepGoing: keepGoing).start
            case "mid", "midi": data = song.midi()
            default: return .failure("\(name): the name must end in .wav or .mid")
            }
            do {
                try data.write(to: url)
            } catch {
                return .failure("\(name): cannot be written: \(error.localizedDescription)", .writeFailed)
            }
            return Answer(value: name)
        default:
            break
        }

        guard let player else { return .failure("playing music is not available here", .unavailable) }
        let id = request["id"] as? String
        switch call {
        case "play":
            let song = try LuaSong(request)
            let music = try song.render(instruments: instruments, keepGoing: keepGoing)
            let id = UUID().uuidString
            do {
                try wait(keepGoing: keepGoing) { try await player.play(music, id: id) }
                // Until the last note ends; it may ring on, also while the
                // script plays something else.
                while request["wait"] as? Bool ?? true, let position = player.position(of: id),
                      song.loops || position < music.seconds {
                    guard keepGoing() else { throw Stopped() }
                    Thread.sleep(forTimeInterval: song.loops ? 0.05 : min(0.05, max(0.001, music.seconds - position)))
                }
            } catch {
                player.stop(id)
                throw error
            }
            return Answer(value: ["id": id, "seconds": music.seconds, "beats": song.beats] as [String: Any])
        case "position":
            return Answer(value: player.position(of: id ?? ""))
        case "stop":
            if let id { player.stop(id) } else { player.stopAll() }
            return Answer()
        default:
            return .failure("unknown music call '\(call)'")
        }
    }
}
