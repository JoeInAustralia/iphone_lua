import XCTest
import LuaMetadata
@testable import LuaCompletion

/// The fields and methods of what functions return and give to callbacks.
final class FieldCompletionTests: XCTestCase {
    private let catalog = try! Catalog.standard()

    private func items(_ source: String) -> [CompletionItem] {
        let caret = (source as NSString).range(of: "|").location
        let text = (source as NSString).replacingCharacters(in: NSRange(location: caret, length: 1), with: "")
        return CompletionEngine(catalog: catalog).complete(text: text, cursor: caret).items
    }

    private func names(_ source: String) -> [String] { items(source).map(\.label) }

    func testResults() {
        XCTAssertEqual(names("local r = http.get(\"x\")\nr.|"), ["status", "ok", "body", "headers", "url"])
        XCTAssertEqual(names("local r = http.get(\"x\")\nr:|"), ["json"])
        XCTAssertEqual(names("local r = assert(http.get(\"x\"))\nr.st|").first, "status")
        XCTAssertEqual(names("local size = graphics.text_size(\"x\")\nprint(size.|)"), ["width", "height"])
        XCTAssertEqual(names("local here\nhere = location.current()\nhere.la|").first, "latitude")
        XCTAssertEqual(names("local text, lines = vision.text(\"a.png\")\nlines[1].|").prefix(2), ["text", "x"])
        XCTAssertEqual(names("local text, lines = vision.text(\"a.png\")\ntext.|"), [])
        XCTAssertTrue(names("local text = vision.text(\"a.png\")\ntext:|").contains("upper"))
        XCTAssertEqual(names("local r, message = http.get(\"x\")\nmessage.|"), [])
    }

    func testItemsSayWhatTheyAre() throws {
        let signal = try XCTUnwrap(items("local d = bluetooth.find(\"x\")\nd.|").first { $0.label == "signal" })
        XCTAssertEqual(signal.detail, "signal: integer (can be missing)")
        XCTAssertEqual(signal.summary, "Strength in dBm: nearer to 0 is stronger.")
        XCTAssertEqual(signal.snippet, "signal")
        XCTAssertEqual(signal.kind, .field)
    }

    func testLongerExpressions() {
        XCTAssertEqual(names("sensors.read(\"tilt\").|"), ["pitch", "roll", "yaw", "timestamp", "elapsed", "time"])
        XCTAssertEqual(names("print(sensors.read({sensor = \"height\"}).|)"), ["height", "timestamp", "elapsed", "time"])
        XCTAssertEqual(names("vision.faces()[1].box.|"), ["x", "y", "width", "height"])
        XCTAssertEqual(names("vision.faces()[1].eyes[2].|"), ["x", "y"])
        XCTAssertEqual(names("local name = homekit.homes()[1].name\nname:upp|").first, "upper")
        XCTAssertEqual(names("(location.find(\"x\")).lat|").first, "latitude")
        XCTAssertEqual(names("local h = sensors.read(\"height\").height - 1\nh.|"), [])
        XCTAssertEqual(names("local a = b or http.get(\"x\")\na.|").first, "status")
        XCTAssertEqual(names("local n = #vision.faces() + 1\nn.|"), [])
        XCTAssertEqual(names("local g = graphics\ng.touches()[1].|"), ["id", "x", "y"])
    }

    func testTheFirstArgumentChoosesTheFields() {
        XCTAssertTrue(names("local r = sensors.read(which)\nr.|").contains("heading"), "all that there can be")
        XCTAssertFalse(names("local r = sensors.read(\"tilt\")\nr.|").contains("heading"))
        XCTAssertEqual(names("camera.on({\"barcode\", on_event = function(event) event.| end})"),
                       ["text", "type", "x", "y", "timestamp", "elapsed"])
        XCTAssertEqual(names("camera.on({\"dark\", on_event = function(event) event.| end})"),
                       ["brightness", "timestamp", "elapsed"])
        XCTAssertEqual(names("camera.watch_brightness(function(r) r.| end)"), ["brightness", "timestamp", "elapsed"])
        XCTAssertEqual(names("vision.on({trigger = \"object\", on_event = function(e) e.| end})"),
                       ["count", "timestamp", "elapsed", "name", "confidence"])
        XCTAssertEqual(names("vision.watch({\"hands\", on_event = function(found)\n  found[1].joints.ind|\nend})").prefix(4).sorted(),
                       ["index_base", "index_lower", "index_tip", "index_upper"])
    }

    func testLoops() {
        XCTAssertEqual(names("for i, home in ipairs(homekit.homes()) do home.| end").first, "name")
        XCTAssertEqual(names("for i, home in ipairs(homekit.homes()) do i.| end"), [])
        XCTAssertEqual(names("local all = bluetooth.devices()\nfor _, d in ipairs(all) do\n  d:conn|\nend").first, "connect")
        XCTAssertEqual(names("for _, d in ipairs(bluetooth.devices()) do\n  for _, c in ipairs(d:characteristics()) do c.uu| end\nend"),
                       ["uuid"])
    }

    func testCallbacks() {
        XCTAssertEqual(names("graphics.show({on_draw = function(frame) x = frame.| end})"), ["dt", "timestamp", "elapsed"])
        XCTAssertEqual(names("graphics.show({on_touch = function(touch)\n  if touch.ph|"), ["phase"], "not finished yet")
        XCTAssertEqual(names("nearby.host({\"game\", on_message = function(event)\n  event.phone.|\nend})"), ["id", "name"])
        XCTAssertTrue(names("nearby.host({\"game\", on_message = function(event)\n  event.phone:|\nend})").contains("send"))
        XCTAssertEqual(names("trigger.on(function(event) event.so| end)").first, "source")
        XCTAssertEqual(names("trigger.on({function(event) event.so| end})").first, "source")
        XCTAssertEqual(names("local s = sqlite.open()\ns:transaction(function(db) db:exe| end)").first, "exec")
        XCTAssertEqual(names("location.watch({on_event = function(here, other) other.| end})"), [])
        XCTAssertEqual(names("string.gsub(s, \"x\", function(m) m.| end)"), [])
    }

