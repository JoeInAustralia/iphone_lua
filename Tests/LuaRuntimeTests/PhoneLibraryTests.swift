import Foundation
import XCTest
@testable import LuaRuntime

/// What a script asked of the phone.
final class PhoneLog: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func note(_ line: String) { lock.withLock { lines.append(line) } }
    var all: [String] { lock.withLock { lines } }
}

private struct FakeHaptics: LuaHapticPlayer {
    let log = PhoneLog()
    var isAvailable: Bool { true }
    func play(_ haptic: LuaHaptic) async throws { log.note(haptic.rawValue) }
    func play(_ events: [LuaHapticEvent]) async throws {
        for event in events {
            log.note("\(event.time) \(event.duration.map { "\($0)" } ?? "tap") \(event.strength) \(event.sharpness)")
        }
    }
    func stop() { log.note("stop") }
}

private struct FakeSpeaker: LuaSpeaker {
    let log = PhoneLog()
    /// Speaks until stopped.
    var isEndless = false
    func voices() -> [LuaVoice] {
        [LuaVoice(id: "k", name: "Karen", language: "en-AU"),
         LuaVoice(id: "k2", name: "Karen", language: "en-AU", quality: .premium),
         LuaVoice(id: "d", name: "Daniel", language: "en-GB", quality: .enhanced),
         LuaVoice(id: "c", name: "Carmit", language: "he-IL")]
    }
    func say(_ utterance: LuaUtterance, waits: Bool) async throws {
        log.note("\(utterance.text) \(utterance.voice ?? "-") \(utterance.speed) \(utterance.pitch) \(utterance.volume) \(waits)")
        if isEndless { try await Task.sleep(nanoseconds: 20_000_000_000) }
    }
    func stop() { log.note("stop") }
    var isSpeaking: Bool { true }
}

private final class FakePedometer: LuaPedometer, @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (@Sendable (Int) -> Void)?
    private var _asked: [(Date, Date)] = []
    var isAvailable = true
    var refusal: String?

    var isOn: Bool { lock.withLock { handler != nil } }
    var asked: [(Date, Date)] { lock.withLock { _asked } }

    func steps(from start: Date, to end: Date) async throws -> LuaSteps {
        if let refusal { throw LuaServiceError(refusal, .permissionDenied) }
        lock.withLock { _asked.append((start, end)) }
        return LuaSteps(steps: 1234, distance: 900.4, floorsUp: 3)
    }
    func start(handler: @escaping @Sendable (Int) -> Void) { lock.withLock { self.handler = handler } }
    func stop() { lock.withLock { handler = nil } }
    func walk(to total: Int) { lock.withLock { handler }?(total) }
}

private final class FakeLocation: LuaLocationSource, @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (@Sendable (LuaPosition) -> Void)?
    var isAllowed = true
    /// Sent as soon as it is switched on.
    var first: [LuaPosition] = []
    var problem: String?

    var isOn: Bool { lock.withLock { handler != nil } }
    func authorize() async throws -> Bool { isAllowed }
    func start(handler: @escaping @Sendable (LuaPosition) -> Void) {
        lock.withLock { self.handler = handler }
        let first = first
        DispatchQueue.global().async { first.forEach(handler) }
    }
    func stop() { lock.withLock { handler = nil } }
    func move(_ latitude: Double, _ longitude: Double) {
        lock.withLock { handler }?(LuaPosition(latitude: latitude, longitude: longitude, accuracy: 5, speed: 1.5))
    }
    func place(at address: String) async throws -> LuaPlace? {
        address == "nowhere" ? nil : LuaPlace(latitude: -33.86, longitude: 151.21, parts: ["address": address, "city": "Sydney"])
    }
    func address(latitude: Double, longitude: Double) async throws -> LuaPlace? {
        latitude == 0 ? nil : LuaPlace(latitude: latitude, longitude: longitude, parts: ["country_code": "AU"])
    }
}

/// Answers the question for a secret.
private final class FakeInterface: LuaInterfaceHost, @unchecked Sendable {
    let log = PhoneLog()
    let answer: LuaDialogResponse
    init(_ answer: LuaDialogResponse) { self.answer = answer }
    func show(_ layers: [LuaInterfaceLayer]) {}
    func present(_ dialog: LuaDialog) async -> LuaDialogResponse {
        log.note("\(dialog.title) \(dialog.message ?? "-") \(dialog.isSecret)")
        return answer
    }
    func startTimer(id: Int, interval: TimeInterval, repeats: Bool) {}
    func cancelTimer(id: Int) {}
    func close() {}
}

