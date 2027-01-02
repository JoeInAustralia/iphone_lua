import CoreBluetooth
import LuaRuntime
import UIKit

/// Finds and connects Bluetooth Low Energy devices for the `bluetooth`
/// library, with Core Bluetooth on the main thread.
@MainActor
final class BluetoothController: NSObject {
    static let shared = BluetoothController()

    /// Something waited for: an answer of a device.
    private final class Pending<Value> {
        private var continuation: CheckedContinuation<Value, Error>?
        private(set) var isFinished = false

        func start(_ continuation: CheckedContinuation<Value, Error>) { self.continuation = continuation }

        /// Does nothing the second time.
        func finish(_ result: Result<Value, Error>) {
            guard !isFinished else { return }
            isFinished = true
            continuation?.resume(with: result)
            continuation = nil
        }
    }

    private struct Scan {
        var services: [CBUUID]
        var handler: @Sendable (LuaBluetoothDevice) -> Void
    }

    /// A connection, from the moment it is asked for.
    private final class Link {
        let peripheral: CBPeripheral
        var onLoss: @Sendable (String?) -> Void
        /// Connected, and all it has is known.
        var isReady = false
        var servicesLeft = 0
        var characteristics: [String: CBCharacteristic] = [:]
        var found: [LuaBluetoothCharacteristic] = []
        var connects: [Pending<[LuaBluetoothCharacteristic]>] = []
        var reads: [String: [Pending<Data>]] = [:]
        var writes: [String: [Pending<Void>]] = [:]
        var subscriptions: [String: [Pending<Void>]] = [:]
        var signals: [Pending<Int>] = []
        var handlers: [String: [UUID: @Sendable (Data) -> Void]] = [:]

        init(_ peripheral: CBPeripheral, onLoss: @escaping @Sendable (String?) -> Void) {
            self.peripheral = peripheral
            self.onLoss = onLoss
        }

        func key(of characteristic: CBCharacteristic) -> String? {
            characteristics.first { $0.value === characteristic }?.key
        }

        func fail(_ error: Error) {
            connects.forEach { $0.finish(.failure(error)) }
            reads.values.joined().forEach { $0.finish(.failure(error)) }
            writes.values.joined().forEach { $0.finish(.failure(error)) }
            subscriptions.values.joined().forEach { $0.finish(.failure(error)) }
            signals.forEach { $0.finish(.failure(error)) }
        }
    }

    static let refusedMessage = "this app may not use Bluetooth (allow it in Settings > Privacy & Security > Bluetooth)"
    fileprivate static func explained(_ error: Error) -> LuaServiceError {
        let code: LuaFailureCode = switch error {
        case CBError.connectionTimeout: .timeout
        case CBError.peripheralDisconnected, CBError.notConnected: .disconnected
        case CBError.connectionFailed: .connectionFailed
        case CBATTError.insufficientAuthentication, CBATTError.insufficientAuthorization,
             CBATTError.insufficientEncryption, CBError.encryptionTimedOut: .permissionDenied
        default: .failed
        }
        return LuaServiceError(error.localizedDescription, code)
    }

    /// Throws when Bluetooth cannot be used.
    static func check(_ state: CBManagerState) throws {
        switch state {
        case .poweredOn: break
        case .unauthorized: throw LuaServiceError(refusedMessage, .permissionDenied)
        case .unsupported: throw LuaServiceError("this device has no Bluetooth Low Energy", .unsupported)
        default: throw LuaServiceError("Bluetooth is off (turn it on in Settings)", .unavailable)
        }
    }

    private static let lost = LuaServiceError("the connection was lost", .disconnected)

    /// Made when a script first needs it, since making it asks the user for
    /// access.
    private var manager: CBCentralManager?
    /// Core Bluetooth forgets devices that nobody keeps.
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var scans: [UUID: Scan] = [:]
    private var links: [UUID: Link] = [:]
    /// Connections that the app has ended, until iOS says so.
    private var closing: Set<UUID> = []

    // MARK: Access

