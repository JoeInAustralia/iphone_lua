#if canImport(Network)
import Foundation
import Network
import dnssd

/// Finds phones with Bonjour, on the same Wi-Fi network or directly from
/// phone to phone (peer-to-peer Wi-Fi), and connects to them over TCP.
///
/// The app's Info.plist must name `serviceType` under `NSBonjourServices`
/// and have an `NSLocalNetworkUsageDescription`. No entitlement is needed.
public final class LuaSystemNearbyNetwork: LuaNearbyNetwork {
    public static let shared = LuaSystemNearbyNetwork()
    public static let serviceType = "_lua-nearby._tcp"

    private let queue = DispatchQueue(label: "LuaSystemNearbyNetwork", qos: .userInitiated)

    private init() {}

    private static func parameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        // Notices within some 10 seconds that the other phone is gone.
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 4
        tcp.keepaliveInterval = 2
        tcp.keepaliveCount = 3
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.includePeerToPeer = true
        return parameters
    }

    private static func isDenied(_ error: NWError) -> Bool {
        if case .dns(let code) = error { return code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) }
        return false
    }

    public func advertise(room: String, phone: String,
                          onChange: @escaping @Sendable (LuaNearbyStatus) -> Void,
                          onConnection: @escaping @Sendable (any LuaNearbyConnection) -> Void) -> any LuaNearbyActivity {
        Advertisement(room: room, phone: phone, queue: queue, onChange: onChange, onConnection: onConnection)
    }

    public func browse(onChange: @escaping @Sendable (LuaNearbyStatus) -> Void,
                       onFound: @escaping @Sendable ([LuaNearbyService]) -> Void) -> any LuaNearbyActivity {
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil), using: parameters)
        browser.stateUpdateHandler = { state in
            switch state {
            case .waiting(let error), .failed(let error):
                onChange(Self.isDenied(error) ? .denied : .failed(error.localizedDescription))
            case .ready:
                onChange(.ready)
            default:
                break
            }
        }
        browser.browseResultsChangedHandler = { results, _ in
            onFound(results.compactMap { result in
                guard case .service(let name, _, _, _) = result.endpoint,
                      case .bonjour(let record) = result.metadata,
                      let room = record["room"], let phone = record["phone"] else { return nil }
                return LuaNearbyService(key: name, room: room, phone: NearbyChannel.cleanName(phone),
                                        address: result.endpoint)
            })
        }
        browser.start(queue: queue)
        return Browsing(browser: browser)
    }

    public func connect(to service: LuaNearbyService) async throws -> any LuaNearbyConnection {
        guard let endpoint = service.address as? NWEndpoint else { throw NearbyError.closed }
        let connection = Connection(NWConnection(to: endpoint, using: Self.parameters()), queue: queue)
        try await connection.waitUntilReady()
        return connection
    }

    private final class Browsing: LuaNearbyActivity, @unchecked Sendable {
        let key: String? = nil
        private let browser: NWBrowser
        init(browser: NWBrowser) { self.browser = browser }
        func stop() { browser.cancel() }
    }

    /// Listens until stopped, starting again when iOS ends the listener, as
    /// it may while the phone is locked.
    private final class Advertisement: LuaNearbyActivity, @unchecked Sendable {
        /// Says nothing about the phone; the record has the names.
        let key: String? = UUID().uuidString.lowercased()
        private let record: NWTXTRecord
        private let queue: DispatchQueue
        private let onChange: @Sendable (LuaNearbyStatus) -> Void
        private let onConnection: @Sendable (any LuaNearbyConnection) -> Void
        // Used on the queue.
        private var listener: NWListener?
        private var isStopped = false

        init(room: String, phone: String, queue: DispatchQueue,
             onChange: @escaping @Sendable (LuaNearbyStatus) -> Void,
             onConnection: @escaping @Sendable (any LuaNearbyConnection) -> Void) {
            record = NWTXTRecord(["room": room, "phone": phone])
            self.queue = queue
            self.onChange = onChange
            self.onConnection = onConnection
            queue.async { self.start() }
        }

        func stop() {
            queue.async {
                self.isStopped = true
                self.listener?.cancel()
                self.listener = nil
            }
        }

        private func start() {
            guard !isStopped else { return }
            let listener: NWListener
            do {
                listener = try NWListener(using: LuaSystemNearbyNetwork.parameters())
            } catch {
                return restart(after: error.localizedDescription)
            }
            listener.service = NWListener.Service(name: key, type: LuaSystemNearbyNetwork.serviceType, txtRecord: record)
            listener.serviceRegistrationUpdateHandler = { [weak self] change in
                if case .add = change { self?.onChange(.ready) }
            }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .waiting(let error):
                    self.onChange(isDenied(error) ? .denied : .failed(error.localizedDescription))
                case .failed(let error):
                    if isDenied(error) { self.onChange(.denied) }
                    self.listener?.cancel()
                    self.restart(after: error.localizedDescription)
                default:
                    break
                }
            }
            let queue = queue
            listener.newConnectionHandler = { [weak self] connection in
                guard let self else { return connection.cancel() }
                let connection = Connection(connection, queue: queue)
                connection.start()
                self.onConnection(connection)
            }
            self.listener = listener
            listener.start(queue: queue)
        }

        private func restart(after problem: String) {
            listener = nil
            onChange(.failed(problem))
            queue.asyncAfter(deadline: .now() + 1) { [weak self] in self?.start() }
        }
    }

    private final class Connection: LuaNearbyConnection, @unchecked Sendable {
        private let connection: NWConnection
        private let queue: DispatchQueue
        private let ready = NearbyPromise<Error?>()

        init(_ connection: NWConnection, queue: DispatchQueue) {
            self.connection = connection
            self.queue = queue
        }

        func start() {
            let ready = ready
            connection.stateUpdateHandler = { [weak connection] state in
                switch state {
                case .ready:
                    ready.fulfil(nil)
                case .failed(let error):
                    ready.fulfil(error)
                    connection?.cancel()
                case .cancelled:
                    ready.fulfil(NearbyError.closed)
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }

        /// Gives up after some seconds: the service may be a leftover of a
        /// phone that is gone.
        func waitUntilReady() async throws {
            start()
            queue.asyncAfter(deadline: .now() + 8) { [ready, connection] in
                if !ready.isFulfilled { connection.cancel() }
            }
            let error = await withTaskCancellationHandler { await ready.value } onCancel: { cancel() }
            if let error { throw error }
        }

        func send(_ data: Data, completion: @escaping @Sendable (Error?) -> Void) {
            connection.send(content: data, completion: .contentProcessed { completion($0) })
        }

        func receive(_ count: Int) async throws -> Data {
            var data = Data()
            while data.count < count {
                let wanted = min(count - data.count, 65536)
                data += try await withTaskCancellationHandler {
                    try await receivePart(wanted)
                } onCancel: {
                    cancel()
                }
            }
            return data
        }

        private func receivePart(_ count: Int) async throws -> Data {
            try await withCheckedThrowingContinuation { continuation in
                connection.receive(minimumIncompleteLength: 1, maximumLength: count) { data, _, _, error in
                    if let data, !data.isEmpty {
                        continuation.resume(returning: data)
                    } else {
                        continuation.resume(throwing: error ?? NearbyError.closed)
                    }
                }
            }
        }

        func close() {
            // The end of the stream goes out after the data. The other phone
            // then closes its side; it may not, so this does not wait long.
            connection.send(content: nil, contentContext: .finalMessage, isComplete: true,
                            completion: .contentProcessed { _ in })
            queue.asyncAfter(deadline: .now() + 3) { [connection] in connection.cancel() }
        }

        func cancel() { connection.cancel() }
    }
}
#endif