    func testNamedFunctions() {
        XCTAssertEqual(names("local function key(event) event.sh| end\ngraphics.show({on_key = key})").first, "shift")
        XCTAssertEqual(names("function draw(frame)\n  frame.|\nend\ngraphics.show({title = \"x\", on_draw = draw})"), ["dt", "timestamp", "elapsed"])
        XCTAssertEqual(names("local function key(event) event.| end\nkey(1)"), [])
    }

    func testWidgetsHaveTheirArguments() {
        let slider = names("local volume = ui.slider({min = 0})\nvolume.|")
        XCTAssertEqual(slider.first, "value")
        XCTAssertTrue(slider.contains("max") && slider.contains("hidden") && slider.contains("parent"))
        XCTAssertFalse(slider.contains("items"))
        XCTAssertTrue(names("ui.slider({on_change = function(s) s.| end})").contains("step"))
        XCTAssertTrue(names("ui.list({on_select = function(event) event.widget.| end})").contains("items"))
        XCTAssertEqual(names("ui.list({on_select = function(event) event.item.sub| end})"), ["subtitle"])
        XCTAssertEqual(names("ui.map({on_tap = function(event) event.place.| end})"), ["latitude", "longitude"])
        XCTAssertTrue(names("local c = ui.canvas()\nc:draw(function(canvas) canvas.| end)").contains("frame_rate"))
        XCTAssertFalse(names("local all = ui.screens()\nall[1].|").contains("title"))
        XCTAssertTrue(names("local all = ui.screens()\nall[1].|").contains("hidden"), "those that all have")
        XCTAssertEqual(names("local home = ui.screen()\nhome.on_search = function(event) event.te| end").first, "text")
    }

    func testTablesOfTheScript() {
        XCTAssertEqual(names("local app = {}\napp.lamp = homekit.find(\"Lamp\")\napp.lamp.rea|"), ["reachable"])
        XCTAssertEqual(names("local app = {lamp = homekit.find(\"Lamp\")}\napp.lamp:tog|"), ["toggle"])
        XCTAssertTrue(names("local r = http.get(\"x\")\nr.mine = 1\nr.|").contains("mine"))
        XCTAssertEqual(names("local lamp\nui.button({on_tap = function()\n  lamp = homekit.find(\"Lamp\")\nend})\nlamp.rea|"),
                       ["reachable"], "assigned in a function in a table")
    }

    func testNamesThatDoNotLeadAnywhere() {
        for source in ["local a = a\na.|", "a = b\nb = a\na.|", "x = x.next\nx.|", "local http = {}\nhttp.get(\"x\").|",
                       "f().|", ").|", "].|", "a[|", "for _, x in ipairs(x) do x.| end", "local t = {t = t.t}\nt.t.t.|"] {
            XCTAssertEqual(names(source).filter { !["next", "t"].contains($0) }, [], source)
        }
    }

    /// What the other completions of arguments know too.
    func testMethodsOfResults() {
        let source = "bluetooth.find(\"x\"):on_value({|})"
        let caret = (source as NSString).range(of: "|").location
        let result = CompletionEngine(catalog: catalog).complete(text: source.replacingOccurrences(of: "|", with: ""),
                                                                 cursor: caret, explicit: true)
        XCTAssertTrue(result.items.contains { $0.label == "on_event" })
    }

    /// Every field and method that the examples use is described.
    func testExamplesUseDescribedFields() {
        var found = 0
        for library in catalog.libraries where library.origin == .bundled {
            for (entry, code) in library.entries.flatMap({ entry in entry.examples.map { (entry, $0.code) } }) {
                let (used, unknown) = undescribed(in: code)
                found += used
                XCTAssertEqual(unknown, [], entry.name)
            }
        }
        XCTAssertGreaterThan(found, 200)
    }

    /// How often the code uses a member of something whose type is known,
    /// and those that the type does not have.
    private func undescribed(in code: String) -> (used: Int, unknown: [String]) {
        let source = Array(code.utf16)
        let tokens = LuaLexer.tokens(in: source).filter { $0.kind != .comment }
        let inference = TypeInference(tokens: tokens, index: DocumentIndex(tokens: tokens, source: source), catalog: catalog)
        let widgetFields = Set(catalog.library(named: "ui")!.entries.flatMap(\.signatures).flatMap(\.parameters).map(\.name))
        var used = 0
        var unknown: [String] = []
        for i in tokens.indices.dropFirst() where tokens[i].kind == .name && [".", ":"].contains(tokens[i - 1].text) {
            guard let value = inference.receiver(before: tokens[i].range.lowerBound) else { continue }
            // The script's own tables, and widgets of any kind.
            if value.typeNames.contains(where: { ["any", "table"].contains($0) }) { continue }
            if value.typeNames.contains("widget"), widgetFields.contains(tokens[i].text) { continue }
            let known = value.typeNames.flatMap { type in
                (type == "string" ? catalog.stringMethods : catalog.members(of: type)).map(\.shortName)
            } + inference.fields(of: value).map(\.name)
            used += 1
            if !known.contains(tokens[i].text) { unknown.append(tokens[i - 1].text + tokens[i].text) }
        }
        return (used, unknown)
    }
}
