import AVFoundation
import LuaRuntime
import UIKit

/// The microphone and the loudspeaker, for the `sound` library.
final class AppMicrophone: LuaMicrophone, @unchecked Sendable {
    static let shared = AppMicrophone()

    /// Everything about the engine and the player happens here.
    private let control = DispatchQueue(label: "AppMicrophone")
    private var engine: AVAudioEngine?
    private var handler: (@Sendable (LuaSoundChunk) -> Void)?
    private var measures = true
    private var player: AVAudioPlayer?
    /// Beeps, which sound over each other.
    private var beeps: [AVAudioPlayer] = []
    /// Whether the camera records sound, which needs the audio session too.
    private var isShared = false
    /// Whether text is read aloud.
    private var isSpeaking: Bool { AppSpeaker.shared.isSpeaking }
    private var isPlayingMusic: Bool { AppMusicPlayer.shared.isPlaying }

    /// Guards the recording, which the engine's thread writes.
    private let lock = NSLock()
    private var recording: Recording?

    /// Finishes recordings, one after the other.
    private let writing = DispatchQueue(label: "AppMicrophone.writing")
    /// Of a recording that ended by itself; on `writing`.
    private var lastError: Error?

    private struct Recording {
        var writer: SoundWriter
        var onEnd: @Sendable (Error?) -> Void
        var isEnding = false
    }

