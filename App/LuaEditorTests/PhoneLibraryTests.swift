import AVFoundation
import LocalAuthentication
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
            XCTAssertNil(try store.secret(named: "a", reason: ""))
            XCTAssertEqual(try store.secrets().mapValues(\.scripts), [:])
            XCTAssertFalse(try store.removeSecret(named: "a"))
            try store.setSecret("one", named: "a", info: LuaSecretInfo(scripts: []))
            try store.setSecret("zwei ü", named: "a", info: LuaSecretInfo(scripts: ["a.lua", "ü/b.lua"]))
            try store.setSecret("", named: "b", info: LuaSecretInfo(scripts: ["a.lua"]))
            try store.setScripts([], ofSecret: "b")
            XCTAssertEqual(try store.secret(named: "a", reason: ""), "zwei ü")
            XCTAssertEqual(try store.secret(named: "b", reason: ""), "")
            XCTAssertEqual(try store.secrets().mapValues(\.scripts), ["a": ["a.lua", "ü/b.lua"], "b": []])
            XCTAssertTrue(try store.removeSecret(named: "a"))
            XCTAssertTrue(try store.removeSecret(named: "b"))
            XCTAssertEqual(try store.secrets().mapValues(\.scripts), [:])
        }
    }

    func testScriptsShareSecretsWithShortcuts() async throws {
        let name = "test-\(UUID().uuidString)"
        let runner = await RunController()
        await runner.run("secrets.set({'\(name)', value = 'abc'}) print(app.event().source, app.is_on_screen())")
        await runner.waitUntilFinished()
        let output = await runner.entries.map(\.text).joined()
        XCTAssertTrue(output.contains("editor\ttrue\n"), output)
        let text = try await ShortcutScriptRun.run("""
            local secret = secrets.get('\(name)')
            secrets.remove('\(name)')
            return secret .. " " .. app.event().source .. " " .. tostring(app.is_on_screen())
            """, chunkName: "test", input: nil, script: "main.lua")
        XCTAssertEqual(text, "abc shortcut false")
    }

    /// Reading one asks for the passcode, which only a person can give.
    func testKeychainWithConfirmation() throws {
        let service = "tests-\(UUID().uuidString)"
        let store = LuaKeychainSecrets(service: service, accessGroup: nil)
        try store.setSecret("open", named: "a", info: LuaSecretInfo(scripts: ["a.lua"]))
        let info = LuaSecretInfo(scripts: ["a.lua"], needsConfirmation: true)
        guard LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            print("PHONE no passcode here")
            XCTAssertThrowsError(try store.setSecret("hidden", named: "a", info: info)) {
                XCTAssertTrue($0.localizedDescription.contains("passcode"), $0.localizedDescription)
            }
            XCTAssertTrue(try store.removeSecret(named: "a"))
            return
        }
        print("PHONE has a passcode")
        try store.setSecret("hidden", named: "a", info: info)
        XCTAssertEqual(try store.secrets(), ["a": info])
        // Without confirmation there is only an empty value.
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                                      kSecAttrAccount: "a", kSecReturnData: true]
        var value: CFTypeRef?
        XCTAssertEqual(SecItemCopyMatching(query as CFDictionary, &value), errSecSuccess)
        XCTAssertEqual(value as? Data, Data())
        // These do not ask.
        try store.setScripts(["b.lua"], ofSecret: "a")
        XCTAssertEqual(try store.secrets(), ["a": LuaSecretInfo(scripts: ["b.lua"], needsConfirmation: true)])
        try store.setSecret("open again", named: "a", info: LuaSecretInfo())
        XCTAssertEqual(try store.secret(named: "a", reason: ""), "open again")
        try store.setSecret("hidden", named: "a", info: info)
        XCTAssertTrue(try store.removeSecret(named: "a"))
        XCTAssertEqual(try store.secrets(), [:])
    }

    func testScriptsCannotChangeScripts() async throws {
        let name = "victim-\(UUID().uuidString).lua"
        try ScriptLibrary.create(name, text: "return 1")
        defer { try? ScriptLibrary.delete(name) }
        let text = try await ShortcutScriptRun.run("""
            local problem = select(2, files.write({"\(name)", data = ""}))
            assert(not io.open("\(name)", "w") and not os.remove("\(name)"))
            return problem
            """, chunkName: "test", input: nil)
        XCTAssertTrue(text.contains("already there"), text)
        XCTAssertEqual(try ScriptLibrary.source(of: name), "return 1")
    }

    func testSecretsBelongToScripts() async throws {
        let id = UUID().uuidString
        let (secret, script) = ("test-\(id)", "owner-\(id).lua")
        let store = SharedFolder.secrets
        defer {
            _ = try? store.removeSecret(named: secret)
            for name in ScriptLibrary.scripts() where name.contains(id) { try? ScriptLibrary.delete(name) }
        }
        func scripts() throws -> [String]? { try store.secrets()[secret]?.scripts }
        func read(as script: String?) async throws -> String {
            try await ShortcutScriptRun.run("return assert(secrets.get('\(secret)'))", chunkName: "test", input: nil, script: script)
        }
        try ScriptLibrary.create(script, text: "")
        _ = try await ShortcutScriptRun.run("secrets.set({'\(secret)', value = 'abc'})", chunkName: "test", input: nil, script: script)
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
        let text = try await ShortcutScriptRun.run("return sensors.steps({from = os.time() - 3600}).steps > 0",
                                                   chunkName: "test", input: nil)
        XCTAssertEqual(text, "true")
    }

    /// What should work out of sight is there for scripts that run so, and
    /// finding that out asks nothing. In the Simulator only the vibration motor
    /// is missing, which comes before where the script runs.
    func testCapabilitiesInTheBackground() async throws {
        for capability in LuaCapability.allCases where capability != .widgets && capability != .haptics {
            let text = try await ShortcutScriptRun.run(
                "local c = app.capability('\(capability.rawValue)') return tostring(c.limitation) .. ': ' .. tostring(c.reason)",
                chunkName: "test", input: nil)
            print("CAPABILITY", capability.rawValue, text)
            let works = capability.details.places.contains(.background)
            XCTAssertEqual(text.hasPrefix("context"), !works, "\(capability.rawValue): \(text)")
        }
        let text = try await ShortcutScriptRun.run("return app.capability('camera').supported", chunkName: "test", input: nil)
        XCTAssertEqual(text, "true")
    }

    /// On screen, everything is there.
    @MainActor
    func testCapabilitiesOnScreen() async throws {
        let runner = RunController()
        runner.run(LuaCapability.allCases.map {
            "local c = app.capability('\($0.rawValue)') if c.limitation == 'context' then print('\($0.rawValue)', c.reason) end"
        }.joined(separator: "\n") + "\nprint('checked')")
        await runner.waitUntilFinished()
        XCTAssertEqual(runner.entries.filter { $0.kind == .output || $0.kind == .error }.map(\.text), ["checked\n"])
    }

    /// As far as machines without a loudspeaker allow: nothing crashes, and
    /// what waits comes back.
    @MainActor
    func testBeepsHapticsAndSpeech() async throws {
        let runner = RunController()
        runner.run("""
            print("beep", sound.beep({"C5", seconds = 0.1}))
            print("chord", sound.beep({440, seconds = 0.2, wait = false}), sound.beep({660, seconds = 0.1}))
            print("haptics", (haptics.play("heavy")), (haptics.vibrate({seconds = 0.1})), haptics.is_available())
            print("voices", #speech.voices() > 0, #speech.voices({language = "en"}) > 0)
            print("speech", speech.say({"Hi", speed = 2}))
            speech.say({"This takes much longer to say than the test lasts", wait = false})
            print("speaking", speech.is_speaking())
            """)
        await runner.waitUntilFinished()
        let output = runner.entries.map(\.text).joined()
        print("PHONE", output)
        XCTAssertTrue(output.contains("haptics\t"), output)
        XCTAssertTrue(output.contains("speaking\ttrue\n"), output)
        XCTAssertFalse(AppSpeaker.shared.isSpeaking, "the end of the script ends the speech")
    }

    /// As far as machines without a loudspeaker allow, as above.
    @MainActor
    func testMusic() async throws {
        let runner = RunController()
        runner.run("""
            local tune = music.play({"C4 E4", tempo = 480})
            print("tune", tune ~= nil, tune and tune:is_playing())
            local drums = music.play({"kick hat", tempo = 480, loop = true, wait = false})
            if drums then
              -- Longer than once through.
              music.play({"-:6", tempo = 480})
              print("loop", drums:is_playing(), drums:beat() < 2)
            else
              print("loop", true, true)
            end
            """)
        await runner.waitUntilFinished()
        let output = runner.entries.map(\.text).joined()
        print("MUSIC", output)
        XCTAssertTrue(output.contains("tune\ttrue\tfalse\n") || output.contains("tune\tfalse"), output)
        XCTAssertTrue(output.contains("loop\ttrue\ttrue\n"), output)
        // What has reached its end may still ring out, but a loop never would.
        for _ in 0..<50 where AppMusicPlayer.shared.isPlaying { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertFalse(AppMusicPlayer.shared.isPlaying, "the end of the script ends the music")
    }

    /// The recorded instruments are in the app, and scripts get them.
    func testRecordedInstruments() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "Instruments", withExtension: "sf2"))
        XCTAssertNotNil(Bundle.main.url(forResource: "Instruments-license", withExtension: "txt"))
        XCTAssertEqual(LuaConfiguration().instruments, url)
    }

    /// Sounds of the kinds that `sound.record` makes.
    func testInstrumentsFromRecordings() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for (name, format) in [("a.m4a", kAudioFormatMPEG4AAC), ("a.caf", kAudioFormatLinearPCM)] {
            var settings: [String: Any] = [AVFormatIDKey: format, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1]
            if format == kAudioFormatLinearPCM { settings[AVLinearPCMBitDepthKey] = 16 }
            let file = try AVAudioFile(forWriting: folder.appendingPathComponent(name), settings: settings)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 22_050))
            buffer.frameLength = 22_050
            for i in 0..<22_050 { buffer.floatChannelData![0][i] = Float(0.5 * sin(Double(i) * 440 * 2 * .pi / 44_100)) }
            try file.write(from: buffer)
        }
        let lua = try LuaInterpreter(configuration: LuaConfiguration(fileAccess: [LuaFileAccess(folder)]))
        try lua.execute("""
            for _, name in ipairs{"a.m4a", "a.caf"} do
              music.save({"A4 E5", path = name .. ".wav", instrument = music.instrument({name, note = "A4", loop = true})})
            end
            """)
        for name in ["a.m4a.wav", "a.caf.wav"] {
            let size = try Data(contentsOf: folder.appendingPathComponent(name)).count
            XCTAssertGreaterThan(size, 176_400, name)
        }
    }

    /// The microphone's way of measuring makes the loudspeaker quiet. That a
    /// machine may have no loudspeaker does not matter here.
    func testPlaysAsLoudlyAfterMeasuring() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        try await LuaInterpreter(configuration: LuaConfiguration(fileAccess: [LuaFileAccess(url.deletingLastPathComponent())]))
            .execute("music.save({'C4', path = '\(url.lastPathComponent)'})")
        let sound = try Data(contentsOf: url), session = AVAudioSession.sharedInstance()
        let ways: [() async throws -> Void] = [
            { try await AppMicrophone.shared.play(url, waits: false) },
            { try await AppMicrophone.shared.play(sound, waits: false) },
            { try AppMicrophone.shared.prepareForMusic() },
        ]
        for (i, play) in ways.enumerated() {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
            try? await play()
            XCTAssertEqual(session.category, .playback, "\(i)")
            XCTAssertEqual(session.mode, .default, "\(i)")
            AppMicrophone.shared.stopPlaying()
        }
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
