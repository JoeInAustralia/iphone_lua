import Foundation

// Recognizing what makes a sound, for the `sound` library. Apple's Sound
// Analysis does it (`LuaSystemSounds`); the rest is here, so that it can be
// tested without a phone.

/// What a second or so of sound may be.
public struct LuaSoundGuess: Sendable, Equatable {
    /// Such as `dog bark`.
    public var name: String
    /// From 0 to 1.
    public var confidence: Double

    public init(name: String, confidence: Double) {
        self.name = name
        self.confidence = confidence
    }
}

/// Recognizes sounds.
public protocol LuaSoundRecognizer: Sendable {
    /// The names it can give.
    func names() async throws -> [String]
    /// What is heard in a file, for each part of it. Throws when it cannot be
    /// read.
    func recognize(_ url: URL) async throws -> [[LuaSoundGuess]]
    /// Starts recognizing sound that comes bit by bit. `handler` gets what
    /// each part of it may be, and the time of the middle of that part, on any
    /// thread.
    func listen(_ handler: @escaping @Sendable (TimeInterval, [LuaSoundGuess]) -> Void) throws -> any LuaSoundStream
}

/// Sound that is being recognized.
public protocol LuaSoundStream: Sendable {
    func hear(_ chunk: LuaSoundChunk)
    func stop()
}

enum SoundGuesses {
    /// The length of the parts in which sounds are recognized, and from the
    /// start of one to the start of the next. Short sounds get lost in longer
    /// parts.
    static let window: TimeInterval = 1
    static let step: TimeInterval = 0.5

    static let lowestListed = 0.3
    static let lowestTrigger = 0.5

    static func plainName(_ name: String) -> String { VisionService.plainName(name) }

    /// The likeliest first, without those below `lowest`.
    static func list(_ guesses: [LuaSoundGuess], atLeast lowest: Double) -> [[String: Any]] {
        guesses.filter { $0.confidence >= lowest }
            .sorted { ($1.confidence, $0.name) < ($0.confidence, $1.name) }
            .map(fields)
    }

    static func fields(_ guess: LuaSoundGuess) -> [String: Any] {
        ["name": guess.name, "confidence": (guess.confidence * 1000).rounded() / 1000]
    }

    /// Each name once, with the most certain of the parts.
    static func best(_ parts: [[LuaSoundGuess]]) -> [LuaSoundGuess] {
        var best: [String: Double] = [:]
        for guess in parts.joined() { best[guess.name] = max(best[guess.name] ?? 0, guess.confidence) }
        return best.map { LuaSoundGuess(name: $0.key, confidence: $0.value) }
    }
}
