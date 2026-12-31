import Foundation

/// The network of the system.
public enum LuaSystemNetwork {
    /// Apple's Network framework and Bonjour; `nil` where there are none
    /// (Linux).
    public static var available: (any LuaNetwork)? {
        #if canImport(Network)
        return AppleNetwork.shared
        #else
        return nil
        #endif
    }
}

#if canImport(Network)
import CryptoKit
import Network
import Security
import dnssd

/// Needs `NSLocalNetworkUsageDescription` in the app's Info.plist and, to
/// look for services, their types under `NSBonjourServices`. No entitlement.
private final class AppleNetwork: LuaNetwork {
    static let shared = AppleNetwork()
    private let queue = DispatchQueue(label: "LuaSystemNetwork", qos: .userInitiated)

    fileprivate static func problem(_ error: NWError) -> LuaServiceError {
        switch error {
        case .posix(let code):
            guard code != .ECANCELED else { return LuaServiceError("closed", .disconnected) }
            return LuaServiceError(String(cString: strerror(code.rawValue)).lowercased(),
                                   LuaServiceError.posix(Int(code.rawValue)) ?? .connectionFailed)
        case .dns(let code):
            return problem(dns: code)
        case .tls(let status):
            let reason = SecCopyErrorMessageString(status, nil) as String?
            return LuaServiceError("no secure connection: \(reason ?? "error \(status)")", .connectionFailed)
        default:
            return LuaServiceError(error.localizedDescription, .connectionFailed)
        }
    }

    fileprivate static func problem(dns code: DNSServiceErrorType) -> LuaServiceError {
        switch Int(code) {
        case kDNSServiceErr_PolicyDenied: return LuaServiceError(localNetworkDenied, .permissionDenied)
        case kDNSServiceErr_NoAuth:
            return LuaServiceError("this app may not look for services of this type", .unsupported)
        case kDNSServiceErr_NoSuchName, kDNSServiceErr_NoSuchRecord:
            return LuaServiceError("there is no such address", .connectionFailed)
        case kDNSServiceErr_BadParam: return LuaServiceError("this is not a valid name or type of a service")
        default: return LuaServiceError("Bonjour error \(code)", .failed)
        }
    }

    // MARK: Connections

    func connect(host: String, port: Int, security: LuaNetworkSecurity,
                 timeout: TimeInterval) async throws -> any LuaNetworkConnection {
        guard let port = NWEndpoint.Port(rawValue: UInt16(port)) else { throw LuaServiceError("not a valid port") }
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        // Notices within about a minute that the other side is gone.
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 30
        tcp.keepaliveInterval = 10
        tcp.keepaliveCount = 3
        let check = CertificateCheck()
        let parameters = NWParameters(tls: tlsOptions(security, check), tcp: tcp)
        let connection = Connection(NWConnection(host: NWEndpoint.Host(host), port: port, using: parameters),
                                    queue: queue)
        do {
            try await connection.start(timeout: timeout)
        } catch {
            throw check.hasRefused.value == true
                ? LuaServiceError("the server's certificate is not the one given in 'trust'", .connectionFailed) : error
        }
        return connection
    }

    private final class CertificateCheck: Sendable {
        let hasRefused = NearbyLatest<Bool>()
    }

    private func tlsOptions(_ security: LuaNetworkSecurity, _ check: CertificateCheck) -> NWProtocolTLS.Options? {
        switch security {
        case .none:
            return nil
        case .tls:
            return NWProtocolTLS.Options()
        case .trusting(let fingerprint):
            let options = NWProtocolTLS.Options()
            // Takes the place of the system's own check.
            sec_protocol_options_set_verify_block(options.securityProtocolOptions, { _, trust, complete in
                let trust = sec_trust_copy_ref(trust).takeRetainedValue()
                let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first
                let seen = leaf.map { leaf in
                    SHA256.hash(data: SecCertificateCopyData(leaf) as Data).map { String(format: "%02x", $0) }.joined()
                }
                if seen != fingerprint { check.hasRefused.value = true }
                complete(seen == fingerprint)
            }, queue)
            return options
        }
    }