    private init() {
        // iOS stops the engine for a phone call, when the app leaves the
        // screen and when headphones come or go.
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
            self?.resume(always: false)
        }
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if type == AVAudioSession.InterruptionType.ended.rawValue {
                self?.resume(always: false)
            } else {
                self?.endRecording()
            }
        }
        // The app may not listen then, and iOS may end it.
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.endRecordingInBackground()
        }
        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
            self?.endRecording()
            self?.resume(always: true)
        }
        center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) { [weak self] _ in
            self?.resume(always: true)
        }
    }

    func authorize() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    // MARK: Listening

    func start(measures: Bool, handler: @escaping @Sendable (LuaSoundChunk) -> Void) throws {
        try control.sync {
            self.handler = handler
            self.measures = measures
            do {
                try startEngine()
            } catch {
                self.handler = nil
                stopEngine()
                throw error
            }
        }
        KeepAwake.set(.microphone, true)
    }

    func stop() {
        control.sync {
            handler = nil
            stopEngine()
            releaseSession()
        }
        KeepAwake.set(.microphone, false)
    }

    /// Prepares the audio session for a video with sound, or lets it go.
    func shareWithCamera(_ shares: Bool) throws {
        try control.sync {
            guard shares != isShared else { return }
            isShared = shares
            guard shares else {
                releaseSession()
                return
            }
            // Listening for claps goes on, with the session as it is.
            guard engine == nil else { return }
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker])
                try session.setActive(true)
            } catch {
                isShared = false
                throw LuaServiceError("the microphone cannot be used now: \(error.localizedDescription)", .unavailable)
            }
        }
    }

    /// Prepares the audio session for reading text aloud.
    func prepareForSpeech() throws {
        try control.sync {
            guard engine == nil, !isShared else { return }
            do {
                let session = AVAudioSession.sharedInstance()
                // Music goes on quietly.
                try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
                try session.setActive(true)
            } catch {
                throw LuaServiceError("the speaker cannot be used now: \(error.localizedDescription)", .unavailable)
            }
        }
    }

    /// Prepares the audio session for the `music` library.
    func prepareForMusic() throws {
        try control.sync {
            guard engine == nil, !isShared, !isSpeaking else { return }
            do {
                let session = AVAudioSession.sharedInstance()
                if session.category != .playback || session.mode != .default || !session.categoryOptions.isEmpty {
                    try session.setCategory(.playback, mode: .default)
                }
                try session.setActive(true)
            } catch {
                throw LuaServiceError("the speaker cannot be used now: \(error.localizedDescription)", .unavailable)
            }
        }
    }

    /// Lets the audio session go after speech or music, but not at once: more
    /// often follows.
    func speechEnded() {
        control.asyncAfter(deadline: .now() + 1) { [weak self] in self?.releaseSession() }
    }

    /// The camera took or gave back the microphone, which can stop the
    /// engine.
    func cameraChanged() { resume(always: false) }

    private func resume(always: Bool) {
        control.async { [self] in
            guard handler != nil, always || engine?.isRunning != true else { return }
            stopEngine()
            do { try startEngine() } catch { endRecording() }
        }
    }

    private func startEngine() throws {
        guard let handler else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            // Measurement mode leaves the sound as it is, so that levels
            // can be compared. Speech is very quiet in it, and so is what the
            // loudspeaker plays.
            try session.setCategory(.playAndRecord, mode: measures ? .measurement : .default, options: [.defaultToSpeaker])
            try session.setActive(true)
        } catch {
            throw LuaServiceError("the microphone cannot be used now: \(error.localizedDescription)", .unavailable)
        }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        // Without a microphone there is no format, and a tap would crash.
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw LuaServiceError("there is no microphone", .unsupported)
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, when in
            self?.record(buffer)
            guard let samples = buffer.floatChannelData?[0] else { return }
            let count = Int(buffer.frameLength)
            let time = when.isHostTimeValid ? AVAudioTime.seconds(forHostTime: when.hostTime)
                : ProcessInfo.processInfo.systemUptime - Double(count) / buffer.format.sampleRate
            handler(LuaSoundChunk(time: time, samples: Array(UnsafeBufferPointer(start: samples, count: count)),
                                  sampleRate: buffer.format.sampleRate))
        }
        self.engine = engine
        do {
            try engine.start()
        } catch {
            throw LuaServiceError("the microphone cannot be used now: \(error.localizedDescription)", .unavailable)
        }
    }

    private func stopEngine() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    /// Lets other apps' sound go on.
    private func releaseSession() {
        beeps.removeAll { !$0.isPlaying }
        guard engine == nil, !isShared, !isSpeaking, !isPlayingMusic, player?.isPlaying != true, beeps.isEmpty else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Recording

    func startRecording(to url: URL, onEnd: @escaping @Sendable (Error?) -> Void) throws {
        writing.sync {
            lastError = nil
            lock.withLock { recording = Recording(writer: SoundWriter(url), onEnd: onEnd) }
        }
    }

    /// On the engine's thread.
    private func record(_ buffer: AVAudioPCMBuffer) {
        let mustEnd = lock.withLock {
            guard let recording, !recording.isEnding else { return false }
            recording.writer.write(buffer)
            guard recording.writer.error != nil || recording.writer.isFull else { return false }
            self.recording?.isEnding = true
            return true
        }
        if mustEnd { endRecording() }
    }

    func stopRecording() throws {
        try writing.sync {
            if let recording = takeRecording() {
                try recording.writer.finish()
            } else if let lastError {
                // It ended by itself just now.
                self.lastError = nil
                throw lastError
            }
        }
    }

    private func takeRecording() -> Recording? {
        lock.withLock {
            defer { recording = nil }
            return recording
        }
    }

    /// Finishes the recording without being asked to, because no more sound
    /// comes. `completion` is called when all is done.
    private func endRecording(completion: @escaping @Sendable () -> Void = {}) {
        writing.async { [self] in
            guard let recording = takeRecording() else {
                completion()
                return
            }
            var problem: Error?
            do { try recording.writer.finish() } catch { problem = error }
            lastError = problem
            // Not here: whoever waits for `stopRecording` may hold what
            // `onEnd` needs.
            DispatchQueue.global(qos: .userInitiated).async { [problem] in
                recording.onEnd(problem)
                completion()
            }
        }
    }

    /// iOS lets the app go on for a moment, for the file.
    private func endRecordingInBackground() {
        guard lock.withLock({ recording != nil }) else { return }
        MainActor.assumeIsolated {
            let application = UIApplication.shared
            var task = UIBackgroundTaskIdentifier.invalid
            let end: @MainActor () -> Void = {
                guard task != .invalid else { return }
                application.endBackgroundTask(task)
                task = .invalid
            }
            task = application.beginBackgroundTask(withName: "Recording") { MainActor.assumeIsolated { end() } }
            endRecording { DispatchQueue.main.async { MainActor.assumeIsolated { end() } } }
        }
    }

    // MARK: Playing

    func play(_ url: URL, waits: Bool) async throws {
        let player = try control.sync {
            let session = AVAudioSession.sharedInstance()
            if engine == nil, !isShared {
                // With the mode, as that of the microphone is quiet.
                try session.setCategory(.playback, mode: .default)
                try session.setActive(true)
            }
            let player = try AVAudioPlayer(contentsOf: url)
            guard player.play() else { throw LuaServiceError("cannot be played", .readFailed) }
            self.player?.stop()
            self.player = player
            return player
        }
        guard waits else { return }
        while player.isPlaying {
            do {
                try await Task.sleep(nanoseconds: 20_000_000)
            } catch {
                player.stop()
                throw error
            }
        }
        control.sync { releaseSession() }
    }

    func play(_ sound: Data, waits: Bool) async throws {
        let beep = try control.sync {
            do {
                let session = AVAudioSession.sharedInstance()
                if engine == nil, !isShared, !isSpeaking, !isPlayingMusic, player?.isPlaying != true {
                    // Music goes on.
                    if session.category != .playback || session.mode != .default
                        || !session.categoryOptions.contains(.mixWithOthers) {
                        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                    }
                    try session.setActive(true)
                }
                let beep = try AVAudioPlayer(data: sound)
                guard beep.play() else { throw LuaServiceError("the speaker cannot be used now", .unavailable) }
                beeps.removeAll { !$0.isPlaying }
                beeps.append(beep)
                return beep
            } catch let error as LuaServiceError {
                throw error
            } catch {
                throw LuaServiceError("the speaker cannot be used now: \(error.localizedDescription)", .unavailable)
            }
        }
        // Not at once: another beep often follows.
        control.asyncAfter(deadline: .now() + beep.duration + 1) { [weak self] in self?.releaseSession() }
        guard waits else { return }
        while beep.isPlaying {
            do {
                try await Task.sleep(nanoseconds: 5_000_000)
            } catch {
                beep.stop()
                throw error
            }
        }
    }

    func stopPlaying() {
        control.sync {
            guard player != nil || !beeps.isEmpty else { return }
            player?.stop()
            player = nil
            beeps.forEach { $0.stop() }
            beeps = []
            releaseSession()
        }
    }
}

