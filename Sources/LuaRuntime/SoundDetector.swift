import Foundation

/// A piece of what the microphone hears.
public struct LuaSoundChunk: Sendable {
    /// When it starts, in seconds since the phone started
    /// (`ProcessInfo.systemUptime`).
    public var time: TimeInterval
    /// One channel, from -1 to 1.
    public var samples: [Float]
    public var sampleRate: Double

    public init(time: TimeInterval, samples: [Float], sampleRate: Double) {
        self.time = time
        self.samples = samples
        self.sampleRate = sampleRate
    }
}

/// How loud a few milliseconds of sound are.
struct SoundBlock: Equatable {
    var time: TimeInterval
    /// The mean of the squares of the samples.
    var power: Double
    /// The largest sample.
    var peak: Double

    static let duration = 0.005

    /// Decibels, 0 being the loudest that can be recorded.
    static func decibels(power: Double) -> Double { max(-120, 10 * log10(max(power, 1e-12))) }
    static func decibels(peak: Double) -> Double { max(-120, 20 * log10(max(peak, 1e-6))) }

    var level: Double { Self.decibels(power: power) }
}

/// Cuts sound into blocks of equal length, across the chunks it comes in.
struct SoundBlocks {
    private var sum = 0.0
    private var peak = 0.0
    private var count = 0
    private var start: TimeInterval = 0

    mutating func add(_ chunk: LuaSoundChunk) -> [SoundBlock] {
        let size = max(1, Int((chunk.sampleRate * SoundBlock.duration).rounded()))
        var blocks: [SoundBlock] = []
        blocks.reserveCapacity(chunk.samples.count / size + 1)
        for (i, sample) in chunk.samples.enumerated() {
            if count == 0 { start = chunk.time + Double(i) / chunk.sampleRate }
            let value = Double(sample)
            sum += value * value
            peak = max(peak, abs(value))
            count += 1
            if count >= size {
                blocks.append(SoundBlock(time: start, power: sum / Double(count), peak: peak))
                sum = 0
                peak = 0
                count = 0
            }
        }
        return blocks
    }
}

/// A sound that set off a trigger.
struct HeardSound: Equatable {
    var time: TimeInterval
    var level: Double
}

/// What the microphone can listen for.
public enum LuaSoundTrigger: String, Sendable, CaseIterable {
    case clap, loud
}

/// Recognises a trigger in a stream of blocks.
struct SoundDetector {
    let trigger: LuaSoundTrigger
    /// How loud the sound must be, in decibels.
    let threshold: Double

    /// Switching on the microphone can click.
    private var ignoreUntil: TimeInterval?

    // clap
    private var background = 0.0
    private var hasBackground = false
    private var recent: [Double] = []
    private var burst: (start: TimeInterval, peak: Double, tailPower: Double, tailBlocks: Int, grows: Bool)?
    private var waitsForQuietBelow: Double?

    // loud
    private var window: [SoundBlock] = []
    private var isLoud = false
    private var quietSince: TimeInterval?

    init(_ trigger: LuaSoundTrigger, threshold: Double) {
        self.trigger = trigger
        self.threshold = threshold
    }

    mutating func process(_ block: SoundBlock) -> HeardSound? {
        guard let ignoreUntil else {
            ignoreUntil = block.time + 0.2
            return nil
        }
        guard block.time >= ignoreUntil else { return nil }
        switch trigger {
        case .clap: return clap(block)
        case .loud: return loud(block)
        }
    }

    /// A clap is over the background at once and gone again within a tenth
    /// of a second. Speech and music rise more slowly, or last.
    private mutating func clap(_ block: SoundBlock) -> HeardSound? {
        let level = block.level
        defer {
            recent.append(level)
            if recent.count > 4 { recent.removeFirst() }
        }
        if var current = burst {
            let age = block.time - current.start
            if age < 0.03 {
                current.peak = max(current.peak, level)
            } else if level > current.peak + 3 {
                current.grows = true
            }
            if age >= 0.1 {
                current.tailPower += block.power
                current.tailBlocks += 1
            }
            burst = current
            guard age >= 0.15 else { return nil }
            burst = nil
            let tail = SoundBlock.decibels(power: current.tailPower / Double(max(1, current.tailBlocks)))
            if !current.grows && current.peak >= threshold && current.peak - tail >= 10 {
                return HeardSound(time: current.start, level: current.peak)
            }
            // Something that lasts: not a clap until it is over.
            waitsForQuietBelow = current.peak - 10
            return nil
        }
        if let limit = waitsForQuietBelow {
            if level < limit { waitsForQuietBelow = nil }
        } else if hasBackground, recent.count == 4, level > max(background + 15, threshold - 10),
                  level - recent.min()! >= 10 {
            burst = (block.time, level, 0, 0, false)
            return nil
        }
        // About a second to get used to a new background.
        background = hasBackground ? background + (level - background) * SoundBlock.duration : level
        hasBackground = true
        return nil
    }

    private mutating func loud(_ block: SoundBlock) -> HeardSound? {
        window.append(block)
        guard window.count >= 10 else { return nil }
        if window.count > 10 { window.removeFirst() }
        let level = SoundBlock.decibels(power: window.reduce(0) { $0 + $1.power } / Double(window.count))
        if isLoud {
            // One loud sound is reported once, with its little dips.
            guard level < threshold - 6 else {
                quietSince = nil
                return nil
            }
            let since = quietSince ?? block.time
            quietSince = since
            if block.time - since >= 0.2 { isLoud = false }
            return nil
        }
        guard level >= threshold else { return nil }
        isLoud = true
        quietSince = nil
        return HeardSound(time: window[0].time, level: level)
    }
}
