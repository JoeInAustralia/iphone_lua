import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// A UDP socket, which can send to anyone and hear from anyone. It uses the
/// system's sockets directly: the Network framework has only connections
/// between two addresses.
final class DatagramSocket: @unchecked Sendable {
    private let descriptor: Int32
    private let source: any DispatchSourceRead
    /// Whether it speaks IPv6 (and through it, IPv4), or only IPv4.
    private let isIPv6: Bool
    let port: Int

    /// `port` 0 is any free one. `onReceive` gets each message with the
    /// sender's address and port, or `nil` when the socket has failed.
    init(port: Int, onReceive: @escaping @Sendable ((Data, String, Int)?) -> Void) throws {
        #if canImport(Darwin)
        let kind = SOCK_DGRAM
        #else
        let kind = Int32(SOCK_DGRAM.rawValue)
        #endif
        var on: Int32 = 1, off: Int32 = 0
        let size = socklen_t(MemoryLayout<Int32>.size)
        var descriptor: Int32 = -1
        var isIPv6 = true
        var problem = LuaServiceError("no socket", .failed)
        for v6 in [true, false] {
            descriptor = socket(v6 ? AF_INET6 : AF_INET, kind, 0)
            guard descriptor >= 0 else {
                problem = Self.lastProblem()
                continue
            }
            isIPv6 = v6
            if v6 { setsockopt(descriptor, Int32(IPPROTO_IPV6), IPV6_V6ONLY, &off, size) }
            setsockopt(descriptor, SOL_SOCKET, SO_BROADCAST, &on, size)
            _ = fcntl(descriptor, F_SETFL, fcntl(descriptor, F_GETFL) | O_NONBLOCK)
            var address = Self.any(port: port, v6: v6)
            if Self.withPointer(&address, v6: v6, { bind(descriptor, $0, $1) }) == 0 { break }
            problem = Self.lastProblem()
            close(descriptor)
            descriptor = -1
        }
        guard descriptor >= 0 else { throw problem }
        self.descriptor = descriptor
        self.isIPv6 = isIPv6
        var bound = sockaddr_storage()
        var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
        _ = withUnsafeMutablePointer(to: &bound) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
        }
        self.port = Self.read(bound)?.1 ?? port

        source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: DispatchQueue(label: "DatagramSocket"))
        let fd = descriptor
        source.setEventHandler {
            var buffer = [UInt8](repeating: 0, count: 65536)
            while true {
                var from = sockaddr_storage()
                var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
                let count = withUnsafeMutablePointer(to: &from) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        recvfrom(fd, &buffer, buffer.count, 0, $0, &length)
                    }
                }
                if count >= 0 {
                    guard let (address, port) = Self.read(from) else { continue }
                    onReceive((Data(buffer[..<count]), address, port))
                } else if errno == EINTR || errno == ECONNREFUSED {
                    continue  // the second is about something sent earlier
                } else {
                    if errno != EAGAIN && errno != EWOULDBLOCK {
                        onReceive(nil)  // which stops this
                    }
                    return
                }
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
    }

    deinit { source.cancel() }

    func stop() { source.cancel() }

    /// `address` is a number, as `NetworkAddresses.find` gives.
    func send(_ data: Data, to address: String, port: Int) throws {
        guard !source.isCancelled else { throw LuaServiceError("closed", .disconnected) }
        guard var target = Self.target(address, port: port, v6: isIPv6) else {
            throw LuaServiceError("\(address) cannot be reached from here", .connectionFailed)
        }
        let sent = data.withUnsafeBytes { bytes in
            Self.withPointer(&target, v6: isIPv6) { sendto(descriptor, bytes.baseAddress, bytes.count, 0, $0, $1) }
        }
        guard sent == data.count else {
            if errno == EMSGSIZE { throw LuaServiceError("the message is too large for UDP") }
            throw Self.lastProblem()
        }
    }

    // MARK: Addresses

    private static func lastProblem() -> LuaServiceError {
        let code = errno
        return LuaServiceError(String(cString: strerror(code)).lowercased(), LuaServiceError.posix(Int(code)) ?? .failed)
    }

    private static func any(port: Int, v6: Bool) -> sockaddr_storage {
        target(v6 ? "::" : "0.0.0.0", port: port, v6: v6)!
    }

    /// An IPv6 socket reaches IPv4 addresses as "::ffff:1.2.3.4".
    private static func target(_ address: String, port: Int, v6: Bool) -> sockaddr_storage? {
        var storage = sockaddr_storage()
        let parts = address.split(separator: "%", maxSplits: 1).map(String.init)
        let isValid = withUnsafeMutablePointer(to: &storage) { pointer -> Bool in
            if v6 {
                return pointer.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
                    #if canImport(Darwin)
                    $0.pointee.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
                    #endif
                    $0.pointee.sin6_family = sa_family_t(AF_INET6)
                    $0.pointee.sin6_port = in_port_t(port).bigEndian
                    if parts.count > 1 { $0.pointee.sin6_scope_id = if_nametoindex(parts[1]) }
                    let text = address.contains(":") ? parts[0] : "::ffff:" + address
                    return inet_pton(AF_INET6, text, &$0.pointee.sin6_addr) == 1
                }
            }
            return pointer.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                #if canImport(Darwin)
                $0.pointee.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                #endif
                $0.pointee.sin_family = sa_family_t(AF_INET)
                $0.pointee.sin_port = in_port_t(port).bigEndian
                return inet_pton(AF_INET, address, &$0.pointee.sin_addr) == 1
            }
        }
        return isValid ? storage : nil
    }

    private static func withPointer<T>(_ storage: inout sockaddr_storage, v6: Bool,
                                       _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
        let length = v6 ? MemoryLayout<sockaddr_in6>.size : MemoryLayout<sockaddr_in>.size
        return withUnsafePointer(to: &storage) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(length)) }
        }
    }

    private static func read(_ storage: sockaddr_storage) -> (String, Int)? {
        var storage = storage
        return withUnsafePointer(to: &storage) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { NetworkAddresses.read($0) }
        }
    }
}

