import CLua
import Foundation

/// An embedded Lua 5.4 interpreter with its own, persistent global state.
///
/// Each interpreter is isolated from every other one. Globals defined by one
/// execution remain visible to the next, which is what a REPL needs; create
/// a new interpreter for a fresh environment.
///
/// Executions on one interpreter run one at a time: `execute` and `evaluate`
/// block the calling thread (the `async` variants run on the interpreter's
/// own queue). `cancel()` may be called from any thread. Output and module
/// callbacks are called on the thread running the code and must not call
/// back into the same interpreter.
public final class LuaInterpreter: @unchecked Sendable {
    public typealias OutputHandler = @Sendable (LuaOutputStream, String) -> Void
    /// Returns the source of a module for `require`, or `nil` when it is not
    /// known, in which case `moduleDirectories` are searched next.
    public typealias ModuleProvider = @Sendable (String) -> String?

    private let runtime: OpaquePointer
    private let callbacks: Callbacks
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "LuaInterpreter", qos: .userInitiated)

    /// Creates an interpreter.
    ///
    /// - Parameters:
    ///   - configuration: Libraries, limits and module directories.
    ///   - output: Receives everything written by `print`, `io.write`,
    ///     `io.stdout`, `io.stderr` and Lua warnings.
    /// - Throws: `LuaError` with kind `.memoryLimit` or `.outOfMemory` when
    ///   the state cannot be created.
    public init(configuration: LuaConfiguration = LuaConfiguration(),
                output: OutputHandler? = nil) throws {
        RegexEngine.install()
        let callbacks = Callbacks(output: output)
        let context = Unmanaged.passUnretained(callbacks).toOpaque()
        guard let runtime = luart_new(configuration.libraries.rawValue | 1,
                                      configuration.memoryLimit.map { max(1, $0) } ?? 0,
                                      outputCallback, context) else {
            throw LuaError(kind: configuration.memoryLimit == nil ? .outOfMemory : .memoryLimit,
                           message: "could not create the Lua state")
        }
        self.runtime = runtime
        self.callbacks = callbacks
        self.configuration = configuration
        luart_set_host(runtime, hostCallback)
        // So that all times of events have the same start.
        if let started = configuration.sensing?.started { luart_set_started(runtime, started) }
        applyConfiguration()
    }

    deinit {
        luart_close(runtime)
    }

    /// The current settings. Changes apply to the next execution.
    public var configuration: LuaConfiguration {
        didSet { withLock { applyConfiguration() } }
    }

    /// Supplies module sources to `require` ahead of `moduleDirectories`,
    /// for example from unsaved editor buffers.
    public var moduleProvider: ModuleProvider? {
        get { callbacks.moduleProvider }
        set {
            withLock {
                callbacks.moduleProvider = newValue
                luart_set_module_provider(runtime, newValue == nil ? nil : moduleCallback)
            }
        }
    }

    /// Bytes currently held by the Lua state.
    public var memoryUsed: Int {
        withLock { Int(luart_memory_used(runtime)) }
    }

    /// Approximate number of VM instructions run by the last execution.
    public var lastInstructionCount: UInt64 {
        withLock { luart_instruction_count(runtime) }
    }

    /// Stops the running execution, which then throws a `LuaError` of kind
    /// `.cancelled`. Safe to call from any thread. Lua code that is inside a
    /// single long C call (such as a pattern match) stops when the call
    /// returns.
    public func cancel() {
        luart_cancel(runtime)
    }

    // MARK: - Execution

    /// Runs a chunk of Lua code and returns the values it returns.
    ///
    /// - Parameter chunkName: Names the code in error messages and
    ///   tracebacks, e.g. `main:3: attempt to call a nil value`.
    @discardableResult
    public func execute(_ code: String, chunkName: String = "main") throws -> [LuaValue] {
        try run(code, chunkName: chunkName, repl: false, token: nil)
    }

    /// Runs one REPL entry. The entry is first tried as an expression, so
    /// `1 + 1` returns `2`, then as a statement. Globals persist between
    /// entries; `local` variables last only for their entry, as in the
    /// standalone `lua` interpreter. A syntax error with
    /// `isIncompleteInput` set means the entry needs more lines.
    @discardableResult
    public func evaluate(_ code: String, chunkName: String = "stdin") throws -> [LuaValue] {
        try run(code, chunkName: chunkName, repl: true, token: nil)
    }

    /// Runs a Lua source file. Errors name the file by its last path
    /// component. A first line starting with `#` is ignored, as by `lua`.
    @discardableResult
    public func execute(fileAt url: URL) throws -> [LuaValue] {
        let (code, name) = try Self.readSource(url)
        return try execute(code, chunkName: name)
    }

    /// Runs a chunk on the interpreter's queue. Cancelling the task cancels
    /// the execution.
    @discardableResult
    public func execute(_ code: String, chunkName: String = "main") async throws -> [LuaValue] {
        try await runAsync { token in
            try self.run(code, chunkName: chunkName, repl: false, token: token)
        }
    }

    /// Runs one REPL entry on the interpreter's queue. Cancelling the task
    /// cancels the execution.
    @discardableResult
    public func evaluate(_ code: String, chunkName: String = "stdin") async throws -> [LuaValue] {
        try await runAsync { token in
            try self.run(code, chunkName: chunkName, repl: true, token: token)
        }
    }

    /// Runs a Lua source file on the interpreter's queue. Cancelling the
    /// task cancels the execution.
    @discardableResult
    public func execute(fileAt url: URL) async throws -> [LuaValue] {
        let (code, name) = try Self.readSource(url)
        return try await execute(code, chunkName: name)
    }

    /// Runs a chunk on the interpreter's queue and returns the values it
    /// returns as text, the form Shortcuts takes them in: strings as they
    /// are, tables as JSON (an error if they hold functions or other values
    /// JSON cannot show), `nil` as `nil`, and other values as `tostring`
    /// shows them. Cancelling the task cancels the execution.
    public func executeReturningText(_ code: String, chunkName: String = "main") async throws -> [String?] {
        try await runAsync { token in
            try self.run(code, chunkName: chunkName, repl: false, token: token) { L, index, display in
                try self.text(L, at: index, display: display)
            }
        }
    }

    /// Runs one REPL entry on the interpreter's queue, as `evaluate` does,
    /// and returns the values it returns as text to show: tables with their
    /// contents, as in `{1, 2, name = "x"}`, unless they have a `__tostring`
    /// of their own, and other values as `tostring` shows them. Cancelling
    /// the task cancels the execution.
    public func evaluateDescribing(_ code: String, chunkName: String = "stdin") async throws -> [String] {
        try await runAsync { token in
            try self.run(code, chunkName: chunkName, repl: true, token: token) { L, index, display in
                let text = self.string(L, at: display)
                guard lua_type(L, index) == LUA_TTABLE, text.hasPrefix("table: 0x") else { return text }
                var describer = TableDescriber(L)
                return describer.describe(index)
            }
        }
    }

    /// The syntax error in a REPL entry, or `nil` when it compiles. Nothing
    /// is run.
    public static func syntaxError(inEntry code: String, chunkName: String = "stdin") -> LuaError? {
        guard let lua = try? LuaInterpreter(configuration: LuaConfiguration(libraries: [])) else { return nil }
        // Code after a return is compiled but never reached.
        func check(_ start: String) -> LuaError? {
            do {
                _ = try lua.run("do return end " + start + code, chunkName: chunkName, repl: false, token: nil)
                return nil
            } catch {
                return error as? LuaError
            }
        }
        guard let asExpression = check("return "), let asStatement = check("") else { return nil }
        // `1 +` is only unfinished as an expression.
        return asExpression.isIncompleteInput && !asStatement.isIncompleteInput ? asExpression : asStatement
    }

    /// Whether a REPL entry needs more lines: it is the start of valid code.
    /// A quoted string without its closing quote does not count, since it
    /// cannot go on in the next line.
    public static func isIncomplete(entry code: String) -> Bool {
        guard let error = syntaxError(inEntry: code) else { return false }
        return error.isIncompleteInput && !error.message.contains("unfinished string")
    }

    // MARK: - Interface events

    /// Whether the last execution ended because the script called
    /// `os.exit`. Such an execution counts as successful.
    public var didExit: Bool {
        withLock { luart_exited(runtime) != 0 }
    }

    /// Delivers an event from the `ui` library's interface or the
    /// `graphics` library's canvas, running the callback it names; errors in the callback are thrown like those of
    /// `execute`. Changes the callback makes to the widgets, and what it
    /// draws, reach `LuaConfiguration.interface` and `.canvas` before this
    /// returns.
    public func send(_ event: LuaInterfaceEvent) throws {
        lock.lock()
        defer { lock.unlock() }
        luart_reset_cancel(runtime)
        let data = event.json
        let status = data.withUnsafeBytes { bytes in
            luart_dispatch(runtime, event.library, bytes.baseAddress?.assumingMemoryBound(to: CChar.self), bytes.count)
        }
        guard status == LUART_OK else {
            throw makeError(status)
        }
    }

    /// Delivers an event on the interpreter's queue. Cancelling the task
    /// cancels the callback.
    public func send(_ event: LuaInterfaceEvent) async throws {
        _ = try await runAsync { token in
            if token.isCancelled {
                throw LuaError(kind: .cancelled, message: "execution cancelled")
            }
            try self.send(event)
            return []
        }
    }

    // MARK: - Implementation

    private func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }

    private func applyConfiguration() {
        callbacks.services = HostServices(configuration, graphics: callbacks.graphics)
        luart_set_memory_limit(runtime, configuration.memoryLimit.map { max(1, $0) } ?? 0)
        luart_set_instruction_limit(runtime, configuration.instructionLimit ?? 0)
        luart_set_time_limit(runtime, configuration.timeLimit ?? 0)
        luart_set_module_path(runtime, configuration.packagePath)
        luart_clear_file_roots(runtime)
        for access in configuration.fileAccess {
            luart_add_file_root(runtime, access.directory.standardizedFileURL.path, access.isWritable ? 1 : 0)
        }
        luart_set_home(runtime, configuration.workingDirectory?.standardizedFileURL.path)
        luart_set_protects_scripts(runtime, configuration.protectsScripts ? 1 : 0)
        if let input = configuration.shortcutInput {
            var bytes = Array(input.utf8)
            let count = bytes.count
            bytes.append(0)
            _ = bytes.withUnsafeBufferPointer { buffer in
                buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) {
                    luart_set_shortcut_input(runtime, $0, count)
                }
            }
        } else {
            _ = luart_set_shortcut_input(runtime, nil, 0)
        }
        let storage = [configuration.storageURL, configuration.sharedStorageURL].map { $0?.standardizedFileURL }
        for url in storage.compactMap({ $0 }) {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
        }
        luart_set_storage_path(runtime, storage[0]?.path, storage[1]?.path)
        luart_set_shows_all_storage(runtime, configuration.showsAllStorage ? 1 : 0)
    }

    private static func readSource(_ url: URL) throws -> (String, String) {
        var code = String(decoding: try Data(contentsOf: url), as: UTF8.self)
        if code.hasPrefix("#") {
            code = "--" + code  // keeps line numbers
        }
        return (code, url.lastPathComponent)
    }

    private func runAsync<T: Sendable>(_ body: @escaping @Sendable (CancellationToken) throws -> T)
        async throws -> T
    {
        let token = CancellationToken()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    continuation.resume(with: Result { try body(token) })
                }
            }
        } onCancel: {
            token.cancel()
            self.cancel()
        }
    }

    private func run(_ code: String, chunkName: String, repl: Bool,
                     token: CancellationToken?) throws -> [LuaValue] {
        try run(code, chunkName: chunkName, repl: repl, token: token) { L, index, display in
            value(L, at: index, display: display)
        }
    }

    /// Runs code and converts each returned value with `convert`, which
    /// gets the state, the value's stack index and its display string's.
    private func run<T>(_ code: String, chunkName: String, repl: Bool, token: CancellationToken?,
                        convert: (OpaquePointer?, Int32, Int32) throws -> T) throws -> [T] {
        lock.lock()
        defer { lock.unlock() }
        // Reset before checking the token: a cancel that lands after the
        // check sets the runtime flag again.
        luart_reset_cancel(runtime)
        if token?.isCancelled == true {
            throw LuaError(kind: .cancelled, message: "execution cancelled")
        }
        var bytes = Array(code.utf8)
        let length = bytes.count
        bytes.append(0)
        var count: Int32 = 0
        let status = bytes.withUnsafeBufferPointer { buffer in
            ("=" + chunkName).withCString { name in
                buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buffer.count) {
                    luart_execute(runtime, $0, length, name, repl ? 1 : 0, &count)
                }
            }
        }
        guard status == LUART_OK else {
            throw makeError(status)
        }
        let L = luart_state(runtime)
        let n = Int32(count)
        let base = lua_gettop(L) - 2 * n
        defer { lua_settop(L, base) }
        return try (1..<(n + 1)).map { i in
            try convert(L, base + i, base + n + i)
        }
    }

    /// The text of a returned value for `executeReturningText`.
    private func text(_ L: OpaquePointer?, at index: Int32, display: Int32) throws -> String? {
        switch lua_type(L, index) {
        case LUA_TNIL:
            return nil
        case LUA_TSTRING:
            return string(L, at: index)
        case LUA_TTABLE:
            let top = lua_gettop(L)
            defer { lua_settop(L, top) }
            var length = 0
            guard let json = luart_json_text(runtime, index, &length) else {
                throw LuaError(kind: .runtime,
                               message: "the script returned a table that cannot be converted to JSON (\(string(L, at: display)))")
            }
            return String(decoding: UnsafeRawBufferPointer(start: json, count: length), as: UTF8.self)
        default:
            return string(L, at: display)
        }
    }

    private func value(_ L: OpaquePointer?, at index: Int32, display: Int32) -> LuaValue {
        let type = lua_type(L, index)
        switch type {
        case LUA_TNIL:
            return .nil
        case LUA_TBOOLEAN:
            return .boolean(lua_toboolean(L, index) != 0)
        case LUA_TNUMBER:
            if lua_isinteger(L, index) != 0 {
                return .integer(Int64(lua_tointegerx(L, index, nil)))
            }
            return .number(lua_tonumberx(L, index, nil))
        case LUA_TSTRING:
            return .string(string(L, at: index))
        default:
            return .other(typeName: String(cString: lua_typename(L, type)),
                          description: string(L, at: display))
        }
    }

    private func string(_ L: OpaquePointer?, at index: Int32) -> String {
        var length = 0
        guard let pointer = lua_tolstring(L, index, &length) else { return "" }
        return String(decoding: UnsafeRawBufferPointer(start: pointer, count: length),
                      as: UTF8.self)
    }

    private func makeError(_ status: luart_status) -> LuaError {
        let kind: LuaError.Kind
        switch status {
        case LUART_SYNTAX_ERROR: kind = .syntax
        case LUART_MEMORY_LIMIT: kind = .memoryLimit
        case LUART_INSTRUCTION_LIMIT: kind = .instructionLimit
        case LUART_TIME_LIMIT: kind = .timeLimit
        case LUART_CANCELLED: kind = .cancelled
        case LUART_OUT_OF_MEMORY: kind = .outOfMemory
        case LUART_ERROR_IN_HANDLER: kind = .errorInErrorHandling
        default: kind = .runtime
        }
        let line = luart_error_line(runtime)
        return LuaError(
            kind: kind,
            message: String(cString: luart_error_message(runtime)),
            source: luart_error_source(runtime).map { String(cString: $0) },
            line: line >= 0 ? Int(line) : nil,
            traceback: kind == .runtime ? luart_error_traceback(runtime).map { String(cString: $0) } : nil,
            isIncompleteInput: luart_error_incomplete(runtime) != 0
        )
    }
}

