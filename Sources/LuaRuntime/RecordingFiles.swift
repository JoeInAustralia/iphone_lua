import Foundation

/// Where recordings of `sound` and `camera` grow until they are finished.
/// Each has a folder of its own here, with a note that says where it belongs,
/// and only moves there once it is complete. So a script never replaces a
/// file with half a recording, and when the app ends in the middle of one,
/// `recover` finds what there is.
public final class LuaRecordings: Sendable {
    /// A recording on its way.
    public struct Draft: Sendable, Equatable {
        /// Its folder, in which there may be other files too.
        public var folder: URL
        public var file: URL
        public var destination: URL
        public var overwrites: Bool
    }

    private struct Note: Codable {
        var file: String
        /// Below `root` when it can be, as iOS may move the app's folders.
        var destination: String
        var isBelowRoot: Bool
        var overwrites: Bool
    }

    /// The sound as it came, next to a recording of another kind.
    public static let safetyCopy = "sound.wav"

    private let folder: URL
    private let root: URL?
    /// The folders of the recordings that are not left over, in all runs.
    private static let active = Active()

    private final class Active: @unchecked Sendable {
        let lock = NSLock()
        var names: Set<String> = []
    }

    /// Recordings grow in `folder`; most belong below `root`.
    public init(folder: URL = FileManager.default.temporaryDirectory.appendingPathComponent("LuaRecordings"),
                root: URL? = nil) {
        self.folder = folder
        self.root = root
    }

    public func begin(_ destination: URL, overwrites: Bool = false) throws -> Draft {
        let id = UUID().uuidString
        let own = folder.appendingPathComponent(id, isDirectory: true)
        let draft = Draft(folder: own, file: own.appendingPathComponent("recording." + destination.pathExtension.lowercased()),
                          destination: destination, overwrites: overwrites)
        var note = Note(file: draft.file.lastPathComponent, destination: destination.path, isBelowRoot: false,
                        overwrites: overwrites)
        if let root = root?.path, destination.path.hasPrefix(root + "/") {
            note.destination = String(destination.path.dropFirst(root.count + 1))
            note.isBelowRoot = true
        }
        Self.active.lock.withLock { _ = Self.active.names.insert(id) }
        do {
            try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
            try JSONEncoder().encode(note).write(to: own.appendingPathComponent("note.json"))
        } catch {
            discard(draft)
            throw LuaServiceError("\(destination.lastPathComponent): cannot be recorded: \(error.localizedDescription)",
                                  .writeFailed)
        }
        return draft
    }

