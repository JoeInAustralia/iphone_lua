import Foundation
import XCTest
@testable import LuaRuntime

/// Collects output written by an interpreter.
final class OutputRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var chunks: [(LuaOutputStream, String)] = []

    var handler: LuaInterpreter.OutputHandler {
        { [self] stream, text in
            lock.lock()
            chunks.append((stream, text))
            lock.unlock()
        }
    }

    func text(_ stream: LuaOutputStream = .standardOutput) -> String {
        lock.lock()
        defer { lock.unlock() }
        return chunks.filter { $0.0 == stream }.map(\.1).joined()
    }
}

final class ExecutionTests: XCTestCase {
    func testReturnsValues() throws {
        let lua = try LuaInterpreter()
        let values = try lua.execute("return nil, true, 42, 1.5, 'hi', {}, print")
        XCTAssertEqual(values.count, 7)
        XCTAssertEqual(Array(values.prefix(5)), [nil, true, 42, 1.5, "hi"])
        XCTAssertEqual(values[5].typeName, "table")
        XCTAssertTrue(values[5].description.hasPrefix("table: "))
        XCTAssertEqual(values[6].typeName, "function")
    }

    func testNoReturnValues() throws {
        let lua = try LuaInterpreter()
        XCTAssertEqual(try lua.execute("local x = 1"), [])
    }

    func testNumberFormattingMatchesLua() throws {
        let lua = try LuaInterpreter()
        let values = try lua.execute("return 1.0, 1e100, -0.5, 2^53, 1/0, 10 // 3, 7 / 2")
        let fromLua = try lua.execute(
            "return tostring(1.0), tostring(1e100), tostring(-0.5), tostring(2^53), tostring(1/0), tostring(10 // 3), tostring(7 / 2)"
        )
        XCTAssertEqual(values.map(\.description), fromLua.map(\.description))
        XCTAssertEqual(values[0].description, "1.0")
        XCTAssertEqual(values[5], .integer(3))
    }

    func testTostringMetamethodIsUsedForDisplay() throws {
        let lua = try LuaInterpreter()
        let values = try lua.execute("return setmetatable({}, {__tostring = function() return 'point(1, 2)' end})")
        XCTAssertEqual(values, [.other(typeName: "table", description: "point(1, 2)")])
    }

    func testStringsWithEmbeddedZerosAndUnicode() throws {
        let lua = try LuaInterpreter()
        XCTAssertEqual(try lua.execute("return 'a\\0b', 'héllo ✓', #'héllo'"),
                       [.string("a\u{0}b"), "héllo ✓", 6])
    }

    func testGlobalStatePersistsBetweenExecutions() throws {
        let lua = try LuaInterpreter()
        try lua.execute("counter = 10; function bump() counter = counter + 1 return counter end")
        try lua.execute("bump()")
        XCTAssertEqual(try lua.execute("return bump()"), [12])
    }

    func testInterpretersAreIsolated() throws {
        let a = try LuaInterpreter()
        let b = try LuaInterpreter()
        try a.execute("shared = 1")
        XCTAssertEqual(try b.execute("return shared"), [nil])
    }

    func testExecuteFileSkipsShebangAndNamesErrorsAfterFile() throws {
        let dir = try TemporaryDirectory()
        let url = dir.url.appendingPathComponent("script.lua")
        try "#!/usr/bin/env lua\nlocal x = 1\nerror('boom')\n".write(to: url, atomically: true, encoding: .utf8)
        let lua = try LuaInterpreter()
        XCTAssertThrowsError(try lua.execute(fileAt: url)) { error in
            let error = error as! LuaError
            XCTAssertEqual(error.message, "script.lua:3: boom")
            XCTAssertEqual(error.line, 3)
            XCTAssertEqual(error.source, "script.lua")
        }
    }

    func testAsyncExecute() async throws {
        let lua = try LuaInterpreter()
        let values = try await lua.execute("return 6 * 7")
        XCTAssertEqual(values, [42])
    }
}

