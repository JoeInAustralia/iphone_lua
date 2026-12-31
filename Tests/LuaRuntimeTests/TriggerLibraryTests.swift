import Foundation
import XCTest
@testable import LuaRuntime

final class TriggerLibraryTests: XCTestCase {
    private func make(_ motion: FakeMotion? = nil, _ microphone: FakeMicrophone? = nil,
                      libraries: LuaLibraries = .all) throws -> (LuaInterpreter, LuaSensing) {
        let sensing = LuaSensing(motion: motion, microphone: microphone, started: 0)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: libraries, timeLimit: 20,
                                                                     sensing: sensing))
        sensing.onEvent = { event in try? lua.send(event) }
        return (lua, sensing)
    }

    private func message(_ lua: LuaInterpreter, _ code: String) -> String {
        do {
            try lua.execute(code, chunkName: "main")
            return "no error"
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    func testOneFunctionRespondsToAllThatCounts() throws {
        let motion = FakeMotion(), microphone = FakeMicrophone()
        let (lua, sensing) = try make(motion, microphone)
        try lua.execute("""
            seen = {}
            trigger.on(function(event)
              seen[#seen + 1] = event.source
              last = event
            end)
            """)
        XCTAssertFalse(sensing.isListening, "nothing counts yet")
        sensing.signal(.siri)
        try lua.execute("""
            siri = trigger.use("siri")
            clap = trigger.use({"clap", level = -40})
            moved = trigger.use("moved")
            """)
        XCTAssertTrue(sensing.isListening)
        XCTAssertTrue(sensing.isListening(for: .siri))
        sensing.signal(.siri)
        XCTAssertEqual(try lua.execute("return last.time > 0"), [.boolean(true)])
        microphone.hear(Noise.make(2, Noise.clap(at: 1)), from: 0)
        XCTAssertEqual(try lua.execute("return last.level < 0, math.abs(last.time - 1) < 0.02"),
                       [.boolean(true), .boolean(true)])
        for i in 0..<100 {
            motion.send(LuaMotionSample(time: Double(i) / 50, gravity: LuaVector(0, 0, -9.81),
                                        acceleration: LuaVector(0, 0, i == 75 ? 3 : 0)))
        }
        try lua.execute("trigger.fire() trigger.fire('button')")
        XCTAssertEqual(try lua.execute("return table.concat(seen, ' ')"),
                       [.string("siri clap moved script button")])

        try lua.execute("siri:stop() siri:stop() clap:stop() moved:stop()")
        XCTAssertFalse(sensing.isListening(for: .siri))
        XCTAssertFalse(sensing.isListening)
        sensing.signal(.siri)
        XCTAssertEqual(try lua.execute("return #seen"), [.integer(5)])
    }

    func testEndingTheScriptEndsTheSignals() throws {
        let (lua, sensing) = try make()
        try lua.execute("trigger.use('siri')")
        sensing.stop()
        XCTAssertFalse(sensing.isListening)
    }

    func testSeveralFunctionsAndStopping() throws {
        let (lua, _) = try make()
        XCTAssertEqual(try lua.execute("""
            local text = ""
            local first, second
            first = trigger.on(function() text = text .. "a"; second:stop() end)
            second = trigger.on(function() text = text .. "b" end)
            trigger.on(function() text = text .. "c" end)
            trigger.fire()
            first:stop()
            first:stop()
            trigger.fire()
            return text
            """), [.string("acc")])
    }

    /// Whatever the other libraries notice can be a trigger.
    func testKnowsEveryTrigger() throws {
        let known = LuaSignal.allCases.map(\.rawValue) + LuaTouchTrigger.allCases.map(\.rawValue) + LuaMotionTrigger.allCases.map(\.rawValue)
            + SurroundingsTrigger.allCases.map(\.rawValue)
            + LuaSoundTrigger.allCases.map(\.rawValue) + ["movement", "barcode", "steps", "homekit", "text", "object",
               "face", "animal", "body", "hand", "bluetooth"]
        let (lua, _) = try make()
        let text = message(lua, "trigger.use('luck')")
        XCTAssertTrue(text.hasPrefix("main:1: there is no trigger 'luck' (use "), text)
        let list = text.dropFirst("main:1: there is no trigger 'luck' (use ".count).dropLast()
        XCTAssertEqual(list.components(separatedBy: ", ").sorted(), known.sorted())
    }

    func testErrorsNameTheLineOfTheScript() throws {
        let (lua, _) = try make(FakeMotion(), FakeMicrophone())
        for (code, expected) in [
            "trigger.on()": "trigger.on: 'on_event' is missing",
            "trigger.use()": "trigger.use: 'source' is missing",
            "trigger.use('clap', 5)": "trigger.use: takes its values by name: trigger.use({\"clap\", level = ...})",
            "trigger.use({'clap', level = 5})": "'level' must be from -120 to 0, not 5",
            "trigger.use({'siri', word = 'cheese'})": "trigger.use: unknown argument 'word' (it takes source, level, sensitivity, area, gap, text, languages, fast, name, confidence, count, side, fingers, every, activity, accessory, room, device, value and format)",
            "trigger.use({'shaken', level = 5})": "'level' does not go with \"shaken\"",
            "trigger.use('movement')": "the camera is not available here",
            "trigger.fire(true)": "trigger.fire: 'source' must be a string, not true",
            "x = trigger.on(print).stop()":
                "bad self to 'stop' (a listener expected; call it with a colon, as in listener:stop())",
        ] {
            XCTAssertEqual(message(lua, "\n" + code), "main:2: " + expected, code)
        }
        let (small, _) = try make(libraries: [.trigger])
        XCTAssertEqual(message(small, "trigger.use('clap')"), "main:1: the trigger 'clap' needs the 'sound' library")
        let bare = try LuaInterpreter()
        XCTAssertEqual(message(bare, "trigger.use('siri')"),
                       "main:1: signals from outside the script are not available here")
        XCTAssertEqual(message(bare, "trigger.on(function() error('boom') end)\ntrigger.fire()"), "main:1: boom")
    }
}
