import HomeKit
import LuaRuntime
import XCTest
@testable import LuaEditor

/// A lock, a garage door, an alarm, a thermostat and a door sensor whose
/// values are Apple's own constants.
private final class ConstantHome: LuaHomeController, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: LuaHomeValue]

    init(_ values: [String: Int]) {
        self.values = values.mapValues { .number(Double($0)) }
    }

    func authorize() async throws -> Bool { true }

    func homes() async throws -> [LuaHome] {
        let characteristics = withLock { values.keys.sorted() }.map {
            LuaHomeCharacteristic(id: $0, name: HomeKitNames.characteristicTypes[$0] ?? $0, format: .int)
        }
        let service = LuaHomeService(id: "s", name: "All", type: "other", characteristics: characteristics)
        return [LuaHome(id: "h", name: "Home", accessories: [LuaHomeAccessory(id: "a", name: "All", services: [service])])]
    }

    func value(ofCharacteristic id: String) async throws -> LuaHomeValue? { withLock { values[id] } }

    func setValue(_ value: LuaHomeValue, ofCharacteristic id: String) async throws { withLock { values[id] = value } }

    func runScene(id: String) async throws {}

    func watch(characteristic id: String,
               handler: @escaping @Sendable (LuaHomeValue) -> Void) async throws -> LuaHomeWatch {
        LuaHomeWatch(value: withLock { values[id] }) {}
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}

final class HomeKitTests: XCTestCase {
    /// homekit.lua has its own table of what the numbers mean. A mistake
    /// there could unlock a door, so it is checked against HomeKit's.
    func testStatesMatchAppleConstants() async throws {
        let cases: [(type: String, value: Int, name: LuaValue)] = [
            (HMCharacteristicTypeTargetLockMechanismState, HMCharacteristicValueTargetLockMechanismState.secured.rawValue, "locked"),
            (HMCharacteristicTypeTargetLockMechanismState, HMCharacteristicValueTargetLockMechanismState.unsecured.rawValue, "unlocked"),
            (HMCharacteristicTypeCurrentLockMechanismState, HMCharacteristicValueLockMechanismState.secured.rawValue, "locked"),
            (HMCharacteristicTypeCurrentLockMechanismState, HMCharacteristicValueLockMechanismState.unsecured.rawValue, "unlocked"),
            (HMCharacteristicTypeCurrentLockMechanismState, HMCharacteristicValueLockMechanismState.jammed.rawValue, "jammed"),
            (HMCharacteristicTypeTargetDoorState, HMCharacteristicValueTargetDoorState.open.rawValue, "open"),
            (HMCharacteristicTypeTargetDoorState, HMCharacteristicValueTargetDoorState.closed.rawValue, "closed"),
            (HMCharacteristicTypeCurrentDoorState, HMCharacteristicValueDoorState.open.rawValue, "open"),
            (HMCharacteristicTypeCurrentDoorState, HMCharacteristicValueDoorState.closed.rawValue, "closed"),
            (HMCharacteristicTypeCurrentDoorState, HMCharacteristicValueDoorState.opening.rawValue, "opening"),
            (HMCharacteristicTypeCurrentDoorState, HMCharacteristicValueDoorState.closing.rawValue, "closing"),
            (HMCharacteristicTypeCurrentDoorState, HMCharacteristicValueDoorState.stopped.rawValue, "stopped"),
            (HMCharacteristicTypeTargetSecuritySystemState, HMCharacteristicValueTargetSecuritySystemState.stayArm.rawValue, "stay"),
            (HMCharacteristicTypeTargetSecuritySystemState, HMCharacteristicValueTargetSecuritySystemState.awayArm.rawValue, "away"),
            (HMCharacteristicTypeTargetSecuritySystemState, HMCharacteristicValueTargetSecuritySystemState.nightArm.rawValue, "night"),
            (HMCharacteristicTypeTargetSecuritySystemState, HMCharacteristicValueTargetSecuritySystemState.disarm.rawValue, "off"),
            (HMCharacteristicTypeCurrentSecuritySystemState, HMCharacteristicValueCurrentSecuritySystemState.triggered.rawValue, "triggered"),
            (HMCharacteristicTypeTargetHeatingCooling, HMCharacteristicValueHeatingCooling.off.rawValue, "off"),
            (HMCharacteristicTypeTargetHeatingCooling, HMCharacteristicValueHeatingCooling.heat.rawValue, "heat"),
            (HMCharacteristicTypeTargetHeatingCooling, HMCharacteristicValueHeatingCooling.cool.rawValue, "cool"),
            (HMCharacteristicTypeTargetHeatingCooling, HMCharacteristicValueHeatingCooling.auto.rawValue, "auto"),
            (HMCharacteristicTypeContactState, HMCharacteristicValueContactState.detected.rawValue, true),
            (HMCharacteristicTypeContactState, HMCharacteristicValueContactState.none.rawValue, false),
        ]
        for (type, value, name) in cases {
            let home = ConstantHome([type: value])
            let lua = try LuaInterpreter(configuration: LuaConfiguration(homes: home))
            let characteristic = try XCTUnwrap(HomeKitNames.characteristicTypes[type])
            let read = try await lua.execute("return homekit.find('All'):get('\(characteristic)')")
            XCTAssertEqual(read, [name], characteristic)
            // Writing the name back gives the same number.
            _ = try await lua.execute("local a = homekit.find('All') assert(a:set({\(characteristic) = a:get('\(characteristic)')}))")
            let written = try await home.value(ofCharacteristic: type)
            XCTAssertEqual(written, .number(Double(value)), characteristic)
        }
    }

    func testNamesAreDistinct() {
        XCTAssertEqual(Set(HomeKitNames.characteristicTypes.values).count, HomeKitNames.characteristicTypes.count)
        XCTAssertEqual(Set(HomeKitNames.serviceTypes.values).count, HomeKitNames.serviceTypes.count)
    }
}
