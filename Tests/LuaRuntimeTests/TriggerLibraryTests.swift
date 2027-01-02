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
            return try outcome(lua, code)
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
        XCTAssertEqual(try lua.execute("return last.elapsed > 0"), [.boolean(true)])
        microphone.hear(Noise.make(2, Noise.clap(at: 1)), from: 0)
        XCTAssertEqual(try lua.execute("return last.level < 0, math.abs(last.elapsed - 1) < 0.02"),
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

    func testData() throws {
        let (lua, _) = try make()
        XCTAssertEqual(try lua.execute("""
            local got = {}
            trigger.on(function(event) got[#got + 1] = event end)
            local data = {name = "Alice", source = "me"}
            trigger.fire({"visitor", data = data})
            trigger.fire({data = false})
            trigger.fire("visitor")
            return got[1].source, got[1].data == data, got[1].timestamp > 1e9, got[1].elapsed >= 0,
                   got[2].source, got[2].data, got[3].data
            """), ["visitor", true, true, true, "script", false, nil])
    }

    /// Everyone has the current event before the next one.
    func testEventsFiredMeanwhileWait() throws {
        let (lua, sensing) = try make()
        try lua.execute("""
            seen = {}
            trigger.on(function(event)
              seen[#seen + 1] = "a:" .. event.source
              if event.source == "one" or event.source == "siri" then
                trigger.fire("two")
                trigger.fire("three")
                seen[#seen + 1] = "fired"
              elseif event.source == "two" then
                trigger.fire("four")
              end
            end)
            trigger.on(function(event) seen[#seen + 1] = "b:" .. event.source end)
            function take() local text = table.concat(seen, " ") seen = {} return text end
            trigger.use("siri")
            """)
        let rest = "a:two b:two a:three b:three a:four b:four"
        XCTAssertEqual(try lua.execute("trigger.fire('one') return take()"), [.string("a:one fired b:one " + rest)])
        sensing.signal(.siri)
        XCTAssertEqual(try lua.execute("return take()"), [.string("a:siri fired b:siri " + rest)])
        // One that keeps firing does not fill the stack.
        XCTAssertEqual(try lua.execute("""
            local n = 0
            trigger.on(function(event)
              if event.source == "again" and n < 100000 then n = n + 1 seen = {} trigger.fire("again") end
            end)
            trigger.fire("again")
            return n
            """), [100000])
    }

    /// Neither an error nor a yield keeps later events from getting through.
    func testAfterAnErrorEventsStartAfresh() throws {
        let (lua, _) = try make()
        XCTAssertEqual(try lua.execute("""
            local seen = {}
            trigger.on(function(event)
              seen[#seen + 1] = event.source
              if event.source == "bad" then trigger.fire("dropped") error("boom", 0) end
              if event.source == "yields" then coroutine.yield() end
            end)
            local _, first = pcall(trigger.fire, "bad")
            trigger.fire("good")
            local _, second = coroutine.resume(coroutine.create(function() trigger.fire("yields") end))
            trigger.fire("next")
            local thread = coroutine.create(function() trigger.fire("bad") end)
            coroutine.resume(thread)
            trigger.on(function(event)
              -- Ending the old one for good does not end the current one.
              if event.source == "last" then coroutine.close(thread) trigger.fire("waits") seen[#seen + 1] = "end" end
            end)
            trigger.fire("last")
            return first, second, table.concat(seen, " ")
            """), ["boom", "attempt to yield across a C-call boundary", "bad good yields next bad last end waits"])
    }

    /// Whatever the other libraries notice can be a trigger.
    func testKnowsEveryTrigger() throws {
        let known = LuaSignal.allCases.map(\.rawValue) + LuaTouchTrigger.allCases.map(\.rawValue) + LuaMotionTrigger.allCases.map(\.rawValue)
            + SurroundingsTrigger.allCases.map(\.rawValue)
            + LuaSoundTrigger.allCases.map(\.rawValue) + ["movement", "barcode", "bright", "dark", "steps", "homekit", "text", "object",
               "face", "animal", "body", "hand", "bluetooth", "whistle", "sound"]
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
            "trigger.use('movement')": "the camera is not available here [unavailable]",
            "trigger.fire(true)": "trigger.fire: 'source' must be a string, not true",
            "x = trigger.on(print).stop()":
                "bad self to 'stop' (a listener expected; call it with a colon, as in listener:stop())",
        ] {
            XCTAssertEqual(message(lua, "\n" + code), located("main:2: ", expected), code)
        }
        let (small, _) = try make(libraries: [.trigger])
        XCTAssertEqual(message(small, "trigger.use('clap')"), "main:1: the trigger 'clap' needs the 'sound' library")
        let bare = try LuaInterpreter()
        XCTAssertEqual(message(bare, "trigger.use('siri')"),
                       "signals from outside the script are not available here [unavailable]")
        XCTAssertEqual(message(bare, "trigger.on(function() error('boom') end)\ntrigger.fire()"), "main:1: boom")
    }
}