    private func startedManager() async throws -> CBCentralManager {
        if manager == nil {
            if CBManager.authorization == .notDetermined, UIApplication.shared.applicationState == .background {
                throw LuaServiceError("this script needs Bluetooth: run it in the app once, to be asked for access", .unavailable)
            }
            // iOS shows an alert when Bluetooth is off.
            manager = CBCentralManager(delegate: self, queue: .main,
                                       options: [CBCentralManagerOptionShowPowerAlertKey: true])
        }
        let manager = manager!
        // There is no limit on the user's time to answer; stopping the
        // script cancels the sleep.
        while manager.state == .unknown || manager.state == .resetting {
            try await Task.sleep(for: .milliseconds(20))
        }
        return manager
    }

    func authorize() async throws -> Bool {
        if CBManager.authorization == .notDetermined { _ = try await startedManager() }
        return CBManager.authorization == .allowedAlways
    }

    func state() async -> LuaBluetoothState {
        switch CBManager.authorization {
        case .notDetermined: return .notAsked
        case .denied, .restricted: return .notAllowed
        default: break
        }
        switch try? await startedManager().state {
        case .poweredOn: return .on
        case .unsupported: return .unsupported
        case .unauthorized: return .notAllowed
        default: return .off
        }
    }

    /// The manager, once Bluetooth can be used.
    private func ready() async throws -> CBCentralManager {
        let manager = try await startedManager()
        try Self.check(manager.state)
        return manager
    }

    // MARK: Finding devices

    private func device(_ peripheral: CBPeripheral) -> LuaBluetoothDevice {
        peripherals[peripheral.identifier] = peripheral
        return LuaBluetoothDevice(id: peripheral.identifier.uuidString, name: peripheral.name)
    }

    func device(id: String) async throws -> LuaBluetoothDevice? {
        let manager = try await ready()
        guard let id = UUID(uuidString: id) else { return nil }
        return (peripherals[id] ?? manager.retrievePeripherals(withIdentifiers: [id]).first).map(device)
    }

    /// iOS lists them only by service: without any given, looks for the
    /// usual ones.
    func connectedDevices(services: [String]) async throws -> [LuaBluetoothDevice] {
        let manager = try await ready()
        let usual = ["180A", "180F", "180D", "181A", "1816", "1818", "1826", "6E400001-B5A3-F393-E0A9-E50E24DCCA9E"]
        return (services.isEmpty ? usual : services).flatMap { service in
            manager.retrieveConnectedPeripherals(withServices: [CBUUID(string: service)]).map {
                var device = device($0)
                device.services = [service]
                return device
            }
        }
    }

