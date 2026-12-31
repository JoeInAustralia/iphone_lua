import Foundation
@testable import LuaRuntime
#if canImport(Glibc)
import Glibc
#endif

/// This computer's own network: real connections, made by the system's
/// `LuaNetwork` where there is one, and simulated Bonjour services.
final class TestNetwork: LuaNetwork, @unchecked Sendable {
    private struct Activity: LuaNetworkActivity {
        var onStop: @Sendable () -> Void
        func stop() { onStop() }
    }

    private let lock = NSLock()
    private var services: [UUID: LuaNetworkService] = [:]
    private var browsers: [UUID: (String, @Sendable ([String]) -> Void)] = [:]
    var serviceTypes: [String]?
    /// What looking for services says about the permission.
    var status = LuaNearbyStatus.ready

    var isQuiet: Bool { lock.withLock { services.isEmpty && browsers.isEmpty } }

    func connect(host: String, port: Int, security: LuaNetworkSecurity,
                 timeout: TimeInterval) async throws -> any LuaNetworkConnection {
        if let system = LuaSystemNetwork.available {
            return try await system.connect(host: host, port: port, security: security, timeout: timeout)
        }
        #if canImport(Glibc)
        guard security == .none else { throw LuaServiceError("no TLS here", .unsupported) }
        return try PlainConnection(host: host, port: port)
        #else
        throw LuaServiceError("no network", .connectionFailed)
        #endif
    }

    func listen(port: Int, onConnection: @escaping @Sendable (any LuaNetworkConnection) -> Void)
        async throws -> any LuaNetworkListener {
        if let system = LuaSystemNetwork.available {
            return try await system.listen(port: port, onConnection: onConnection)
        }
        #if canImport(Glibc)
        return try PlainListener(port: port, onConnection: onConnection)
        #else
        throw LuaServiceError("no network", .connectionFailed)
        #endif
    }

    private func tell() {
        let (services, browsers) = lock.withLock { (Array(self.services.values), Array(self.browsers.values)) }
        for (type, onFound) in browsers { onFound(services.filter { $0.type == type }.map(\.name).sorted()) }
    }

    func browse(type: String, onChange: @escaping @Sendable (LuaNearbyStatus) -> Void,
                onFound: @escaping @Sendable ([String]) -> Void) -> any LuaNetworkActivity {
        let id = UUID()
        onChange(status)
        if status == .ready {
            lock.withLock { browsers[id] = (type, onFound) }
            tell()
        }
        return Activity { [weak self] in self?.lock.withLock { _ = self?.browsers.removeValue(forKey: id) } }
    }

    func resolve(name: String, type: String, timeout: TimeInterval) async throws -> LuaNetworkService {
        guard let service = lock.withLock({ services.values.first { $0.name == name && $0.type == type } }) else {
            throw LuaServiceError("timeout", .timeout)
        }
        return service
    }

    func advertise(_ service: LuaNetworkService) async throws -> any LuaNetworkActivity {
        let id = UUID()
        var service = service
        service.host = "phone.local"
        lock.withLock { services[id] = service }
        tell()
        return Activity { [weak self] in
            self?.lock.withLock { _ = self?.services.removeValue(forKey: id) }
            self?.tell()
        }
    }
}

// MARK: - TCP with plain sockets, for Linux

#if canImport(Glibc)
private let stream = Int32(SOCK_STREAM.rawValue)

private func withAddress<T>(_ host: String, _ port: Int, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
    var address = sockaddr_in()
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = in_port_t(port).bigEndian
    inet_pton(AF_INET, host == "localhost" ? "127.0.0.1" : host, &address.sin_addr)
    return withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
    }
}

private func problem() -> LuaServiceError {
    let code = errno
    return LuaServiceError(String(cString: strerror(code)).lowercased(), LuaServiceError.posix(Int(code)) ?? .failed)
}

private final class PlainConnection: LuaNetworkConnection, @unchecked Sendable {
    let address: String, port: Int
    private let descriptor: Int32
    private let sending = DispatchQueue(label: "send"), receiving = DispatchQueue(label: "receive")

    init(host: String, port: Int) throws {
        address = host
        self.port = port
        descriptor = socket(AF_INET, stream, 0)
        guard withAddress(host, port, { Glibc.connect(descriptor, $0, $1) }) == 0 else {
            defer { close(descriptor) }
            throw problem()
        }
    }

    init(accepted: Int32) {
        descriptor = accepted
        address = "127.0.0.1"
        port = 1
    }

    deinit { close(descriptor) }

    func send(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sending.async { [self] in
                var rest = [UInt8](data)[...]
                while !rest.isEmpty {
                    let count = rest.withUnsafeBytes { Glibc.send(descriptor, $0.baseAddress!, $0.count, Int32(MSG_NOSIGNAL)) }
                    guard count > 0 else { return continuation.resume(throwing: problem()) }
                    rest = rest.dropFirst(count)
                }
                continuation.resume()
            }
        }
    }

    func receive() async throws -> Data? {
        try await withCheckedThrowingContinuation { continuation in
            receiving.async { [self] in
                var buffer = [UInt8](repeating: 0, count: 65536)
                let count = recv(descriptor, &buffer, buffer.count, 0)
                if count < 0 { return continuation.resume(throwing: problem()) }
                continuation.resume(returning: count == 0 ? nil : Data(buffer[..<count]))
            }
        }
    }

    func finish() {
        sending.async { [self] in _ = shutdown(descriptor, 1) }
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { [self] in cancel() }
    }

    func cancel() { _ = shutdown(descriptor, 2) }
}

private final class PlainListener: LuaNetworkListener, @unchecked Sendable {
    let port: Int
    private let descriptor: Int32

    init(port: Int, onConnection: @escaping @Sendable (any LuaNetworkConnection) -> Void) throws {
        let descriptor = socket(AF_INET, stream, 0)
        var on: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &on, socklen_t(MemoryLayout<Int32>.size))
        guard withAddress("127.0.0.1", port, { bind(descriptor, $0, $1) }) == 0, Glibc.listen(descriptor, 16) == 0 else {
            defer { close(descriptor) }
            throw problem()
        }
        var bound = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &bound) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
        }
        self.port = Int(in_port_t(bigEndian: bound.sin_port))
        self.descriptor = descriptor
        Thread.detachNewThread {
            while true {
                let accepted = accept(descriptor, nil, nil)
                guard accepted >= 0 else { break }
                onConnection(PlainConnection(accepted: accepted))
            }
            close(descriptor)
        }
    }

    func stop() { _ = shutdown(descriptor, 2) }
}
#endif
