import Foundation
import XCTest
@testable import LuaRuntime

/// A phone that says what the test wants.
private struct FakePhone: LuaCapabilitySource {
    var states: [LuaCapability: LuaCapabilityState] = [:]
    var version = 26
    func state(of capability: LuaCapability) async -> LuaCapabilityState {
        states[capability] ?? LuaCapabilityState(hasHardware: true, permission: .granted)
    }
    func hasVersion(_ version: Int) -> Bool { version <= self.version }
}

private struct SilentTimers: LuaTimerScheduler {
    func requestAuthorization() async throws -> Bool { XCTFail("asked for permission"); return true }
    func start(_ timer: LuaTimer) async throws {}
    func cancel(id: String) async throws {}
    func pending() async throws -> [LuaPendingTimer] { [] }
}

private struct SilentPedometer: LuaPedometer {
    var isAvailable: Bool { true }
    func steps(from start: Date, to end: Date) async throws -> LuaSteps { XCTFail("counted"); return LuaSteps(steps: 0) }
    func start(handler: @escaping @Sendable (Int) -> Void) {}
    func stop() {}
}

final class CapabilityTests: XCTestCase {
    private func lua(_ phone: (any LuaCapabilitySource)? = FakePhone(),
                     _ execution: LuaExecution = LuaExecution(script: "a.lua"),
                     change: (inout LuaConfiguration) -> Void = { _ in }) throws -> LuaInterpreter {
        var configuration = LuaConfiguration(
            clipboard: LuaMemoryClipboard(),
            sensing: LuaSensing(motion: nil, microphone: nil, pedometer: SilentPedometer()),
            execution: execution, timers: SilentTimers(), capabilities: phone)
        change(&configuration)
        return try LuaInterpreter(configuration: configuration)
    }

    /// The fields of the report in order, as "available=true permission=...".
    private func report(_ name: String, _ lua: LuaInterpreter) throws -> String {
        let values = try lua.execute("""
            local list = {}
            for key, value in pairs(app.capability("\(name)")) do list[#list + 1] = key .. "=" .. tostring(value) end
            table.sort(list)
            return table.concat(list, " ")
            """)
        guard case .string(let text)? = values.first else { return "nothing" }
        return text
    }

    private func report(_ name: String, _ state: LuaCapabilityState, _ execution: LuaExecution = LuaExecution()) throws -> String {
        let capability = try XCTUnwrap(LuaCapability(rawValue: name))
        return try report(name, lua(FakePhone(states: [capability: state]), execution))
    }

    func testAvailable() throws {
        XCTAssertEqual(try report("step_history", lua()), "available=true permission=granted supported=true")
        XCTAssertEqual(try report("clipboard", lua()), "available=true permission=not_required supported=true")
    }

    func testPermissions() throws {
        func steps(_ permission: LuaPermissionStatus?) throws -> String {
            try report("step_history", LuaCapabilityState(hasHardware: true, permission: permission))
        }
        XCTAssertEqual(try steps(.denied), "available=false code=permission_denied limitation=permission permission=denied "
            + "reason=this app may not know your motion and fitness; allow it in Settings, under Privacy & Security > "
            + "Motion & Fitness supported=true")
        XCTAssertEqual(try steps(.restricted), "available=false code=permission_denied limitation=permission "
            + "permission=restricted reason=Screen Time, or who manages this device, does not let the app know your "
            + "motion and fitness supported=true")
        XCTAssertEqual(try steps(.notDetermined), "available=true permission=not_determined "
            + "reason=iOS will ask whether this app may know your motion and fitness supported=true")
        XCTAssertEqual(try steps(nil), "available=true permission=unknown "
            + "reason=iOS does not say in advance whether this app may know your motion and fitness supported=true")
    }

    func testHardwareAndVersion() throws {
        XCTAssertEqual(try report("step_history", LuaCapabilityState(hasHardware: false, permission: .denied)),
                       "available=false code=unsupported limitation=hardware permission=denied "
                        + "reason=this device does not have a step counter supported=false")
        XCTAssertEqual(try report("timers", lua(FakePhone(version: 18))),
                       "available=false code=unsupported limitation=ios_version permission=granted "
                        + "reason=this needs iOS 26 or later supported=false")
        XCTAssertEqual(try report("timers", lua()), "available=true permission=granted supported=true")
        // An app built without AlarmKit, on a new iOS.
        XCTAssertTrue(try report("timers", LuaCapabilityState(problem: .init("no AlarmKit", .version, code: .unsupported)))
            .hasSuffix("supported=false"))
    }

    func testTemporary() throws {
        let off = LuaCapabilityState(hasHardware: true, permission: .granted, problem: .init("it is off"))
        XCTAssertEqual(try report("step_history", off), "available=false code=unavailable limitation=temporary "
            + "permission=granted reason=it is off supported=true")
    }