private func message(_ lua: LuaInterpreter, _ code: String) -> String {
    do {
        return try outcome(lua, code)
    } catch {
        return (error as? LuaError)?.message ?? "\(error)"
    }
}

private func scripts(_ store: LuaMemorySecrets) -> [String: [String]] { store.secrets().mapValues(\.scripts) }

final class PhoneLibraryTests: XCTestCase {
    func testContext() throws {
        let code = "return app.event().source, app.is_on_screen()"
        XCTAssertEqual(try LuaInterpreter().execute(code), [.string("editor"), .boolean(true)])
        for source in LuaExecution.Source.allCases {
            let lua = try LuaInterpreter(configuration: LuaConfiguration(
                execution: LuaExecution(source, isOnScreen: false)))
            XCTAssertEqual(try lua.execute(code), [.string(source.rawValue), .boolean(false)])
        }
    }

    func testEvent() throws {
        // The fields in order, as in "action=tap source=widget".
        func event(_ execution: LuaExecution, input: String? = nil, before: String = "") throws -> LuaValue? {
            let lua = try LuaInterpreter(configuration: LuaConfiguration(shortcutInput: input, execution: execution))
            return try lua.execute("""
                \(before)
                local list = {}
                for name, value in pairs(app.event()) do list[#list + 1] = name .. "=" .. value end
                table.sort(list)
                return table.concat(list, " ")
                """).first
        }
        let date = Date(timeIntervalSince1970: 1000.5)
        XCTAssertEqual(try event(LuaExecution()), "source=editor")
        XCTAssertEqual(try event(LuaExecution(.shortcut, date: date), input: "7 \"ü\""),
                       "input=7 \"ü\" source=shortcut timestamp=1000.5")
        XCTAssertEqual(try event(LuaExecution(.refresh, isOnScreen: false)), "action=refresh source=widget")
        XCTAssertEqual(try event(LuaExecution(.tap, isOnScreen: true)), "action=tap source=widget")
        XCTAssertEqual(try event(LuaExecution(.button("add"), isOnScreen: false)), "action=button button=add source=widget")
        XCTAssertEqual(try event(LuaExecution(LuaAction(.timer, id: "eggs", button: "Show"), isOnScreen: true)),
                       "action=button button=Show id=eggs source=timer")
        // Asking does not use it up, and changing the table changes nothing.
        XCTAssertEqual(try event(LuaExecution(LuaAction(.notification, id: "tea"), isOnScreen: true),
                                 before: "app.event().source = 'me' app.event().id = nil"),
                       "action=tap id=tea source=notification")
    }

