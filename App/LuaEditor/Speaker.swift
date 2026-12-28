import AVFoundation
import LuaRuntime

/// Reads text aloud, for the `speech` library.
final class AppSpeaker: NSObject, LuaSpeaker, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    static let shared = AppSpeaker()

    /// Used on the main thread only, and made when something is first said.
    private lazy var synthesizer: AVSpeechSynthesizer = {
        let synthesizer = AVSpeechSynthesizer()
        synthesizer.delegate = self
        return synthesizer
    }()
    private let lock = NSLock()
    /// What has not been said yet, with the scripts that wait for it.
    private var waiting: [ObjectIdentifier: (utterance: AVSpeechUtterance, done: (@Sendable () -> Void)?)] = [:]

    func voices() -> [LuaVoice] {
        AVSpeechSynthesisVoice.speechVoices().map { voice in
            let quality: LuaVoice.Quality = switch voice.quality {
            case .premium: .premium
            case .enhanced: .enhanced
            default: .standard
            }
            return LuaVoice(id: voice.identifier, name: voice.name, language: voice.language, quality: quality)
        }
    }

    func say(_ utterance: LuaUtterance, waits: Bool) async throws {
        let speech = AVSpeechUtterance(string: utterance.text)
        speech.voice = utterance.voice.flatMap(AVSpeechSynthesisVoice.init(identifier:))
        speech.rate = Self.rate(utterance.speed)
        speech.pitchMultiplier = Float(utterance.pitch)
        speech.volume = Float(utterance.volume)
        try AppMicrophone.shared.shareWithSpeech(true)
        guard waits else {
            add(speech, done: nil)
            return
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                add(speech) { continuation.resume() }
            }
        } onCancel: {
            stop()
        }
        try Task.checkCancellation()
    }

    private func add(_ speech: AVSpeechUtterance, done: (@Sendable () -> Void)?) {
        lock.withLock { waiting[ObjectIdentifier(speech)] = (speech, done) }
        // A script stopped just now has nobody left to stop the speech.
        if Task.isCancelled {
            finish(speech)
        } else {
            DispatchQueue.main.async { [self] in
                guard lock.withLock({ waiting[ObjectIdentifier(speech)] != nil }) else { return }
                synthesizer.speak(speech)
            }
        }
    }

    /// iOS counts from 0 to 1, with normal speech at 0.5 and everything above
    /// 0.65 too fast to follow.
    static func rate(_ speed: Double) -> Float {
        let normal = AVSpeechUtteranceDefaultSpeechRate
        let rate = speed <= 1 ? normal * Float(speed) : normal + Float(speed - 1) * 0.15
        return min(AVSpeechUtteranceMaximumSpeechRate, max(AVSpeechUtteranceMinimumSpeechRate, rate))
    }

    var isSpeaking: Bool { lock.withLock { !waiting.isEmpty } }

    func stop() {
        let left = lock.withLock {
            defer { waiting.removeAll() }
            return Array(waiting.values)
        }
        guard !left.isEmpty else { return }
        DispatchQueue.main.async { [self] in synthesizer.stopSpeaking(at: .immediate) }
        left.forEach { $0.done?() }
        try? AppMicrophone.shared.shareWithSpeech(false)
    }

    private func finish(_ speech: AVSpeechUtterance) {
        let (item, isLast) = lock.withLock {
            let item = waiting.removeValue(forKey: ObjectIdentifier(speech))
            return (item, item != nil && waiting.isEmpty)
        }
        if isLast { try? AppMicrophone.shared.shareWithSpeech(false) }
        item?.done?()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finish(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finish(utterance)
    }
}