/// Writes a recording. Its sound goes to a WAV file as it comes, which is good
/// whenever the app ends; an M4A file is made at the same time, but without
/// its end it is worth nothing.
private final class SoundWriter {
    private let url: URL
    private let isWAV: Bool
    private let copyURL: URL
    private var copy: LuaWaveWriter?
    private var encoded: AVAudioFile?
    private var format: AVAudioFormat?
    /// For sound in another format, as when headphones are plugged in.
    private var converter: AVAudioConverter?
    private(set) var error: Error?

    init(_ url: URL) {
        self.url = url
        isWAV = url.pathExtension.lowercased() == "wav"
        copyURL = isWAV ? url : url.deletingLastPathComponent().appendingPathComponent(LuaRecordings.safetyCopy)
    }

    var isFull: Bool { (copy?.length ?? 0) > LuaWaveWriter.largest }

    func write(_ given: AVAudioPCMBuffer) {
        guard error == nil else { return }
        do {
            if copy == nil {
                copy = try LuaWaveWriter(copyURL, sampleRate: Int(given.format.sampleRate.rounded()),
                                         channels: Int(given.format.channelCount))
                format = given.format
                if !isWAV { encoded = try? SoundFiles.make(url, format: given.format) }
            }
            guard let buffer = try fitting(given), buffer.frameLength > 0 else { return }
            try copy?.append(Self.samples(of: buffer))
            // Without this one, `finish` makes it from the other.
            do { try encoded?.write(from: buffer) } catch { encoded = nil }
        } catch {
            self.error = error
        }
    }

