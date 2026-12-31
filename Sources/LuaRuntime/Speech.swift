import Foundation

/// A voice that can read text aloud.
public struct LuaVoice: Sendable, Equatable {
    public enum Quality: Int, Sendable {
        case standard, enhanced, premium
    }

    public var id: String
    public var name: String
    /// Such as "en-AU".
    public var language: String
    public var quality: Quality

    public init(id: String, name: String, language: String, quality: Quality = .standard) {
        self.id = id
        self.name = name
        self.language = language
        self.quality = quality
    }

    /// Whether it speaks `wanted`: a language ("en") or one of its kinds
    /// ("en-AU").
    func speaks(_ wanted: String) -> Bool {
        let own = language.lowercased(), wanted = wanted.lowercased().replacingOccurrences(of: "_", with: "-")
        return own == wanted || own.hasPrefix(wanted + "-")
    }

    var fields: [String: Any] {
        ["id": id, "name": name, "language": language, "quality": "\(quality)"]
    }
}

/// Text to read aloud.
public struct LuaUtterance: Sendable, Equatable {
    public var text: String
    /// The `id` of a voice; `nil` for the one iOS uses.
    public var voice: String?
    /// 1 is normal.
    public var speed: Double
    /// 1 is the voice's own.
    public var pitch: Double
    /// From 0 to 1.
    public var volume: Double

    public init(_ text: String, voice: String? = nil, speed: Double = 1, pitch: Double = 1, volume: Double = 1) {
        self.text = text
        self.voice = voice
        self.speed = speed
        self.pitch = pitch
        self.volume = volume
    }
}

/// Reads text aloud, for the `speech` library.
public protocol LuaSpeaker: Sendable {
    func voices() -> [LuaVoice]
    /// Speaks after what is being said now. Returns when it has finished if
    /// `waits`, and at once otherwise. Cancellation stops it.
    func say(_ utterance: LuaUtterance, waits: Bool) async throws
    func stop()
    var isSpeaking: Bool { get }
}

extension HostBridge {
    static func speech(_ call: String, _ request: [String: Any], speaker: any LuaSpeaker,
                       keepGoing: () -> Bool) throws -> Answer {
        switch call {
        case "say":
            let voice = try voice(named: request["voice"] as? String, language: request["language"] as? String,
                                  from: speaker)
            let utterance = LuaUtterance(request["text"] as? String ?? "", voice: voice?.id,
                                         speed: number(request["speed"]) ?? 1, pitch: number(request["pitch"]) ?? 1,
                                         volume: number(request["volume"]) ?? 1)
            guard utterance.text.contains(where: { !$0.isWhitespace }) else { return Answer() }
            let waits = request["wait"] as? Bool ?? true
            try wait(keepGoing: keepGoing) { try await speaker.say(utterance, waits: waits) }
            return Answer()
        case "stop":
            speaker.stop()
            return Answer()
        case "speaking":
            return Answer(value: speaker.isSpeaking)
        case "voices":
            let language = request["language"] as? String
            let voices = speaker.voices().filter { language == nil || $0.speaks(language!) }
                .sorted { ($0.language, $0.name, $0.id) < ($1.language, $1.name, $1.id) }
            return Answer(value: voices.map(\.fields))
        default:
            return .failure("unknown speech call '\(call)'")
        }
    }

    /// The best voice with this name (or id) and language; `nil` when
    /// neither is given.
    private static func voice(named name: String?, language: String?, from speaker: any LuaSpeaker) throws -> LuaVoice? {
        guard name != nil || language != nil else { return nil }
        var voices = speaker.voices()
        if let language {
            voices = voices.filter { $0.speaks(language) }
            if voices.isEmpty { throw LuaServiceError("there is no voice for the language '\(language)' (see speech.voices)", .notFound) }
        }
        if let name {
            voices = voices.filter { $0.id == name || $0.name.lowercased() == name.lowercased() }
            if voices.isEmpty {
                throw LuaServiceError("there is no voice '\(name)'" + (language.map { " for '\($0)'" } ?? "")
                                      + " (see speech.voices)", .notFound)
            }
        }
        // The first of the best ones.
        return voices.reduce(nil) { best, voice in
            guard let best, best.quality.rawValue >= voice.quality.rawValue else { return voice }
            return best
        }
    }
}