    /// Libraries whose flags do not fit in 32 bits.
    func testLibrariesCanBeLeftOut() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: [.location, .app]))
        XCTAssertEqual(try lua.execute("return type(location), type(app), type(secrets), type(speech), type(haptics)"),
                       [.string("table"), .string("table"), .string("nil"), .string("nil"), .string("nil")])
        XCTAssertTrue(LuaLibraries.bundled.contains(.location))
    }

    // MARK: Secrets

    func testSecrets() throws {
        let store = LuaMemorySecrets()
        let configuration = LuaConfiguration(secrets: LuaSecrets(script: "a.lua", store: store))
        let lua = try LuaInterpreter(configuration: configuration)
        XCTAssertEqual(try lua.execute("""
            secrets.set({"key", value = "pässword\\n"})
            secrets.set({"a", value = "1"})
            secrets.set({"a", value = "2"})
            return secrets.get("key"), secrets.get("a"), secrets.get("none"), table.concat(secrets.names(), ",")
            """), [.string("pässword\n"), .string("2"), .nil, .string("a,key")])
        // So does the next run.
        XCTAssertEqual(try LuaInterpreter(configuration: configuration)
            .execute("return secrets.remove('a'), secrets.remove('a'), secrets.get('a'), #secrets.names()"),
                       [.boolean(true), .boolean(false), .nil, .integer(1)])
        for (code, expected) in [
            "secrets.get()": "secrets.get: 'name' is missing",
            "secrets.get('')": "the name of a secret must not be empty",
            "secrets.set('a')": "secrets.set: 'value' is missing",
            "secrets.ask('b')": "there is no secret 'b' yet, and it can only be asked for on screen; run the script in the app once [unavailable]",
        ] {
            XCTAssertEqual(message(lua, "\n" + code), located("main:2: ", expected))
        }
        XCTAssertEqual(message(try LuaInterpreter(), "secrets.get('a')"), "secrets are not available here [unavailable]")
    }

    func testAskingForASecret() throws {
        let store = LuaMemorySecrets()
        func ask(_ response: LuaDialogResponse, _ code: String) throws -> ([LuaValue], [String]) {
            let interface = FakeInterface(response)
            let lua = try LuaInterpreter(configuration: LuaConfiguration(
                interface: interface, secrets: LuaSecrets(script: "a.lua", store: store)))
            return (try lua.execute(code), interface.log.all)
        }
        var (values, asked) = try ask(LuaDialogResponse(button: 1, text: "typed"), "return secrets.ask('key')")
        XCTAssertEqual(values, [.nil])
        (values, _) = try ask(LuaDialogResponse(button: 2, text: "  "), "return secrets.ask('key')")
        XCTAssertEqual(values, [.nil])
        XCTAssertEqual(scripts(store), [:])
        (values, asked) = try ask(LuaDialogResponse(button: 2, text: " abc\n"), "return secrets.ask({'key', message = 'Please'})")
        XCTAssertEqual(values, [.string("abc")])
        XCTAssertEqual(asked, ["key Please true"])
        (values, asked) = try ask(LuaDialogResponse(button: 1), "return secrets.ask('key')")
        XCTAssertEqual(values, [.string("abc")])
        XCTAssertEqual(asked, [], "asks only once")
        XCTAssertEqual(scripts(store), ["key": ["a.lua"]])
    }

    func testScriptsAskBeforeTheyUseSecretsOfOthers() throws {
        let store = LuaMemorySecrets()
        store.setSecret("abc", named: "key", info: LuaSecretInfo(scripts: ["a.lua"]))
        store.setSecret("old", named: "nobody's", info: LuaSecretInfo(scripts: []))
        func run(_ script: String, _ code: String, answer button: Int?) throws -> ([LuaValue], [String]) {
            let interface = button.map { FakeInterface(LuaDialogResponse(button: $0)) }
            let lua = try LuaInterpreter(configuration: LuaConfiguration(
                interface: interface, secrets: LuaSecrets(script: script, store: store)))
            return (try lua.execute(code, chunkName: "main"), interface?.log.all ?? [])
        }
        let refusal = LuaValue.string("you did not allow b.lua to use the secret 'key'")
        for call in ["get('key')", "ask('key')", "set({'key', value = 'mine'})", "remove('key')"] {
            let (values, asked) = try run("b.lua", """
                local function try() return secrets.\(call) end local _, e = try() local _, again = try() return e, again, #secrets.names()
                """, answer: 1)
            XCTAssertEqual(values, [refusal, refusal, .integer(0)], call)
            XCTAssertEqual(asked, ["Let b.lua use the secret “key”? It is used by a.lua. Allow this only if you trust b.lua. false"],
                           "asks once in a run")
        }
        XCTAssertEqual(try store.secret(named: "key", reason: ""), "abc")

        // Where nobody can be asked.
        var error = try run("b.lua", "return secrets.get('key')", answer: nil).0
        XCTAssertEqual(error, [.nil, .string("the secret 'key' belongs to another script; run b.lua in the app once to allow it"), "permission_denied"])
        error = try run(LuaSecrets.shortcutCode, "return secrets.get('key')", answer: nil).0
        XCTAssertEqual(error, [.nil, .string("the secret 'key' belongs to another script; to use it, save this code as a script, and run that in the app once to allow it"), "permission_denied"])

        // Allowed once, in all later runs.
        XCTAssertEqual(try run("b.lua", "return secrets.get('key')", answer: 2).0, [.string("abc")])
        XCTAssertEqual(try run("b.lua", "secrets.set({'key', value = 'new'}) return secrets.get('key'), secrets.names()[1]", answer: nil).0,
                       [.string("new"), .string("key")])
        XCTAssertEqual(scripts(store)["key"], ["a.lua", "b.lua"])
        XCTAssertEqual(try run("a.lua", "return secrets.get('key')", answer: nil).0, [.string("new")])
        // From before scripts had to ask, or of a deleted script.
        XCTAssertEqual(try run("a.lua", "return secrets.get(\"nobody's\")", answer: 2).0, [.string("old")])
        XCTAssertEqual(scripts(store)["nobody's"], ["a.lua"])
    }

    func testSecretsThatNeedConfirmation() throws {
        let log = PhoneLog()
        let store = LuaMemorySecrets { reason in
            log.note(reason)
            return !reason.hasPrefix("b.lua")
        }
        func run(_ script: String, _ code: String, onScreen: Bool = true) throws -> [LuaValue] {
            let interface = onScreen ? FakeInterface(LuaDialogResponse(button: 2, text: "typed")) : nil
            return try LuaInterpreter(configuration: LuaConfiguration(
                interface: interface, secrets: LuaSecrets(script: script, store: store))).execute(code, chunkName: "main")
        }
        // Typing or setting it is no use; every other touch is.
        XCTAssertEqual(try run("a.lua", """
            secrets.set({"set", value = "1", confirm = true})
            return secrets.ask({"asked", confirm = true}), secrets.names()[2]
            """), [.string("typed"), .string("set")])
        XCTAssertEqual(log.all, [])
        XCTAssertEqual(try run("a.lua", """
            local both = secrets.get("set") .. secrets.ask("set")
            secrets.set({"set", value = "2"})
            return both, secrets.get("set"), secrets.remove("set")
            """), [.string("11"), .string("2"), .boolean(true)])
        XCTAssertEqual(log.all, Array(repeating: "a.lua wants to use the secret “set”.", count: 5))

        // One that is there already gets the protection too, and keeps it.
        XCTAssertEqual(try run("a.lua", "secrets.set({'old', value = 'x'}) secrets.ask({'old', confirm = true}) secrets.ask('old')"), [])
        XCTAssertEqual(store.secrets()["old"], LuaSecretInfo(scripts: ["a.lua"], needsConfirmation: true))
        XCTAssertEqual(log.all.count, 6)

        XCTAssertEqual(try run("b.lua", "return secrets.get('old')"),
                       [.nil, .string("you did not confirm the use of the secret 'old'"), "permission_denied"])
        XCTAssertEqual(try run("a.lua", "return secrets.remove('old')", onScreen: false),
                       [.nil, .string("the secret 'old' needs your confirmation, which works only on screen"), "unavailable"])
        XCTAssertNotNil(store.secrets()["old"])
        XCTAssertThrowsError(try run("a.lua", "secrets.set({'a', value = 'b', confrim = true})"))
    }

    func testSecretsFollowScripts() throws {
        let store = LuaMemorySecrets()
        store.setSecret("1", named: "x", info: LuaSecretInfo(scripts: ["a.lua", "b.lua"]))
        store.setSecret("2", named: "y", info: LuaSecretInfo(scripts: ["c.lua"]))
        // c.lua was deleted in the Files app, say, so a.lua can take its name.
        store.scriptsMoved([("a.lua", "c.lua")])
        XCTAssertEqual(scripts(store), ["x": ["c.lua", "b.lua"], "y": []])
        store.scriptsMoved([("c.lua", "b.lua"), ("b.lua", "c.lua")])
        XCTAssertEqual(scripts(store), ["x": ["b.lua", "c.lua"], "y": []])
        store.forget(scripts: ["b.lua"])
        XCTAssertEqual(scripts(store), ["x": ["c.lua"], "y": []])
        XCTAssertEqual(try store.secret(named: "y", reason: ""), "2")
    }

    // MARK: Haptics

    func testHaptics() throws {
        let player = FakeHaptics()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(haptics: player))
        try lua.execute("""
            assert(haptics.is_available())
            haptics.play()
            haptics.play("heavy")
            haptics.vibrate()
            haptics.vibrate({seconds = 2, strength = 0.5, sharpness = 0})
            haptics.pattern({events = {{}, {at = 0.5, seconds = 1, strength = 0.25}}})
            haptics.stop()
            """)
        XCTAssertEqual(player.log.all, ["success", "heavy", "0.0 0.4 1.0 0.5", "0.0 2.0 0.5 0.0", "0.0 tap 1.0 0.5",
                                        "0.5 1.0 0.25 0.5", "stop"])
        for name in LuaHaptic.allCases { try lua.execute("haptics.play('\(name.rawValue)')") }
        for (code, expected) in [
            "haptics.play('boom')": "there is no haptic 'boom' (use success, warning, error, selection, light, medium, heavy, soft, rigid)",
            "haptics.vibrate({seconds = 60})": "'seconds' must be from 0.01 to 30, not 60",
            "haptics.vibrate({seconds = 1, loud = 1})": "haptics.vibrate: unknown argument 'loud' (it takes seconds, strength and sharpness)",
            "haptics.pattern({events = {}})": "haptics.pattern needs a list of taps, as in haptics.pattern({events = {{at = 0}, {at = 0.2}}})",
            "haptics.pattern({events = {{at = -1}}})": "'at' must be from 0 to 30, not -1",
        ] {
            XCTAssertEqual(message(lua, "\n" + code), located("main:2: ", expected))
        }
        XCTAssertEqual(message(try LuaInterpreter(), "haptics.play()"), "haptics are not available here [unavailable]")
    }

    // MARK: Speech

    func testSpeech() throws {
        let speaker = FakeSpeaker()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(speech: speaker))
        try lua.execute("""
            speech.say("hi")
            speech.say("  ")
            speech.say({"a", language = "en-au"})
            speech.say({"b", language = "en"})
            speech.say({"c", language = "he", speed = 2, pitch = 0.5, volume = 0.25, wait = false})
            speech.say({"d", voice = "daniel"})
            speech.say({"e", voice = "k"})
            assert(speech.is_speaking())
            speech.stop()
            """)
        XCTAssertEqual(speaker.log.all, ["hi - 1.0 1.0 1.0 true", "a k2 1.0 1.0 1.0 true", "b k2 1.0 1.0 1.0 true",
                                         "c c 2.0 0.5 0.25 false", "d d 1.0 1.0 1.0 true", "e k 1.0 1.0 1.0 true", "stop"])
        XCTAssertEqual(try lua.execute("""
            local v = speech.voices({language = "en"})
            return #speech.voices(), #v, v[1].name, v[2].quality, v[3].language
            """), [.integer(4), .integer(3), .string("Karen"), .string("premium"), .string("en-GB")])
        for (code, expected) in [
            "speech.say()": "speech.say: 'text' is missing",
            "speech.say({'a', language = 'e'})": "there is no voice for the language 'e' (see speech.voices) [not_found]",
            "speech.say({'a', voice = 'Karen', language = 'he'})": "there is no voice 'Karen' for 'he' (see speech.voices) [not_found]",
            "speech.say({'a', speed = 9})": "'speed' must be from 0.25 to 4, not 9",
        ] {
            XCTAssertEqual(message(lua, "\n" + code), located("main:2: ", expected))
        }
    }

    func testStoppingTheScriptEndsTheWait() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(timeLimit: 0.3, speech: FakeSpeaker(isEndless: true)))
        let start = Date()
        XCTAssertNotEqual(message(lua, "speech.say('for ever')"), "no error")
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    // MARK: Beeps

    func testNotes() {
        func check(_ note: String, _ expected: Double?, line: UInt = #line) {
            let found = LuaTone.frequency(ofNote: note)
            guard let expected else { return XCTAssertNil(found, note, line: line) }
            XCTAssertEqual(found ?? 0, expected, accuracy: 0.01, note, line: line)
        }
        check("A4", 440)
        check("a", 440)
        check("C4", 261.63)
        check("C5", 523.25)
        check("F#4", 369.99)
        check("Gb4", 369.99)
        check("bb3", 233.08)
        check("B", 493.88)
        check("Cb4", 246.94)
        check("C0", 16.35)
        for wrong in ["", "H4", "C10", "C-1", "4", "C##", "do", "C4x"] { check(wrong, nil) }
    }

    func testTones() {
        for timbre in LuaTone.Timbre.allCases {
            let samples = LuaTone(frequency: 441, duration: 0.5, timbre: timbre, volume: 0.6).samples()
            XCTAssertEqual(samples.count, 22_050)
            // No click at either end.
            XCTAssertLessThan(abs(samples[0]) + abs(samples[21_849 + 200]), 0.01, "\(timbre)")
            let peak = samples.map(abs).max()!
            XCTAssertEqual(peak, [.square, .sawtooth].contains(timbre) ? 0.3 : 0.6, accuracy: 0.001, "\(timbre)")
            // Counts the waves in the middle.
            let middle = samples[8000..<12_410]
            let rises = zip(middle, middle.dropFirst()).filter { $0 <= 0 && $1 > 0 }.count
            XCTAssertEqual(Double(rises), 44.1, accuracy: 1.5, "\(timbre)")
        }
        // Very short, very high and silent ones work too.
        XCTAssertEqual(LuaTone(duration: 0.01).samples().count, 441)
        XCTAssertTrue(LuaTone(frequency: 20_000, duration: 0.1, timbre: .square).samples().allSatisfy { abs($0) <= 1 })
        XCTAssertEqual(LuaTone(volume: 0).samples().map(abs).max(), 0)

        let wav = LuaTone(duration: 0.1).wav()
        XCTAssertEqual(wav.count, 44 + 4410 * 2)
        XCTAssertEqual(String(decoding: wav[0..<4] + wav[8..<16], as: UTF8.self), "RIFFWAVEfmt ")
    }

    func testBeep() throws {
        let microphone = FakeMicrophone()
        microphone.isAllowed = false  // it is not needed
        let lua = try LuaInterpreter(configuration: LuaConfiguration(
            sensing: LuaSensing(motion: nil, microphone: microphone)))
        try lua.execute("""
            sound.beep()
            sound.beep({"C5", seconds = 0.1})
            sound.beep({300, seconds = 1, tone = "square", volume = 0.5, wait = false})
            """)
        XCTAssertEqual(microphone.log, ["sound \(44 + 11_025 * 2) true", "sound \(44 + 4410 * 2) true",
                                        "sound \(44 + 44_100 * 2) false"])
        for tone in LuaTone.Timbre.allCases { try lua.execute("sound.beep({tone = '\(tone.rawValue)'})") }
        for (code, expected) in [
            "sound.beep('H')": "there is no note 'H' (use a letter from A to G, # or b if need be, and an octave from 0 to 9, as in \"C5\" or \"F#4\")",
            "sound.beep(5)": "'pitch' must be from 20 to 20000, not 5",
            "sound.beep({440, seconds = 100})": "'seconds' must be from 0.01 to 30, not 100",
            "sound.beep({440, seconds = 1, tone = 'x'})": "there is no tone 'x' (use soft, pure, triangle, square, sawtooth)",
        ] {
            XCTAssertEqual(message(lua, "\n" + code), located("main:2: ", expected))
        }
    }

    // MARK: Steps

    private func make(_ pedometer: FakePedometer? = nil, _ location: FakeLocation? = nil,
                      isOnScreen: Bool = true) throws -> (LuaInterpreter, LuaSensing) {
        let sensing = LuaSensing(motion: nil, microphone: nil, pedometer: pedometer, location: location, started: 0)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(timeLimit: 20, sensing: sensing))
        if isOnScreen { sensing.onEvent = { event in try? lua.send(event) } }
        return (lua, sensing)
    }

    func testCountingSteps() throws {
        let pedometer = FakePedometer()
        // Scripts out of sight can do this too.
        let (lua, _) = try make(pedometer, isOnScreen: false)
        XCTAssertEqual(try lua.execute("""
            local today = sensors.steps()
            sensors.steps({from = 1000, to = 2000})
            sensors.steps({from = 1000})
            return today.steps, today.distance, today.floors_up, today.floors_down
            """), [.integer(1234), .integer(900), .integer(3), .nil])
        let asked = pedometer.asked
        XCTAssertEqual(asked[0].0, Calendar.current.startOfDay(for: asked[0].1))
        XCTAssertEqual(asked[0].1.timeIntervalSinceNow, 0, accuracy: 10)
        XCTAssertEqual(asked[1].0.timeIntervalSince1970, 1000)
        XCTAssertEqual(asked[1].1.timeIntervalSince1970, 2000)
        XCTAssertEqual(asked[2].1.timeIntervalSinceNow, 0, accuracy: 10)
        XCTAssertEqual(message(lua, "sensors.steps({from = 2, to = 1})"), "main:1: 'from' must be an earlier time than 'to'")
        XCTAssertEqual(message(lua, "sensors.on({'steps', on_event = print})"), "the trigger 'steps' only works in a script on screen [unavailable]")
        XCTAssertEqual(message(lua, "sensors.read('tilt')"), "the sensors are not available here [unavailable]")
        XCTAssertEqual(message(lua, "trigger.use('siri')"), "signals from outside the script are not available here [unavailable]")
        pedometer.refusal = "not allowed"
        XCTAssertEqual(message(lua, "sensors.steps()"), "not allowed [permission_denied]")
        pedometer.isAvailable = false
        XCTAssertEqual(message(lua, "sensors.steps()"), "this device cannot count steps [unsupported]")
        XCTAssertEqual(message(try LuaInterpreter(), "sensors.steps()"), "the sensors are not available here [unavailable]")
    }

    func testStepsAsATrigger() throws {
        let pedometer = FakePedometer()
        let (lua, sensing) = try make(pedometer)
        try lua.execute("""
            seen = {}
            local function note(name) return function(e) seen[#seen + 1] = name .. e.steps end end
            each = sensors.on({"steps", on_event = note("e")})
            tens = sensors.on({"steps", on_event = note("t"), every = 10})
            """)
        XCTAssertTrue(sensing.isListening)
        func seen() throws -> LuaValue? {
            try lua.execute("table.sort(seen) local s = table.concat(seen, ' ') seen = {} return s").first
        }
        pedometer.walk(to: 4)
        XCTAssertEqual(try seen(), .string("e4"))
        pedometer.walk(to: 4)
        XCTAssertEqual(try seen(), .string(""))
        pedometer.walk(to: 12)
        XCTAssertEqual(try seen(), .string("e12 t12"))
        // Counts from when it began to listen.
        try lua.execute("""
            each:stop()
            trigger.on(function(e) seen[#seen + 1] = e.source .. e.steps end)
            trigger.use({"steps", every = 5})
            """)
        pedometer.walk(to: 16)
        XCTAssertEqual(try seen(), .string(""))
        pedometer.walk(to: 18)
        XCTAssertEqual(try seen(), .string("steps6"))
        XCTAssertTrue(pedometer.isOn)
        sensing.stop()
        XCTAssertFalse(pedometer.isOn)
        XCTAssertFalse(sensing.isListening)
        XCTAssertEqual(message(lua, "sensors.on({'steps', on_event = print, every = 0})"), "main:1: 'every' must be from 1 to 1000000, not 0")
        XCTAssertEqual(message(lua, "sensors.on({'shaken', on_event = print, every = 2})"), "main:1: 'every' does not go with \"shaken\"")
    }

    func testWaitingForSteps() throws {
        let pedometer = FakePedometer()
        let (lua, sensing) = try make(pedometer)
        XCTAssertEqual(try lua.execute("return sensors.wait_for({'steps', timeout = 0.1})"), [.nil])
        XCTAssertFalse(pedometer.isOn)
        DispatchQueue.global().async {
            while !pedometer.isOn { usleep(2000) }
            pedometer.walk(to: 7)
            pedometer.walk(to: 25)
        }
        XCTAssertEqual(try lua.execute("return sensors.wait_for({'steps', timeout = 10, every = 20}).steps"), [.integer(25)])
        XCTAssertFalse(pedometer.isOn)
        XCTAssertFalse(sensing.isListening)
    }

    // MARK: Location

    func testCurrentLocation() throws {
        let source = FakeLocation()
        let (lua, _) = try make(nil, source, isOnScreen: false)
        source.first = [LuaPosition(latitude: 1, longitude: 1, accuracy: 5, date: Date(timeIntervalSinceNow: -600)),
                        LuaPosition(latitude: 2, longitude: 2, accuracy: 900),
                        LuaPosition(latitude: -33.8, longitude: 151.2, accuracy: 10, altitude: 58)]
        XCTAssertEqual(try lua.execute("""
            local here = location.current()
            return here.latitude, here.longitude, here.accuracy, here.altitude, here.speed, math.abs(here.timestamp - os.time()) < 5
            """), [.number(-33.8), .number(151.2), .integer(10), .integer(58), .nil, .boolean(true)])
        XCTAssertFalse(source.isOn)

        // A rough one is better than none.
        source.first = [LuaPosition(latitude: 2, longitude: 2, accuracy: 900), LuaPosition(latitude: 3, longitude: 3, accuracy: 950)]
        XCTAssertEqual(try lua.execute("return location.current({timeout = 1}).latitude"), [.integer(2)])
        source.first = []
        XCTAssertEqual(message(lua, "location.current({timeout = 1})"), "the location could not be found within 1 seconds [timeout]")
        source.problem = "because"
        XCTAssertEqual(message(lua, "location.current({timeout = 1})"), "because [unavailable]")
        XCTAssertEqual(message(lua, "location.watch(print)"),
                       "location.watch only works in a script on screen; use location.current here [unavailable]")
        source.isAllowed = false
        XCTAssertEqual(try lua.execute("return location.authorize()"), [.boolean(false)])
        XCTAssertTrue(message(lua, "location.current()").hasPrefix("this app may not know the location; allow it in Settings"))
        XCTAssertEqual(message(try LuaInterpreter(), "location.current()"), "the location is not available here [unavailable]")
    }

    func testWatchingTheLocation() throws {
        let source = FakeLocation()
        let (lua, sensing) = try make(nil, source)
        try lua.execute("""
            all, far = 0, 0
            a = location.watch(function(p) all = all + 1; speed = p.speed end)
            b = location.watch({function(p) far = far + 1 end, meters = 100})
            """)
        XCTAssertTrue(sensing.isListening)
        source.move(10, 20)
        source.move(10.0005, 20)  // 55 m
        source.move(10.001, 20)   // 111 m
        XCTAssertEqual(try lua.execute("return all, far, speed"), [.integer(3), .integer(2), .number(1.5)])
        try lua.execute("a:stop()")
        XCTAssertTrue(source.isOn)
        try lua.execute("b:stop()")
        XCTAssertFalse(source.isOn)
        XCTAssertFalse(sensing.isListening)
    }

    func testAddresses() throws {
        let source = FakeLocation()
        source.first = [LuaPosition(latitude: 5, longitude: 6, accuracy: 5)]
        let (lua, _) = try make(nil, source)
        XCTAssertEqual(try lua.execute("""
            local place = location.find("12 King St")
            local here = location.address()
            return place.city, place.address, place.latitude, location.find("nowhere"), location.find(" "),
              here.latitude, here.country_code, location.address({position = {latitude = 0, longitude = 0}})
            """), [.string("Sydney"), .string("12 King St"), .number(-33.86), .nil, .nil, .integer(5), .string("AU"), .nil])
    }

    /// Against known results for the WGS 84 ellipsoid.
    func testDistancesAndDirections() throws {
        // Flinders Peak to Buninyong, a published example.
        let flinders = LuaCoordinate(latitude: -(37 + 57 / 60.0 + 3.72030 / 3600), longitude: 144 + 25 / 60.0 + 29.52440 / 3600)
        let buninyong = LuaCoordinate(latitude: -(37 + 39 / 60.0 + 10.15610 / 3600), longitude: 143 + 55 / 60.0 + 35.38390 / 3600)
        let path = flinders.path(to: buninyong)
        XCTAssertEqual(path.distance, 54_972.271, accuracy: 0.01)
        XCTAssertEqual(path.bearing, 306 + 52 / 60.0 + 5.37 / 3600, accuracy: 0.0001)
        let end = flinders.destination(bearing: path.bearing, distance: path.distance)
        XCTAssertEqual(end.latitude, buninyong.latitude, accuracy: 1e-8)
        XCTAssertEqual(end.longitude, buninyong.longitude, accuracy: 1e-8)

        // A degree along the equator, across the date line, and to a pole.
        let line = LuaCoordinate(latitude: 0, longitude: 179.5)
        XCTAssertEqual(line.path(to: LuaCoordinate(latitude: 0, longitude: -179.5)).distance, 111_319.491, accuracy: 0.01)
        XCTAssertEqual(line.path(to: LuaCoordinate(latitude: 0, longitude: -179.5)).bearing, 90, accuracy: 1e-6)
        XCTAssertEqual(line.destination(bearing: 90, distance: 111_319.491).longitude, -179.5, accuracy: 1e-6)
        XCTAssertEqual(line.path(to: LuaCoordinate(latitude: 90, longitude: 0)).distance, 10_001_965.729, accuracy: 0.01)
        XCTAssertEqual(line.path(to: line).distance, 0)
        // Opposite each other, only roughly.
        XCTAssertEqual(line.path(to: LuaCoordinate(latitude: 0.1, longitude: 0)).distance, 20_000_000, accuracy: 50_000)

        let lua = try LuaInterpreter()
        for (code, expected) in [
            "location.distance({from = {}, to = {}})": "location.distance: 'from' must be a table with a latitude (-90 to 90) and a longitude (-180 to 180), not a table",
            "location.bearing({latitude = 1, longitude = 1})": "location.bearing: unknown argument 'latitude' (it takes from and to)",
            "location.address({position = {latitude = 91, longitude = 1}})": "location.address: 'position' must be a table with a latitude (-90 to 90) and a longitude (-180 to 180), not a table",
        ] {
            XCTAssertEqual(message(lua, "\n" + code), located("main:2: ", expected))
        }
    }

    // MARK: Example

    /// Finds the treasure of Examples/treasure-hunt.lua.
    func testTreasureHunt() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/treasure-hunt.lua")
        let source = FakeLocation(), speaker = FakeSpeaker(), player = FakeHaptics(), microphone = FakeMicrophone()
        source.first = [LuaPosition(latitude: -33.8, longitude: 151.2, accuracy: 5)]
        let sensing = LuaSensing(motion: nil, microphone: microphone, pedometer: FakePedometer(), location: source)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(
            timeLimit: 20, interface: FakeInterface(LuaDialogResponse(button: 1)), sensing: sensing,
            haptics: player, speech: speaker))
        sensing.onEvent = { event in try? lua.send(event) }
        // The script keeps the treasure to itself, so this listens in.
        try lua.execute("""
            local distance = location.distance
            function location.distance(call) treasure = call.to return distance(call) end
            """)
        try lua.execute(try String(contentsOf: url, encoding: .utf8), chunkName: "treasure-hunt.lua")
        XCTAssertTrue(sensing.isListening)
        guard case .number(let latitude)? = try lua.execute("return treasure.latitude").first,
              case .number(let longitude)? = try lua.execute("return treasure.longitude").first else {
            return XCTFail("no treasure")
        }
        source.move((latitude - 33.8) / 2, (longitude + 151.2) / 2)
        XCTAssertEqual(player.log.all, ["light"])
        source.move(latitude, longitude)
        XCTAssertFalse(sensing.isListening)
        XCTAssertEqual(speaker.log.all.count, 2)
        XCTAssertTrue(speaker.log.all[1].hasPrefix("You found it, in 0 steps!"))
        XCTAssertEqual(microphone.log.count, 4)
    }
}
