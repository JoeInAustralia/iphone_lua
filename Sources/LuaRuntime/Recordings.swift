import CLua
import Foundation
#if canImport(AVFoundation)
import AVFoundation
#endif

/// One recording as a SoundFont or a script's file has it, and the notes that
/// it is for.
struct LuaZone: Sendable {
    var keys: ClosedRange<Int> = 0...127
    var velocities: ClosedRange<Int> = 0...127
    /// The note that was recorded, in semitones.
    var root = 60.0
    /// How far notes are apart, in semitones.
    var spacing = 1.0
    var rate = 44_100.0
    /// From -1, left, to 1.
    var pan = 0.0
    /// Two bytes a sample, from `offset` on.
    var data = Data()
    var offset = 0
    var sound = luart_zone()
    /// Semitones above 60 make these shorter.
    var holdScale = 0.0
    var decayScale = 0.0

    /// How far to go in the recording for each sample of a note.
    func step(for note: Double, rate: Double) -> Double {
        pow(2, (note - root) * spacing / 12) * self.rate / rate
    }

    /// `sound` for a note.
    func sound(for note: Double) -> luart_zone {
        var sound = sound
        sound.hold *= pow(2, (60 - note) * holdScale / 1200)
        sound.decay *= pow(2, (60 - note) * decayScale / 1200)
        return sound
    }
}

/// What a track of a song plays: an instrument from a SoundFont, or a script's
/// own recordings.
struct LuaSampledInstrument: Sendable {
    var zones: [LuaZone]
    /// Recordings of drums, for their names in a tune.
    var drums: [LuaDrum: LuaZone] = [:]

    func zones(for note: Double, velocity: Int) -> [LuaZone] {
        let key = Int(note.rounded())
        return zones.filter { $0.keys.contains(key) && $0.velocities.contains(velocity) }
    }
}

// MARK: - SoundFont files

/// A SoundFont 2 file. Nothing in it is trusted: each number is checked before
/// it is used as a place in the file.
final class LuaSoundFont: @unchecked Sendable {
    struct Preset: Equatable {
        var name: String
        var bank: Int
        var program: Int
        fileprivate var zones: Range<Int>
    }

    /// In the order of banks and programs.
    let presets: [Preset]
    private let data: Data
    private var chunks: [String: Range<Int>] = [:]
    private let lock = NSLock()
    private var known: [Int: LuaSampledInstrument] = [:]

    /// The app's own, if this is the app.
    static let builtIn = Bundle.main.url(forResource: "Instruments", withExtension: "sf2")

    private static let lock = NSLock()
    private static var last: (url: URL, changed: Date?, font: LuaSoundFont)?
    private static var builtInFont: (url: URL, font: LuaSoundFont)?

    /// Keeps the app's own and the last one that a script used.
    static func open(_ url: URL, isBuiltIn: Bool = false) throws -> LuaSoundFont {
        try lock.withLock {
            if isBuiltIn {
                if let builtInFont, builtInFont.url == url { return builtInFont.font }
                let font = try LuaSoundFont(contentsOf: url)
                builtInFont = (url, font)
                return font
            }
            let changed = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
            if let last, last.url == url, last.changed == changed { return last.font }
            let font = try LuaSoundFont(contentsOf: url)
            last = (url, changed, font)
            return font
        }
    }