    /// What was counted can be read for a shortcut, but not followed.
    func testWhereTheScriptRuns() throws {
        let shortcut = LuaExecution(.shortcut, isOnScreen: false, script: "a.lua")
        let button = LuaExecution(.button("a"), isOnScreen: false, script: "a.lua")
        let refresh = LuaExecution(.refresh, isOnScreen: false, script: "a.lua")
        for execution in [shortcut, button] {
            XCTAssertEqual(try report("step_history", lua(FakePhone(), execution)), "available=true permission=granted supported=true")
            XCTAssertEqual(try report("live_steps", lua(FakePhone(), execution)),
                           "available=false code=unavailable limitation=context permission=granted "
                            + "reason=this only works in a script on screen supported=true")
        }
        XCTAssertEqual(try report("step_history", lua(FakePhone(), refresh)),
                       "available=false code=unavailable limitation=context permission=granted "
                        + "reason=this does not work when iOS refreshes a widget supported=true")
        // The widget extension knows nothing of the hardware.
        XCTAssertEqual(try report("camera", lua(LuaSystemCapabilities(), refresh)),
                       "available=false code=unavailable limitation=context permission=unknown "
                        + "reason=this only works in a script on screen")
    }

    /// iOS shows the question about the location only on screen.
    func testQuestionsInTheBackground() throws {
        let asked = LuaCapabilityState(permission: .notDetermined)
        let phone = FakePhone(states: [.location: asked, .timers: asked])
        struct Nowhere: LuaLocationSource {
            func authorize() async throws -> Bool { XCTFail("asked for permission"); return false }
            func start(handler: @escaping @Sendable (LuaPosition) -> Void) {}
            func stop() {}
            var problem: String? { nil }
            func place(at address: String) async throws -> LuaPlace? { nil }
            func address(latitude: Double, longitude: Double) async throws -> LuaPlace? { nil }
        }
        let background = try lua(phone, LuaExecution(.shortcut, isOnScreen: false)) {
            $0.sensing = LuaSensing(motion: nil, microphone: nil, location: Nowhere())
        }
        let location = try report("location", background)
        XCTAssertTrue(location.hasPrefix("available=false code=unavailable limitation=permission permission=not_determined"), location)
        let timers = try report("timers", background)
        XCTAssertTrue(timers.contains("available=true") && timers.contains("perhaps only on screen"), timers)
        let screen = try lua(phone) { $0.sensing = LuaSensing(motion: nil, microphone: nil, location: Nowhere()) }
        XCTAssertTrue(try report("location", screen).hasPrefix("available=true permission=not_determined"))
    }

    func testWhatTheAppLacks() throws {
        XCTAssertEqual(try report("homekit", lua()), "available=false code=unavailable limitation=context "
            + "permission=granted reason=this is not available here supported=true")
        XCTAssertEqual(try lua().execute("return app.is_available('file_writing')"), [.boolean(false)])
        let writes = try lua { $0.fileAccess = [LuaFileAccess(FileManager.default.temporaryDirectory)] }
        XCTAssertEqual(try writes.execute("return app.is_available('file_writing')"), [.boolean(true)])
    }

    func testSmartHomeNeedsAHub() throws {
        let store = LuaMemorySecrets()
        let homes = LuaSmartHomes(store: store)
        let lua = try lua { $0.smartHomes = homes }
        let before = try report("smart_home", lua)
        XCTAssertTrue(before.hasPrefix("available=false code=not_found limitation=setup"), before)
        let hub = LuaPairedHub(type: "dirigera", id: "1", name: "Hub", details: [:])
        try store.setSecret(String(decoding: JSONEncoder().encode(hub), as: UTF8.self), named: hub.key, info: LuaSecretInfo())
        XCTAssertEqual(try report("smart_home", lua), "available=true permission=granted supported=true")
    }

    func testIsAvailable() throws {
        XCTAssertEqual(try lua().execute("return app.is_available('timers'), app.is_available({name = 'homekit'})"),
                       [.boolean(true), .boolean(false)])
    }

    func testUnknownNamesAreErrors() throws {
        for (call, message) in [
            ("app.capability('blutooth')", "main:2: there is no capability 'blutooth' (did you mean 'bluetooth'?)"),
            ("app.is_available('depth')", "main:2: there is no capability 'depth' (did you mean 'back_depth' or 'front_depth'?)"),
        ] {
            XCTAssertThrowsError(try lua().execute("local a\na = \(call)", chunkName: "main")) {
                XCTAssertEqual(($0 as? LuaError)?.message, message)
            }
        }
        XCTAssertThrowsError(try lua().execute("app.capability('xyz')")) {
            XCTAssertTrue(($0 as? LuaError)?.message.contains("(use activity, addresses, ") == true, "\($0)")
        }
    }

    /// Without a source nothing is claimed about the phone.
    func testUnknownPhone() throws {
        XCTAssertEqual(try report("step_history", lua(nil)), "available=true permission=unknown "
            + "reason=iOS does not say in advance whether this app may know your motion and fitness")
    }

    /// Examples/what-can-it-do.lua has a line for each, as text for a
    /// shortcut.
    func testExample() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/what-can-it-do.lua")
        guard let source = try? String(contentsOf: file, encoding: .utf8) else {
            throw XCTSkip("the sources are not on this device")
        }
        let values = try lua(FakePhone(), LuaExecution(.shortcut, isOnScreen: false)).execute(source)
        guard case .string(let text)? = values.first else { return XCTFail("no text") }
        let names = text.split(separator: "\n").map { String($0.prefix { $0 != ":" }) }
        XCTAssertEqual(names.sorted(), LuaCapability.allCases.map(\.rawValue).sorted())
        XCTAssertTrue(text.contains("\nstep_history: yes\n"), text)
    }

    func testTheSystemAnswers() throws {
        for capability in LuaCapability.allCases {
            XCTAssertNoThrow(try lua(LuaSystemCapabilities()).execute("return app.capability('\(capability.rawValue)')"))
        }
    }
}
