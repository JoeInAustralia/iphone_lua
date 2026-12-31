import Foundation
import XCTest
import LuaRuntime

private final class FakeHomeScreen: LuaHomeWidgetHost, @unchecked Sendable {
    var action: String?
    var updates: [LuaHomeWidgetUpdate] = []
    var problem: String?

    func update(_ update: LuaHomeWidgetUpdate) throws {
        if let problem { throw LuaServiceError(problem) }
        updates.append(update)
    }
}

final class WidgetsLibraryTests: XCTestCase {
    private let host = FakeHomeScreen()
    private lazy var lua = try! LuaInterpreter(configuration: LuaConfiguration(widgets: host))

    func testShow() throws {
        try lua.execute("""
            widgets.show({
              ui.vstack({
                ui.label({text = "Shabbat", style = "headline"}),
                ui.button({title = "Done", action = "done 1"}),
              }),
              small = ui.label({text = "Small"}),
              tap = "shabbat.lua", background = "indigo", refresh = 3600,
            })
            """)
        let update = try XCTUnwrap(host.updates.first)
        XCTAssertEqual(host.updates.count, 1)
        XCTAssertEqual(update.refresh, 3600)
        XCTAssertNil(update.script)
        let entry = try XCTUnwrap(update.entries.first)
        XCTAssertNil(entry.at)
        XCTAssertEqual(entry.tap, "shabbat.lua")
        XCTAssertEqual(entry.background, "indigo")
        XCTAssertEqual(entry.contents(for: .small)?.string("text"), "Small")
        let stack = try XCTUnwrap(entry.contents(for: .large))
        XCTAssertEqual(stack.children.map(\.type), ["label", "button"])
        XCTAssertEqual(stack.children[1].string("action"), "done 1")
    }

    func testShowTakesAWidgetByItself() throws {
        try lua.execute("widgets.show(ui.label({text = 'Hello'}))")
        XCTAssertEqual(host.updates.first?.entries.first?.view?.string("text"), "Hello")
    }

    func testTimeline() throws {
        try lua.execute("""
            widgets.timeline({entries = {
              {at = 1000, ui.label({text = "one"})},
              {at = 2000, ui.label({text = "two"}), tap = "https://example.com"},
            }, refresh = 7200, script = "other.lua"})
            """)
        let update = try XCTUnwrap(host.updates.first)
        XCTAssertEqual(update.entries.map(\.at), [1000, 2000])
        XCTAssertEqual(update.entries[1].tap, "https://example.com")
        XCTAssertEqual(update.script, "other.lua")
        XCTAssertEqual(update.refresh, 7200)
    }

    func testAction() throws {
        XCTAssertEqual(try lua.execute("return widgets.action()"), [nil])
        host.action = "done 1"
        XCTAssertEqual(try lua.execute("return widgets.action()"), ["done 1"])
        XCTAssertEqual(try LuaInterpreter().execute("return widgets.action()"), [nil])
    }

    func testImageDataArrivesAsBase64() throws {
        try lua.execute("""
            for _, text in ipairs{"", "a", "ab", "abc", "\\0\\255\\254\\1"} do
              widgets.show(ui.image({data = text}))
            end
            """)
        let data = host.updates.map { $0.entries[0].view?.string("data").flatMap { Data(base64Encoded: $0) } }
        XCTAssertEqual(data, [Data(), Data("a".utf8), Data("ab".utf8), Data("abc".utf8), Data([0, 255, 254, 1])])
    }

    func testErrorsNameTheScriptsLine() {
        for (code, message) in [
            ("widgets.show()", "there is nothing to show"),
            ("widgets.show({})", "there is nothing to show"),
            ("widgets.show({{}})", "'contents' must be a widget, not a table"),
            ("widgets.show({ui.label(), ui.label()})", "only the first value can go without a name"),
            ("widgets.show({ui.vstack({ui.textfield()})})", "a Home Screen widget cannot hold a textfield"),
            ("widgets.show({ui.button({title = 'x'})})", "needs an 'action'"),
            ("widgets.show({ui.label(), colour = 'red'})", "unknown argument 'colour'"),
            ("widgets.show({ui.label(), refresh = 'daily'})", "'refresh' must be a number"),
            ("widgets.show({ui.label(), tap = {}})", "'tap' must be a string"),
            ("widgets.timeline({entries = {}})", "there are no entries"),
            ("widgets.timeline({entries = {{ui.label()}}})", "entry 1: 'at' is missing"),
            ("widgets.timeline({entries = {{at = 1, ui.label()}}, tap = 'x'})", "unknown argument 'tap'"),
        ] {
            XCTAssertThrowsError(try lua.execute("\n" + code), code) { error in
                let text = (error as? LuaError)?.message ?? ""
                XCTAssertTrue(text.hasPrefix("main:2: ") && text.contains(message), "\(code): \(text)")
            }
        }
        XCTAssertTrue(host.updates.isEmpty)
    }

    func testAppProblemsAreRaised() {
        host.problem = "too large"
        XCTAssertThrowsError(try lua.execute("widgets.show(ui.label({text = 'x'}))")) { error in
            XCTAssertEqual((error as? LuaError)?.message, "main:1: too large")
        }
        XCTAssertThrowsError(try LuaInterpreter().execute("widgets.show(ui.label({text = 'x'}))")) { error in
            XCTAssertEqual((error as? LuaError)?.message, "main:1: Home Screen widgets are not available here")
        }
    }
}
