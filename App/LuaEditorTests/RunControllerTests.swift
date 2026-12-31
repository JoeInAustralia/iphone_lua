import XCTest
@testable import LuaEditor
import LuaRuntime

@MainActor
final class RunControllerTests: XCTestCase {
    private func run(_ code: String, in runner: RunController? = nil) async -> RunController {
        let runner = runner ?? RunController()
        runner.run(code)
        await runner.waitUntilFinished()
        return runner
    }

    func testCollectsOutputInOrder() async {
        let runner = await run("print('a') io.stderr:write('b\\n') print('c')")
        XCTAssertFalse(runner.isRunning)
        XCTAssertEqual(runner.entries.map(\.kind), [.info, .output, .errorOutput, .output, .info])
        XCTAssertEqual(runner.entries[1].text, "a\n")
        XCTAssertEqual(runner.entries[2].text, "b\n")
        XCTAssertEqual(runner.entries[3].text, "c\n")
        XCTAssertTrue(runner.entries[4].text.hasPrefix("Finished"))
    }

    func testShowsReturnedValues() async {
        let runner = await run("return 1, 'two'")
        XCTAssertTrue(runner.entries.contains { $0.text == "Returned 1, two\n" })
    }

    func testReportsErrorLine() async {
        let runner = await run("local x = 1\nerror('boom')")
        let error = runner.entries.last
        XCTAssertEqual(error?.kind, .error)
        XCTAssertEqual(error?.line, 2)
        XCTAssertTrue(error?.text.hasPrefix("main.lua:2: boom") == true)
    }

    func testReportsSyntaxErrorLine() async {
        let runner = await run("x = = 1")
        XCTAssertEqual(runner.entries.last?.kind, .error)
        XCTAssertEqual(runner.entries.last?.line, 1)
    }

    func testStop() async {
        let runner = RunController()
        runner.run("while true do end")
        XCTAssertTrue(runner.isRunning)
        try? await Task.sleep(nanoseconds: 100_000_000)
        runner.stop()
        await runner.waitUntilFinished()
        XCTAssertFalse(runner.isRunning)
        XCTAssertTrue(runner.entries.last?.text.hasPrefix("Stopped") == true)
    }

    func testEachRunStartsFresh() async {
        let runner = await run("x = 1")
        _ = await run("print(x)", in: runner)
        XCTAssertTrue(runner.entries.contains { $0.kind == .output && $0.text == "nil\n" })
    }

    func testKeepsConsoleBounded() async {
        let runner = RunController()
        runner.maximumCharacters = 100
        _ = await run("for i = 1, 1000 do print(i) end", in: runner)
        XCTAssertLessThanOrEqual(runner.entries.reduce(0) { $0 + $1.text.count }, 100)
        XCTAssertTrue(runner.entries.last?.text.hasPrefix("Finished") == true)
    }

    func testClear() async {
        let runner = await run("print(1)")
        runner.clear()
        XCTAssertTrue(runner.entries.isEmpty)
    }
}

/// Sensors that never send anything.
private struct StillMotionSource: LuaMotionSource {
    func isAvailable(_ sensor: LuaSensor) -> Bool { true }
    func start(rate: Double, handler: @escaping @Sendable (LuaMotionSample) -> Void) throws {}
    func stop() {}
}

@MainActor
final class ConsoleEntryTests: XCTestCase {
    @discardableResult
    private func enter(_ entry: String, in runner: RunController) async -> ConsoleEntry? {
        runner.enter(entry)
        await runner.waitUntilFinished()
        XCTAssertFalse(runner.isRunning)
        return runner.entries.last
    }

    func testShowsValues() async {
        let runner = RunController()
        await enter("1 + 1", in: runner)
        XCTAssertEqual(runner.entries.map(\.kind), [.input, .result])
        XCTAssertEqual(runner.entries.map(\.text), ["> 1 + 1\n", "2\n"])
        let table = await enter("{1, x = 'a'}", in: runner)
        XCTAssertEqual(table?.text, "{1, x = \"a\"}\n")
        let output = await enter("print('hi')", in: runner)
        XCTAssertEqual(output?.kind, .output)
    }