    /// Finishes the file with what there is, even after an error.
    func finish() throws {
        guard let copy, copy.length > 0 else {
            if let error { throw LuaServiceError("cannot be recorded: \(error.localizedDescription)", .writeFailed) }
            throw LuaServiceError("the microphone gave no sound", .unavailable)
        }
        try copy.finish()
        guard !isWAV else { return }
        let isComplete = encoded != nil && error == nil
        // Letting go of the file finishes it.
        encoded = nil
        if !isComplete || !SoundFiles.isPlayable(url) { try SoundFiles.convert(copyURL, to: url) }
    }

    private func fitting(_ buffer: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer? {
        guard let format, buffer.format != format else { return buffer }
        if converter?.inputFormat != buffer.format { converter = AVAudioConverter(from: buffer.format, to: format) }
        let capacity = Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate
        guard let converter, let result = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(capacity) + 1024) else {
            return nil
        }
        var isGiven = false
        var problem: NSError?
        converter.convert(to: result, error: &problem) { _, status in
            status.pointee = isGiven ? .noDataNow : .haveData
            defer { isGiven = true }
            return isGiven ? nil : buffer
        }
        if let problem { throw problem }
        return result
    }

    /// All channels in turn.
    private static func samples(of buffer: AVAudioPCMBuffer) -> [Float] {
        guard let channels = buffer.floatChannelData else { return [] }
        let count = Int(buffer.frameLength), width = Int(buffer.format.channelCount), step = buffer.stride
        if width == 1, step == 1 { return Array(UnsafeBufferPointer(start: channels[0], count: count)) }
        var samples: [Float] = []
        samples.reserveCapacity(count * width)
        for frame in 0..<count {
            for channel in 0..<width { samples.append(channels[channel][frame * step]) }
        }
        return samples
    }
}

/// Sound files of the kinds that scripts can record.
enum SoundFiles {
    static func make(_ url: URL, format: AVAudioFormat) throws -> AVAudioFile {
        var settings: [String: Any] = [
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
        ]
        if url.pathExtension.lowercased() == "m4a" {
            settings[AVFormatIDKey] = kAudioFormatMPEG4AAC
        } else {
            settings[AVFormatIDKey] = kAudioFormatLinearPCM
            settings[AVLinearPCMBitDepthKey] = 16
            settings[AVLinearPCMIsFloatKey] = false
            settings[AVLinearPCMIsBigEndianKey] = false
        }
        return try AVAudioFile(forWriting: url, settings: settings, commonFormat: format.commonFormat,
                               interleaved: format.isInterleaved)
    }

    /// Makes one of a WAV file.
    static func convert(_ source: URL, to url: URL) throws {
        let sound = try AVAudioFile(forReading: source)
        try? FileManager.default.removeItem(at: url)
        let result = try make(url, format: sound.processingFormat)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: sound.processingFormat, frameCapacity: 65_536) else {
            throw LuaServiceError("there is not enough memory", .failed)
        }
        while sound.framePosition < sound.length {
            try sound.read(into: buffer)
            guard buffer.frameLength > 0 else { break }
            try result.write(from: buffer)
        }
    }

    static func isPlayable(_ url: URL) -> Bool { ((try? AVAudioFile(forReading: url))?.length ?? 0) > 0 }
}

extension LuaRecordings {
    /// Those of all scripts.
    static let shared = LuaRecordings(folder: URL.applicationSupportDirectory.appendingPathComponent("Recordings"),
                                      root: ScriptLibrary.directory)

    /// Saves what recordings held when iOS ended the app.
    func recover() async {
        await recover(convert: { try SoundFiles.convert($0, to: $1) }, isPlayable: { url in
            guard url.pathExtension == "mov" else { return SoundFiles.isPlayable(url) }
            return (try? await AVURLAsset(url: url).load(.isPlayable)) == true
        })
    }
}