    init(contentsOf url: URL) throws {
        // Such files can be larger than the memory: only what is used is read.
        data = try Data(contentsOf: url, options: .alwaysMapped)
        guard data.count > 12, Self.text(data, 0, 4) == "RIFF", Self.text(data, 8, 4) == "sfbk" else {
            throw LuaServiceError("it is not a SoundFont (.sf2) file", .invalidData)
        }
        var lists = [12..<data.count]
        while let list = lists.popLast() {
            var at = list.lowerBound
            while at + 8 <= list.upperBound {
                let name = Self.text(data, at, 4)
                let body = at + 8..<min(at + 8 + Self.long(data, at + 4), list.upperBound)
                if name == "LIST", body.count >= 4 {
                    lists.append(body.lowerBound + 4..<body.upperBound)
                } else {
                    chunks[name] = body
                }
                at = body.upperBound + body.count % 2
            }
        }
        for name in ["phdr", "pbag", "pgen", "inst", "ibag", "igen", "shdr", "smpl"] where chunks[name] == nil {
            throw LuaServiceError("the SoundFont is damaged or of a kind that is not supported", .invalidData)
        }
        let headers = chunks["phdr"]!
        var presets: [Preset] = []
        // The last one only marks the end.
        for at in stride(from: headers.lowerBound, to: headers.upperBound - 75, by: 38) {
            let first = Self.word(data, at + 24), next = Self.word(data, at + 38 + 24)
            guard first < next else { continue }
            presets.append(Preset(name: Self.text(data, at, 20), bank: Self.word(data, at + 22),
                                  program: Self.word(data, at + 20), zones: first..<next))
        }
        self.presets = presets.sorted { ($0.bank, $0.program) < ($1.bank, $1.program) }
        guard !presets.isEmpty else { throw LuaServiceError("the SoundFont has no instruments", .invalidData) }
    }

    func instrument(bank: Int, program: Int) throws -> LuaSampledInstrument? {
        guard let preset = presets.first(where: { $0.bank == bank && $0.program == program }) else { return nil }
        return try lock.withLock {
            if let instrument = known[bank << 8 | program] { return instrument }
            let instrument = LuaSampledInstrument(zones: try zones(of: preset))
            known[bank << 8 | program] = instrument
            return instrument
        }
    }

    // MARK: Reading

    private static func word(_ data: Data, _ at: Int) -> Int {
        guard at >= 0, at + 2 <= data.count else { return 0 }
        return Int(data[at]) | Int(data[at + 1]) << 8
    }
    private static func long(_ data: Data, _ at: Int) -> Int { word(data, at) | word(data, at + 2) << 16 }
    private static func text(_ data: Data, _ at: Int, _ count: Int) -> String {
        guard at >= 0, at + count <= data.count else { return "" }
        let bytes = data[at..<at + count].prefix { $0 != 0 }
        return (String(bytes: bytes, encoding: .utf8) ?? String(bytes: bytes, encoding: .isoLatin1) ?? "")
            .trimmingCharacters(in: .whitespaces)
    }

    /// A number of a record; 0 when there is no such record.
    private func number(_ chunk: String, size: Int, _ index: Int, _ field: Int) -> Int {
        let place = chunks[chunk]!
        let at = place.lowerBound + index * size + field
        return index >= 0 && at + 2 <= place.upperBound ? Self.word(data, at) : 0
    }

    private typealias Values = [Int: Int]
    /// The numbers of the settings, called generators in the format.
    private enum Setting {
        static let vibrato = 6, cutoff = 8, resonance = 9, pan = 17, vibratoDelay = 23, vibratoSpeed = 24
        static let delay = 33, attack = 34, hold = 35, decay = 36, sustain = 37, release = 38
        static let holdScale = 39, decayScale = 40, instrument = 41, keys = 43, velocities = 44
        static let quieter = 48, semitones = 51, cents = 52, sample = 53, loops = 54, spacing = 56, root = 58
        /// They belong to one recording, so a preset cannot change them.
        static let onlyOfInstruments: Set = [0, 1, 2, 3, 4, 12, 45, 46, 47, 50, 53, 54, 57, 58]
    }

    /// The zones of a preset or instrument that name an instrument or sample
    /// (`link`), each with the settings that are for all of them.
    private func settings(_ bag: String, _ generators: String, _ zones: Range<Int>, link: Int) -> [Values] {
        var shared: Values = [:]
        var all: [Values] = []
        for zone in zones {
            var values: Values = [:]
            let first = number(bag, size: 4, zone, 0), end = number(bag, size: 4, zone + 1, 0)
            guard first <= end else { continue }
            for i in first..<end {
                values[number(generators, size: 4, i, 0)] = number(generators, size: 4, i, 2)
            }
            if values[link] != nil {
                all.append(shared.merging(values) { $1 })
            } else if zone == zones.lowerBound {
                shared = values
            }
        }
        return all
    }

