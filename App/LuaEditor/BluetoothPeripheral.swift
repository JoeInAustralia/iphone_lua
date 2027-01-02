import CoreBluetooth
import LuaRuntime
import UIKit

/// Has the phone act as a Bluetooth Low Energy device for others, for
/// `bluetooth.advertise`, with Core Bluetooth on the main thread.
@MainActor
final class BluetoothPeripheral: NSObject {
    static let shared = BluetoothPeripheral()

    /// What a script offers, from the moment it asks.
    private final class Offer {
        let offer: LuaBluetoothOffer
        let handler: @Sendable (LuaBluetoothVisit) -> Void
        var data: [String: Data]
        var characteristics: [String: CBMutableCharacteristic] = [:]
        var subscribers: [String: [UUID: CBCentral]] = [:]
        /// Services that iOS has not confirmed yet.
        var unconfirmed: [CBMutableService] = []
        var isAdvertising = false
        var failure: LuaServiceError?

        init(_ offer: LuaBluetoothOffer, handler: @escaping @Sendable (LuaBluetoothVisit) -> Void) {
            self.offer = offer
            self.handler = handler
            data = Dictionary(offer.values.map { ($0.id, $0.data) }) { $1 }
        }

        func value(of characteristic: CBCharacteristic) -> LuaBluetoothOffer.Value? {
            guard let id = characteristics.first(where: { $0.value === characteristic })?.key else { return nil }
            return offer.values.first { $0.id == id }
        }
    }

    /// The most bytes that Bluetooth allows a value to have.
    private static let longest = 512

    /// Made when a script first needs it, since making it asks the user for
    /// access.
    private var manager: CBPeripheralManager?
    private var current: Offer?
    /// iOS can take another message for subscribers.
    private var canSend = true

    private func startedManager() async throws -> CBPeripheralManager {
        let manager = manager ?? CBPeripheralManager(delegate: self, queue: .main,
                                                     options: [CBPeripheralManagerOptionShowPowerAlertKey: true])
        self.manager = manager
        // There is no limit on the user's time to answer; stopping the
        // script cancels the sleep.
        while manager.state == .unknown || manager.state == .resetting {
            try await Task.sleep(for: .milliseconds(20))
        }
        try BluetoothController.check(manager.state)
        return manager
    }

    // MARK: Offering