    /// Moves a complete recording to where it belongs, and returns that. The
    /// name gets a number when another file has it by now, unless the script
    /// wanted it replaced.
    public func finish(_ draft: Draft) throws -> URL {
        let files = FileManager.default
        var url = draft.destination
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if draft.overwrites, files.fileExists(atPath: url.path) {
            // In one step, so that there is always a complete one; what comes
            // from another volume has to move next to it first.
            var new = draft.file
            if rename(new.path, url.path) != 0 {
                new = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString)")
                try files.moveItem(at: draft.file, to: new)
                guard rename(new.path, url.path) == 0 else {
                    let error = errno
                    try? files.moveItem(at: new, to: draft.file)
                    throw NSError(domain: NSPOSIXErrorDomain, code: Int(error))
                }
            }
        } else {
            let name = url.deletingPathExtension().lastPathComponent, ending = url.pathExtension
            var count = 1
            while files.fileExists(atPath: url.path) {
                count += 1
                url = url.deletingLastPathComponent().appendingPathComponent("\(name) \(count).\(ending)")
            }
            try files.moveItem(at: draft.file, to: url)
        }
        discard(draft)
        return url
    }

    /// Forgets a recording in which there is nothing.
    public func discard(_ draft: Draft) {
        try? FileManager.default.removeItem(at: draft.folder)
        release(draft)
    }

    /// Leaves it for `recover`.
    func release(_ draft: Draft) {
        Self.active.lock.withLock { _ = Self.active.names.remove(draft.folder.lastPathComponent) }
    }

    /// Finishes the recordings that the app could not, and returns where they
    /// are now. `convert` makes the second file of the first, which is a WAV
    /// file; `isPlayable` looks at a file that may lack its end. What cannot be
    /// saved stays for the next time.
    @discardableResult
    public func recover(convert: @Sendable (URL, URL) throws -> Void,
                        isPlayable: @Sendable (URL) async -> Bool) async -> [URL] {
        let files = FileManager.default
        var saved: [URL] = []
        for own in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            guard !Self.active.lock.withLock({ Self.active.names.contains(own.lastPathComponent) }),
                  let data = try? Data(contentsOf: own.appendingPathComponent("note.json")),
                  let note = try? JSONDecoder().decode(Note.self, from: data) else { continue }
            let destination: URL
            if note.isBelowRoot {
                guard let root else { continue }
                destination = root.appendingPathComponent(note.destination)
            } else {
                destination = URL(fileURLWithPath: note.destination)
            }
            let draft = Draft(folder: own, file: own.appendingPathComponent(note.file), destination: destination,
                              overwrites: note.overwrites)
            let copy = own.appendingPathComponent(Self.safetyCopy)
            let sound = files.fileExists(atPath: copy.path) ? copy
                : draft.file.pathExtension == "wav" ? draft.file : nil
            do {
                if let sound {
                    guard try LuaWaveWriter.repair(sound) else {
                        discard(draft)
                        continue
                    }
                    if sound != draft.file {
                        try? files.removeItem(at: draft.file)
                        try convert(sound, draft.file)
                    }
                } else if !files.fileExists(atPath: draft.file.path) {
                    discard(draft)
                    continue
                }
                guard await isPlayable(draft.file) else { continue }
                saved.append(try finish(draft))
            } catch {
                continue
            }
        }
        return saved
    }
}

/// Writes sound to a WAV file as it comes. The file is good up to the last
/// piece whatever happens, but for the lengths at its beginning, which
/// `finish` and `repair` put right.
public final class LuaWaveWriter {
    private static let headerLength = 44
    /// The format has no room for more.
    public static let largest = 4_000_000_000

    private let file: FileHandle
    private let url: URL
    /// The bytes of sound so far.
    public private(set) var length = 0

    public init(_ url: URL, sampleRate: Int, channels: Int) throws {
        self.url = url
        var header = Data()
        func add(_ text: String) { header.append(contentsOf: text.utf8) }
        func add(_ value: Int, bytes: Int) {
            for i in 0..<bytes { header.append(UInt8(truncatingIfNeeded: value >> (8 * i))) }
        }
        add("RIFF"); add(0, bytes: 4); add("WAVEfmt "); add(16, bytes: 4)
        add(1, bytes: 2); add(channels, bytes: 2); add(sampleRate, bytes: 4)
        add(sampleRate * channels * 2, bytes: 4); add(channels * 2, bytes: 2); add(16, bytes: 2)
        add("data"); add(0, bytes: 4)
        try header.write(to: url)
        file = try FileHandle(forWritingTo: url)
        try file.seekToEnd()
    }

    /// Adds samples from -1 to 1, those of all channels in turn.
    public func append(_ samples: [Float]) throws {
        let values = samples.map { Int16((min(max($0, -1), 1) * 32767).rounded()).littleEndian }
        let data = values.withUnsafeBytes { Data($0) }
        try file.write(contentsOf: data)
        length += data.count
    }

    public func finish() throws {
        try file.close()
        try Self.repair(url)
    }

