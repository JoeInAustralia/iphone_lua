import Foundation
import LuaRuntime
import XCTest

/// Records what the `ui` library asks of the app.
private final class RecordingHost: LuaInterfaceHost, @unchecked Sendable {
    private let lock = NSLock()
    private var _layers: [[LuaInterfaceLayer]] = []
    private var _dialogs: [LuaDialog] = []
    private var _timers: [(id: Int, interval: TimeInterval, repeats: Bool)] = []
    private var _cancelled: [Int] = []
    private var _closed = false
    var answer = LuaDialogResponse(button: 1)

    var renders: [[LuaInterfaceLayer]] { lock.withLock { _layers } }
    var layers: [LuaInterfaceLayer] { renders.last ?? [] }
    /// The base's navigation stack in use.
    var screens: [LuaWidget] { layers.first?.currentStack ?? [] }
    var dialogs: [LuaDialog] { lock.withLock { _dialogs } }
    var timers: [(id: Int, interval: TimeInterval, repeats: Bool)] { lock.withLock { _timers } }
    var cancelled: [Int] { lock.withLock { _cancelled } }
    var closed: Bool { lock.withLock { _closed } }

    func show(_ layers: [LuaInterfaceLayer]) { lock.withLock { _layers.append(layers) } }
    func present(_ dialog: LuaDialog) async -> LuaDialogResponse {
        lock.withLock { _dialogs.append(dialog) }
        return answer
    }
    func startTimer(id: Int, interval: TimeInterval, repeats: Bool) {
        lock.withLock { _timers.append((id, interval, repeats)) }
    }
    func cancelTimer(id: Int) { lock.withLock { _cancelled.append(id) } }
    func close() { lock.withLock { _closed = true } }
}

private extension LuaWidget {
    /// The first widget of this type, depth first.
    func find(_ type: String) -> LuaWidget? {
        if self.type == type { return self }
        for child in children {
            if let found = child.find(type) { return found }
        }
        return nil
    }
}

