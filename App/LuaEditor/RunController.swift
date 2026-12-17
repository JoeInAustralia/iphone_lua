import Foundation
import LuaRuntime
import Observation

/// One block of console text.
struct ConsoleEntry: Identifiable, Equatable {
    enum Kind: Equatable {
        /// Written by the script to standard output.
        case output
        /// Written by the script to standard error.
        case errorOutput
        /// A message from the app, such as "Finished".
        case info
        /// An error that stopped the script.
        case error
    }

    let id: Int
    var kind: Kind
    var text: String
    /// For errors: the line of the script to show.
    var line: Int?
}

/// Runs scripts and collects their output for the console.
///
/// Every run gets a fresh interpreter, so nothing carries over from one run
/// to the next.
@MainActor
@Observable
final class RunController {
    private(set) var entries: [ConsoleEntry] = []
    private(set) var isRunning = false
    /// Changes whenever console text is added, to scroll to the end.
    private(set) var revision = 0

    /// The console keeps at most this many characters, dropping the oldest.
    var maximumCharacters = 200_000
    /// Scripts see the app's Documents folder (shown in the Files app) as
    /// their folder: relative paths in `files`, `io` and `os` start there.
    /// `storage` values are kept out of sight, in Application Support.
    var configuration = LuaConfiguration(
        memoryLimit: 256 * 1024 * 1024,
        fileAccess: [LuaFileAccess(URL.documentsDirectory)],
        storageURL: URL.applicationSupportDirectory.appending(path: "storage.json")
    )

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var nextID = 0
    @ObservationIgnored private var characterCount = 0

    /// Runs `code`. Errors name the code `chunkName`, as in `main.lua:3: ...`.
    func run(_ code: String, chunkName: String = "main.lua") {
        guard !isRunning else { return }
        isRunning = true
        append(.info, "Running \(chunkName)\n")
        let buffer = OutputBuffer { [weak self] stream, text in
            self?.append(stream == .standardError ? .errorOutput : .output, text)
        }
        let configuration = configuration
        task = Task {
            let start = Date()
            let result: Result<[LuaValue], Error>
            do {
                let interpreter = try LuaInterpreter(configuration: configuration, output: { buffer.write($0, $1) })
                result = .success(try await interpreter.execute(code, chunkName: chunkName))
            } catch {
                result = .failure(error)
            }
            buffer.flush()
            self.finish(result, chunkName: chunkName, elapsed: Date().timeIntervalSince(start))
        }
    }

    /// Stops the running script.
    func stop() {
        task?.cancel()
    }

    /// Waits for the current run to end.
    func waitUntilFinished() async {
        await task?.value
    }

    func clear() {
        entries.removeAll()
        characterCount = 0
        revision += 1
    }

    private func finish(_ result: Result<[LuaValue], Error>, chunkName: String, elapsed: TimeInterval) {
        let time = String(format: "%.2f s", elapsed)
        switch result {
        case .success(let values):
            if !values.isEmpty {
                append(.info, "Returned " + values.map(\.description).joined(separator: ", ") + "\n")
            }
            append(.info, "Finished in \(time)\n")
        case .failure(let error as LuaError) where error.kind == .cancelled:
            append(.info, "Stopped after \(time)\n")
        case .failure(let error as LuaError):
            var text = error.message
            if let traceback = error.traceback {
                text += "\n" + traceback
            }
            let line = error.source == chunkName ? error.line : nil
            append(.error, text + "\n", line: line)
        case .failure(let error):
            append(.error, error.localizedDescription + "\n")
        }
        isRunning = false
        task = nil
    }

    private func append(_ kind: ConsoleEntry.Kind, _ text: String, line: Int? = nil) {
        guard !text.isEmpty else { return }
        if kind == .output || kind == .errorOutput, let last = entries.indices.last,
           entries[last].kind == kind {
            entries[last].text += text
        } else {
            entries.append(ConsoleEntry(id: nextID, kind: kind, text: text, line: line))
            nextID += 1
        }
        characterCount += text.count
        trim()
        revision += 1
    }

    private func trim() {
        while characterCount > maximumCharacters, let first = entries.first {
            let excess = characterCount - maximumCharacters
            if first.text.count <= excess {
                entries.removeFirst()
                characterCount -= first.text.count
            } else {
                entries[0].text.removeFirst(excess)
                characterCount -= excess
            }
        }
    }
}

/// Collects output from the interpreter's thread and hands it to the main
/// thread in batches, in order.
private final class OutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var pending: [(LuaOutputStream, String)] = []
    private var isScheduled = false
    private let deliver: @MainActor (LuaOutputStream, String) -> Void

    init(deliver: @escaping @MainActor (LuaOutputStream, String) -> Void) {
        self.deliver = deliver
    }

    /// Called on the interpreter's thread.
    func write(_ stream: LuaOutputStream, _ text: String) {
        lock.lock()
        if let last = pending.last, last.0 == stream {
            pending[pending.count - 1].1 += text
        } else {
            pending.append((stream, text))
        }
        let schedule = !isScheduled
        isScheduled = true
        lock.unlock()
        if schedule {
            DispatchQueue.main.async { self.flush() }
        }
    }

    /// Delivers everything written so far. Called on the main thread.
    func flush() {
        lock.lock()
        let chunks = pending
        pending.removeAll()
        isScheduled = false
        lock.unlock()
        MainActor.assumeIsolated {
            for (stream, text) in chunks {
                deliver(stream, text)
            }
        }
    }
}