    private func zones(of preset: Preset) throws -> [LuaZone] {
        var zones: [LuaZone] = []
        for outer in settings("pbag", "pgen", preset.zones, link: Setting.instrument) {
            let index = outer[Setting.instrument]!
            let first = number("inst", size: 22, index, 20), end = number("inst", size: 22, index + 1, 20)
            guard first < end else { continue }
            for inner in settings("ibag", "igen", first..<end, link: Setting.sample) {
                if let zone = try zone(outer, inner) { zones.append(zone) }
                guard zones.count < 5000 else { return zones }
            }
        }
        return zones
    }

    private func zone(_ outer: Values, _ inner: Values) throws -> LuaZone? {
        func signed(_ value: Int) -> Int { value > 32_767 ? value - 65_536 : value }
        /// The preset's settings come on top of the instrument's.
        func value(_ setting: Int, default normal: Int = 0) -> Double {
            Double(inner[setting].map(signed) ?? normal)
                + (Setting.onlyOfInstruments.contains(setting) ? 0 : Double(outer[setting].map(signed) ?? 0))
        }
        func seconds(_ setting: Int) -> Double {
            let value = value(setting, default: -12_000)
            return value <= -12_000 ? 0 : pow(2, min(value, 8000) / 1200)
        }
        func range(_ setting: Int) -> ClosedRange<Int>? {
            let a = outer[setting] ?? 0x7F00, b = inner[setting] ?? 0x7F00
            let low = max(a & 255, b & 255), high = min(a >> 8, b >> 8)
            return low <= high ? low...high : nil
        }
        guard let keys = range(Setting.keys), let velocities = range(Setting.velocities) else { return nil }

        let headers = chunks["shdr"]!, samples = chunks["smpl"]!
        let header = headers.lowerBound + inner[Setting.sample]! * 46
        guard header + 46 <= headers.upperBound else { return nil }
        func field(_ at: Int) -> Int { Self.long(data, header + at) }
        /// Fine and coarse shifts of the places in the recording.
        func moved(_ at: Int, _ fine: Int, _ coarse: Int) -> Int {
            field(at) + Int(value(fine)) + Int(value(coarse)) * 32_768
        }
        let kind = Self.word(data, header + 44)
        guard kind & 0x8000 == 0 else { return nil }  // in the ROM of a sound card
        guard kind & 0x10 == 0 else {
            throw LuaServiceError("the SoundFont is compressed (.sf3), which is not supported; use an .sf2 file", .invalidData)
        }
        let start = moved(20, 0, 4), end = moved(24, 1, 12)
        let rate = field(36)
        guard start >= 0, end - start >= 4, end <= samples.count / 2, (400...200_000).contains(rate) else { return nil }

        var zone = LuaZone(keys: keys, velocities: velocities)
        let recorded = inner[Setting.root].map(signed).flatMap { (0...127).contains($0) ? $0 : nil }
            ?? { $0 <= 127 ? $0 : 60 }(Int(data[header + 40]))
        let correction = Double(Int8(bitPattern: data[header + 41]))
        zone.spacing = value(Setting.spacing, default: 100) / 100
        let tuning = value(Setting.semitones) + (value(Setting.cents) + correction) / 100
        zone.root = Double(recorded)
        zone.rate = Double(rate) * pow(2, tuning / 12)
        zone.pan = max(-1, min(1, value(Setting.pan) / 500))
        zone.data = data
        zone.offset = samples.lowerBound + 2 * start
        zone.sound.count = UInt32(end - start)
        let mode = (inner[Setting.loops] ?? 0) & 3
        if mode & 1 == 1 {
            let from = moved(28, 2, 45) - start, to = moved(32, 3, 50) - start
            if from >= 0, to > from + 1, to <= end - start {
                zone.sound.loop_start = UInt32(from)
                zone.sound.loop_end = UInt32(to)
                zone.sound.loops_after = mode == 1 ? 1 : 0
            }
        }
        // The first sound cards made only 0.4 of the difference, and those who
        // make SoundFonts count on it. Half as loud leaves room for chords.
        zone.sound.gain = 0.5 * pow(10, -max(0, value(Setting.quieter)) * 0.4 / 200)
        zone.sound.delay = min(seconds(Setting.delay), 20)
        zone.sound.attack = min(seconds(Setting.attack), 100)
        zone.sound.hold = min(seconds(Setting.hold), 20)
        zone.sound.decay = seconds(Setting.decay)
        zone.sound.sustain = max(0, min(100, value(Setting.sustain) / 10))
        zone.sound.release = seconds(Setting.release)
        zone.holdScale = value(Setting.holdScale)
        zone.decayScale = value(Setting.decayScale)
        let cutoff = value(Setting.cutoff, default: 13_500)
        if cutoff < 13_500 {
            zone.sound.cutoff = 8.176 * pow(2, max(1500, cutoff) / 1200)
            zone.sound.resonance = max(0, min(40, value(Setting.resonance) / 10))
        }
        zone.sound.vibrato = max(-1200, min(1200, value(Setting.vibrato)))
        zone.sound.vibrato_delay = seconds(Setting.vibratoDelay)
        zone.sound.vibrato_speed = 8.176 * pow(2, max(-16_000, min(4500, value(Setting.vibratoSpeed))) / 1200)
        return zone
    }
}