final class OutputTests: XCTestCase {
    func testPrintIsCaptured() throws {
        let out = OutputRecorder()
        let lua = try LuaInterpreter(output: out.handler)
        try lua.execute("print('hello', 1, nil, true, 2.0) print()")
        XCTAssertEqual(out.text(), "hello\t1\tnil\ttrue\t2.0\n\n")
    }

    func testIoWriteAndStandardStreams() throws {
        let out = OutputRecorder()
        let lua = try LuaInterpreter(output: out.handler)
        try lua.execute("""
            io.write('a', 1, 'b')
            io.stdout:write('c'):write('d')
            io.stderr:write('oops\\n')
            io.write('\\n')
            assert(io.write('') == io.stdout)
            """)
        XCTAssertEqual(out.text(.standardOutput), "a1bcd\n")
        XCTAssertEqual(out.text(.standardError), "oops\n")
    }

    func testIoWriteFollowsDefaultOutput() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).txt").path
        defer { try? FileManager.default.removeItem(atPath: path) }
        let out = OutputRecorder()
        let lua = try LuaInterpreter(output: out.handler)
        try lua.execute("""
            local path = '\(path)'
            local console = io.output()
            assert(console == io.stdout and io.type(console) == 'file')
            io.write('before ')
            local file = io.output(path)
            assert(file ~= console and io.output() == file)
            assert(io.write('to file ', 1, ' ', 2.5) == file)
            print('printed')
            assert(io.flush())
            assert(io.close())
            local ok, message = pcall(io.write, 'x')
            assert(not ok and message:find('default output file is closed', 1, true), message)
            assert(io.output(console) == console)
            io.write('after')
            local handle = assert(io.open(path, 'a'))
            io.output(handle)
            io.write(' more')
            io.output(io.stdout)
            handle:close()
            local check = assert(io.open(path))
            local text = check:read('a')
            check:close()
            assert(text == 'to file 1 2.5 more', text)
            """)
        XCTAssertEqual(out.text(.standardOutput), "before printed\nafter")
    }

    func testConsoleAsDefaultOutput() throws {
        let out = OutputRecorder()
        let lua = try LuaInterpreter(output: out.handler)
        try lua.execute("""
            io.output(io.stderr)
            assert(io.write('error') == io.stderr)
            io.output(io.stdout)
            io.output():write('one ')
            assert(io.flush() == true)
            assert(not io.close() and not io.close(io.stdout))
            io.write('two')
            local ok, message = pcall(function() io.write({}) end)
            assert(not ok and message:find("bad argument #1 to 'write'", 1, true), message)
            assert(io.type(io.stdout) == 'file' and io.type(1) == nil)
            assert(not pcall(io.output, {}))
            """)
        XCTAssertEqual(out.text(.standardOutput), "one two")
        XCTAssertEqual(out.text(.standardError), "error")
    }

    func testPrintUsesTostring() throws {
        let out = OutputRecorder()
        let lua = try LuaInterpreter(output: out.handler)
        try lua.execute("print(setmetatable({}, {__tostring = function() return 'custom' end}))")
        XCTAssertEqual(out.text(), "custom\n")
    }

    func testWarningsGoToStandardError() throws {
        let out = OutputRecorder()
        let lua = try LuaInterpreter(output: out.handler)
        try lua.execute("warn('hidden') warn('@on') warn('visible ', 'warning')")
        XCTAssertEqual(out.text(.standardError), "Lua warning: visible warning\n")
    }

    func testOutputBeforeErrorIsDelivered() throws {
        let out = OutputRecorder()
        let lua = try LuaInterpreter(output: out.handler)
        XCTAssertThrowsError(try lua.execute("print('before') error('x')"))
        XCTAssertEqual(out.text(), "before\n")
    }
}

