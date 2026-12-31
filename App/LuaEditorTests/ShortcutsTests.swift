import XCTest
@testable import LuaEditor
import LuaRuntime

/// The Shortcuts actions' script runs, the script list and the x-callback
/// URLs of `shortcuts.run`.
final class ShortcutsTests: XCTestCase {
    func testReturnsTextAndJSON() async throws {
        let text = try await ShortcutScriptRun.run("return 'hello'", chunkName: "code", input: nil)
        XCTAssertEqual(text, "hello")
        let number = try await ShortcutScriptRun.run("return 6 * 7", chunkName: "code", input: nil)
        XCTAssertEqual(number, "42")
        let table = try await ShortcutScriptRun.run("return {weekday = 'Friday', shabbat = true}",
                                                    chunkName: "code", input: nil)
        let decoded = try JSONSerialization.jsonObject(with: Data(table.utf8)) as? [String: Any]
        XCTAssertEqual(decoded?["weekday"] as? String, "Friday")
        XCTAssertEqual(decoded?["shabbat"] as? Bool, true)
    }

    func testGivesPrintedTextWhenNothingIsReturned() async throws {
        let text = try await ShortcutScriptRun.run("print('one') print('two')", chunkName: "code", input: nil)
        XCTAssertEqual(text, "one\ntwo")
    }

    func testInput() async throws {
        let input = #"{"latitude": 31.78, "longitude": 35.22}"#
        let text = try await ShortcutScriptRun.run("""
            local place = shortcuts.input_json()
            return place.latitude + place.longitude
            """, chunkName: "code", input: input)
        XCTAssertEqual(text, "67.0")
        let plain = try await ShortcutScriptRun.run("return shortcuts.input():upper()", chunkName: "code", input: "abc")
        XCTAssertEqual(plain, "ABC")
    }