    private final class Connection: LuaNetworkConnection, @unchecked Sendable {
        let address: String
        let port: Int
        private let connection: NWConnection
        private let queue: DispatchQueue
        private let ready = NearbyPromise<LuaServiceError?>()
        private let problem = NearbyLatest<LuaServiceError>()
        private let isAtEnd = NearbyLatest<Bool>()

        init(_ connection: NWConnection, queue: DispatchQueue) {
            self.connection = connection
            self.queue = queue
            if case .hostPort(let host, let port) = connection.endpoint {
                // Without the name of the interface, as in "fe80::1%en0".
                let text = "\(host)".split(separator: "%").first.map(String.init) ?? "\(host)"
                address = text.hasPrefix("::ffff:") && text.contains(".") ? String(text.dropFirst(7)) : text
                self.port = Int(port.rawValue)
            } else {
                address = ""
                port = 0
            }
        }

        func start() {
            let ready = ready, problem = problem
            connection.stateUpdateHandler = { [weak connection] state in
                switch state {
                case .ready:
                    ready.fulfil(nil)
                case .waiting(let error):
                    // The system would try again when the network changes.
                    if connection?.currentPath?.unsatisfiedReason == .localNetworkDenied {
                        // The user may just be answering the question.
                        problem.value = LuaServiceError(localNetworkDenied, .permissionDenied)
                        return
                    }
                    problem.value = AppleNetwork.problem(error)
                    switch error {
                    case .posix(.ECONNREFUSED), .dns, .tls:
                        ready.fulfil(AppleNetwork.problem(error))
                        connection?.cancel()
                    default:
                        break
                    }
                case .failed(let error):
                    ready.fulfil(AppleNetwork.problem(error))
                    connection?.cancel()
                case .cancelled:
                    ready.fulfil(LuaServiceError("closed", .disconnected))
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }

        func start(timeout: TimeInterval) async throws {
            start()
            do {
                try await withNetworkDeadline(timeout, cancel: { self.cancel() }) {
                    if let problem = await self.ready.value { throw problem }
                }
            } catch let error as LuaServiceError where error.code == .timeout {
                throw problem.value ?? error
            }
        }

        func send(_ data: Data) async throws {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                connection.send(content: data, completion: .contentProcessed { error in
                    if let error {
                        continuation.resume(throwing: AppleNetwork.problem(error))
                    } else {
                        continuation.resume()
                    }
                })
            }
        }

        func receive() async throws -> Data? {
            if isAtEnd.value == true { return nil }
            return try await withCheckedThrowingContinuation { continuation in
                connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [isAtEnd] data, _, isComplete, error in
                    if isComplete { isAtEnd.value = true }
                    if let data, !data.isEmpty {
                        continuation.resume(returning: data)
                    } else if let error {
                        continuation.resume(throwing: AppleNetwork.problem(error))
                    } else {
                        continuation.resume(returning: nil)
                    }
                }
            }
        }

        func finish() {
            // The end of the stream goes out after the data. The other side
            // may not close its own, so this does not wait long.
            connection.send(content: nil, contentContext: .finalMessage, isComplete: true,
                            completion: .contentProcessed { _ in })
            queue.asyncAfter(deadline: .now() + 3) { [connection] in connection.cancel() }
        }

        func cancel() { connection.cancel() }
    }

    // MARK: Listening

    func listen(port: Int, onConnection: @escaping @Sendable (any LuaNetworkConnection) -> Void)
        async throws -> any LuaNetworkListener {
        let listener = Listener(queue: queue, onConnection: onConnection)
        try await listener.start(port: port)
        return listener
    }