final class ReplTests: XCTestCase {
    func testExpressionsReturnValues() throws {
        let lua = try LuaInterpreter()
        XCTAssertEqual(try lua.evaluate("1 + 1"), [2])
        XCTAssertEqual(try lua.evaluate("'a', 'b'"), ["a", "b"])
    }

    func testStatementsRunAndStatePersists() throws {
        let lua = try LuaInterpreter()
        XCTAssertEqual(try lua.evaluate("x = 5"), [])
        XCTAssertEqual(try lua.evaluate("x * 2"), [10])
        XCTAssertEqual(try lua.evaluate("function double(n) return n * 2 end"), [])
        XCTAssertEqual(try lua.evaluate("double(x)"), [10])
    }

    func testLocalsLastOnlyForTheirEntry() throws {
        let lua = try LuaInterpreter()
        try lua.evaluate("local y = 3")
        XCTAssertEqual(try lua.evaluate("y"), [nil])
    }

    func testEntriesThatNeedMoreLines() {
        for code in ["function f()", "if x then", "for i = 1, 3 do\n  print(i)", "t = {1,", "print(1", "1 +", "x =",
                     "s = [[a", "function f() return 1"] {
            XCTAssertTrue(LuaInterpreter.isIncomplete(entry: code), code)
        }
        for code in ["1 + 1", "x", "x = 1", "x = = 1", "print('a)", "f(1))", "for i = 1, 3 do print(i) end", "",
                     "local x = 5 -- five", "return 1", "end"] {
            XCTAssertFalse(LuaInterpreter.isIncomplete(entry: code), code)
        }
    }

    func testSyntaxErrorInEntryRunsNothing() {
        XCTAssertNil(LuaInterpreter.syntaxError(inEntry: "while true do end"))
        XCTAssertNil(LuaInterpreter.syntaxError(inEntry: "'a' .. 'b'"))
        XCTAssertEqual(LuaInterpreter.syntaxError(inEntry: "x = = 1")?.kind, .syntax)
    }

    func testDescribesValuesOfEntries() async throws {
        let lua = try LuaInterpreter()
        func describe(_ code: String) async throws -> [String] { try await lua.evaluateDescribing(code) }
        var result = try await describe("1, 'two', nil, true, 2.0")
        XCTAssertEqual(result, ["1", "two", "nil", "true", "2.0"])
        result = try await describe("{}, {1, 'b\\n', {2.5, false}}")
        XCTAssertEqual(result, ["{}", "{1, \"b\\n\", {2.5, false}}"])
        result = try await describe("{3, y = 1, x = print, [10] = 'ten', ['a b'] = 2, ['end'] = 3}")
        XCTAssertEqual(result, ["{\n  3,\n  [\"a b\"] = 2,\n  [\"end\"] = 3,\n  [10] = \"ten\",\n  x = function,\n  y = 1\n}"])
        result = try await describe("{name = 'Ann', age = 30}")
        XCTAssertEqual(result, ["{age = 30, name = \"Ann\"}"])
        result = try await describe("setmetatable({}, {__tostring = function() return 'me' end})")
        XCTAssertEqual(result, ["me"])
        try await lua.execute("t = {} t.t = t")
        result = try await describe("t")
        XCTAssertEqual(result, ["{t = {…}}"])
        result = try await describe("(function() local t = {} for i = 1, 1000 do t[i] = i end return t end)()")
        XCTAssertTrue(result[0].hasSuffix("199, 200, …}"), result[0])
        result = try await describe("x = 5")
        XCTAssertEqual(result, [])
        // The stack is left as it was.
        let values = try await lua.evaluate("1 + 1")
        XCTAssertEqual(values, [2])
    }

    func testIncompleteInputIsDetected() throws {
        let lua = try LuaInterpreter()
        XCTAssertThrowsError(try lua.evaluate("function f()")) { error in
            let error = error as! LuaError
            XCTAssertEqual(error.kind, .syntax)
            XCTAssertTrue(error.isIncompleteInput)
        }
        XCTAssertThrowsError(try lua.evaluate("x = = 1")) { error in
            let error = error as! LuaError
            XCTAssertEqual(error.kind, .syntax)
            XCTAssertFalse(error.isIncompleteInput)
        }
        XCTAssertEqual(try lua.evaluate("function f()\nreturn 7\nend"), [])
        XCTAssertEqual(try lua.evaluate("f()"), [7])
    }
}

