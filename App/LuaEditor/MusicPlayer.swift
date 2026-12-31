import AVFoundation
import LuaRuntime

/// Plays the music of the `music` library.
final class AppMusicPlayer: LuaMusicPlayer, @unchecked Sendable {
    static let shared = AppMusicPlayer()

    private struct Piece {
        /// Everything, or the beginning.
        var first: AVAudioPlayer
        /// What follows without a gap, again and again.
        var loop: AVAudioPlayer?
        /// By the loudspeaker's clock.
        var started: TimeInterval
        /// Once through, without the ringing of the last notes.
        var seconds: TimeInterval

        var isPlaying: Bool { first.isPlaying || loop?.isPlaying == true }
        /// Since the start, less what is still to come before it.
        var position: TimeInterval { max(0, first.deviceCurrentTime - started) }

        func stop() {
            first.stop()
            loop?.stop()
        }
    }

    private let lock = NSLock()
    private var pieces: [String: Piece] = [:]

    var isPlaying: Bool { lock.withLock { pieces.values.contains(where: \.isPlaying) } }

    func play(_ music: LuaRenderedMusic, id: String) async throws {
        try AppMicrophone.shared.prepareForMusic()
        let first: AVAudioPlayer, loop: AVAudioPlayer?
        do {
            first = try AVAudioPlayer(data: music.start)
            loop = try music.loop.map(AVAudioPlayer.init(data:))
        } catch {
            throw LuaServiceError("the speaker cannot be used now: \(error.localizedDescription)", .unavailable)
        }
        // Both start by the same clock, so the second follows without a gap.
        // Music that ends need not be planned, and sounds sooner.
        loop?.numberOfLoops = -1
        first.prepareToPlay()
        loop?.prepareToPlay()
        let start = first.deviceCurrentTime + (loop == nil ? 0 : 0.05)
        let plays = loop == nil ? first.play()
            : first.play(atTime: start) && loop!.play(atTime: start + first.duration)
        guard plays else {
            first.stop()
            loop?.stop()
            throw LuaServiceError("the speaker cannot be used now", .unavailable)
        }
        let piece = Piece(first: first, loop: loop, started: start, seconds: music.seconds)
        lock.withLock { pieces[id] = piece }
        // A script stopped just now has nobody left to stop the music.
        guard !Task.isCancelled else {
            stop(id)
            throw CancellationError()
        }
        KeepAwake.set(.music, true)
        if loop == nil { tidy(after: first.duration + 0.2) }
    }

    func position(of id: String) -> TimeInterval? {
        lock.withLock { pieces[id].flatMap { $0.isPlaying ? $0.position : nil } }
    }

    func stop(_ id: String) {
        guard let piece = lock.withLock({ pieces.removeValue(forKey: id) }) else { return }
        piece.stop()
        tidy(after: 0)
    }

    func stopAll() {
        let left = lock.withLock {
            let left = pieces.filter { $0.value.loop != nil || $0.value.position < $0.value.seconds }
            for id in left.keys { pieces[id] = nil }
            return left.values
        }
        guard !left.isEmpty else { return }
        left.forEach { $0.stop() }
        tidy(after: 0)
    }

    /// Lets go of what has ended.
    private func tidy(after delay: TimeInterval) {
        DispatchQueue.global().asyncAfter(deadline: .now() + delay) { [self] in
            let isSilent = lock.withLock {
                pieces = pieces.filter(\.value.isPlaying)
                return pieces.isEmpty
            }
            guard isSilent else { return }
            KeepAwake.set(.music, false)
            AppMicrophone.shared.speechEnded()
        }
    }
}