// MARK: - A script's own recordings

/// A sound file as samples for `LuaZone`.
struct LuaRecording {
    var data: Data
    var rate: Double
    /// The note and the part to repeat, if the file says so.
    var note: Double?
    var loop: Range<Int>?

    var count: Int { data.count / 2 }

    private static let longest = 120.0

    init(contentsOf url: URL) throws {
        let file = try Data(contentsOf: url, options: .mappedIfSafe)
        if file.count > 12, file.prefix(4) == Data("RIFF".utf8), file[8..<12] == Data("WAVE".utf8),
           let recording = try Self(wav: file) {
            self = recording
            return
        }
        #if canImport(AVFoundation)
        do {
            let sound = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: true)
            let format = sound.processingFormat
            try Self.check(frames: Int(sound.length), rate: format.sampleRate)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sound.length)) else {
                throw LuaServiceError("there is not enough memory for the recording", .failed)
            }
            try sound.read(into: buffer)
            let list = buffer.audioBufferList.pointee.mBuffers
            guard let bytes = list.mData else { throw LuaServiceError("the recording is empty", .invalidData) }
            let size = 4 * Int(format.channelCount)
            let raw = Data(bytes: bytes, count: min(Int(list.mDataByteSize), Int(buffer.frameLength) * size))
            self.init(raw, channels: Int(format.channelCount), bytes: 4, isDecimal: true, rate: format.sampleRate)
        } catch let error as LuaServiceError {
            throw error
        } catch {
            throw LuaServiceError("it is not a sound file that can be read", .invalidData)
        }
        #else
        throw LuaServiceError("it is not a WAV file that can be read", .invalidData)
        #endif
    }

    private static func check(frames: Int, rate: Double) throws {
        guard frames >= 4 else { throw LuaServiceError("the recording is empty", .invalidData) }
        guard Double(frames) / rate <= longest else {
            throw LuaServiceError("the recording lasts more than \(Int(longest)) seconds", .invalidData)
        }
    }

    private init(_ raw: Data, channels: Int, bytes: Int, isDecimal: Bool, rate: Double) {
        let frames = raw.count / (channels * bytes)
        var samples = Data(count: 2 * frames)
        samples.withUnsafeMutableBytes { out in
            raw.withUnsafeBytes { from in
                luart_sampler_convert(from.bindMemory(to: UInt8.self).baseAddress, frames, Int32(channels), Int32(bytes),
                                      isDecimal ? 1 : 0, 0.7, out.bindMemory(to: UInt8.self).baseAddress)
            }
        }
        data = samples
        self.rate = rate
    }

    /// `nil` for a kind of WAV that iOS may know, such as a compressed one.
    private init?(wav file: Data) throws {
        func word(_ at: Int) -> Int { at + 2 <= file.count ? Int(file[at]) | Int(file[at + 1]) << 8 : 0 }
        func long(_ at: Int) -> Int { word(at) | word(at + 2) << 16 }
        var format = 0..<0, samples = 0..<0, hints = 0..<0
        var at = 12
        while at + 8 <= file.count {
            let body = at + 8..<min(at + 8 + long(at + 4), file.count)
            switch file[at..<at + 4] {
            case Data("fmt ".utf8): format = body
            case Data("data".utf8): samples = body
            case Data("smpl".utf8): hints = body
            default: break
            }
            at = body.upperBound + body.count % 2
        }
        guard format.count >= 16 else { return nil }
        var kind = word(format.lowerBound)
        if kind == 0xFFFE, format.count >= 26 { kind = word(format.lowerBound + 24) }
        let channels = word(format.lowerBound + 2), rate = Double(long(format.lowerBound + 4))
        let bits = word(format.lowerBound + 14), bytes = bits / 8
        guard kind == 1 && [8, 16, 24, 32].contains(bits) || kind == 3 && [32, 64].contains(bits),
              (1...16).contains(channels), (400...200_000).contains(rate) else { return nil }
        try Self.check(frames: samples.count / (channels * bytes), rate: rate)
        // A copy, so that it starts at 0.
        self.init(Data(file[samples]), channels: channels, bytes: bytes, isDecimal: kind == 3, rate: rate)
        if hints.count >= 36 {
            let key = long(hints.lowerBound + 12)
            // Many programs write 0 when they do not know.
            if (12...127).contains(key) { note = Double(key) + Double(long(hints.lowerBound + 16)) / 4_294_967_296 }
            if long(hints.lowerBound + 28) > 0, hints.count >= 60 {
                let from = long(hints.lowerBound + 44), to = long(hints.lowerBound + 48) + 1
                if from + 1 < to, to <= count { loop = from..<to }
            }
        }
    }

    /// Leaves out the silence before the sound; answers with its samples.
    mutating func trim() -> Int {
        let lead = max(0, edge(0.05) - Int(rate * 0.005))
        guard lead > 0, count - lead >= 4 else { return 0 }
        data = Data(data[(2 * lead)...])
        loop = loop.flatMap { $0.lowerBound >= lead ? $0.lowerBound - lead..<$0.upperBound - lead : nil }
        return lead
    }

    /// Where the sound starts, or ends.
    func edge(_ part: Double, last: Bool = false) -> Int {
        data.withUnsafeBytes {
            luart_sampler_edge($0.bindMemory(to: UInt8.self).baseAddress!, count, part, last ? 1 : 0)
        }
    }

    /// Makes the end of the part to repeat go over into its start.
    mutating func smoothLoop(_ loop: Range<Int>) {
        self.loop = loop
        let fade = min(loop.count / 2, loop.lowerBound, Int(rate * 0.05))
        guard fade > 1 else { return }
        func sample(_ i: Int) -> Double { Double(Int16(bitPattern: UInt16(data[2 * i]) | UInt16(data[2 * i + 1]) << 8)) }
        for i in 0..<fade {
            let part = Double(i + 1) / Double(fade)
            let at = loop.upperBound - fade + i
            // Two unlike sounds that change places keep their loudness so.
            let mixed = sample(at) * (1 - part).squareRoot() + sample(loop.lowerBound - fade + i) * part.squareRoot()
            let bits = UInt16(bitPattern: Int16(max(-32_767, min(32_767, mixed.rounded()))))
            data[2 * at] = UInt8(bits & 255)
            data[2 * at + 1] = UInt8(bits >> 8)
        }
    }

    var zone: LuaZone {
        var zone = LuaZone()
        zone.rate = rate
        zone.data = data
        zone.sound.count = UInt32(count)
        zone.sound.gain = 0.5
        zone.sound.sustain = 0
        if let loop {
            zone.sound.loop_start = UInt32(loop.lowerBound)
            zone.sound.loop_end = UInt32(loop.upperBound)
            zone.sound.loops_after = 1
        }
        return zone
    }
}