final class ErrorTests: XCTestCase {
    func testSyntaxErrorLocation() throws {
        let lua = try LuaInterpreter()
        XCTAssertThrowsError(try lua.execute("local a = 1\nlocal b = = 2\n", chunkName: "main")) { error in
            let error = error as! LuaError
            XCTAssertEqual(error.kind, .syntax)
            XCTAssertEqual(error.source, "main")
            XCTAssertEqual(error.line, 2)
            XCTAssertTrue(error.message.hasPrefix("main:2:"), error.message)
            XCTAssertNil(error.traceback)
        }
    }

    func testRuntimeErrorLocationAndTraceback() throws {
        let lua = try LuaInterpreter()
        let code = """
            local function inner()
              local t = nil
              return t.field
            end
            local function outer() return inner() + 1 end
            outer()
            """
        XCTAssertThrowsError(try lua.execute(code, chunkName: "app")) { error in
            let error = error as! LuaError
            XCTAssertEqual(error.kind, .runtime)
            XCTAssertEqual(error.line, 3)
            XCTAssertEqual(error.source, "app")
            XCTAssertTrue(error.message.contains("attempt to index a nil value"), error.message)
            let traceback = try! XCTUnwrap(error.traceback)
            XCTAssertTrue(traceback.contains("stack traceback:"))
            XCTAssertTrue(traceback.contains("in local 'inner'") || traceback.contains("in function 'inner'")
                          || traceback.contains("in upvalue 'inner'"), traceback)
        }
    }

    func testErrorLevelPointsAtCaller() throws {
        let lua = try LuaInterpreter()
        let code = """
            local function check(v)
              if not v then error('bad value', 2) end
            end
            check(true)
            check(false)
            """
        XCTAssertThrowsError(try lua.execute(code)) { error in
            let error = error as! LuaError
            XCTAssertEqual(error.message, "main:5: bad value")
            XCTAssertEqual(error.line, 5)
        }
    }

    func testNonStringErrorObjects() throws {
        let lua = try LuaInterpreter()
        XCTAssertThrowsError(try lua.execute("error({code = 1})")) { error in
            XCTAssertEqual((error as! LuaError).message, "(error object is a table value)")
        }
        XCTAssertThrowsError(try lua.execute("error(setmetatable({}, {__tostring = function() return 'custom error' end}))")) { error in
            XCTAssertEqual((error as! LuaError).message, "custom error")
        }
    }

    func testStateIsUsableAfterErrors() throws {
        let lua = try LuaInterpreter()
        try lua.execute("value = 1")
        XCTAssertThrowsError(try lua.execute("value = 2; error('x')"))
        XCTAssertThrowsError(try lua.execute("this is not lua"))
        XCTAssertEqual(try lua.execute("return value"), [2])
    }
}