    func scan(services: [String],
              handler: @escaping @Sendable (LuaBluetoothDevice) -> Void) async throws -> @Sendable () -> Void {
        _ = try await ready()
        let token = UUID()
        scans[token] = Scan(services: services.map { CBUUID(string: $0) }, handler: handler)
        adjustScan()
        return {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let controller = BluetoothController.shared
                    controller.scans[token] = nil
                    controller.adjustScan()
                }
            }
        }
    }

    /// Scans for what all scans together look for.
    private func adjustScan() {
        keepAwake()
        guard let manager, manager.state == .poweredOn else { return }
        guard !scans.isEmpty else {
            manager.stopScan()
            return
        }
        let services = scans.values.contains { $0.services.isEmpty } ? nil : Array(Set(scans.values.flatMap(\.services)))
        manager.scanForPeripherals(withServices: services, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    private func keepAwake() { KeepAwake.set(.bluetooth, !scans.isEmpty || !links.isEmpty) }

    private func discovered(_ peripheral: CBPeripheral, _ advertisement: [String: Any], signal: Int) {
        var device = device(peripheral)
        device.name = advertisement[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name
        // 127 means that it is not known.
        device.signal = signal == 127 ? nil : signal
        let services = [CBAdvertisementDataServiceUUIDsKey, CBAdvertisementDataOverflowServiceUUIDsKey]
            .flatMap { advertisement[$0] as? [CBUUID] ?? [] }
        device.services = services.map(\.uuidString)
        device.manufacturerData = advertisement[CBAdvertisementDataManufacturerDataKey] as? Data
        let data = advertisement[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] ?? [:]
        device.serviceData = Dictionary(data.map { ($0.key.uuidString, $0.value) }) { $1 }
        device.isConnectable = advertisement[CBAdvertisementDataIsConnectable] as? Bool ?? false
        for scan in scans.values where scan.services.isEmpty || scan.services.contains(where: services.contains) {
            scan.handler(device)
        }
    }

    // MARK: Connections

    /// Waits for what a delegate method brings. `add` keeps it for that.
    private func wait<Value>(_ add: (Pending<Value>) -> Void,
                             onCancel: @escaping @MainActor () -> Void = {}) async throws -> Value {
        let pending = Pending<Value>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending.start(continuation)
                if Task.isCancelled { pending.finish(.failure(CancellationError())) } else { add(pending) }
            }
        } onCancel: {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard !pending.isFinished else { return }
                    pending.finish(.failure(CancellationError()))
                    onCancel()
                }
            }
        }
    }

    func connect(_ id: String,
                 onLoss: @escaping @Sendable (String?) -> Void) async throws -> [LuaBluetoothCharacteristic] {
        let manager = try await ready()
        guard let id = UUID(uuidString: id),
              let peripheral = peripherals[id] ?? manager.retrievePeripherals(withIdentifiers: [id]).first else {
            throw LuaServiceError("this phone does not know the device (find it first)", .notFound)
        }
        peripherals[id] = peripheral
        if let link = links[id] {
            link.onLoss = onLoss
            if link.isReady { return link.found }
        } else {
            links[id] = Link(peripheral, onLoss: onLoss)
            peripheral.delegate = self
            keepAwake()
            // Otherwise when iOS has ended the last one.
            if !closing.contains(id) { manager.connect(peripheral) }
        }
        let link = links[id]!
        return try await wait({ link.connects.append($0) }, onCancel: { [weak self, weak link] in
            guard let self, let link, self.links[id] === link, !link.isReady,
                  link.connects.allSatisfy(\.isFinished) else { return }
            self.close(link)
        })
    }

    func disconnect(_ id: String) {
        guard let id = UUID(uuidString: id), let link = links[id] else { return }
        close(link)
    }

    private func close(_ link: Link) {
        let id = link.peripheral.identifier
        links[id] = nil
        keepAwake()
        if link.peripheral.state == .connected { closing.insert(id) }
        manager?.cancelPeripheralConnection(link.peripheral)
        link.fail(Self.lost)
    }

    private func ended(_ peripheral: CBPeripheral, _ error: Error?) {
        let id = peripheral.identifier
        if closing.remove(id) != nil {
            // Asked for again in the meantime.
            if links[id] != nil { manager?.connect(peripheral) }
            return
        }
        guard let link = links.removeValue(forKey: id) else { return }
        keepAwake()
        link.fail(error.map(Self.explained) ?? Self.lost)
        if link.isReady { link.onLoss(error?.localizedDescription) }
    }

    private func stateChanged() {
        guard let manager else { return }
        if manager.state == .poweredOn {
            adjustScan()
        } else if manager.state != .unknown {
            // iOS says nothing about the connections then.
            closing = []
            let all = links
            links = [:]
            keepAwake()
            for link in all.values {
                link.fail(LuaServiceError("Bluetooth is off", .unavailable))
                if link.isReady { link.onLoss("Bluetooth is off") }
            }
        }
    }

    private func discoveredServices(_ peripheral: CBPeripheral, _ error: Error?) {
        guard let link = links[peripheral.identifier], !link.isReady else { return }
        let services = peripheral.services ?? []
        guard error == nil, !services.isEmpty else {
            discoveredAll(link)
            return
        }
        link.servicesLeft = services.count
        services.forEach { peripheral.discoverCharacteristics(nil, for: $0) }
    }

    private func discoveredCharacteristics(_ peripheral: CBPeripheral) {
        guard let link = links[peripheral.identifier], !link.isReady else { return }
        link.servicesLeft -= 1
        if link.servicesLeft == 0 { discoveredAll(link) }
    }

    private func discoveredAll(_ link: Link) {
        for service in link.peripheral.services ?? [] {
            for characteristic in service.characteristics ?? [] {
                // A device may have several of a kind.
                let name = "\(service.uuid.uuidString)/\(characteristic.uuid.uuidString)"
                var key = name, count = 1
                while link.characteristics[key] != nil {
                    count += 1
                    key = "\(name)/\(count)"
                }
                link.characteristics[key] = characteristic
                let uses = characteristic.properties
                link.found.append(LuaBluetoothCharacteristic(
                    id: key, uuid: characteristic.uuid.uuidString, service: service.uuid.uuidString,
                    isReadable: uses.contains(.read),
                    isWritable: uses.contains(.write) || uses.contains(.writeWithoutResponse),
                    isWatchable: uses.contains(.notify) || uses.contains(.indicate)))
            }
        }
        link.isReady = true
        link.connects.forEach { $0.finish(.success(link.found)) }
        link.connects = []
    }

    // MARK: Values

    private func link(_ device: String) throws -> Link {
        guard let id = UUID(uuidString: device), let link = links[id], link.isReady else {
            throw LuaServiceError("the device is not connected", .disconnected)
        }
        return link
    }

    private func characteristic(_ key: String, of link: Link) throws -> CBCharacteristic {
        guard let found = link.characteristics[key] else {
            throw LuaServiceError("the device no longer has this value", .notFound)
        }
        return found
    }

    func value(of key: String, device: String) async throws -> Data {
        let link = try link(device)
        let characteristic = try characteristic(key, of: link)
        return try await wait({ pending in
            link.reads[key] = (link.reads[key] ?? []).filter { !$0.isFinished } + [pending]
            link.peripheral.readValue(for: characteristic)
        })
    }

    func setValue(_ value: Data, of key: String, device: String) async throws {
        let link = try link(device)
        let characteristic = try characteristic(key, of: link)
        if characteristic.properties.contains(.write) {
            try await wait({ (pending: Pending<Void>) in
                link.writes[key] = (link.writes[key] ?? []).filter { !$0.isFinished } + [pending]
                link.peripheral.writeValue(value, for: characteristic, type: .withResponse)
            })
            return
        }
        // Without confirmation only little fits at a time, and what comes too
        // fast is lost.
        let size = max(link.peripheral.maximumWriteValueLength(for: .withoutResponse), 1)
        var rest = value[...]
        repeat {
            while !link.peripheral.canSendWriteWithoutResponse {
                guard link.peripheral.state == .connected else { throw Self.lost }
                try await Task.sleep(for: .milliseconds(5))
            }
            link.peripheral.writeValue(Data(rest.prefix(size)), for: characteristic, type: .withoutResponse)
            rest = rest.dropFirst(size)
        } while !rest.isEmpty
    }

    func watch(_ key: String, device: String,
               handler: @escaping @Sendable (Data) -> Void) async throws -> @Sendable () -> Void {
        let link = try link(device)
        let characteristic = try characteristic(key, of: link)
        let token = UUID()
        let isFirst = link.handlers[key, default: [:]].isEmpty
        link.handlers[key, default: [:]][token] = handler
        let end: @Sendable () -> Void = {
            DispatchQueue.main.async { MainActor.assumeIsolated { BluetoothController.shared.unwatch(token) } }
        }
        do {
            if isFirst || !characteristic.isNotifying {
                try await wait({ (pending: Pending<Void>) in
                    link.subscriptions[key] = (link.subscriptions[key] ?? []).filter { !$0.isFinished } + [pending]
                    link.peripheral.setNotifyValue(true, for: characteristic)
                })
            }
        } catch {
            unwatch(token)
            throw error
        }
        return end
    }

    private func unwatch(_ token: UUID) {
        for link in links.values {
            for key in link.handlers.keys where link.handlers[key]?.removeValue(forKey: token) != nil {
                guard link.handlers[key]?.isEmpty == true, let characteristic = link.characteristics[key] else { continue }
                link.peripheral.setNotifyValue(false, for: characteristic)
            }
        }
    }

    func signal(of device: String) async throws -> Int {
        let link = try link(device)
        return try await wait({ pending in
            link.signals = link.signals.filter { !$0.isFinished } + [pending]
            link.peripheral.readRSSI()
        })
    }

    private func result<Value>(_ value: Value, _ error: Error?) -> Result<Value, Error> {
        error.map { .failure(BluetoothController.explained($0)) } ?? .success(value)
    }

    private func updatedValue(_ characteristic: CBCharacteristic, of peripheral: CBPeripheral, _ error: Error?) {
        guard let link = links[peripheral.identifier], let key = link.key(of: characteristic) else { return }
        let value = characteristic.value ?? Data()
        link.reads.removeValue(forKey: key)?.forEach { $0.finish(result(value, error)) }
        if error == nil { link.handlers[key]?.values.forEach { $0(value) } }
    }

    private func wrote(_ characteristic: CBCharacteristic, of peripheral: CBPeripheral, _ error: Error?) {
        guard let link = links[peripheral.identifier], let key = link.key(of: characteristic) else { return }
        link.writes.removeValue(forKey: key)?.forEach { $0.finish(result((), error)) }
    }

    private func subscribed(_ characteristic: CBCharacteristic, of peripheral: CBPeripheral, _ error: Error?) {
        guard let link = links[peripheral.identifier], let key = link.key(of: characteristic),
              // The end of an earlier watch is not the answer.
              characteristic.isNotifying || error != nil else { return }
        link.subscriptions.removeValue(forKey: key)?.forEach { $0.finish(result((), error)) }
    }

    private func readSignal(_ signal: Int, of peripheral: CBPeripheral, _ error: Error?) {
        guard let link = links[peripheral.identifier] else { return }
        let waiting = link.signals
        link.signals = []
        waiting.forEach { $0.finish(result(signal, error)) }
    }
}