// MARK: - Requests

/// The instrument that a script made with `music.instrument`: what is in its
/// files is read when it is played.
struct LuaInstrumentRequest: Hashable {
    /// A SoundFont and the instrument in it.
    struct Preset: Hashable {
        var path: String
        var bank: Int
        var program: Int
    }
    struct Recording: Hashable {
        var path: String
        var file: String
        var note: Double?
        var drum: LuaDrum?
    }
    enum Loop: Hashable {
        case none
        /// The file says where, or else most of its
        /// second half.
        case automatic
        case seconds(Double, Double)
    }

    var preset: Preset?
    var file = ""
    var recordings: [Recording] = []
    var loop = Loop.none
    var release = 0.3

    /// A kit, whose notes are drums.
    var isKit: Bool { preset?.bank == 128 }
    var drums: Set<LuaDrum> { Set(recordings.compactMap(\.drum)) }

    init(_ request: [String: Any]) throws {
        file = request["file"] as? String ?? ""
        release = HostBridge.number(request["release"]) ?? release
        if let path = request["font"] as? String {
            preset = Preset(path: path, bank: Int(HostBridge.number(request["bank"]) ?? 0),
                            program: Int(HostBridge.number(request["program"]) ?? 0))
        }
        for one in request["recordings"] as? [[String: Any]] ?? [] {
            var recording = Recording(path: one["path"] as? String ?? "", file: one["file"] as? String ?? "")
            if let name = one["note"] as? String {
                recording.drum = LuaDrum(rawValue: name)
                recording.note = LuaNote.number(of: name).map(Double.init)
                if recording.drum == nil, recording.note == nil { throw LuaNote.unknown(Substring(name)) }
            } else {
                recording.note = HostBridge.number(one["note"])
            }
            recordings.append(recording)
        }
        if let ends = request["loop"] as? [Any], ends.count == 2,
           let from = HostBridge.number(ends[0]), let to = HostBridge.number(ends[1]) {
            loop = .seconds(from, to)
        } else if request["loop"] as? Bool == true {
            loop = .automatic
        }
    }