final class LimitTests: XCTestCase {
    func testInstructionLimit() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(instructionLimit: 100_000))
        XCTAssertThrowsError(try lua.execute("while true do end")) { error in
            XCTAssertEqual((error as! LuaError).kind, .instructionLimit)
        }
        XCTAssertGreaterThan(lua.lastInstructionCount, 100_000)
        XCTAssertLessThan(lua.lastInstructionCount, 110_000)
        // Short programs still run, and the limit applies per execution.
        for _ in 0..<5 {
            XCTAssertEqual(try lua.execute("local s = 0 for i = 1, 1000 do s = s + i end return s"), [500500])
        }
    }

    func testTimeLimit() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(timeLimit: 0.2))
        let start = Date()
        XCTAssertThrowsError(try lua.execute("while true do end")) { error in
            XCTAssertEqual((error as! LuaError).kind, .timeLimit)
            XCTAssertEqual((error as! LuaError).message, "time limit exceeded")
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
    }

    func testLimitsCanBeChanged() throws {
        let lua = try LuaInterpreter()
        lua.configuration.instructionLimit = 10_000
        XCTAssertThrowsError(try lua.execute("for i = 1, 1e7 do end"))
        lua.configuration.instructionLimit = nil
        XCTAssertNoThrow(try lua.execute("for i = 1, 1e5 do end"))
    }

    func testPcallCannotSwallowLimit() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(instructionLimit: 50_000))
        let code = """
            while true do
              pcall(function() while true do end end)
            end
            """
        XCTAssertThrowsError(try lua.execute(code)) { error in
            XCTAssertEqual((error as! LuaError).kind, .instructionLimit)
        }
        XCTAssertEqual(try lua.execute("return pcall(error, 'still works')"), [false, "still works"])
    }

    func testLimitAppliesInsideCoroutines() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(instructionLimit: 50_000))
        let code = """
            local co = coroutine.wrap(function() while true do end end)
            co()
            """
        XCTAssertThrowsError(try lua.execute(code)) { error in
            XCTAssertEqual((error as! LuaError).kind, .instructionLimit)
        }
        let swallowing = """
            while true do
              coroutine.resume(coroutine.create(function() while true do end end))
            end
            """
        XCTAssertThrowsError(try lua.execute(swallowing)) { error in
            XCTAssertEqual((error as! LuaError).kind, .instructionLimit)
        }
    }

    func testMemoryLimit() throws {
        let limit = 8 * 1024 * 1024
        let lua = try LuaInterpreter(configuration: LuaConfiguration(memoryLimit: limit))
        try lua.execute("keep = 'still here'")
        XCTAssertThrowsError(try lua.execute("local t = {} for i = 1, 1e8 do t[i] = i end")) { error in
            let error = error as! LuaError
            XCTAssertEqual(error.kind, .memoryLimit)
            XCTAssertEqual(error.message, "memory limit exceeded")
        }
        XCTAssertThrowsError(try lua.execute("return string.rep('x', 64 * 1024 * 1024)")) { error in
            XCTAssertEqual((error as! LuaError).kind, .memoryLimit)
        }
        XCTAssertLessThanOrEqual(lua.memoryUsed, limit)
        XCTAssertEqual(try lua.execute("collectgarbage() return keep"), ["still here"])
    }

    func testMemoryLimitTooSmallForState() {
        XCTAssertThrowsError(try LuaInterpreter(configuration: LuaConfiguration(memoryLimit: 1024))) { error in
            XCTAssertEqual((error as! LuaError).kind, .memoryLimit)
        }
    }

    func testMemoryUsedIsTracked() throws {
        let lua = try LuaInterpreter()
        // What opening the libraries left behind would go at any moment.
        try lua.execute("collectgarbage()")
        let before = lua.memoryUsed
        try lua.execute("big = string.rep('x', 1024 * 1024)")
        XCTAssertGreaterThan(lua.memoryUsed, before + 1_000_000)
        try lua.execute("big = nil collectgarbage()")
        XCTAssertLessThan(lua.memoryUsed, before + 100_000)
    }
}

final class CancellationTests: XCTestCase {
    func testCancelFromAnotherThread() throws {
        let lua = try LuaInterpreter()
        let started = DispatchSemaphore(value: 0)
        lua.moduleProvider = { name in
            if name == "signal" { started.signal() }
            return "return true"
        }
        DispatchQueue.global().async {
            started.wait()
            Thread.sleep(forTimeInterval: 0.05)
            lua.cancel()
        }
        XCTAssertThrowsError(try lua.execute("require 'signal' while true do end")) { error in
            let error = error as! LuaError
            XCTAssertEqual(error.kind, .cancelled)
            XCTAssertTrue(error.isInterruption)
        }
        // A cancel only affects the execution it was aimed at.
        XCTAssertEqual(try lua.execute("return 1"), [1])
    }