    func advertise(_ offer: LuaBluetoothOffer,
                   handler: @escaping @Sendable (LuaBluetoothVisit) -> Void) async throws -> @Sendable () -> Void {
        let manager = try await startedManager()
        guard current == nil else {
            throw LuaServiceError("another script offers values already", .busy)
        }
        let offered = Offer(offer, handler: handler)
        current = offered
        KeepAwake.set(.peripheral, true)
        publish(offered, with: manager)
        do {
            while !offered.isAdvertising {
                if let failure = offered.failure { throw failure }
                try await Task.sleep(for: .milliseconds(10))
            }
        } catch {
            end(offered)
            throw error
        }
        return { [weak offered] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let offered { BluetoothPeripheral.shared.end(offered) }
                }
            }
        }
    }

    private func end(_ offer: Offer) {
        guard current === offer else { return }
        current = nil
        KeepAwake.set(.peripheral, false)
        guard let manager, manager.state == .poweredOn else { return }
        manager.stopAdvertising()
        manager.removeAllServices()
    }

    /// Gives iOS the services, and then tells others of them. Again when
    /// Bluetooth is back, as iOS forgets them without it.
    private func publish(_ offer: Offer, with manager: CBPeripheralManager) {
        manager.stopAdvertising()
        manager.removeAllServices()
        offer.characteristics = [:]
        canSend = true
        let services = offer.offer.services
        offer.unconfirmed = services.map { CBMutableService(type: CBUUID(string: $0), primary: true) }
        for (uuid, service) in zip(services, offer.unconfirmed) {
            service.characteristics = offer.offer.values.filter { $0.service == uuid }.map { value in
                var properties: CBCharacteristicProperties = [], permissions: CBAttributePermissions = []
                if value.isReadable {
                    properties.insert(.read)
                    permissions.insert(.readable)
                }
                if value.isWritable {
                    properties.formUnion([.write, .writeWithoutResponse])
                    permissions.insert(.writeable)
                }
                if value.isWatchable { properties.insert(.notify) }
                // Without a value here, iOS asks for it each time.
                let characteristic = CBMutableCharacteristic(type: CBUUID(string: value.uuid), properties: properties,
                                                             value: nil, permissions: permissions)
                offer.characteristics[value.id] = characteristic
                return characteristic
            }
            manager.add(service)
        }
    }

    private func added(_ service: CBService, _ error: Error?) {
        // It may be of an earlier offer.
        guard let current, let manager, current.unconfirmed.contains(where: { $0 === service }) else { return }
        if let error {
            let isReserved = (error as? CBError)?.code == .uuidNotAllowed
            current.failure = current.failure ?? (isReserved
                ? LuaServiceError("iOS keeps the service '\(service.uuid.uuidString)' to itself (use another 'service')", .unsupported)
                : LuaServiceError(error.localizedDescription, .failed))
            return
        }
        current.unconfirmed.removeAll { $0 === service }
        guard current.unconfirmed.isEmpty, current.failure == nil else { return }
        manager.startAdvertising([
            CBAdvertisementDataLocalNameKey: current.offer.name,
            CBAdvertisementDataServiceUUIDsKey: current.offer.services.map { CBUUID(string: $0) },
        ])
    }

    private func startedAdvertising(_ error: Error?) {
        guard let current else { return }
        if let error {
            current.failure = LuaServiceError(error.localizedDescription, .failed)
        } else {
            current.isAdvertising = true
        }
    }

    private func stateChanged() {
        guard let manager, let current else { return }
        if manager.state == .poweredOn {
            publish(current, with: manager)
        } else {
            if !current.isAdvertising { current.failure = LuaServiceError("Bluetooth is off", .unavailable) }
            // iOS says nothing about the subscriptions then.
            let all = current.subscribers
            current.subscribers = [:]
            for (id, centrals) in all {
                for (index, sender) in centrals.keys.enumerated() {
                    current.handler(.subscribed(false, to: id, count: centrals.count - index - 1,
                                                sender: sender.uuidString))
                }
            }
        }
    }

    // MARK: Values

    func update(_ id: String, to data: Data) async throws {
        guard let current else { return }
        guard let value = current.offer.values.first(where: { $0.id == id }) else { return }
        current.data[id] = data
        var rest = data[...]
        repeat {
            guard let centrals = current.subscribers[id], !centrals.isEmpty,
                  let characteristic = current.characteristics[id], let manager else { return }
            // Of other values, those that subscribed get as much as fits.
            let size = value.isStream ? max(centrals.values.map(\.maximumUpdateValueLength).min() ?? 20, 1) : data.count
            if manager.updateValue(Data(rest.prefix(size)), for: characteristic, onSubscribedCentrals: nil) {
                rest = rest.dropFirst(size)
                continue
            }
            canSend = false
            while !canSend {
                try await Task.sleep(for: .milliseconds(5))
                guard self.current === current, manager.state == .poweredOn else { return }
            }
        } while !rest.isEmpty
    }

    private func read(_ request: CBATTRequest) {
        guard let current, let value = current.value(of: request.characteristic) else {
            manager?.respond(to: request, withResult: .attributeNotFound)
            return
        }
        let data = current.data[value.id] ?? Data()
        guard request.offset <= data.count else {
            manager?.respond(to: request, withResult: .invalidOffset)
            return
        }
        request.value = Data(data.dropFirst(request.offset))
        manager?.respond(to: request, withResult: .success)
    }

    /// All or none of the requests, as iOS wants it. A long value comes in
    /// pieces with offsets.
    private func write(_ requests: [CBATTRequest]) {
        guard let first = requests.first else { return }
        var written: [(id: String, data: Data, sender: String)] = []
        for request in requests {
            guard let value = current?.value(of: request.characteristic) else {
                manager?.respond(to: first, withResult: .attributeNotFound)
                return
            }
            let piece = request.value ?? Data()
            if request.offset == 0 {
                written.append((value.id, piece, request.central.identifier.uuidString))
            } else if let last = written.last, last.id == value.id, last.data.count == request.offset {
                written[written.count - 1].data.append(piece)
            } else {
                manager?.respond(to: first, withResult: .invalidOffset)
                return
            }
        }
        guard written.allSatisfy({ $0.data.count <= Self.longest }) else {
            manager?.respond(to: first, withResult: .invalidAttributeValueLength)
            return
        }
        manager?.respond(to: first, withResult: .success)
        for (id, data, sender) in written {
            current?.data[id] = data
            current?.handler(.wrote(data, to: id, sender: sender))
        }
    }

    private func subscribed(_ central: CBCentral, _ characteristic: CBCharacteristic, _ isSubscribed: Bool) {
        guard let current, let value = current.value(of: characteristic) else { return }
        current.subscribers[value.id, default: [:]][central.identifier] = isSubscribed ? central : nil
        current.handler(.subscribed(isSubscribed, to: value.id, count: current.subscribers[value.id]?.count ?? 0,
                                    sender: central.identifier.uuidString))
    }
}

// Called on the main thread, the manager's queue.
extension BluetoothPeripheral: CBPeripheralManagerDelegate {
    nonisolated func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        MainActor.assumeIsolated { stateChanged() }
    }

    nonisolated func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        MainActor.assumeIsolated { added(service, error) }
    }

    nonisolated func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        MainActor.assumeIsolated { startedAdvertising(error) }
    }

    nonisolated func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        MainActor.assumeIsolated { read(request) }
    }

    nonisolated func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        MainActor.assumeIsolated { write(requests) }
    }

    nonisolated func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral,
                                       didSubscribeTo characteristic: CBCharacteristic) {
        MainActor.assumeIsolated { subscribed(central, characteristic, true) }
    }

    nonisolated func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral,
                                       didUnsubscribeFrom characteristic: CBCharacteristic) {
        MainActor.assumeIsolated { subscribed(central, characteristic, false) }
    }

    nonisolated func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        MainActor.assumeIsolated { canSend = true }
    }
}