    func testKeepsVariablesBetweenEntries() async {
        let runner = RunController()
        await enter("x = 2", in: runner)
        await enter("local y = 3", in: runner)
        await enter("local function add(a, b) return a + b end", in: runner)
        let sum = await enter("add(x, y)", in: runner)
        XCTAssertEqual(sum?.text, "5\n")
    }

    func testKeepsLocalsOnlyWhereItCan() {
        XCTAssertEqual(RunController.keepingLocals("x = 1"), "x = 1")
        XCTAssertEqual(RunController.keepingLocals("local x = 1"), "local x = 1\n;_ENV.x = x")
        XCTAssertEqual(RunController.keepingLocals("local x = 1 return x"), "local x = 1 return x")
        XCTAssertEqual(RunController.keepingLocals("local x = = 1"), "local x = = 1")
    }

    func testSeesTheGlobalsOfTheLastRun() async {
        let runner = RunController()
        runner.run("total = 40 local hidden = 1\nfunction fail()\n  error('boom')\nend")
        await runner.waitUntilFinished()
        var entry = await enter("total + 2", in: runner)
        XCTAssertEqual(entry?.text, "42\n")
        entry = await enter("hidden", in: runner)
        XCTAssertEqual(entry?.text, "nil\n")
        // An error in the script's own code leads to its line.
        entry = await enter("fail()", in: runner)
        XCTAssertEqual(entry?.kind, .error)
        XCTAssertEqual(entry?.line, 3)
        // The next run starts afresh.
        runner.run("print(total)")
        await runner.waitUntilFinished()
        XCTAssertTrue(runner.entries.contains { $0.kind == .output && $0.text == "nil\n" })
        entry = await enter("total", in: runner)
        XCTAssertEqual(entry?.text, "nil\n")
    }

    func testSeesTheGlobalsOfARunThatFailed() async {
        let runner = RunController()
        runner.run("reached = 7 error('stop')")
        await runner.waitUntilFinished()
        let entry = await enter("reached", in: runner)
        XCTAssertEqual(entry?.text, "7\n")
    }

    func testErrorsAreBrief() async {
        let entry = await enter("error('boom')", in: RunController())
        XCTAssertEqual(entry?.text, "console:1: boom\n")
        XCTAssertNil(entry?.line)
    }

    func testStop() async {
        let runner = RunController()
        runner.enter("while true do end")
        try? await Task.sleep(for: .milliseconds(400))
        XCTAssertTrue(runner.showsProgress)
        runner.stop()
        await runner.waitUntilFinished()
        XCTAssertFalse(runner.showsProgress)
        XCTAssertTrue(runner.entries.last?.text.hasPrefix("Stopped") == true)
        let entry = await enter("1", in: runner)
        XCTAssertEqual(entry?.text, "1\n")
    }

    func testEntriesCanListenAgainAfterStop() async {
        let runner = RunController()
        runner.motion = StillMotionSource()
        for _ in 1...2 {
            runner.enter("listener = sensors.on({'shaken', on_event = print})")
            await runner.waitUntilFinished()
            XCTAssertTrue(runner.isRunning)
            XCTAssertTrue(runner.entries.last?.text.hasPrefix("Listening") == true)
            runner.stop()
            XCTAssertFalse(runner.isRunning)
            XCTAssertTrue(runner.entries.last?.text.hasPrefix("Stopped") == true)
        }
        let entry = await enter("1", in: runner)
        XCTAssertEqual(entry?.text, "1\n")
    }

    func testFilesLeftOpenAreWritten() async throws {
        let runner = RunController()
        let url = URL.documentsDirectory.appending(path: "console-test.txt")
        defer { try? FileManager.default.removeItem(at: url) }
        runner.run("local f = io.open('console-test.txt', 'w') f:write('kept')")
        await runner.waitUntilFinished()
        // Waits for the script's files to be closed.
        await enter("1", in: runner)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "kept")
    }
}

@MainActor
final class ConsolePromptTests: XCTestCase {
    private func type(_ text: String, in prompt: ConsolePrompt) {
        for character in text { prompt.editor.textView.insertText(String(character)) }
    }

    func testReturnRunsCompleteEntries() async {
        let runner = RunController()
        let prompt = ConsolePrompt(runner: runner, scriptName: "main.lua")
        type("x = 6\n", in: prompt)
        await runner.waitUntilFinished()
        type("x * 7\n", in: prompt)
        await runner.waitUntilFinished()
        XCTAssertEqual(runner.entries.last?.text, "42\n")
        XCTAssertTrue(prompt.isEmpty)
        XCTAssertEqual(prompt.editor.text, "")
    }

