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
        runner.run("ui.show(ui.screen{title = 'Hi', ui.label{text = 'Hello'}})")
        await runner.waitUntilFinished()
        await waitUntil { runner.isShowingInterface }
        XCTAssertTrue(runner.isRunning)
        XCTAssertEqual(runner.session?.screens.first?.string("title"), "Hi")
        runner.stop()
        XCTAssertFalse(runner.isRunning)
        XCTAssertFalse(runner.isShowingInterface)
        XCTAssertTrue(runner.entries.last?.text.hasPrefix("Closed after") == true)
    }

    func testCallbackErrorsEndTheRunWithTheirLine() async {
        let runner = RunController()
        runner.run("ui.show(ui.screen{ui.button{title = 'x', on_tap = function()\n  error('boom')\nend}})")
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
            runner.run("ui.show(ui.screen{}) ui.close() print('done')")
            await runner.waitUntilFinished()
            return runner
        }()
        XCTAssertFalse(runner.isRunning)
        XCTAssertTrue(runner.entries.contains { $0.text == "done\n" })
        XCTAssertTrue(runner.entries.last?.text.hasPrefix("Finished") == true)
    }
}