enum NetworkAddresses {
    /// The address, as a number, and the port.
    static func read(_ pointer: UnsafePointer<sockaddr>) -> (String, Int)? {
        let port: Int, length: Int
        switch Int32(pointer.pointee.sa_family) {
        case AF_INET:
            length = MemoryLayout<sockaddr_in>.size
            port = pointer.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                Int(in_port_t(bigEndian: $0.pointee.sin_port))
            }
        case AF_INET6:
            length = MemoryLayout<sockaddr_in6>.size
            port = pointer.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
                Int(in_port_t(bigEndian: $0.pointee.sin6_port))
            }
        default:
            return nil
        }
        var name = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(pointer, socklen_t(length), &name, socklen_t(name.count), nil, 0, NI_NUMERICHOST) == 0 else {
            return nil
        }
        let text = String(cString: name)
        return (text.hasPrefix("::ffff:") && text.contains(".") ? String(text.dropFirst(7)) : text, port)
    }

    /// Looks up a host's address, IPv4 if it has one. Blocks its thread, so
    /// it has one of its own.
    static func find(_ host: String, timeout: TimeInterval = 10) async throws -> String {
        let found = NearbyPromise<String?>()
        DispatchQueue.global(qos: .userInitiated).async {
            for family in [AF_INET, AF_INET6] {
                var hints = addrinfo()
                hints.ai_family = family
                var list: UnsafeMutablePointer<addrinfo>?
                guard getaddrinfo(host, nil, &hints, &list) == 0 else { continue }
                defer { freeaddrinfo(list) }
                if let address = list?.pointee.ai_addr, let (text, _) = read(address) { return found.fulfil(text) }
            }
            found.fulfil(nil)
        }
        let address = try await withNetworkDeadline(timeout, cancel: { found.fulfil(nil) }) { await found.value }
        guard let address else { throw LuaServiceError("there is no such address: \(host)", .connectionFailed) }
        return address
    }

    /// This phone's address on its network, IPv4 if it has one: that of the
    /// Wi-Fi, rather than of the mobile network.
    static func own() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var best: (Int, String)?
        var next = list
        while let entry = next?.pointee {
            next = entry.ifa_next
            let flags = Int(entry.ifa_flags)
            let isUsable = flags & Int(IFF_UP) != 0 && flags & Int(IFF_LOOPBACK) == 0
            let name = String(cString: entry.ifa_name)
            // Mobile network, tunnels and links between Apple devices.
            let isOther = ["pdp_ip", "utun", "ipsec", "awdl", "llw", "docker"].contains { name.hasPrefix($0) }
            guard isUsable, !isOther, let pointer = entry.ifa_addr, let (address, _) = read(pointer),
                  !address.hasPrefix("fe80:"), !address.hasPrefix("169.254.") else { continue }
            let rank = (address.contains(":") ? 2 : 0) + (name == "en0" ? 0 : 1)
            if best == nil || rank < best!.0 { best = (rank, address) }
        }
        return best?.1
    }
}