final class InterfaceLibraryTests: XCTestCase {
    private var host: RecordingHost!
    private var output = OutputBox()
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        host = RecordingHost()
        output = OutputBox()
        let output = output
        lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: .all, interface: host),
                                 output: { _, text in output.append(text) })
    }

    private func string(_ code: String) throws -> String? {
        if case .string(let value)? = try lua.execute(code).first { return value }
        return nil
    }

    func testShowSendsTheScreenTree() throws {
        try lua.execute("""
            local count = ui.label({text = "Count: 0", style = "title"})
            ui.show(ui.screen({
              title = "Counter",
              count,
              ui.hstack({spacing = 8, ui.button({title = "Add", on_tap = function() end}), ui.spacer()}),
            }))
            """)
        let screen = try XCTUnwrap(host.screens.first)
        XCTAssertEqual(screen.type, "screen")
        XCTAssertEqual(screen.string("title"), "Counter")
        XCTAssertEqual(screen.children.map(\.type), ["label", "hstack"])
        XCTAssertEqual(screen.children[0].string("text"), "Count: 0")
        XCTAssertEqual(screen.children[0].string("style"), "title")
        let button = try XCTUnwrap(screen.find("button"))
        XCTAssertEqual(button.string("title"), "Add")
        XCTAssertTrue(button.has("on_tap"))
        XCTAssertEqual(screen.children[1].number("spacing"), 8)
    }

    func testNothingIsSentBeforeShow() throws {
        try lua.execute("local b = ui.button({title = 'x'}); b.title = 'y'")
        XCTAssertTrue(host.renders.isEmpty)
    }

    func testTapRunsTheCallbackAndSendsChanges() throws {
        try lua.execute("""
            local n = 0
            label = ui.label({text = "0"})
            button = ui.button({title = "Add", on_tap = function(b)
              n = n + 1
              label.text = n
              print("tapped " .. b.title)
            end})
            ui.show(ui.screen({label, button}))
            """)
        let id = try XCTUnwrap(host.screens.first?.find("button")?.id)
        try lua.send(.tap(id))
        try lua.send(.tap(id))
        XCTAssertEqual(host.renders.count, 3)
        XCTAssertEqual(host.screens.first?.find("label")?.string("text"), "2")
        XCTAssertEqual(output.text, "tapped Add\ntapped Add\n")
    }

    func testUnchangedTreeIsNotSentAgain() throws {
        try lua.execute("""
            ui.show(ui.screen({ui.button({title = "Nothing", on_tap = function() end})}))
            """)
        let id = try XCTUnwrap(host.screens.first?.find("button")?.id)
        try lua.send(.tap(id))
        XCTAssertEqual(host.renders.count, 1)
    }

    func testChangeSetsTheValueBeforeTheCallback() throws {
        try lua.execute("""
            name = ui.textfield({placeholder = "Name", on_change = function(field)
              print(field.value, field.value)
            end})
            ui.show(ui.screen({name}))
            """)
        let field = try XCTUnwrap(host.screens.first?.find("textfield"))
        XCTAssertEqual(field.revision, 0)
        try lua.send(.change(field.id, .string("Ada")))
        XCTAssertEqual(output.text, "Ada\tAda\n")
        XCTAssertEqual(try string("return name.value"), "Ada")
        // The app's own edit does not count as the script setting the value.
        XCTAssertEqual(host.screens.first?.find("textfield")?.revision, 0)
        try lua.execute("name.value = 'Bob'")
        XCTAssertEqual(host.screens.first?.find("textfield")?.revision, 1)
        XCTAssertEqual(host.screens.first?.find("textfield")?.string("value"), "Bob")
    }

    func testValueKinds() throws {
        try lua.execute("""
            s = ui.slider({min = 0, max = 10, on_change = function(w) print("slider", w.value) end})
            t = ui.switch({title = "On", on_change = function(w) print("switch", w.value) end})
            p = ui.picker({items = {"Red", "Green"}, on_change = function(w) print("picker", w.value) end})
            n = ui.numberfield({on_change = function(w) print("number", w.value) end})
            ui.show(ui.screen({ui.form({ui.section({title = "Settings", s, t, p, n})})}))
            """)
        let screen = try XCTUnwrap(host.screens.first)
        try lua.send(.change(try XCTUnwrap(screen.find("slider")).id, .number(2.5)))
        try lua.send(.change(try XCTUnwrap(screen.find("switch")).id, .boolean(true)))
        try lua.send(.change(try XCTUnwrap(screen.find("picker")).id, .number(2)))
        try lua.send(.change(try XCTUnwrap(screen.find("numberfield")).id, .null))
        XCTAssertEqual(output.text, "slider\t2.5\nswitch\ttrue\npicker\t2\nnumber\tnil\n")
        XCTAssertEqual(screen.find("picker")?.items.map(\.title), ["Red", "Green"])
        XCTAssertEqual(screen.find("section")?.string("title"), "Settings")
    }

    func testListSelectAndDelete() throws {
        try lua.execute("""
            local fruit = {"Apple", "Banana", "Cherry"}
            list = ui.list({items = fruit,
              on_select = function(event) print("select", event.index, event.item) end,
              on_delete = function(event)
                table.remove(fruit, event.index)
                event.widget.items = fruit
              end})
            ui.show(ui.screen({list}))
            """)
        let id = try XCTUnwrap(host.screens.first?.find("list")?.id)
        try lua.send(.select(id, index: 2))
        try lua.send(.delete(id, index: 1))
        XCTAssertEqual(output.text, "select\t2\tBanana\n")
        XCTAssertEqual(host.screens.first?.find("list")?.items.map(\.title), ["Banana", "Cherry"])
        XCTAssertEqual(try string("return list.items[1]"), "Banana")
    }

    func testRichListItems() throws {
        try lua.execute("""
            ui.show(ui.screen({ui.list({items = {{title = "Inbox", detail = 3, icon = "tray"}}})}))
            """)
        let item = try XCTUnwrap(host.screens.first?.find("list")?.items.first)
        XCTAssertEqual(item, LuaWidgetItem(title: "Inbox", subtitle: nil, detail: "3", icon: "tray", colour: nil))
    }

    func testTreeEditing() throws {
        try lua.execute("""
            box = ui.vstack()
            a, b, c = ui.label({text = "a"}), ui.label({text = "b"}), ui.label({text = "c"})
            box:add({a, c})
            box:insert({b, index = 2})
            ui.show(ui.screen({box}))
            """)
        func texts() -> [String] {
            host.screens.first?.find("vstack")?.children.compactMap { $0.string("text") } ?? []
        }
        XCTAssertEqual(texts(), ["a", "b", "c"])
        try lua.execute("box:remove(1); box:remove(c)")
        XCTAssertEqual(texts(), ["b"])
        try lua.execute("other = ui.hstack({b})")  // moves b
        XCTAssertEqual(texts(), [])
        XCTAssertEqual(try string("return tostring(#box:children()) .. tostring(b.parent == other)"), "0true")
        try lua.execute("box:add({a, b}); box:clear()")
        XCTAssertEqual(texts(), [])
    }

    func testNavigation() throws {
        try lua.execute("""
            home = ui.screen({title = "Home"})
            ui.show(home)
            detail = ui.push(ui.screen({title = "Detail"}))
            """)
        XCTAssertEqual(host.screens.map { $0.string("title") }, ["Home", "Detail"])
        try lua.send(.back(depth: 1))
        XCTAssertEqual(try string("return tostring(#ui.screens())"), "1")
        try lua.execute("ui.push(detail); ui.push(ui.label({text = 'wrapped'}))")
        XCTAssertEqual(host.screens.count, 3)
        XCTAssertEqual(host.screens.last?.children.first?.string("text"), "wrapped")
        try lua.execute("assert(ui.pop()); ui.pop(); assert(ui.pop() == nil)")
        XCTAssertEqual(host.screens.count, 1)
    }

    private func titles(_ screens: [LuaWidget]?) -> [String?] {
        (screens ?? []).map { $0.string("title") }
    }

    func testToolbarsAndMenus() throws {
        try lua.execute("""
            ui.show(ui.screen({
              title = "Notes", large_title = true, tint = "orange",
              ui.toolbar({ui.button({icon = "plus", on_tap = function() print("add") end})}),
              ui.toolbar({place = "bottom", ui.label({text = "3 notes"}), ui.spacer(),
                ui.menu({icon = "arrow.up.arrow.down",
                  ui.button({title = "By name", on_tap = function(b) print(b.title) end}),
                  ui.divider(),
                  ui.menu({title = "More", ui.switch({title = "Reverse"})}),
                })}),
              ui.label({text = "body"}),
            }))
            """)
        let screen = try XCTUnwrap(host.screens.first)
        XCTAssertEqual(screen.children.map(\.type), ["toolbar", "toolbar", "label"])
        XCTAssertEqual(screen.children[1].string("place"), "bottom")
        XCTAssertEqual(screen.boolean("large_title"), true)
        try lua.send(.tap(try XCTUnwrap(screen.find("button")).id))
        try lua.send(.tap(try XCTUnwrap(screen.find("menu")?.find("button")).id))
        XCTAssertEqual(output.text, "add\nBy name\n")
    }

    func testTabsKeepTheirOwnNavigation() throws {
        try lua.execute("""
            tabs = ui.tabs({
              on_change = function(t) print("tab", t.value, t.value) end,
              ui.screen({title = "Today", icon = "sun.max"}),
              ui.screen({title = "Settings", icon = "gear"}),
            })
            ui.show(tabs)
            ui.push(ui.screen({title = "Day"}))
            """)
        let base = try XCTUnwrap(host.layers.first)
        XCTAssertEqual(base.id, 0)
        XCTAssertEqual(base.stacks.map { titles($0) }, [["Today", "Day"], ["Settings"]])
        let tabs = try XCTUnwrap(base.tabs)
        XCTAssertEqual(tabs.children, [])
        XCTAssertEqual(tabs.revision, 0)

        try lua.send(.change(tabs.id, .number(2)))
        XCTAssertEqual(output.text, "tab\t2\t2\n")
        try lua.execute("ui.push(ui.screen({title = 'About'}))")
        XCTAssertEqual(host.layers.first?.stacks.map { titles($0) }, [["Today", "Day"], ["Settings", "About"]])
        XCTAssertEqual(titles(host.screens), ["Settings", "About"])

        // Going back in a tab that is not the one in use.
        try lua.send(.back(depth: 1, root: base.stacks[0][0].id))
        try lua.send(.back(depth: 1, root: 9999))
        try lua.execute("tabs.value = 1")
        XCTAssertEqual(host.layers.first?.stacks.map { titles($0) }, [["Today"], ["Settings", "About"]])
        XCTAssertEqual(host.layers.first?.tabs?.revision, 1)
        XCTAssertEqual(try string("return tostring(#ui.screens())"), "1")
        try lua.execute("tabs:remove(1)")
        XCTAssertEqual(titles(host.screens), ["Settings", "About"])
        try lua.execute("tabs:clear()")
        XCTAssertEqual(try string("return tostring(#ui.screens())"), "0")
        XCTAssertThrowsError(try lua.execute("ui.push(ui.screen())"))
    }

    func testSheets() throws {
        try lua.execute("""
            ui.show(ui.screen({title = "Home"}))
            ui.sheet({ui.screen({title = "New"}), size = "medium", locked = true,
              on_dismiss = function(s) print("closed " .. s.title) end})
            ui.push(ui.screen({title = "Colour"}))
            """)
        XCTAssertEqual(host.layers.map { titles($0.currentStack) }, [["Home"], ["New", "Colour"]])
        XCTAssertEqual(host.layers[1].size, "medium")
        XCTAssertTrue(host.layers[1].isLocked)
        XCTAssertFalse(host.layers[0].isLocked)
        try lua.execute("ui.pop(); assert(ui.pop() == nil); assert(ui.dismiss().title == 'New'); assert(ui.dismiss() == nil)")
        XCTAssertEqual(host.layers.count, 1)
        XCTAssertEqual(output.text, "closed New\n")
    }

    func testSwipingASheetAwayClosesThoseOverIt() throws {
        try lua.execute("""
            ui.show(ui.screen({title = "Home"}))
            local function note(s) print("closed " .. s.title) end
            ui.sheet({ui.screen({title = "One"}), on_dismiss = note})
            ui.sheet({ui.screen({title = "Two"}), on_dismiss = note})
            """)
        let one = host.layers[1].id
        XCTAssertNotEqual(one, host.layers[2].id)
        try lua.send(.dismiss(layer: one))
        try lua.send(.dismiss(layer: one))  // gone
        XCTAssertEqual(output.text, "closed Two\nclosed One\n")
        XCTAssertEqual(host.layers.count, 1)
        try lua.execute("ui.sheet(ui.screen()); ui.show(ui.screen({title = 'Other'}))")
        XCTAssertEqual(host.layers.map { titles($0.currentStack) }, [["Other"]])
    }

    func testSearchAndRefresh() throws {
        try lua.execute("""
            ui.show(ui.screen({
              on_search = function(event) print("search", event.text, event.widget.type) end,
              on_refresh = function(screen) print("refresh", screen.type) end,
            }))
            """)
        let id = try XCTUnwrap(host.screens.first?.id)
        try lua.send(.search(id, "milk"))
        try lua.send(.refresh(id))
        XCTAssertEqual(output.text, "search\tmilk\tscreen\nrefresh\tscreen\n")
    }

    func testRowsCardsAndDates() throws {
        try lua.execute("""
            when = ui.datepicker({title = "Due", mode = "datetime", on_change = function(w) print(w.value) end})
            assert(math.abs(when.value - os.time()) < 5)
            ui.show(ui.screen({
              ui.card({ui.row({title = "Colour", detail = 3, on_tap = function(r) print(r.title) end})}),
              when,
              ui.empty({title = "Nothing here", ui.button({title = "Add"})}),
              ui.list({items = {{title = "Milk", section = "Shop"}, "Eggs"}}),
            }))
            """)
        let screen = try XCTUnwrap(host.screens.first)
        XCTAssertEqual(screen.find("row")?.string("detail"), "3")
        try lua.send(.tap(try XCTUnwrap(screen.find("row")).id))
        try lua.send(.change(try XCTUnwrap(screen.find("datepicker")).id, .number(86400)))
        XCTAssertEqual(output.text, "Colour\n86400\n")
        XCTAssertEqual(screen.find("list")?.items.map(\.section), ["Shop", nil])
        XCTAssertEqual(screen.find("empty")?.children.count, 1)
    }

    /// The sample app starts, adds a task from its sheet and lists it.
    func testTasksExample() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/tasks.lua")
        guard let source = try? String(contentsOf: file, encoding: .utf8) else {
            throw XCTSkip("the sources are not on this device")
        }
        try lua.execute(source, chunkName: "tasks.lua")
        XCTAssertEqual(host.layers.first?.stacks.count, 3)
        XCTAssertEqual(host.screens.first?.find("empty")?.string("title"), "No Tasks")
        try lua.send(.tap(try XCTUnwrap(host.screens.first?.find("toolbar")?.find("button")).id))
        let sheet = try XCTUnwrap(host.layers.last?.currentStack.first)
        try lua.send(.change(try XCTUnwrap(sheet.find("textfield")).id, .string("Buy milk")))
        let add = try XCTUnwrap(sheet.children.filter { $0.type == "toolbar" }.last?.find("button"))
        try lua.send(.tap(add.id))
        XCTAssertEqual(host.layers.count, 1)
        let list = try XCTUnwrap(host.screens.first?.find("list"))
        XCTAssertEqual(list.items.map(\.title), ["Buy milk"])
        XCTAssertEqual(host.screens.first?.string("badge"), "1")
        try lua.send(.select(list.id, index: 1))
        XCTAssertEqual(host.screens.count, 2)
        let finish = try XCTUnwrap(host.screens.last?.children.last)
        try lua.send(.tap(finish.id))
        XCTAssertEqual(host.screens.first?.find("list")?.items.first?.section, "Done")
        try lua.send(.search(try XCTUnwrap(host.screens.first?.id), "bread"))
        XCTAssertEqual(host.screens.first?.find("empty")?.string("title"), "No Results")
    }

    func testDialogsWaitForTheAnswer() throws {
        host.answer = LuaDialogResponse(button: 2)
        XCTAssertEqual(try string("return ui.alert({'Delete?', message = 'It cannot be undone.', buttons = {'Keep', 'Delete'}})"), "Delete")
        XCTAssertEqual(host.dialogs.last, LuaDialog(kind: .alert, title: "Delete?", message: "It cannot be undone.",
                                                    buttons: ["Keep", "Delete"]))
        XCTAssertEqual(try string("return tostring(ui.confirm('Sure?'))"), "true")
        host.answer = LuaDialogResponse(button: 2, text: "Ada")
        XCTAssertEqual(try string("return ui.prompt({'Name', text = 'A', placeholder = 'Your name'})"), "Ada")
        XCTAssertEqual(host.dialogs.last?.text, "A")
        XCTAssertEqual(host.dialogs.last?.placeholder, "Your name")
        host.answer = LuaDialogResponse(button: 1)
        XCTAssertEqual(try string("return tostring(ui.prompt('Name'))"), "nil")
        XCTAssertEqual(try string("return tostring(ui.confirm('Sure?'))"), "false")
    }

    func testDialogSendsPendingChangesFirst() throws {
        try lua.execute("""
            label = ui.label({text = "before"})
            ui.show(ui.screen({label}))
            """)
        try lua.execute("label.text = 'during'; ui.alert('Hi')")
        XCTAssertEqual(host.renders.count, 2)
        XCTAssertEqual(host.screens.first?.find("label")?.string("text"), "during")
    }

    func testTimers() throws {
        try lua.execute("""
            ticks = 0
            ui.show(ui.screen())
            t = ui.every({interval = 1, call = function() ticks = ticks + 1 end})
            ui.after({delay = 0.5, call = function() print("once") end})
            """)
        XCTAssertEqual(host.timers.map(\.repeats), [true, false])
        XCTAssertEqual(host.timers.map(\.interval), [1, 0.5])
        let (every, after) = (host.timers[0].id, host.timers[1].id)
        try lua.send(.timer(every))
        try lua.send(.timer(every))
        try lua.send(.timer(after))
        try lua.send(.timer(after))  // gone
        XCTAssertEqual(try string("return tostring(ticks)"), "2")
        XCTAssertEqual(output.text, "once\n")
        try lua.execute("t:cancel()")
        XCTAssertEqual(host.cancelled, [every])
        try lua.send(.timer(every))
        XCTAssertEqual(try string("return tostring(ticks)"), "2")
    }

    func testClose() throws {
        try lua.execute("ui.show(ui.screen({ui.button({title = 'Done', on_tap = function() ui.close() end})}))")
        let id = try XCTUnwrap(host.screens.first?.find("button")?.id)
        try lua.send(.tap(id))
        XCTAssertTrue(host.closed)
    }

    func testCallbackErrorsReportTheScriptLine() throws {
        try lua.execute("""
            ui.show(ui.screen({
              ui.button({title = "Fail", on_tap = function()
                error("broken")
              end}),
            }))
            """, chunkName: "app.lua")
        let id = try XCTUnwrap(host.screens.first?.find("button")?.id)
        XCTAssertThrowsError(try lua.send(.tap(id))) { error in
            let error = error as! LuaError
            XCTAssertEqual(error.kind, .runtime)
            XCTAssertEqual(error.message, "app.lua:3: broken")
            XCTAssertEqual(error.source, "app.lua")
            XCTAssertEqual(error.line, 3)
        }
    }

    func testOSExitInCallbackEndsTheProgram() throws {
        try lua.execute("ui.show(ui.screen({ui.button({title = 'Quit', on_tap = function() os.exit() end})}))")
        XCTAssertFalse(lua.didExit)
        let id = try XCTUnwrap(host.screens.first?.find("button")?.id)
        try lua.send(.tap(id))
        XCTAssertTrue(lua.didExit)
    }

    func testCallbacksObeyTheTimeLimit() throws {
        lua.configuration.timeLimit = 0.2
        try lua.execute("ui.show(ui.screen({ui.button({title = 'Spin', on_tap = function() while true do end end})}))")
        let id = try XCTUnwrap(host.screens.first?.find("button")?.id)
        XCTAssertThrowsError(try lua.send(.tap(id))) { error in
            XCTAssertEqual((error as? LuaError)?.kind, .timeLimit)
        }
    }

    func testUnknownEventsAreIgnored() throws {
        try lua.execute("ui.show(ui.screen())")
        try lua.send(.tap(9999))
        try lua.send(.timer(9999))
    }

    func testPropertyErrors() throws {
        let cases: [(String, String)] = [
            ("ui.button({titel = 'x'})", "button has no property 'titel'"),
            ("ui.label({text = {}})", "label.text must be a string, got table"),
            ("ui.label({style = 'huge'})", "label.style must be one of 'large_title'"),
            ("ui.button({on_tap = 1})", "button.on_tap must be a function, got number"),
            ("ui.label({colour = 'chartreuse'})", "label.colour must be a colour: a name such as"),
            ("ui.label({ui.label()})", "ui.label cannot hold other widgets"),
            ("ui.vstack({ui.screen()})", "a screen cannot go inside another widget"),
            ("local v = ui.vstack(); v:add(v)", "a widget cannot go inside itself"),
            ("ui.picker({value = 1.5})", "picker.value must be a whole number"),
            ("ui.list({items = {{subtitle = 'x'}}})", "list.items must be items with a 'title'"),
            ("ui.label().id = 3", "widget.id cannot be changed"),
            ("ui.label().add = 3", "'add' is a method of widgets"),
            ("ui.label('text')", "ui.label takes its values in one table: ui.label({text = ...})"),
            ("ui.push(ui.screen())", "call ui.show before ui.push"),
            ("ui.sheet(ui.screen())", "call ui.show before ui.sheet"),
            ("ui.tabs({ui.label()})", "tabs cannot hold a label (only screen)"),
            ("ui.vstack({ui.tabs()})", "tabs cannot go inside another widget"),
            ("ui.vstack({ui.toolbar()})", "a toolbar can only go directly in a screen"),
            ("ui.toolbar({ui.slider()})", "toolbar cannot hold a slider (only button, label, progress, menu, spacer)"),
            ("ui.show(ui.screen()); ui.push(ui.tabs())", "tabs can only be shown with ui.show"),
            ("ui.show(ui.screen()); ui.sheet({ui.screen(), size = 1})", "ui.sheet: 'size' must be"),
            ("ui.show(ui.screen()); ui.sheet({ui.screen(), sise = 1})", "ui.sheet: unknown argument 'sise'"),
            ("local s = ui.screen(); ui.show(ui.tabs({s})); ui.push(s)", "the screen is already shown"),
        ]
        for (code, expected) in cases {
            XCTAssertThrowsError(try lua.execute(code, chunkName: "t"), code) { error in
                let message = (error as? LuaError)?.message ?? ""
                XCTAssertTrue(message.hasPrefix("t:1: " + expected), "\(code): \(message)")
            }
        }
    }

    func testWidgetsReadBackTheirProperties() throws {
        XCTAssertEqual(try string("""
            local b = ui.button({title = 42, style = "prominent"})
            b:set({enabled = false, colour = "#ff8800"})
            return table.concat({b.type, b.title, b.style, tostring(b.enabled), b.colour, tostring(b.nothing)}, " ")
            """), "button 42 prominent false #ff8800 nil")
        XCTAssertEqual(try string("local l = ui.label(); return tostring(ui.find(l.id) == l)"), "true")
        XCTAssertEqual(try string("return tostring(ui.label()):match('^ui.label %d+$') and 'ok'"), "ok")
    }

    func testShowWithoutAnAppFails() throws {
        let plain = try LuaInterpreter(configuration: LuaConfiguration(libraries: .all))
        XCTAssertThrowsError(try plain.execute("ui.show(ui.screen())", chunkName: "t")) { error in
            XCTAssertEqual((error as? LuaError)?.message, "t:1: the interface is not available here")
        }
    }

    func testSendWithoutTheLibrary() throws {
        let plain = try LuaInterpreter(configuration: LuaConfiguration(libraries: .standard))
        XCTAssertThrowsError(try plain.send(.tap(1))) { error in
            XCTAssertEqual((error as? LuaError)?.message, "the 'ui' library is not open")
        }
    }

    func testWorksWithOnlyTheBaseLibrary() throws {
        let host = RecordingHost()
        let bare = try LuaInterpreter(configuration: LuaConfiguration(libraries: .ui, interface: host))
        try bare.execute("""
            local l = ui.list({items = {"a", {title = "b", icon = "star"}}})
            ui.show(ui.screen({ui.label({text = 1, colour = "#123"}), l}))
            """)
        XCTAssertEqual(host.screens.first?.children.first?.string("text"), "1")
        XCTAssertEqual(host.screens.first?.find("list")?.items.last?.icon, "star")
    }
}

private final class OutputBox: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = ""
    var text: String { lock.withLock { buffer } }
    func append(_ text: String) { lock.withLock { buffer += text } }
}
