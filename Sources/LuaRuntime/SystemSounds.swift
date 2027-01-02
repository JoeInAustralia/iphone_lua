import Foundation

/// Recognizes sounds with the system's Sound Analysis framework, where there
/// is one (not on Linux). Everything happens on the device.
public enum LuaSystemSounds {
    public static var recognizer: (any LuaSoundRecognizer)? {
        #if canImport(SoundAnalysis)
        return SystemSoundRecognizer()
        #else
        return nil
        #endif
    }
}

#if canImport(SoundAnalysis)
import AVFoundation
import SoundAnalysis

private struct SystemSoundRecognizer: LuaSoundRecognizer {
    private static func request() throws -> SNClassifySoundRequest {
        do {
            let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
            request.windowDuration = CMTime(seconds: SoundGuesses.window, preferredTimescale: 48_000)
            request.overlapFactor = 1 - SoundGuesses.step / SoundGuesses.window
            return request
        } catch {
            throw LuaServiceError("sounds cannot be recognized here: \(error.localizedDescription)", .unavailable)
        }
    }

    func names() async throws -> [String] {
        try Self.request().knownClassifications.map(SoundGuesses.plainName).sorted()
    }

    func recognize(_ url: URL) async throws -> [[LuaSoundGuess]] {
        let request = try Self.request()
        let analyzer: SNAudioFileAnalyzer
        var longer: URL?
        defer { if let longer { try? FileManager.default.removeItem(at: longer) } }
        do {
            longer = try Self.lengthened(url)
            analyzer = try SNAudioFileAnalyzer(url: longer ?? url)
        } catch {
            throw LuaServiceError("\(url.lastPathComponent): not a sound file that can be read", .invalidData)
        }
        let found = Findings()
        let observer = Observer { _, guesses in found.add(guesses) } onError: { found.fail($0) }
        try analyzer.add(request, withObserver: observer)
        let running = Running(analyzer)
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                running.analyzer.analyze { _ in continuation.resume() }
            }
        } onCancel: {
            running.analyzer.cancelAnalysis()
        }
        // The analyzer does not keep it.
        return try withExtendedLifetime(observer) { try found.result() }
    }

    /// Apple's analyzer says nothing about a file shorter than its window. A
    /// copy of such a file with silence after it; `nil` when it is long enough.
    private static func lengthened(_ url: URL) throws -> URL? {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let needed = AVAudioFrameCount((SoundGuesses.window + 0.1) * format.sampleRate)
        guard file.length > 0, file.length < AVAudioFramePosition(needed),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: needed) else { return nil }
        try file.read(into: buffer)
        guard let channels = buffer.floatChannelData else { return nil }
        var samples = [Float](repeating: 0, count: Int(needed))
        for channel in 0..<Int(format.channelCount) {
            for i in 0..<Int(buffer.frameLength) { samples[i] += channels[channel][i] / Float(format.channelCount) }
        }
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).wav")
        do {
            let writer = try LuaWaveWriter(copy, sampleRate: Int(format.sampleRate.rounded()), channels: 1)
            try writer.append(samples)
            try writer.finish()
        } catch {
            try? FileManager.default.removeItem(at: copy)
            throw error
        }
        return copy
    }

    func listen(_ handler: @escaping @Sendable (TimeInterval, [LuaSoundGuess]) -> Void) throws -> any LuaSoundStream {
        SystemSoundStream(try Self.request(), handler)
    }
}

/// Apple's analyzers may be used from any thread.
private struct Running: @unchecked Sendable {
    let analyzer: SNAudioFileAnalyzer
    init(_ analyzer: SNAudioFileAnalyzer) { self.analyzer = analyzer }
}

private final class Findings: @unchecked Sendable {
    private let lock = NSLock()
    private var parts: [[LuaSoundGuess]] = []
    private var error: Error?

    func add(_ guesses: [LuaSoundGuess]) { lock.withLock { parts.append(guesses) } }
    func fail(_ error: Error) { lock.withLock { self.error = error } }

    func result() throws -> [[LuaSoundGuess]] {
        try lock.withLock {
            if let error {
                throw LuaServiceError("the sound cannot be recognized: \(error.localizedDescription)", .failed)
            }
            return parts
        }
    }
}

private final class Observer: NSObject, SNResultsObserving {
    /// Given the middle of the part, in seconds.
    private let onResult: (TimeInterval, [LuaSoundGuess]) -> Void
    private let onError: (Error) -> Void

    init(onResult: @escaping (TimeInterval, [LuaSoundGuess]) -> Void, onError: @escaping (Error) -> Void = { _ in }) {
        self.onResult = onResult
        self.onError = onError
    }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult else { return }
        let range = result.timeRange
        // There are about 300 names, most of them next to impossible.
        let guesses = result.classifications.filter { $0.confidence >= 0.01 }
            .map { LuaSoundGuess(name: SoundGuesses.plainName($0.identifier), confidence: $0.confidence) }
        onResult(range.start.seconds + range.duration.seconds / 2, guesses)
    }

    func request(_ request: SNRequest, didFailWithError error: Error) { onError(error) }
}

private final class SystemSoundStream: LuaSoundStream, @unchecked Sendable {
    /// Everything happens here: the analyzer takes its time.
    private let queue = DispatchQueue(label: "LuaRuntime.sounds", qos: .userInitiated)
    private let request: SNClassifySoundRequest
    private let handler: @Sendable (TimeInterval, [LuaSoundGuess]) -> Void
    private var analyzer: SNAudioStreamAnalyzer?
    private var observer: Observer?
    private var format: AVAudioFormat?
    private var position: AVAudioFramePosition = 0
    private var end: TimeInterval = 0
    private var isStopped = false

    init(_ request: SNClassifySoundRequest, _ handler: @escaping @Sendable (TimeInterval, [LuaSoundGuess]) -> Void) {
        self.request = request
        self.handler = handler
    }

    func hear(_ chunk: LuaSoundChunk) {
        queue.async { [self] in
            guard !isStopped, !chunk.samples.isEmpty else { return }
            // The sample rate changes when headphones come or go, and after
            // an interruption the times do not fit any more.
            if format?.sampleRate != chunk.sampleRate || abs(chunk.time - end) > 0.5 { begin(chunk) }
            guard let analyzer, let format,
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(chunk.samples.count)),
                  let channel = buffer.floatChannelData?[0] else { return }
            buffer.frameLength = buffer.frameCapacity
            chunk.samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: $0.count) }
            analyzer.analyze(buffer, atAudioFramePosition: position)
            position += AVAudioFramePosition(chunk.samples.count)
            end = chunk.time + Double(chunk.samples.count) / chunk.sampleRate
        }
    }

    private func begin(_ chunk: LuaSoundChunk) {
        analyzer?.removeAllRequests()
        analyzer = nil
        position = 0
        format = AVAudioFormat(standardFormatWithSampleRate: chunk.sampleRate, channels: 1)
        guard let format else { return }
        let start = chunk.time, handler = handler
        let observer = Observer { time, guesses in handler(start + time, guesses) }
        let analyzer = SNAudioStreamAnalyzer(format: format)
        guard (try? analyzer.add(request, withObserver: observer)) != nil else { return }
        self.observer = observer
        self.analyzer = analyzer
    }

    func stop() {
        queue.async { [self] in
            isStopped = true
            analyzer?.removeAllRequests()
            analyzer = nil
            observer = nil
        }
    }
}
#endif
