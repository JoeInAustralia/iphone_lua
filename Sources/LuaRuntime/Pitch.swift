import CLua
import Foundation

// Pitches and whistles, for the `sound` library. pitch.c does the sums.

/// How high a sound is.
struct HeardPitch: Equatable {
    /// In hertz.
    var frequency: Double

    private var number: Double { 69 + 12 * log2(frequency / 440) }
    /// The nearest note, such as "A4".
    var note: String { LuaNote.name(of: Int(number.rounded())) }
    /// Hundredths of a semitone above that note, from -50 to 50.
    var cents: Double { (number - number.rounded()) * 100 }

    /// What scripts get.
    var fields: [String: Any] {
        ["pitch": (frequency * 100).rounded() / 100, "note": note, "cents": (cents * 10).rounded() / 10]
    }
}

/// The newest samples, across the chunks they come in.
private struct SampleTail {
    private(set) var samples: [Float] = []
    /// When the sample after the last one comes.
    private(set) var end: TimeInterval = 0
    private(set) var rate = 0.0

    /// Returns whether the sound goes on from before.
    mutating func add(_ chunk: LuaSoundChunk, _ added: [Float]) -> Bool {
        // The sample rate changes when headphones come or go.
        let goesOn = chunk.sampleRate == rate && abs(chunk.time - end) < 0.1
        if !goesOn { samples = [] }
        rate = chunk.sampleRate
        samples += added
        end = chunk.time + Double(added.count) / rate
        return goesOn
    }

    mutating func keep(_ count: Int) {
        if samples.count > count { samples.removeFirst(samples.count - count) }
    }

    func time(of index: Int) -> TimeInterval { end - Double(samples.count - index) / rate }
}

private func level(_ samples: UnsafeBufferPointer<Float>) -> Double {
    var sum = 0.0
    for sample in samples { sum += Double(sample) * Double(sample) }
    return SoundBlock.decibels(power: sum / Double(max(1, samples.count)))
}

/// Says again and again which pitch a stream of sound has.
struct PitchFollower {
    struct Reading: Equatable {
        var time: TimeInterval
        var level: Double
        /// `nil` for silence and for sounds without one, such as a hiss.
        var pitch: HeardPitch?
        /// From 0 to 1.
        var clarity: Double
    }

    /// From below a bass guitar's lowest note to above a piccolo's highest.
    static let range = 40.0...5000.0
    /// In decibels: below this, a quiet room hums.
    static let quietest = -65.0

    private let interval: TimeInterval
    private let threshold: Double
    private var tail = SampleTail()
    /// The sample, in `tail`, at which the next reading is due.
    private var next = 0

    init(rate: Double, threshold: Double = quietest) {
        interval = 1 / rate
        self.threshold = threshold
    }

    mutating func add(_ chunk: LuaSoundChunk) -> [Reading] {
        guard chunk.sampleRate > 0 else { return [] }
        let length = Int(luart_pitch_length(chunk.sampleRate, Self.range.lowerBound))
        if !tail.add(chunk, chunk.samples) { next = length }
        let step = max(1, Int((interval * chunk.sampleRate).rounded()))
        var readings: [Reading] = []
        tail.samples.withUnsafeBufferPointer { all in
            while next <= all.count {
                let part = UnsafeBufferPointer(rebasing: all[(next - length)..<next])
                var reading = Reading(time: tail.time(of: next), level: level(part), pitch: nil, clarity: 0)
                if reading.level >= threshold {
                    let frequency = luart_pitch(part.baseAddress, part.count, chunk.sampleRate, Self.range.lowerBound,
                                                Self.range.upperBound, &reading.clarity)
                    if frequency > 0 { reading.pitch = HeardPitch(frequency: frequency) }
                }
                readings.append(reading)
                next += step
            }
        }
        let count = tail.samples.count
        tail.keep(length)
        next -= count - tail.samples.count
        return readings
    }
}

/// Recognizes people's whistles: a pure tone for a while, whose pitch may
/// glide. Voices and most instruments have overtones.
struct WhistleDetector {
    struct Whistle: Equatable {
        var time: TimeInterval
        var level: Double
        var pitch: HeardPitch
    }

    private static let range = 500.0...5000.0
    private static let window = 0.02
    private static let step = 0.01
    /// How long a tone must last.
    private static let shortest = 0.12
    /// A whistle is over after this long without.
    static let gap = 0.2

    /// How loud it must be, in decibels.
    let threshold: Double

    private var filter = [Double](repeating: 0, count: 8)
    private var tail = SampleTail()
    private var next = 0
    private var ignoreUntil: TimeInterval?
    /// The tone that sounds now, which may become a whistle.
    private var tone: (start: TimeInterval, last: TimeInterval, pitch: Double)?
    private var isWhistling: Bool
    private var lastTone: TimeInterval?

    /// `goesOn`: a whistle that sounds at the start is not a new one.
    init(threshold: Double, goesOn: Bool = false) {
        self.threshold = threshold
        isWhistling = goesOn
    }

    mutating func add(_ chunk: LuaSoundChunk) -> [Whistle] {
        guard chunk.sampleRate > 0 else { return [] }
        var samples = chunk.samples
        luart_band_pass(&filter, chunk.samples, &samples, samples.count, chunk.sampleRate,
                        Self.range.lowerBound, Self.range.upperBound)
        let length = Int(Self.window * chunk.sampleRate)
        if !tail.add(chunk, samples) { next = length }
        // Switching on the microphone can click.
        let first = ignoreUntil ?? chunk.time + 0.2
        ignoreUntil = first
        var whistles: [Whistle] = []
        while next <= tail.samples.count {
            let time = tail.time(of: next - length)
            let (loudness, pitch) = tail.samples.withUnsafeBufferPointer { all in
                look(UnsafeBufferPointer(rebasing: all[(next - length)..<next]), rate: chunk.sampleRate)
            }
            if time >= first, let whistle = process(pitch, level: loudness, at: time) { whistles.append(whistle) }
            next += max(1, Int(Self.step * chunk.sampleRate))
        }
        let count = tail.samples.count
        tail.keep(length)
        next -= count - tail.samples.count
        return whistles
    }

    private func look(_ samples: UnsafeBufferPointer<Float>, rate: Double) -> (level: Double, pitch: Double?) {
        let loudness = level(samples)
        guard loudness >= threshold else { return (loudness, nil) }
        var clarity = 0.0
        let pitch = luart_pitch(samples.baseAddress, samples.count, rate, Self.range.lowerBound,
                                Self.range.upperBound, &clarity)
        guard pitch > 0, luart_pitch_purity(samples.baseAddress, samples.count, rate, pitch) > 0.85 else {
            return (loudness, nil)
        }
        return (loudness, pitch)
    }

    private mutating func process(_ pitch: Double?, level: Double, at time: TimeInterval) -> Whistle? {
        guard let pitch else {
            // Now and then a moment is unclear.
            if let tone, time - tone.last > 0.025 { self.tone = nil }
            lastTone = lastTone ?? time
            if isWhistling, time - (lastTone ?? time) >= Self.gap { isWhistling = false }
            return nil
        }
        // A whistle glides, but does not jump: 3 semitones.
        if var tone, abs(log2(pitch / tone.pitch)) < 0.25 {
            tone.last = time
            tone.pitch = pitch
            self.tone = tone
        } else {
            tone = (time, time, pitch)
        }
        let start = tone?.start ?? time
        guard time - start >= Self.shortest || isWhistling else { return nil }
        lastTone = time
        guard !isWhistling else { return nil }
        isWhistling = true
        return Whistle(time: start, level: level, pitch: HeardPitch(frequency: pitch))
    }
}