    func testReturnContinuesUnfinishedEntries() async {
        let runner = RunController()
        let prompt = ConsolePrompt(runner: runner, scriptName: "main.lua")
        type("for i = 1, 2 do\nprint(i)\n", in: prompt)
        XCTAssertTrue(runner.entries.isEmpty)
        type("end\n", in: prompt)
        await runner.waitUntilFinished()
        XCTAssertEqual(runner.entries.last?.text, "1\n2\n")
    }

    func testHistory() async {
        let runner = RunController()
        let prompt = ConsolePrompt(runner: runner, scriptName: "main.lua")
        XCTAssertFalse(prompt.canRecall(.previous))
        for entry in ["a = 1", "b = 2"] {
            type(entry + "\n", in: prompt)
            await runner.waitUntilFinished()
        }
        type("new", in: prompt)
        prompt.recall(.previous)
        XCTAssertEqual(prompt.editor.text, "b = 2")
        prompt.recall(.previous)
        XCTAssertEqual(prompt.editor.text, "a = 1")
        XCTAssertFalse(prompt.canRecall(.previous))
        prompt.recall(.next)
        prompt.recall(.next)
        XCTAssertEqual(prompt.editor.text, "new")
        XCTAssertFalse(prompt.canRecall(.next))
    }
}

@MainActor
final class RunControllerInterfaceTests: XCTestCase {
    private func waitUntil(_ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(5)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    func testInterfaceKeepsTheScriptRunningUntilClosed() async {
        let runner = RunController()
        runner.run("ui.show(ui.screen({title = 'Hi', ui.label({text = 'Hello'})}))")
        await runner.waitUntilFinished()
        await waitUntil { runner.isShowingInterface }
        XCTAssertTrue(runner.isRunning)
        XCTAssertEqual(runner.session?.screens.first?.string("title"), "Hi")
        runner.stop()
        XCTAssertFalse(runner.isRunning)
        XCTAssertFalse(runner.isShowingInterface)
        XCTAssertTrue(runner.entries.last?.text.hasPrefix("Closed after") == true)
    }

    func testEntriesCanShowInterfaces() async {
        let runner = RunController()
        runner.run("label = ui.label({text = 'Hello'}) ui.show(ui.screen({title = 'Hi', label}))")
        await runner.waitUntilFinished()
        await waitUntil { runner.isShowingInterface }
        runner.stop()
        // The closed interface does not come back by itself.
        runner.enter("label.text = 'Bye'")
        await runner.waitUntilFinished()
        XCTAssertFalse(runner.isRunning)
        XCTAssertFalse(runner.isShowingInterface)
        runner.enter("ui.show(ui.screen({title = 'Again', label}))")
        await runner.waitUntilFinished()
        await waitUntil { runner.isShowingInterface }
        XCTAssertTrue(runner.isRunning)
        XCTAssertEqual(runner.session?.screens.first?.string("title"), "Again")
        runner.stop()
        XCTAssertFalse(runner.isRunning)
        XCTAssertFalse(runner.isShowingInterface)
    }

    func testCallbackErrorsEndTheRunWithTheirLine() async {
        let runner = RunController()
        runner.run("ui.show(ui.screen({ui.button({title = 'x', on_tap = function()\n  error('boom')\nend})}))")
        await runner.waitUntilFinished()
        await waitUntil { runner.isShowingInterface }
        let id = runner.session?.screens.first?.children.first?.id ?? 0
        runner.session?.send(.tap(id))
        await waitUntil { !runner.isRunning }
        XCTAssertEqual(runner.entries.last?.kind, .error)
        XCTAssertEqual(runner.entries.last?.line, 2)
    }

    func testCloseInTheScriptFinishesTheRun() async {
        let runner = await {
            let runner = RunController()
            runner.run("ui.show(ui.screen()) ui.close() print('done')")
            await runner.waitUntilFinished()
            return runner
        }()
        XCTAssertFalse(runner.isRunning)
        XCTAssertTrue(runner.entries.contains { $0.text == "done\n" })
        XCTAssertTrue(runner.entries.last?.text.hasPrefix("Finished") == true)
    }
}
