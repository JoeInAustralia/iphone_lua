import Foundation

/// A tone made by the phone itself, for `sound.beep`.
public struct LuaTone: Sendable, Equatable {
    /// What it sounds like.
    public enum Timbre: String, Sendable, CaseIterable {
        /// Struck, as a chime, and dying away.
        case soft
        /// The other ones stay equally loud.
        case pure, triangle, square, sawtooth
    }

    /// In hertz.
    public var frequency: Double
    public var duration: TimeInterval
    public var timbre: Timbre
    /// From 0 to 1.
    public var volume: Double

    /// Without arguments, a short pleasant beep.
    public init(frequency: Double = 880, duration: TimeInterval = 0.25, timbre: Timbre = .soft, volume: Double = 0.7) {
        self.frequency = frequency
        self.duration = duration
        self.timbre = timbre
        self.volume = volume
    }

    /// The frequency of a note such as "C5", "F#4" or "Bb3", tuned to A4 =
    /// 440 Hz; `nil` when it is not one. Without a number it is in the
    /// octave from middle C, as if with 4.
    public static func frequency(ofNote note: String) -> Double? {
        var rest = Substring(note)
        guard let letter = rest.popFirst()?.lowercased(),
              let step = ["c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11][letter] else { return nil }
        var semitone = step
        if let sign = rest.first, "#♯b♭".contains(sign) {
            semitone += "#♯".contains(sign) ? 1 : -1
            rest.removeFirst()
        }
        var octave = 4
        if !rest.isEmpty {
            guard let number = Int(rest), (0...9).contains(number), rest.count == 1 else { return nil }
            octave = number
        }
        return 440 * pow(2, (Double((octave - 4) * 12 + semitone) - 9) / 12)
    }

    /// Samples from -1 to 1.
    public func samples(rate: Double = 44_100) -> [Float] {
        let count = max(1, Int(duration * rate))
        var sum = [Double](repeating: 0, count: count)
        // Parts too high to hear, or for the rate, are left out.
        let limit = min(rate / 2, 18_000)
        for (multiple, strength, decay) in partials where multiple == 1 || frequency * multiple < limit {
            let step = 2 * Double.pi * frequency * multiple / rate
            for i in 0..<count {
                let fading = decay == 0 ? 1 : exp(-decay * Double(i) / Double(count))
                sum[i] += strength * fading * sin(step * Double(i))
            }
        }
        // Sounds that start or stop at once click.
        let attack = min(0.005 * rate, Double(count) / 4), release = min(0.03 * rate, Double(count) / 2)
        for i in 0..<count {
            sum[i] *= min(1, Double(i) / attack, Double(count - 1 - i) / release)
        }
        let peak = sum.reduce(0) { max($0, abs($1)) }
        let scale = peak > 0 ? volume * loudness / peak : 0
        return sum.map { Float($0 * scale) }
    }

    /// The tones with many overtones sound louder than the others.
    private var loudness: Double {
        switch timbre {
        case .soft, .pure, .triangle: return 1
        case .square, .sawtooth: return 0.5
        }
    }

    /// The parts it is made of: multiples of the frequency, their strengths
    /// and how much they have died away at the end.
    private var partials: [(multiple: Double, strength: Double, decay: Double)] {
        switch timbre {
        case .pure:
            return [(1, 1, 0)]
        case .soft:
            return [(1, 1, 4), (2, 0.3, 7), (3, 0.12, 10), (4.2, 0.05, 16)]
        case .triangle:
            return stride(from: 1.0, through: 15, by: 2).enumerated().map { i, n in
                (n, (i % 2 == 0 ? 1 : -1) / (n * n), 0)
            }
        case .square:
            return stride(from: 1.0, through: 31, by: 2).map { ($0, 1 / $0, 0) }
        case .sawtooth:
            return stride(from: 1.0, through: 24, by: 1).map { ($0, 1 / $0, 0) }
        }
    }

    /// A WAV file of the tone, 16 bits, mono.
    public func wav(rate: Double = 44_100) -> Data {
        let samples = samples(rate: rate)
        var data = Data()
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let size = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8))
        add(36 + size)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        add(UInt32(16))
        add(UInt16(1))  // plain samples
        add(UInt16(1))  // one channel
        add(UInt32(rate))
        add(UInt32(rate) * 2)
        add(UInt16(2))
        add(UInt16(16))
        data.append(contentsOf: Array("data".utf8))
        add(size)
        for sample in samples { add(Int16((max(-1, min(1, sample)) * 32_767).rounded())) }
        return data
    }

    /// The tone that a script asks for.
    init(_ request: [String: Any]) throws {
        self.init()
        if let note = request["pitch"] as? String {
            guard let frequency = Self.frequency(ofNote: note) else {
                throw LuaServiceError("there is no note '\(note)' (use a letter from A to G, # or b if need be, "
                                      + "and an octave from 0 to 9, as in \"C5\" or \"F#4\")")
            }
            self.frequency = frequency
        } else if let frequency = HostBridge.number(request["pitch"]) {
            self.frequency = frequency
        }
        if let seconds = HostBridge.number(request["seconds"]) { duration = seconds }
        if let volume = HostBridge.number(request["volume"]) { self.volume = volume }
        if let timbre = (request["tone"] as? String).flatMap(Timbre.init) { self.timbre = timbre }
    }
}
