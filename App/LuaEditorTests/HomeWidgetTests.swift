import LuaHomeWidget
import LuaInterface
import LuaRuntime
import SwiftUI
import XCTest
@testable import LuaEditor

/// Home Screen widgets, up to what the widget extension takes over.
@MainActor
final class HomeWidgetTests: XCTestCase {
    private let folder = "HomeWidgetTests-\(UUID().uuidString)"

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: ScriptLibrary.directory.appending(path: folder))
        HomeWidgets.shareScripts()
    }

    private let counter = """
        local count = storage.get({"widget test", default = 0})
        if widgets.action() == "add" then count = count + 1 end
        if widgets.action() == "fail" then error("boom") end
        storage.set({"widget test", value = count})
        widgets.show({ui.vstack({
          ui.label({text = "Count " .. count}),
          ui.button({title = "Add", action = "add"}),
        })})
        """

    private func text(_ script: String) -> String? {
        SharedFolder.widgets.record(for: script)?.entries.first?.view?.children.first?.string("text")
    }

    func testShortcutsAndButtonsFillTheWidget() async throws {
        let script = "\(folder)/counter.lua"
        try ScriptLibrary.create(script, text: "storage.remove('widget test')\n" + counter)
        _ = try await ShortcutScriptRun.run(ScriptLibrary.source(of: script), chunkName: "counter.lua", input: nil,
                                            script: script)
        XCTAssertEqual(text(script), "Count 0")
        // The extension has the script, to refresh the widget.
        XCTAssertTrue(ScriptMirror.scripts(in: SharedFolder.scripts).contains(script))

        try ScriptLibrary.create(script, text: counter)
        let button = WidgetActionIntent(script: script, action: "add")
        _ = try await button.perform()
        _ = try await button.perform()
        XCTAssertEqual(text(script), "Count 2")

        _ = try await WidgetActionIntent(script: script, action: "fail").perform()
        let record = try XCTUnwrap(SharedFolder.widgets.record(for: script))
        XCTAssertEqual(record.problem, "counter.lua:3: boom")
        XCTAssertTrue(record.showsProblem)
        XCTAssertEqual(text(script), "Count 2")
    }

    func testTheEditorSaysSo() async throws {
        let script = "\(folder)/hello.lua"
        try ScriptLibrary.create(script, text: "")
        let runner = RunController()
        runner.run("widgets.show(ui.label({text = 'Hello'}))", chunkName: script)
        await runner.waitUntilFinished()
        XCTAssertTrue(runner.entries.contains { $0.text.contains("Updated the Home Screen widget") })
        XCTAssertEqual(SharedFolder.widgets.record(for: script)?.entries.first?.view?.string("text"), "Hello")
    }

    /// Pictures of the contents, as the extension draws them.
    func testDrawing() throws {
        let host = Collector()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(widgets: host))
        try lua.execute("""
            local picture = graphics.new_image({size = {40, 40}})
            picture:draw(function() graphics.circle({center = {20, 20}, radius = 18, colour = "orange"}) end)
            widgets.show({
              ui.vstack({
                spacing = 6,
                ui.hstack({ui.image({data = picture:encode("png"), width = 24, height = 24}),
                          ui.label({text = "Shabbat", style = "headline"})}),
                ui.label({text = "Candles 7:49 PM"}),
                ui.label({text = "Havdalah 8:51 PM", colour = "secondary"}),
                ui.progress({value = 0.6}),
                ui.hstack({ui.button({title = "Done", action = "done", style = "prominent", size = "small"}),
                          ui.spacer(), ui.image({symbol = "flame.fill", colour = "red", width = 16, height = 16})}),
              }),
            })
            """)
        let contents = try XCTUnwrap(host.updates.first?.entries.first?.view)
        let view = LuaHomeWidgetView(contents) { _, label in Button {} label: { label } }
            .padding(16)
            .frame(width: 170, height: 170)
            .background(Color(uiColor: .systemBackground))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
        attachment.name = "widget-contents"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private final class Collector: LuaHomeWidgetHost, @unchecked Sendable {
    let action: String? = nil
    var updates: [LuaHomeWidgetUpdate] = []
    func update(_ update: LuaHomeWidgetUpdate) { updates.append(update) }
}