    func testTaskCancellationCancelsExecution() async throws {
        let lua = try LuaInterpreter()
        let task = Task { try await lua.execute("while true do end") }
        try await Task.sleep(nanoseconds: 100_000_000)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("expected cancellation")
        } catch let error as LuaError {
            XCTAssertEqual(error.kind, .cancelled)
        }
        let values = try await lua.evaluate("1 + 2")
        XCTAssertEqual(values, [3])
    }

    func testCancelledBeforeStart() async throws {
        let lua = try LuaInterpreter()
        let task = Task {
            try await Task.sleep(nanoseconds: 50_000_000)
            return try await lua.execute("return 1")
        }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("expected cancellation")
        } catch is CancellationError {
        } catch let error as LuaError {
            XCTAssertEqual(error.kind, .cancelled)
        }
    }
}

final class ModuleTests: XCTestCase {
    func testRequireFromModuleDirectory() throws {
        let dir = try TemporaryDirectory()
        try "local M = {} function M.add(a, b) return a + b end return M"
            .write(to: dir.url.appendingPathComponent("mathx.lua"), atomically: true, encoding: .utf8)
        let pkg = dir.url.appendingPathComponent("geometry")
        try FileManager.default.createDirectory(at: pkg, withIntermediateDirectories: true)
        try "return { name = 'geometry', shapes = require 'geometry.shapes' }"
            .write(to: pkg.appendingPathComponent("init.lua"), atomically: true, encoding: .utf8)
        try "return { 'circle', 'square' }"
            .write(to: pkg.appendingPathComponent("shapes.lua"), atomically: true, encoding: .utf8)

        let lua = try LuaInterpreter(configuration: LuaConfiguration(moduleDirectories: [dir.url]))
        XCTAssertEqual(try lua.execute("return require('mathx').add(2, 3)"), [5])
        XCTAssertEqual(try lua.execute("local g = require 'geometry' return g.name, g.shapes[2]"),
                       ["geometry", "square"])
        XCTAssertEqual(try lua.execute("return require('mathx') == require('mathx')"), [true])
    }

    func testErrorsInModulesNameTheModuleFile() throws {
        let dir = try TemporaryDirectory()
        try "local x = 1\nerror('broken module')"
            .write(to: dir.url.appendingPathComponent("broken.lua"), atomically: true, encoding: .utf8)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(moduleDirectories: [dir.url]))
        XCTAssertThrowsError(try lua.execute("require 'broken'")) { error in
            let error = error as! LuaError
            XCTAssertEqual(error.line, 2)
            XCTAssertTrue(error.source?.hasSuffix("broken.lua") ?? false, String(describing: error.source))
            XCTAssertTrue(error.message.contains("broken module"))
        }
    }

    func testModuleProvider() throws {
        let lua = try LuaInterpreter()
        lua.moduleProvider = { name in
            switch name {
            case "greet": return "return function(who) return 'hello ' .. who end"
            case "pkg.bad": return "return ="
            default: return nil
            }
        }
        XCTAssertEqual(try lua.execute("return require('greet')('world')"), ["hello world"])
        XCTAssertThrowsError(try lua.execute("require 'pkg.bad'")) { error in
            let error = error as! LuaError
            XCTAssertTrue(error.message.contains("error loading module 'pkg.bad'"), error.message)
            XCTAssertTrue(error.message.contains("pkg/bad.lua:1:"), error.message)
        }
    }

    func testMissingModule() throws {
        let lua = try LuaInterpreter()
        XCTAssertThrowsError(try lua.execute("require 'nowhere'")) { error in
            let error = error as! LuaError
            XCTAssertEqual(error.kind, .runtime)
            XCTAssertTrue(error.message.contains("module 'nowhere' not found"), error.message)
        }
    }

    func testDefaultSearchPathsAreRemoved() throws {
        let lua = try LuaInterpreter()
        XCTAssertEqual(try lua.execute("return package.path, package.cpath"), ["", ""])
    }
}