    /// Listens until stopped, starting again when iOS ends the listener, as
    /// it may while the phone is locked.
    private final class Listener: LuaNetworkListener, @unchecked Sendable {
        private let queue: DispatchQueue
        private let onConnection: @Sendable (any LuaNetworkConnection) -> Void
        private let ready = NearbyPromise<Result<Int, LuaServiceError>>()
        // Used on the queue.
        private var listener: NWListener?
        private var isStopped = false

        init(queue: DispatchQueue, onConnection: @escaping @Sendable (any LuaNetworkConnection) -> Void) {
            self.queue = queue
            self.onConnection = onConnection
        }

        var port: Int {
            if case .success(let port)? = ready.current { return port }
            return 0
        }

        func start(port: Int) async throws {
            queue.async { self.open(port) }
            _ = try await withTaskCancellationHandler { try await ready.value.get() } onCancel: { stop() }
        }

        func stop() {
            queue.async {
                self.isStopped = true
                self.listener?.cancel()
                self.listener = nil
                self.ready.fulfil(.failure(LuaServiceError("closed", .disconnected)))
            }
        }

        private func open(_ port: Int) {
            guard !isStopped else { return }
            let parameters = NWParameters.tcp
            // So that a script can run again at once.
            parameters.allowLocalEndpointReuse = true
            // For the local network, not for strangers.
            parameters.prohibitedInterfaceTypes = [.cellular]
            let listener: NWListener
            do {
                listener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: UInt16(port)) ?? .any)
            } catch {
                return failed((error as? NWError).map { AppleNetwork.problem($0) } ?? LuaServiceError(error))
            }
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                guard let self, let listener, listener === self.listener else { return }
                switch state {
                case .ready:
                    self.ready.fulfil(.success(Int(listener.port?.rawValue ?? 0)))
                case .waiting(let error):
                    // Once it has worked, it will again.
                    if !self.ready.isFulfilled { self.failed(AppleNetwork.problem(error)) }
                case .failed(let error):
                    self.failed(AppleNetwork.problem(error))
                default:
                    break
                }
            }
            let queue = queue, onConnection = onConnection
            listener.newConnectionHandler = { connection in
                let connection = Connection(connection, queue: queue)
                connection.start()
                onConnection(connection)
            }
            self.listener = listener
            listener.start(queue: queue)
        }

        private func failed(_ problem: LuaServiceError) {
            listener?.cancel()
            listener = nil
            guard case .success(let port)? = ready.current else {
                return ready.fulfil(.failure(problem))
            }
            queue.asyncAfter(deadline: .now() + 1) { [weak self] in self?.open(port) }
        }
    }

    // MARK: Bonjour

    var serviceTypes: [String]? {
        #if os(macOS)
        return nil
        #else
        return Bundle.main.object(forInfoDictionaryKey: "NSBonjourServices") as? [String] ?? []
        #endif
    }

    private struct Browsing: LuaNetworkActivity, @unchecked Sendable {
        let browser: NWBrowser
        func stop() { browser.cancel() }
    }

    func browse(type: String, onChange: @escaping @Sendable (LuaNearbyStatus) -> Void,
                onFound: @escaping @Sendable ([String]) -> Void) -> any LuaNetworkActivity {
        let browser = NWBrowser(for: .bonjour(type: type, domain: nil), using: NWParameters())
        browser.stateUpdateHandler = { state in
            switch state {
            case .waiting(let error), .failed(let error):
                let problem = Self.problem(error)
                onChange(problem.code == .permissionDenied ? .denied : .failed(problem.message))
            case .ready:
                onChange(.ready)
            default:
                break
            }
        }
        browser.browseResultsChangedHandler = { results, _ in
            // One that is on several interfaces is there several times.
            onFound(Set(results.compactMap { result -> String? in
                guard case .service(let name, _, _, _) = result.endpoint else { return nil }
                return name
            }).sorted())
        }
        browser.start(queue: queue)
        return Browsing(browser: browser)
    }

    func resolve(name: String, type: String, timeout: TimeInterval) async throws -> LuaNetworkService {
        let operation = ServiceOperation<LuaNetworkService>(queue)
        operation.start { reference, context in
            DNSServiceResolve(reference, 0, 0, name, type, "local.", { _, _, _, error, _, host, port, length, record, context in
                guard let context else { return }
                let operation = ServiceOperation<LuaNetworkService>.from(context)
                guard error == kDNSServiceErr_NoError, let host else {
                    return operation.finish(.failure(AppleNetwork.problem(dns: error)))
                }
                var service = LuaNetworkService(name: "", type: "")
                service.host = String(cString: host)
                if service.host.hasSuffix(".") { service.host.removeLast() }
                service.port = Int(UInt16(bigEndian: port))
                if let record, length > 1 {
                    service.details = NWTXTRecord(Data(bytes: record, count: Int(length))).dictionary
                }
                operation.finish(.success(service))
            }, context)
        }
        defer { operation.stop() }
        var service = try await operation.value(timeout: timeout)
        service.name = name
        service.type = type
        return service
    }

    func advertise(_ service: LuaNetworkService) async throws -> any LuaNetworkActivity {
        let operation = ServiceOperation<Void>(queue)
        let record = NWTXTRecord(service.details).data
        operation.start { reference, context in
            record.withUnsafeBytes { bytes in
                DNSServiceRegister(reference, 0, 0, service.name, service.type, nil, nil, UInt16(service.port).bigEndian,
                                   UInt16(bytes.count), bytes.baseAddress, { _, _, error, _, _, _, context in
                    guard let context else { return }
                    ServiceOperation<Void>.from(context).finish(
                        error == kDNSServiceErr_NoError ? .success(())
                            : .failure(AppleNetwork.problem(dns: error)))
                }, context)
            }
        }
        do {
            // The first time, this includes the user's answer to iOS.
            try await operation.value(timeout: 15)
        } catch {
            operation.stop()
            throw error
        }
        return operation
    }

    /// Something asked of the system's Bonjour service, until stopped.
    private final class ServiceOperation<Value: Sendable>: LuaNetworkActivity, @unchecked Sendable {
        private let queue: DispatchQueue
        private let result = NearbyPromise<Result<Value, LuaServiceError>>()
        // Used on the queue.
        private var reference: DNSServiceRef?
        private var isStopped = false

        init(_ queue: DispatchQueue) { self.queue = queue }

        static func from(_ context: UnsafeMutableRawPointer) -> ServiceOperation<Value> {
            Unmanaged<ServiceOperation<Value>>.fromOpaque(context).takeUnretainedValue()
        }

        func finish(_ result: Result<Value, LuaServiceError>) { self.result.fulfil(result) }

        func start(_ body: @escaping @Sendable (UnsafeMutablePointer<DNSServiceRef?>,
                                                UnsafeMutableRawPointer) -> DNSServiceErrorType) {
            queue.async {
                guard !self.isStopped else { return }
                // Kept alive until `stop`, for the callbacks.
                let context = Unmanaged.passRetained(self)
                var reference: DNSServiceRef?
                let error = body(&reference, context.toOpaque())
                guard error == kDNSServiceErr_NoError, let reference else {
                    context.release()
                    return self.finish(.failure(AppleNetwork.problem(dns: error)))
                }
                self.reference = reference
                DNSServiceSetDispatchQueue(reference, self.queue)
            }
        }

        func value(timeout: TimeInterval) async throws -> Value {
            try await withNetworkDeadline(timeout, cancel: { self.finish(.failure(LuaServiceError("closed", .disconnected))) }) {
                try await self.result.value.get()
            }
        }

        func stop() {
            queue.async {
                self.isStopped = true
                self.finish(.failure(LuaServiceError("closed", .disconnected)))
                guard let reference = self.reference else { return }
                self.reference = nil
                DNSServiceRefDeallocate(reference)
                Unmanaged.passUnretained(self).release()
            }
        }
    }
}
#endif