    /// Gives the file the lengths that fit what is in it. Returns whether
    /// there is any sound.
    @discardableResult
    public static func repair(_ url: URL) throws -> Bool {
        let file = try FileHandle(forUpdating: url)
        defer { try? file.close() }
        let size = Int(try file.seekToEnd())
        guard size > headerLength else { return false }
        try file.seek(toOffset: 32)
        let block = try file.read(upToCount: 2).map { Int($0[$0.startIndex]) | Int($0[$0.startIndex + 1]) << 8 } ?? 2
        let length = (size - headerLength) / max(block, 1) * max(block, 1)
        func write(_ value: Int, at offset: UInt64) throws {
            try file.seek(toOffset: offset)
            try file.write(contentsOf: Data((0..<4).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }))
        }
        try file.truncate(atOffset: UInt64(headerLength + length))
        try write(36 + length, at: 4)
        try write(length, at: 40)
        return length > 0
    }
}

/// The recording of one library in one run: `sound` and `camera` treat theirs
/// alike.
final class LuaRecorder: @unchecked Sendable {
    private struct Running {
        var draft: LuaRecordings.Draft
        /// As the script calls it.
        var name: String
        var started: TimeInterval
    }

    private let files: LuaRecordings
    private let lock = NSLock()
    private var running: Running?
    /// How one ended that the script did not stop.
    private var last: Result<String, LuaServiceError>?

    init(files: LuaRecordings) { self.files = files }

    var isRecording: Bool { lock.withLock { running != nil } }

    /// What the script sees of the recording that runs.
    var state: [String: Any]? {
        lock.withLock {
            running.map {
                ["path": $0.name,
                 "elapsed": ((ProcessInfo.processInfo.systemUptime - $0.started) * 10_000).rounded() / 10_000]
            }
        }
    }

    func begin(_ url: URL, name: String, overwrites: Bool) throws -> LuaRecordings.Draft {
        try lock.withLock {
            guard running == nil else { throw LuaServiceError("already recording", .busy) }
            guard overwrites || !FileManager.default.fileExists(atPath: url.path) else {
                throw LuaServiceError("\(name): there is a file with this name already (overwrite = true replaces it)",
                                      .alreadyExists)
            }
            last = nil
            let draft = try files.begin(url, overwrites: overwrites)
            running = Running(draft: draft, name: name, started: ProcessInfo.processInfo.systemUptime)
            return draft
        }
    }

    /// The recording could not start.
    func abandon(_ draft: LuaRecordings.Draft) {
        lock.withLock { if running?.draft == draft { running = nil } }
        files.discard(draft)
    }

    /// The recording is complete, or has an error: then what there is of it
    /// stays for `LuaRecordings.recover`. Returns the script's name for it, or
    /// `nil` when it had ended before.
    @discardableResult
    func end(_ draft: LuaRecordings.Draft, error: Error? = nil,
             byItself: Bool = false) -> Result<String, LuaServiceError>? {
        lock.withLock {
            guard let running, running.draft == draft else { return nil }
            self.running = nil
            let result: Result<String, LuaServiceError>
            if let error {
                let error = LuaServiceError(error)
                files.release(draft)
                result = .failure(error.with(message: "\(running.name): \(error.message)"))
            } else {
                do {
                    let url = try files.finish(draft)
                    result = .success(url.lastPathComponent == draft.destination.lastPathComponent ? running.name
                        : (running.name as NSString).deletingLastPathComponent.isEmpty ? url.lastPathComponent
                        : ((running.name as NSString).deletingLastPathComponent as NSString)
                            .appendingPathComponent(url.lastPathComponent))
                } catch {
                    files.release(draft)
                    result = .failure(LuaServiceError("\(running.name): cannot be saved: \(error.localizedDescription)",
                                                      .writeFailed))
                }
            }
            if byItself { last = result }
            return result
        }
    }

    var draft: LuaRecordings.Draft? { lock.withLock { running?.draft } }

    /// For a script that stops the recording: what has become of it, or `nil`
    /// when there was none.
    func answer(_ result: Result<String, LuaServiceError>?) throws -> Answer {
        let result = result ?? lock.withLock {
            defer { last = nil }
            return last
        }
        return Answer(value: try result?.get())
    }
}
