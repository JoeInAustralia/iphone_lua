/// An error from compiling or running Lua code.
public struct LuaError: Error, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// The code does not compile.
        case syntax
        /// An error was raised while the code ran.
        case runtime
        /// The configured memory limit was reached.
        case memoryLimit
        /// The configured instruction limit was reached.
        case instructionLimit
        /// The configured time limit was reached.
        case timeLimit
        /// `cancel()` was called while the code ran.
        case cancelled
        /// The system could not allocate memory.
        case outOfMemory
        /// An error was raised while handling another error.
        case errorInErrorHandling
    }

    public let kind: Kind
    /// The message, as Lua reports it (e.g. `main:3: attempt to call a nil value`).
    public let message: String
    /// The chunk the error is located in, as Lua shows it (e.g. `main`).
    public let source: String?
    /// The line the error is located at, when known.
    public let line: Int?
    /// A stack traceback, for runtime errors.
    public let traceback: String?
    /// For syntax errors: the code ended before a construct was complete,
    /// so a REPL can ask for another line instead of reporting an error.
    public let isIncompleteInput: Bool

    public init(kind: Kind, message: String, source: String? = nil, line: Int? = nil,
                traceback: String? = nil, isIncompleteInput: Bool = false) {
        self.kind = kind
        self.message = message
        self.source = source
        self.line = line
        self.traceback = traceback
        self.isIncompleteInput = isIncompleteInput
    }

    /// True when execution was stopped by a limit or by cancellation rather
    /// than by an error in the code.
    public var isInterruption: Bool {
        switch kind {
        case .memoryLimit, .instructionLimit, .timeLimit, .cancelled: return true
        default: return false
        }
    }
}

extension LuaError: CustomStringConvertible {
    public var description: String { message }
}
