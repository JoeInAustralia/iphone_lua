import Foundation
import XCTest
import LuaRuntime

/// Answers `shortcuts.run` and records the calls.
final class FakeShortcuts: LuaShortcutRunner, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [(String, String?)] = []
    var delay: TimeInterval = 0

    var calls: [(String, String?)] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    private func record(_ name: String, _ input: String?) {
        lock.lock()
        recorded.append((name, input))
        lock.unlock()
    }

    func runShortcut(named name: String, input: String?) async throws -> String? {
        record(name, input)
        if delay > 0 { try await Task.sleep(nanoseconds: UInt64(delay * 1e9)) }
        switch name {
        case "Echo": return input
        case "Nothing": return nil
        case "Broken": throw LuaServiceError("the shortcut 'Broken' failed")
        default: return "ran \(name)"
        }
    }
}

final class ShortcutsLibraryTests: XCTestCase {
    func testInput() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(shortcutInput: "hello"))
        XCTAssertEqual(try lua.execute("return shortcuts.input()"), ["hello"])
        XCTAssertThrowsError(try lua.execute("return shortcuts.input_json()")) { error in
            XCTAssertTrue((error as? LuaError)?.message.contains("the shortcut's input is not JSON") == true,
                          "\(error)")
        }
    }

    func testNoInput() throws {
        let lua = try LuaInterpreter()
        XCTAssertEqual(try lua.execute("return shortcuts.input(), shortcuts.input_json()"), [nil, nil])
    }

    func testJSONInput() throws {
        let input = #"{"latitude": -33.87, "longitude": 151.21, "name": "Sydney", "days": [5, 6]}"#
        let lua = try LuaInterpreter(configuration: LuaConfiguration(shortcutInput: input))
        XCTAssertEqual(try lua.execute("""
            local place = shortcuts.input_json()
            return place.latitude, place.longitude, place.name, #place.days, place.days[2]
            """), [-33.87, 151.21, "Sydney", 2, 6])
    }

    func testInputChangesWithConfiguration() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(shortcutInput: "one"))
        lua.configuration.shortcutInput = "two"
        XCTAssertEqual(try lua.execute("return shortcuts.input()"), ["two"])
        lua.configuration.shortcutInput = nil
        XCTAssertEqual(try lua.execute("return shortcuts.input()"), [nil])
    }

    func testRun() throws {
        let runner = FakeShortcuts()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(shortcuts: runner))
        XCTAssertEqual(try lua.execute("return shortcuts.run({'Echo', input = 'hi'})"), ["hi"])
        XCTAssertEqual(try lua.execute("return shortcuts.run('Other')"), ["ran Other"])
        XCTAssertEqual(try lua.execute("return shortcuts.run({'Nothing', input = 3})"), [nil])
        XCTAssertEqual(try lua.execute("return shortcuts.run({'Echo', input = {a = 1}})"), [#"{"a":1}"#])
        XCTAssertEqual(try lua.execute("return shortcuts.run({'Echo', input = true})"), ["true"])
        XCTAssertEqual(try lua.execute("return shortcuts.run('Broken')"), [nil, "the shortcut 'Broken' failed"])
        let calls = runner.calls
        XCTAssertEqual(calls.map(\.0), ["Echo", "Other", "Nothing", "Echo", "Echo", "Broken"])
        XCTAssertEqual(calls.map(\.1), ["hi", nil, "3", #"{"a":1}"#, "true", nil])
    }

    func testRunErrors() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(shortcuts: FakeShortcuts()))
        for (code, message) in [
            ("shortcuts.run('')", "the shortcut's name is empty"),
            ("shortcuts.run({'Echo', input = print})", "'input' must be a string, a number, true or false or a table, not a function"),
            ("shortcuts.run({'Echo', input = '\\255'})", "input must be valid UTF-8"),
        ] {
            XCTAssertThrowsError(try lua.execute(code)) { error in
                XCTAssertTrue((error as? LuaError)?.message.contains(message) == true, "\(code): \(error)")
            }
        }
    }

    func testRunNotAvailable() throws {
        let lua = try LuaInterpreter()
        XCTAssertEqual(try lua.execute("return shortcuts.run('Echo')"),
                       [nil, "running shortcuts is not available here"])
    }

    func testRunCanBeCancelled() async throws {
        let runner = FakeShortcuts()
        runner.delay = 30
        let lua = try LuaInterpreter(configuration: LuaConfiguration(timeLimit: 0.3, shortcuts: runner))
        let started = Date()
        do {
            try await lua.execute("shortcuts.run('Echo')")
            XCTFail("expected the time limit")
        } catch let error as LuaError {
            XCTAssertEqual(error.kind, .timeLimit)
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
    }

    func testReturningText() async throws {
        let lua = try LuaInterpreter()
        let results = try await lua.executeReturningText("""
            return "text", 42, 1.5, true, nil, {1, 2, 3}, {name = "x"}
            """)
        XCTAssertEqual(results, ["text", "42", "1.5", "true", nil, "[1,2,3]", #"{"name":"x"}"#])
        let none = try await lua.executeReturningText("local x = 1")
        XCTAssertEqual(none, [])
        do {
            _ = try await lua.executeReturningText("return {f = print}")
            XCTFail("expected an error")
        } catch let error as LuaError {
            XCTAssertTrue(error.message.contains("cannot be converted to JSON"), error.message)
        }
        // The interpreter is still usable, with a clean stack.
        let again = try await lua.executeReturningText("return 'again'")
        XCTAssertEqual(again, ["again"])
    }
}