// Called on the main thread, the manager's queue.
extension BluetoothController: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated { stateChanged() }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi: NSNumber) {
        MainActor.assumeIsolated { discovered(peripheral, advertisementData, signal: rssi.intValue) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated { peripheral.discoverServices(nil) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral,
                                    error: Error?) {
        MainActor.assumeIsolated { ended(peripheral, error) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                                    error: Error?) {
        MainActor.assumeIsolated { ended(peripheral, error) }
    }
}

extension BluetoothController: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated { discoveredServices(peripheral, error) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                                error: Error?) {
        MainActor.assumeIsolated { discoveredCharacteristics(peripheral) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        MainActor.assumeIsolated { updatedValue(characteristic, of: peripheral, error) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        MainActor.assumeIsolated { wrote(characteristic, of: peripheral, error) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated { subscribed(characteristic, of: peripheral, error) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        MainActor.assumeIsolated { readSignal(RSSI.intValue, of: peripheral, error) }
    }
}

/// `bluetooth` for the app's scripts.
struct AppBluetooth: LuaBluetoothRadio {
    func state() async -> LuaBluetoothState { await BluetoothController.shared.state() }

    func authorize() async throws -> Bool { try await BluetoothController.shared.authorize() }

    func device(id: String) async throws -> LuaBluetoothDevice? {
        try await BluetoothController.shared.device(id: id)
    }

    func connectedDevices(services: [String]) async throws -> [LuaBluetoothDevice] {
        try await BluetoothController.shared.connectedDevices(services: services)
    }

    func scan(services: [String],
              handler: @escaping @Sendable (LuaBluetoothDevice) -> Void) async throws -> @Sendable () -> Void {
        try await BluetoothController.shared.scan(services: services, handler: handler)
    }

    func connect(_ id: String,
                 onLoss: @escaping @Sendable (String?) -> Void) async throws -> [LuaBluetoothCharacteristic] {
        try await BluetoothController.shared.connect(id, onLoss: onLoss)
    }

    func disconnect(_ id: String) {
        DispatchQueue.main.async { MainActor.assumeIsolated { BluetoothController.shared.disconnect(id) } }
    }

    func value(of characteristic: String, device: String) async throws -> Data {
        try await BluetoothController.shared.value(of: characteristic, device: device)
    }

    func setValue(_ value: Data, of characteristic: String, device: String) async throws {
        try await BluetoothController.shared.setValue(value, of: characteristic, device: device)
    }

    func watch(_ characteristic: String, device: String,
               handler: @escaping @Sendable (Data) -> Void) async throws -> @Sendable () -> Void {
        try await BluetoothController.shared.watch(characteristic, device: device, handler: handler)
    }

    func signal(of id: String) async throws -> Int { try await BluetoothController.shared.signal(of: id) }

    func advertise(_ offer: LuaBluetoothOffer,
                   handler: @escaping @Sendable (LuaBluetoothVisit) -> Void) async throws -> @Sendable () -> Void {
        try await BluetoothPeripheral.shared.advertise(offer, handler: handler)
    }

    func update(_ value: String, to data: Data) async throws {
        try await BluetoothPeripheral.shared.update(value, to: data)
    }
}

#if targetEnvironment(simulator)
/// The Simulator has no Bluetooth: this makes up a heart rate strap, and a
/// visitor for what scripts offer.
final class SimulatedBluetooth: LuaBluetoothRadio, @unchecked Sendable {
    static let shared = SimulatedBluetooth()
    private static let id = "0A0B0C0D-0000-4000-8000-000000000001"

    private let lock = NSLock()
    private var isConnected = false

    private var strap: LuaBluetoothDevice {
        LuaBluetoothDevice(id: Self.id, name: "Simulated Heart Strap", signal: -Int.random(in: 52...58),
                           services: ["180D", "180F"])
    }

    /// Calls `action` every `interval` seconds, from now on.
    private func every(_ interval: TimeInterval, _ action: @escaping @Sendable () -> Void) -> @Sendable () -> Void {
        let task = Task {
            while !Task.isCancelled {
                action()
                try? await Task.sleep(for: .seconds(interval))
            }
        }
        return { task.cancel() }
    }

    func state() async -> LuaBluetoothState { .on }
    func authorize() async throws -> Bool { true }
    func device(id: String) async throws -> LuaBluetoothDevice? { id == Self.id ? strap : nil }
    func connectedDevices(services: [String]) async throws -> [LuaBluetoothDevice] { [] }

    func scan(services: [String],
              handler: @escaping @Sendable (LuaBluetoothDevice) -> Void) async throws -> @Sendable () -> Void {
        guard services.isEmpty || services.contains(where: strap.services.contains) else { return {} }
        return every(1) { handler(self.strap) }
    }

    func connect(_ id: String,
                 onLoss: @escaping @Sendable (String?) -> Void) async throws -> [LuaBluetoothCharacteristic] {
        guard id == Self.id else { throw LuaServiceError("this phone does not know the device (find it first)", .notFound) }
        lock.withLock { isConnected = true }
        return [
            LuaBluetoothCharacteristic(id: "rate", uuid: "2A37", service: "180D", isWatchable: true),
            LuaBluetoothCharacteristic(id: "battery", uuid: "2A19", service: "180F", isReadable: true),
            LuaBluetoothCharacteristic(id: "maker", uuid: "2A29", service: "180A", isReadable: true),
        ]
    }

    func disconnect(_ id: String) { lock.withLock { isConnected = false } }

    private func checkLink() throws {
        guard lock.withLock({ isConnected }) else { throw LuaServiceError("the device is not connected", .disconnected) }
    }

    func value(of characteristic: String, device: String) async throws -> Data {
        try checkLink()
        return characteristic == "battery" ? Data([82]) : Data("Simulator".utf8)
    }

    func setValue(_ value: Data, of characteristic: String, device: String) async throws { try checkLink() }

    func watch(_ characteristic: String, device: String,
               handler: @escaping @Sendable (Data) -> Void) async throws -> @Sendable () -> Void {
        try checkLink()
        return every(1) { handler(Data([0, UInt8.random(in: 68...76)])) }
    }

    func signal(of id: String) async throws -> Int {
        try checkLink()
        return -55
    }

    /// The visitor subscribes to everything, and says hello on a serial line.
    func advertise(_ offer: LuaBluetoothOffer,
                   handler: @escaping @Sendable (LuaBluetoothVisit) -> Void) async throws -> @Sendable () -> Void {
        let visit = Task {
            try await Task.sleep(for: .seconds(1))
            for value in offer.values where value.isWatchable {
                handler(.subscribed(true, to: value.id, count: 1, sender: Self.id))
            }
            for value in offer.values where value.isStream && value.isWritable {
                handler(.wrote(Data("hello\n".utf8), to: value.id, sender: Self.id))
            }
        }
        return { visit.cancel() }
    }

    func update(_ value: String, to data: Data) async throws {}
}
#endif
