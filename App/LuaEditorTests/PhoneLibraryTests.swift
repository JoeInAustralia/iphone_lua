import AVFoundation
import LuaRuntime
import XCTest
@testable import LuaEditor

/// The app's side of `secrets`, `app`, `speech`, `sound.beep`, `sensors.steps`
/// and `location`.
final class PhoneLibraryTests: XCTestCase {
    func testKeychain() throws {
        // The second has a group that the app is not in.
        for group in [nil, "group.not.ours"] {
            let store = LuaKeychainSecrets(service: "tests-\(UUID().uuidString)", accessGroup: group)
            XCTAssertNil(try store.secret(named: "a"))
            XCTAssertEqual(try store.scriptsBySecret(), [:])
            XCTAssertFalse(try store.removeSecret(named: "a"))
            try store.setSecret("one", named: "a", scripts: [])
            try store.setSecret("zwei ü", named: "a", scripts: ["a.lua", "ü/b.lua"])
            try store.setSecret("", named: "b", scripts: ["a.lua"])
            try store.setScripts([], ofSecret: "b")
            XCTAssertEqual(try store.secret(named: "a"), "zwei ü")
            XCTAssertEqual(try store.secret(named: "b"), "")
            XCTAssertEqual(try store.scriptsBySecret(), ["a": ["a.lua", "ü/b.lua"], "b": []])
            XCTAssertTrue(try store.removeSecret(named: "a"))
            XCTAssertTrue(try store.removeSecret(named: "b"))
            XCTAssertEqual(try store.scriptsBySecret(), [:])
        }
    }

    func testScriptsShareSecretsWithShortcuts() async throws {
        let name = "test-\(UUID().uuidString)"
        let runner = await RunController()
        await runner.run("secrets.set('\(name)', 'abc') print(app.context(), app.on_screen())")
        await runner.waitUntilFinished()
        let output = await runner.entries.map(\.text).joined()
        XCTAssertTrue(output.contains("editor\ttrue\n"), output)
        let text = try await ShortcutScriptRun.run("""
            local secret = secrets.get('\(name)')
            secrets.remove('\(name)')
            return secret .. " " .. app.context() .. " " .. tostring(app.on_screen())
            """, chunkName: "test", input: nil, script: "main.lua")
        XCTAssertEqual(text, "abc shortcut false")
    }

    func testSecretsBelongToScripts() async throws {
        let id = UUID().uuidString
        let (secret, script) = ("test-\(id)", "owner-\(id).lua")
        let store = SharedFolder.secrets
        defer {
            _ = try? store.removeSecret(named: secret)
            for name in ScriptLibrary.scripts() where name.contains(id) { try? ScriptLibrary.delete(name) }
        }
        func scripts() throws -> [String]? { try store.scriptsBySecret()[secret] }
        func read(as script: String?) async throws -> String {
            try await ShortcutScriptRun.run("return secrets.get('\(secret)')", chunkName: "test", input: nil, script: script)
        }
        try ScriptLibrary.create(script, text: "")
        _ = try await ShortcutScriptRun.run("secrets.set('\(secret)', 'abc')", chunkName: "test", input: nil, script: script)
        for other in ["other.lua", nil] {
            do {
                _ = try await read(as: other)
                XCTFail("read by \(other ?? "code")")
            } catch {
                XCTAssertTrue(error.localizedDescription.contains("belongs to another script"), error.localizedDescription)
            }
        }
        // It goes with the script to its new name, but not to a copy.
        let new = try ScriptLibrary.rename(script, to: "renamed-\(id)")
        XCTAssertEqual(try scripts(), [new])
        let text = try await read(as: new)
        XCTAssertEqual(text, "abc")
        try ScriptLibrary.duplicate(new)
        XCTAssertEqual(try scripts(), [new])
        // Text from elsewhere has to ask, as has a new script with the name.
        try ScriptLibrary.create(new, text: "-- replaced")
        XCTAssertEqual(try scripts(), [])
        try store.setScripts([new], ofSecret: secret)
        try ScriptLibrary.delete(new)
        XCTAssertEqual(try scripts(), [])
    }

    func testStepsInTheBackground() async throws {
        let text = try await ShortcutScriptRun.run("return sensors.steps(os.time() - 3600).steps > 0",
                                                   chunkName: "test", input: nil)
        XCTAssertEqual(text, "true")
    }

    /// As far as machines without a loudspeaker allow: nothing crashes, and
    /// what waits comes back.
    @MainActor
    func testBeepsHapticsAndSpeech() async throws {
        let runner = RunController()
        runner.run("""
            print("beep", pcall(sound.beep, "C5", 0.1))
            print("chord", pcall(sound.beep, 440, 0.2, {wait = false}), pcall(sound.beep, 660, 0.1))
            print("haptics", pcall(haptics.play, "heavy"), pcall(haptics.vibrate, 0.1), haptics.available())
            print("voices", #speech.voices() > 0, #speech.voices("en") > 0)
            print("speech", pcall(speech.say, "Hi", {speed = 2}))
            speech.say("This takes much longer to say than the test lasts", {wait = false})
            print("speaking", speech.speaking())
            """)
        await runner.waitUntilFinished()
        let output = runner.entries.map(\.text).joined()
        print("PHONE", output)
        XCTAssertTrue(output.contains("haptics\ttrue\ttrue\t"), output)
        XCTAssertTrue(output.contains("speaking\ttrue\n"), output)
        XCTAssertFalse(AppSpeaker.shared.isSpeaking, "the end of the script ends the speech")
    }

    func testStoppingAScriptThatSpeaks() async throws {
        let runner = await RunController()
        await runner.run("speech.say(('for ever and '):rep(200))")
        try await Task.sleep(for: .seconds(0.5))
        await runner.stop()
        await runner.waitUntilFinished()
        let isRunning = await runner.isRunning
        XCTAssertFalse(isRunning)
        XCTAssertFalse(AppSpeaker.shared.isSpeaking)
    }

    func testSpeechRates() {
        XCTAssertEqual(AppSpeaker.rate(1), AVSpeechUtteranceDefaultSpeechRate)
        XCTAssertLessThan(AppSpeaker.rate(0.5), AppSpeaker.rate(0.8))
        XCTAssertLessThan(AppSpeaker.rate(1.5), AppSpeaker.rate(3))
        XCTAssertLessThanOrEqual(AppSpeaker.rate(4), AVSpeechUtteranceMaximumSpeechRate)
    }
}