// MARK: - Callbacks

private final class Callbacks: @unchecked Sendable {
    let output: LuaInterpreter.OutputHandler?
    var moduleProvider: LuaInterpreter.ModuleProvider?
    /// The images made by scripts, which outlive configuration changes.
    let graphics = GraphicsService()
    var services: HostServices

    init(output: LuaInterpreter.OutputHandler?) {
        services = HostServices(LuaConfiguration(http: nil, clipboard: nil, notifications: nil, graphics: nil),
                                graphics: graphics)
        self.output = output
    }
}

private final class CancellationToken: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}

private let outputCallback: luart_output_fn = { context, stream, data, length in
    guard let context, let data else { return }
    let callbacks = Unmanaged<Callbacks>.fromOpaque(context).takeUnretainedValue()
    guard let output = callbacks.output else { return }
    let text = String(decoding: UnsafeRawBufferPointer(start: data, count: length), as: UTF8.self)
    output(stream == LUART_STDERR ? .standardError : .standardOutput, text)
}

private let hostCallback: luart_host_fn = { context, call in
    guard let context, let call else { return }
    let callbacks = Unmanaged<Callbacks>.fromOpaque(context).takeUnretainedValue()
    HostBridge.answer(call, services: callbacks.services)
}

private let moduleCallback: luart_module_fn = { context, name, length in
    guard let context, let name else { return nil }
    let callbacks = Unmanaged<Callbacks>.fromOpaque(context).takeUnretainedValue()
    guard let source = callbacks.moduleProvider?(String(cString: name)) else { return nil }
    let bytes = Array(source.utf8)
    guard let buffer = malloc(max(bytes.count, 1)) else { return nil }
    bytes.withUnsafeBytes { source in
        if let address = source.baseAddress {
            buffer.copyMemory(from: address, byteCount: source.count)
        }
    }
    length?.pointee = bytes.count
    return buffer.assumingMemoryBound(to: CChar.self)
}
