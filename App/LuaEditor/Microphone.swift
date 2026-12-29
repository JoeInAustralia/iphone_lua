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

    private struct Recording {
        var url: URL
        var file: AVAudioFile?
        var seconds: TimeInterval = 0
        var error: Error?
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
            if type == AVAudioSession.InterruptionType.ended.rawValue { self?.resume(always: false) }
        }
        center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) { [weak self] _ in
            self?.resume(always: true)
        }
    }

    func authorize() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    // MARK: Listening

    func start(handler: @escaping @Sendable (LuaSoundChunk) -> Void) throws {
        try control.sync {
            self.handler = handler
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
                throw LuaServiceError("the microphone cannot be used now: \(error.localizedDescription)")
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
                throw LuaServiceError("the speaker cannot be used now: \(error.localizedDescription)")
            }
        }
    }

    /// Prepares the audio session for the `music` library.
    func prepareForMusic() throws {
        try control.sync {
            guard engine == nil, !isShared, !isSpeaking else { return }
            do {
                let session = AVAudioSession.sharedInstance()
                if session.category != .playback || !session.categoryOptions.isEmpty {
                    try session.setCategory(.playback)
                }
                try session.setActive(true)
            } catch {
                throw LuaServiceError("the speaker cannot be used now: \(error.localizedDescription)")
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
            try? startEngine()
        }
    }

    private func startEngine() throws {
        guard let handler else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            // Measurement mode leaves the sound as it is, so that levels
            // can be compared.
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
            try session.setActive(true)
        } catch {
            throw LuaServiceError("the microphone cannot be used now: \(error.localizedDescription)")
        }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        // Without a microphone there is no format, and a tap would crash.
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw LuaServiceError("there is no microphone")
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
            throw LuaServiceError("the microphone cannot be used now: \(error.localizedDescription)")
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

    func startRecording(to url: URL) throws {
        lock.withLock { recording = Recording(url: url) }
    }

    /// On the engine's thread.
    private func record(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            guard var recording, recording.error == nil else { return }
            do {
                let file: AVAudioFile
                if let open = recording.file {
                    file = open
                } else {
                    file = try Self.makeFile(recording.url, format: buffer.format)
                }
                recording.file = file
                try file.write(from: buffer)
                recording.seconds += Double(buffer.frameLength) / buffer.format.sampleRate
            } catch {
                recording.error = error
            }
            self.recording = recording
        }
    }

    private static func makeFile(_ url: URL, format: AVAudioFormat) throws -> AVAudioFile {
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

    func stopRecording() throws -> TimeInterval {
        // Letting go of the file finishes it.
        let finished = lock.withLock {
            defer { recording = nil }
            return recording.map { ($0.url.lastPathComponent, $0.seconds, $0.error) }
        }
        guard let (name, seconds, error) = finished else { return 0 }
        if let error { throw LuaServiceError("\(name): cannot be recorded: \(error.localizedDescription)") }
        guard seconds > 0 else { throw LuaServiceError("the microphone gave no sound") }
        return seconds
    }

    // MARK: Playing

    func play(_ url: URL, waits: Bool) async throws {
        let player = try control.sync {
            let session = AVAudioSession.sharedInstance()
            if engine == nil, !isShared {
                try session.setCategory(.playback)
                try session.setActive(true)
            }
            let player = try AVAudioPlayer(contentsOf: url)
            guard player.play() else { throw LuaServiceError("cannot be played") }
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
                    if session.category != .playback || !session.categoryOptions.contains(.mixWithOthers) {
                        try session.setCategory(.playback, options: [.mixWithOthers])
                    }
                    try session.setActive(true)
                }
                let beep = try AVAudioPlayer(data: sound)
                guard beep.play() else { throw LuaServiceError("the speaker cannot be used now") }
                beeps.removeAll { !$0.isPlaying }
                beeps.append(beep)
                return beep
            } catch let error as LuaServiceError {
                throw error
            } catch {
                throw LuaServiceError("the speaker cannot be used now: \(error.localizedDescription)")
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