final class SandboxTests: XCTestCase {
    func testProcessFunctionsAreUnsupported() throws {
        let lua = try LuaInterpreter()
        for call in ["package.loadlib('x', 'y')", "debug.sethook()"] {
            XCTAssertThrowsError(try lua.execute(call)) { error in
                let message = (error as! LuaError).message
                XCTAssertTrue(message.hasSuffix("is not supported"), "\(call): \(message)")
                XCTAssertTrue(message.hasPrefix("main:1:"), "\(call): \(message)")
            }
        }
    }

    func testShellCommandsAreNotAvailable() throws {
        let lua = try LuaInterpreter()
        for call in ["os.execute('ls')", "io.popen('ls')"] {
            XCTAssertThrowsError(try lua.execute(call)) { error in
                let error = error as! LuaError
                XCTAssertEqual(error.kind, .runtime)
                XCTAssertTrue(error.message.contains("is not available on "), "\(call): \(error.message)")
                XCTAssertTrue(error.message.hasPrefix("main:1:"), "\(call): \(error.message)")
            }
        }
        // As in C, os.execute() without a command says whether there is a shell.
        XCTAssertEqual(try lua.execute("return os.execute()"), [false])
    }

    func testExitEndsOnlyTheScript() throws {
        let out = OutputRecorder()
        let lua = try LuaInterpreter(output: out.handler)
        XCTAssertEqual(try lua.execute("print('a') os.exit(1) print('b') return 2"), [])
        XCTAssertEqual(out.text(), "a\n")
        // A pcall in the script cannot catch it.
        XCTAssertEqual(try lua.execute("""
            pcall(os.exit, false)
            print('c')
            """), [])
        XCTAssertEqual(try lua.execute("""
            local co = coroutine.wrap(function() os.exit() end)
            pcall(co)
            print('d')
            """), [])
        XCTAssertEqual(out.text(), "a\n")
        // The interpreter keeps working.
        XCTAssertEqual(try lua.execute("return 3"), [3])
    }

    func testBinaryChunksAreRejected() throws {
        let lua = try LuaInterpreter()
        let values = try lua.execute("""
            local f, err = load(string.dump(function() return 1 end))
            return f, err
            """)
        XCTAssertEqual(values.first, .nil)
        XCTAssertTrue(values.last?.description.contains("attempt to load a binary chunk") ?? false)
        XCTAssertEqual(try lua.execute("return load('return 5')()"), [5])
        XCTAssertEqual(try lua.execute("return load('return x', 'chunk', 'b', {x = 9})()"), [9])
    }

    func testLoadPreservesExplicitNilEnvironment() throws {
        let lua = try LuaInterpreter()
        XCTAssertThrowsError(try lua.execute("return load('return print', 'c', 't', nil)()"))
        XCTAssertEqual(try lua.execute("return load('return 1', 'c')()"), [1])
    }

    func testLibrarySelection() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: .pure))
        XCTAssertEqual(try lua.execute("return io, os, package, debug"), [nil, nil, nil, nil])
        XCTAssertEqual(try lua.execute("return string.upper('ok'), math.max(1, 2), utf8.char(65)"),
                       ["OK", 2, "A"])
        XCTAssertEqual(try lua.execute("return type(print), type(pcall)"), ["function", "function"])
    }

    func testStandardLibrariesAvailable() throws {
        let lua = try LuaInterpreter()
        let values = try lua.execute("""
            return type(string.format), type(table.concat), type(math.sqrt),
                   type(os.time), type(io.open), type(coroutine.wrap),
                   type(utf8.len), type(debug.traceback), _VERSION
            """)
        XCTAssertEqual(values.dropLast(), Array(repeating: "function", count: 8))
        XCTAssertEqual(values.last, "Lua 5.4")
    }
}

/// A directory deleted when the value is released.
final class TemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("LuaRuntimeTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}