    /// Errors name the file.
    private static func reading<Result>(_ file: String, _ body: () throws -> Result) throws -> Result {
        do {
            return try body()
        } catch let error as LuaServiceError {
            throw error.with(message: "\(file): \(error.message)")
        } catch {
            throw LuaServiceError("\(file): cannot be read", .readFailed)
        }
    }

    static func font(_ path: String, file: String) throws -> LuaSoundFont {
        try reading(file) { try LuaSoundFont.open(URL(fileURLWithPath: path)) }
    }

    func load() throws -> LuaSampledInstrument {
        if let preset {
            let font = try Self.font(preset.path, file: file)
            let instrument = try Self.reading(file) { try font.instrument(bank: preset.bank, program: preset.program) }
            guard let instrument, !instrument.zones.isEmpty else {
                throw LuaServiceError("\(file): the SoundFont has no such instrument", .notFound)
            }
            return instrument
        }
        var result = LuaSampledInstrument(zones: [])
        for one in recordings {
            var zone = try Self.reading(one.file) { () throws -> LuaZone in
                var recording = try LuaRecording(contentsOf: URL(fileURLWithPath: one.path))
                let length = Double(recording.count) / recording.rate
                let lead = recording.trim()
                switch loop {
                case _ where one.drum != nil:
                    recording.loop = nil
                case .none:
                    break
                case .automatic:
                    // Not where it begins or ends.
                    let end = recording.edge(0.1, last: true)
                    if recording.loop == nil, end >= 80 { recording.smoothLoop(end * 2 / 5..<end * 9 / 10) }
                case .seconds(let from, let to):
                    let start = max(0, Int(from * recording.rate) - lead), end = Int(to * recording.rate) - lead
                    guard start + 32 <= end, end <= recording.count else {
                        throw LuaServiceError(
                            "the loop must be within the \(String(format: "%.2f", length)) seconds of the recording")
                    }
                    recording.smoothLoop(start..<end)
                }
                var zone = recording.zone
                zone.root = one.note ?? recording.note ?? 60
                return zone
            }
            zone.sound.release = release * 100 / 60
            if let drum = one.drum { result.drums[drum] = zone } else { result.zones.append(zone) }
        }
        // Each plays the notes that it is nearest to.
        result.zones.sort { $0.root < $1.root }
        for i in result.zones.indices {
            let low = i == 0 ? 0 : result.zones[i - 1].keys.upperBound + 1
            let high = i + 1 == result.zones.count ? 127
                : max(low, Int((result.zones[i].root + result.zones[i + 1].root) / 2))
            result.zones[i].keys = low...max(low, high)
        }
        return result
    }
}