    func testErrorsName() async {
        do {
            _ = try await ShortcutScriptRun.run("local x = 1\nerror('boom')", chunkName: "sunset.lua", input: nil)
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "sunset.lua:2: boom")
        }
    }

    func testTimeLimit() async throws {
        do {
            _ = try await ShortcutScriptRun.run("while true do end", chunkName: "loop.lua", input: nil, timeLimit: 0.2)
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.hasPrefix("loop.lua did not finish within"),
                          error.localizedDescription)
        }
    }

    func testValues() async throws {
        let key = "ShortcutsTests-\(UUID().uuidString)"
        let set = SetLuaValueIntent()
        set.key = key
        set.value = "Jerusalem"
        _ = try await set.perform()
        let read = try await ShortcutScriptRun.run("return storage.get({shortcuts.input(), scope = 'shared'})", chunkName: "code", input: key)
        XCTAssertEqual(read, "Jerusalem")
        set.value = nil
        _ = try await set.perform()
        let removed = try await ShortcutScriptRun.run("return storage.get({shortcuts.input(), scope = 'shared'})", chunkName: "code", input: key)
        XCTAssertEqual(removed, "")
    }

    /// With a script, the actions reach its own values.
    func testValuesOfAScript() async throws {
        let id = UUID().uuidString
        let name = "ShortcutsTests-\(id).lua"
        try ScriptLibrary.create(name, text: "return storage.get('\(id)')")
        defer { try? ScriptLibrary.delete(name) }
        let set = SetLuaValueIntent()
        set.key = id
        set.value = "mine"
        set.script = LuaScriptEntity(id: name)
        _ = try await set.perform()
        let read = try await ShortcutScriptRun.run(ScriptLibrary.source(of: name), chunkName: name, input: nil, script: name)
        XCTAssertEqual(read, "mine")
        let get = GetLuaValueIntent()
        get.key = id
        let shared = try await get.perform().value
        XCTAssertEqual(shared, "")
        get.script = LuaScriptEntity(id: name)
        let own = try await get.perform().value
        XCTAssertEqual(own, "mine")
        let code = try await ShortcutScriptRun.run("return storage.get('\(id)')", chunkName: "code", input: nil)
        XCTAssertEqual(code, "", "Run Lua Code has values of its own")
    }

    func testScriptLibrary() throws {
        let folder = "ShortcutsTests-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(at: ScriptLibrary.directory.appending(path: folder)) }
        let name = try ScriptLibrary.newName(" \(folder)/sunset ")
        XCTAssertEqual(name, "\(folder)/sunset.lua")
        try ScriptLibrary.create(name, text: "return 1")
        XCTAssertTrue(ScriptLibrary.scripts().contains(name))
        XCTAssertEqual(try ScriptLibrary.source(of: name), "return 1")
        XCTAssertThrowsError(try ScriptLibrary.newName(name))
        XCTAssertThrowsError(try ScriptLibrary.newName("../outside"))
        XCTAssertNil(ScriptLibrary.url(for: "a/../../b.lua"))
        try ScriptLibrary.delete(name)
        XCTAssertFalse(ScriptLibrary.exists(name))
    }

    func testSpokenNames() {
        XCTAssertEqual(ScriptLibrary.spokenNames("games/dont-wake_the-dragon.lua"),
                       ["don't wake the dragon", "dont wake the dragon"])
        XCTAssertEqual(ScriptLibrary.spokenNames("main copy 2.lua"), ["main copy 2"])
        XCTAssertEqual(ScriptLibrary.spokenNames("-.lua"), ["-"])
    }

    /// Siri learns the names from the keys, not from what they expand to.
    func testSiriGetsTheNamesThemselves() {
        let shown = LuaScriptEntity(id: "games/dont-wake.lua").displayRepresentation
        XCTAssertEqual(shown.title.key, "don't wake")
        XCTAssertEqual(shown.synonyms.map(\.key), ["dont wake"])
        XCTAssertEqual(shown.subtitle?.key, "games/dont-wake.lua")
    }

    @MainActor
    func testOpenActionRefusesAMissingScript() async {
        let open = OpenLuaScriptIntent()
        open.script = LuaScriptEntity(id: "missing-\(UUID().uuidString).lua")
        do {
            _ = try await open.perform()
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.hasPrefix("There is no script named missing-"),
                          error.localizedDescription)
        }
        XCTAssertNil(ScriptRequests.shared.pending)
    }

    /// The tests run inside the app, whose screen picks the request up.
    @MainActor
    func testOpenActionRunsTheScriptOnScreen() async throws {
        let id = UUID().uuidString
        let name = "ShortcutsTests-\(id).lua"
        try ScriptLibrary.create(name, text: "storage.set({'\(id)', scope = 'shared', value = app.event().input .. ' ' .. app.event().source .. ' ' .. tostring(app.is_on_screen())})")
        defer { try? ScriptLibrary.delete(name) }
        let open = OpenLuaScriptIntent()
        open.script = LuaScriptEntity(id: name)
        open.input = "from Siri"
        _ = try await open.perform()
        var stored = ""
        for _ in 0..<100 where stored.isEmpty {
            try await Task.sleep(for: .seconds(0.2))
            stored = try await ShortcutScriptRun.run("return storage.get({'\(id)', scope = 'shared'})", chunkName: "code", input: nil)
        }
        XCTAssertEqual(stored, "from Siri shortcut true")
        XCTAssertNil(ScriptRequests.shared.pending)
        _ = try await ShortcutScriptRun.run("storage.remove({'\(id)', scope = 'shared'})", chunkName: "code", input: nil)
    }

    /// "Open" shows a script without running it; "run" without a name then
    /// runs that one.
    @MainActor
    func testOpenThenRunTheOpenScript() async throws {
        let id = UUID().uuidString
        let name = "ShortcutsTests-\(id).lua"
        try ScriptLibrary.create(name, text: "storage.set({'\(id)', scope = 'shared', value = 'ran'})")
        defer { try? ScriptLibrary.delete(name) }
        func stored() async throws -> String {
            try await ShortcutScriptRun.run("return storage.get({'\(id)', scope = 'shared'})", chunkName: "code", input: nil)
        }
        let show = ShowLuaScriptIntent()
        show.script = LuaScriptEntity(id: name)
        _ = try await show.perform()
        for _ in 0..<100 where ScriptRequests.shared.openScript != name {
            try await Task.sleep(for: .seconds(0.2))
        }
        XCTAssertEqual(ScriptRequests.shared.openScript, name)
        try await Task.sleep(for: .seconds(2))
        let before = try await stored()
        XCTAssertEqual(before, "", "opening ran the script")

        _ = try await RunShownLuaScriptIntent().perform()
        var after = ""
        for _ in 0..<100 where after.isEmpty {
            try await Task.sleep(for: .seconds(0.2))
            after = try await stored()
        }
        XCTAssertEqual(after, "ran")
        _ = try await ShortcutScriptRun.run("storage.remove({'\(id)', scope = 'shared'})", chunkName: "code", input: nil)
    }

    /// The tests run inside the app, whose screen passes the signal on.
    @MainActor
    func testTriggerActionSignalsTheRunningScript() async throws {
        let id = UUID().uuidString
        let name = "ShortcutsTests-\(id).lua"
        try ScriptLibrary.create(name, text: """
            trigger.on(function(event) storage.set({'\(id)', scope = 'shared', value = event.source}) end)
            trigger.use("siri")
            """)
        defer { try? ScriptLibrary.delete(name) }
        let run = OpenLuaScriptIntent()
        run.script = LuaScriptEntity(id: name)
        _ = try await run.perform()
        func isWaiting() -> Bool {
            ScriptRequests.shared.openScript == name
                && ScriptRequests.shared.runner?.isListening(for: .siri) == true
        }
        for _ in 0..<100 where !isWaiting() { try await Task.sleep(for: .seconds(0.2)) }
        XCTAssertTrue(isWaiting())
        // The script's last line has run by then.
        try await Task.sleep(for: .seconds(0.5))

        _ = try await TriggerLuaScriptIntent().perform()
        var source = ""
        for _ in 0..<100 where source.isEmpty {
            try await Task.sleep(for: .seconds(0.2))
            source = try await ShortcutScriptRun.run("return storage.get({'\(id)', scope = 'shared'})", chunkName: "code", input: nil)
        }
        XCTAssertEqual(source, "siri")
        _ = try await ShortcutScriptRun.run("storage.remove({'\(id)', scope = 'shared'})", chunkName: "code", input: nil)

        ScriptRequests.shared.runner?.stop()
        do {
            _ = try await TriggerLuaScriptIntent().perform()
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "No running script is waiting for a trigger from Siri.")
        }
        XCTAssertNil(ScriptRequests.shared.signal)
    }

    /// Siri takes each kind of English for a language of its own.
    func testEveryLanguageHasThePhrases() throws {
        func phrases(_ language: String) throws -> [String: String] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: "AppShortcuts", withExtension: "strings",
                                                    subdirectory: nil, localization: language), language)
            return try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], language)
        }
        let english = try phrases("en")
        XCTAssertEqual(english.count, 13)
        for language in ["en-AU", "en-CA", "en-GB", "en-IE", "en-IN", "en-NZ", "en-SG", "en-ZA"] {
            XCTAssertEqual(try phrases(language), english, language)
        }
    }

    @MainActor
    func testInputIsForOneRun() async throws {
        let script = OpenScript("ShortcutsTests-input.lua", text: "print(shortcuts.input())")
        defer { try? ScriptLibrary.delete(script.name) }
        script.run(input: "once")
        await script.runner.waitUntilFinished()
        script.run()
        await script.runner.waitUntilFinished()
        XCTAssertEqual(script.runner.entries.filter { $0.kind == .output }.map(\.text), ["once\n", "nil\n"])
    }

    func testRunURL() throws {
        let url = ShortcutLauncher.runURL(name: "Get Weather & Time", input: "a=b&c", id: "ID")
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.scheme, "shortcuts")
        XCTAssertEqual(components.host, "x-callback-url")
        XCTAssertEqual(components.path, "/run-shortcut")
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(items["name"], "Get Weather & Time")
        XCTAssertEqual(items["input"], "text")
        XCTAssertEqual(items["text"], "a=b&c")
        XCTAssertEqual(items["x-success"], "luaeditor://x-callback/success/ID")
        XCTAssertEqual(items["x-error"], "luaeditor://x-callback/error/ID")
        let noInput = ShortcutLauncher.runURL(name: "N", input: nil, id: "ID")
        XCTAssertFalse(noInput.absoluteString.contains("input="))
    }

    @MainActor
    func testHandlesOnlyItsCallbacks() {
        XCTAssertFalse(ShortcutLauncher.shared.handle(URL(string: "https://example.com/x-callback/success/ID")!))
        XCTAssertTrue(ShortcutLauncher.shared.handle(URL(string: "luaeditor://x-callback/success/unknown?result=1")!))
    }
}
