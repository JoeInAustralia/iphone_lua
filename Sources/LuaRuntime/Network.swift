import Foundation

// What the libraries `socket`, `websocket`, `mqtt`, `webserver` and `bonjour`
// need from the system: connections, a way to accept them, and finding
// services. SystemNetwork.swift uses Apple's Network framework for it;
// Networking.swift is what the libraries do with it.

/// How a connection is protected.
public enum LuaNetworkSecurity: Sendable, Equatable {
    case none
    /// TLS, with a certificate that the system trusts.
    case tls
    /// TLS, with the certificate that has this SHA-256 fingerprint (64 lower
    /// case hex digits) and no other.
    case trusting(String)
}

/// A TCP connection. Methods may be called on any thread.
public protocol LuaNetworkConnection: Sendable {
    /// The other side.
    var address: String { get }
    var port: Int { get }
    /// Returns once the system has taken the data. Data of one call stays
    /// together.
    func send(_ data: Data) async throws
    /// Waits for data and returns what has come, or `nil` at the end. Only
    /// one task may do this at a time.
    func receive() async throws -> Data?
    /// Ends the connection after what was sent.
    func finish()
    /// Ends it at once: waiting calls throw.
    func cancel()
}

public protocol LuaNetworkActivity: Sendable {
    func stop()
}

public protocol LuaNetworkListener: LuaNetworkActivity {
    var port: Int { get }
}

/// A service on the network that Bonjour announces.
public struct LuaNetworkService: Sendable, Equatable {
    public var name: String
    /// Such as `_http._tcp`.
    public var type: String
    public var host: String
    public var port: Int
    /// More about it, as the service itself says.
    public var details: [String: String]

    public init(name: String, type: String, host: String = "", port: Int = 0, details: [String: String] = [:]) {
        self.name = name
        self.type = type
        self.host = host
        self.port = port
        self.details = details
    }
}

public protocol LuaNetwork: Sendable {
    /// Connects over TCP. Throws once `timeout` seconds are over.
    func connect(host: String, port: Int, security: LuaNetworkSecurity,
                 timeout: TimeInterval) async throws -> any LuaNetworkConnection
    /// Accepts connections; port 0 is any free one.
    func listen(port: Int,
                onConnection: @escaping @Sendable (any LuaNetworkConnection) -> Void) async throws -> any LuaNetworkListener
    /// The types of services that the app may look for; `nil` for any.
    var serviceTypes: [String]? { get }
    /// Looks for services, until stopped; `onFound` gets the names of all
    /// there are, each time that changes.
    func browse(type: String, onChange: @escaping @Sendable (LuaNearbyStatus) -> Void,
                onFound: @escaping @Sendable ([String]) -> Void) -> any LuaNetworkActivity
    /// Finds out where a service is.
    func resolve(name: String, type: String, timeout: TimeInterval) async throws -> LuaNetworkService
    /// Lets others find a service, until stopped. The host is this phone.
    func advertise(_ service: LuaNetworkService) async throws -> any LuaNetworkActivity
}

/// For when the user has not allowed the app to use the local network.
let localNetworkDenied = """
    this app is not allowed to use the local network. Run the script in the app and choose Allow when asked, \
    or turn the app on in Settings > Privacy & Security > Local Network, then try again
    """

/// Why a network operation failed, in words for the script.
func networkProblem(_ error: Error) -> String {
    if let error = error as? LocalizedError, let description = error.errorDescription { return description }
    return error is CancellationError ? "closed" : error.localizedDescription
}

/// Runs `body`, and calls `cancel`, which must make it throw, when it takes
/// too long or the task is cancelled.
func withNetworkDeadline<T: Sendable>(_ seconds: TimeInterval, cancel: @escaping @Sendable () -> Void,
                                      _ body: @Sendable () async throws -> T) async throws -> T {
    let expired = NearbyLatest<Bool>()
    let clock = Task {
        try await Task.sleep(nanoseconds: UInt64(max(seconds, 0) * 1_000_000_000))
        expired.value = true
        cancel()
    }
    defer { clock.cancel() }
    do {
        return try await withTaskCancellationHandler { try await body() } onCancel: { cancel() }
    } catch {
        throw expired.value == true ? LuaServiceError("timeout") : error
    }
}

/// Reads a connection in the pieces that a protocol needs. For one task.
final class NetworkReader: @unchecked Sendable {
    let connection: any LuaNetworkConnection
    private var buffer = Data()

    init(_ connection: any LuaNetworkConnection) { self.connection = connection }

    /// Whether the other side ended the connection between two pieces.
    func isAtEnd() async throws -> Bool { buffer.isEmpty ? try await !fill() : false }

    private func fill() async throws -> Bool {
        guard let data = try await connection.receive() else { return false }
        buffer.append(data)
        return true
    }

    func read(_ count: Int) async throws -> Data {
        while buffer.count < count {
            guard try await fill() else { throw LuaServiceError("closed") }
        }
        defer { buffer = Data(buffer.dropFirst(count)) }
        return Data(buffer.prefix(count))
    }

    /// Reads up to and including `mark`, which it leaves out of the result.
    func read(until mark: String, atMost limit: Int) async throws -> Data {
        let mark = Data(mark.utf8)
        var searched = 0
        while true {
            if let range = buffer.range(of: mark, in: max(0, searched - mark.count)..<buffer.count) {
                defer { buffer = Data(buffer[range.upperBound...]) }
                return Data(buffer[..<range.lowerBound])
            }
            searched = buffer.count
            guard searched <= limit else { throw LuaServiceError("the other side sent too much") }
            guard try await fill() else { throw LuaServiceError("closed") }
        }
    }
}
