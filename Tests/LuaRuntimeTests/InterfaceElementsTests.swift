import Foundation
@testable import LuaRuntime
import XCTest

/// Answers `ui.share` and the pickers, and keeps the pictures of canvases.
private final class ChoosingHost: LuaInterfaceHost, @unchecked Sendable {
    private let lock = NSLock()
    private var _layers: [LuaInterfaceLayer] = []
    private var _shared: [LuaSharedItems] = []
    private var _requests: [LuaPickerRequest] = []
    private var _pictures: [Int] = []
    var shares = true
    /// The names and contents of what the person chooses.
    var chosen: [(name: String, text: String)] = []

    var screen: LuaWidget? { lock.withLock { _layers.first?.currentStack.last } }
    var shared: [LuaSharedItems] { lock.withLock { _shared } }
    var requests: [LuaPickerRequest] { lock.withLock { _requests } }
    /// The canvas widgets shown, once for each picture.
    var pictures: [Int] { lock.withLock { _pictures } }

    func show(_ layers: [LuaInterfaceLayer]) { lock.withLock { _layers = layers } }
    func present(_ dialog: LuaDialog) async -> LuaDialogResponse { LuaDialogResponse(button: 1) }
    func startTimer(id: Int, interval: TimeInterval, repeats: Bool) {}
    func cancelTimer(id: Int) {}
    func close() {}

    func share(_ items: LuaSharedItems) async throws -> Bool {
        lock.withLock { _shared.append(items) }
        return shares
    }

    func pick(_ request: LuaPickerRequest) async throws -> [URL] {
        lock.withLock { _requests.append(request) }
        return try chosen.map { file in
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(file.name)
            try Data(file.text.utf8).write(to: url)
            return url
        }
    }

    func showPicture(_ frame: LuaCanvasFrame, inWidget id: Int) { lock.withLock { _pictures.append(id) } }
}

/// Sharing, choosing, and the widgets for charts, maps, canvases, videos and
/// web pages.
final class InterfaceElementsTests: XCTestCase {
    private var host: ChoosingHost!
    private var box: RendererBox!
    private var directory: URL!
    private var output: OutputBox!
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        host = ChoosingHost()
        box = RendererBox()
        output = OutputBox()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("elements-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // As the library has it. Foundation leaves the /private of macOS out.
        let path = try XCTUnwrap(realpath(directory.path, nil))
        defer { free(path) }
        directory = URL(fileURLWithPath: String(cString: path), isDirectory: true)
        lua = try makeLua()
    }

    override func tearDown() {
        lua = nil
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeLua(libraries: LuaLibraries = .all, writable: Bool = true,
                         interface: (any LuaInterfaceHost)? = nil) throws -> LuaInterpreter {
        let box = box!, output = output!
        return try LuaInterpreter(configuration: LuaConfiguration(
            libraries: libraries, fileAccess: [LuaFileAccess(directory, writable: writable)], protectsScripts: true,
            interface: interface ?? host, graphics: { box.renderer }), output: { _, text in output.append(text) })
    }

    private func write(_ text: String, to name: String) throws {
        try Data(text.utf8).write(to: directory.appendingPathComponent(name))
    }

    private func read(_ name: String) -> String? {
        try? String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)
    }

    private func assertError(_ code: String, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try lua.execute(code, chunkName: "t"), file: file, line: line) { error in
            XCTAssertEqual((error as? LuaError)?.message, message, file: file, line: line)
        }
    }

    // MARK: Sharing

    func testShare() throws {
        try write("a,b", to: "table.csv")
        XCTAssertEqual(try lua.execute("""
            return ui.share("Hello"), ui.share({url = "https://example.com", file = "table.csv", image = "\\0png"})
            """), [.boolean(true), .boolean(true)])
        XCTAssertEqual(host.shared, [
            LuaSharedItems(text: "Hello"),
            LuaSharedItems(url: URL(string: "https://example.com"),
                           files: [URL(fileURLWithPath: directory.appendingPathComponent("table.csv").path)],
                           image: Data("\0png".utf8)),
        ])
        host.shares = false
        XCTAssertEqual(try lua.execute("return ui.share(5)"), [.nil])
    }

    func testShareChecksWhatItIsGiven() throws {
        assertError("ui.share()", "t:1: ui.share needs a text, a url, a file or an image")
        assertError("ui.share({})", "t:1: ui.share needs a text, a url, a file or an image")
        assertError("ui.share({txt = 'a'})", "t:1: ui.share: unknown argument 'txt'. Did you mean 'text'?")
        assertError("ui.share({url = 'nowhere'})", "t:1: nowhere: not a valid address")
        assertFailure(lua, "ui.share({file = 'none.txt'})", .notFound, contains: "none.txt: no such file")
        assertFailure(lua, "ui.share({file = '../../etc/passwd'})", .permissionDenied,
                      contains: "../../etc/passwd: outside the permitted directories")
        XCTAssertTrue(host.shared.isEmpty)
    }

    // MARK: Choosing

    func testPickedPhotosAreCopiedToAFolder() throws {
        host.chosen = [("IMG_1.jpg", "one")]
        XCTAssertEqual(try lua.execute("return ui.photo_picker()"), [.string("Picked/IMG_1.jpg")])
        XCTAssertEqual(read("Picked/IMG_1.jpg"), "one")
        // The same photo is not copied twice, and another with its name does
        // not replace it.
        XCTAssertEqual(try lua.execute("return ui.photo_picker()"), [.string("Picked/IMG_1.jpg")])
        host.chosen = [("IMG_1.jpg", "two"), ("IMG_1.jpg", "one"), (".hidden", "three")]
        XCTAssertEqual(try lua.execute("""
            return table.concat(ui.photo_picker({multiple = true, type = "any"}), " ")
            """), [.string("Picked/IMG_1 2.jpg Picked/IMG_1.jpg Picked/hidden")])
        XCTAssertEqual(read("Picked/IMG_1 2.jpg"), "two")
        XCTAssertEqual(host.requests, [.photos(.photo, multiple: false), .photos(.photo, multiple: false),
                                       .photos(.any, multiple: true)])
    }

    func testPickedFiles() throws {
        try write("print('mine')", to: "main.lua")
        host.chosen = [("main.lua", "print('other')")]
        XCTAssertEqual(try lua.execute("return ui.file_picker({types = {'lua', '.txt'}, folder = '.'})"),
                       [.string("main 2.lua")])
        XCTAssertEqual(read("main.lua"), "print('mine')")
        XCTAssertEqual(host.requests, [.files(extensions: ["lua", "txt"], multiple: false)])
        XCTAssertEqual(try lua.execute("return ui.file_picker({folder = 'a/b'})"), [.string("a/b/main.lua")])
        host.chosen = []
        XCTAssertEqual(try lua.execute("return ui.file_picker({multiple = true}) == nil"), [.boolean(true)])
    }

    func testPickersStayInThePermittedFolder() throws {
        assertFailure(lua, "ui.file_picker({folder = '..'})", .permissionDenied, contains: "../file: outside the permitted directories")
        assertError("ui.photo_picker({type = 'cat'})",
                    "t:1: ui.photo_picker: 'type' must be one of 'photo', 'video', 'any'")
        lua = try makeLua(writable: false)
        assertFailure(lua, "ui.file_picker({folder = '.'})", .permissionDenied, contains: "./file: the directory is read-only")
        XCTAssertTrue(host.requests.isEmpty)
    }

    func testAnAppWithoutThemSaysSo() throws {
        final class Plain: LuaInterfaceHost {
            func show(_ layers: [LuaInterfaceLayer]) {}
            func present(_ dialog: LuaDialog) async -> LuaDialogResponse { LuaDialogResponse(button: 1) }
            func startTimer(id: Int, interval: TimeInterval, repeats: Bool) {}
            func cancelTimer(id: Int) {}
            func close() {}
        }
        lua = try makeLua(interface: Plain())
        assertFailure(lua, "ui.share('a')", .unavailable, contains: "sharing is not available here")
        assertFailure(lua, "ui.photo_picker()", .unavailable, contains: "choosing files is not available here")
    }

    // MARK: Widgets

    /// Shows one widget and returns it as the app gets it.
    private func show(_ code: String) throws -> LuaWidget {
        try lua.execute("w = \(code) ui.show(ui.screen({w}))")
        return try XCTUnwrap(host.screen?.children.first)
    }

    func testColorPicker() throws {
        let picker = try show("""
            ui.color_picker({title = "Paint", value = "red", opacity = true, on_change = function(w) print(w.value) end})
            """)
        XCTAssertEqual(picker.string("value"), "red")
        try lua.send(.change(picker.id, .string("#11223344")))
        try lua.send(.change(picker.id, .string("nonsense")))
        XCTAssertEqual(output.text, "#11223344\n#11223344\n")
        XCTAssertEqual(host.screen?.children.first?.revision, picker.revision)
        assertError("w.value = 'reddish'", "t:1: color_picker.value must be a color: a name such as 'red', "
                    + "a hex color such as '#FF8800', or {255, 136, 0}, got string")
    }

    func testGridHoldsWidgets() throws {
        let grid = try show("ui.grid({columns = 3, spacing = 4, ui.button({title = '1'}), ui.button({title = '2'})})")
        XCTAssertEqual(grid.number("columns"), 3)
        XCTAssertEqual(grid.children.count, 2)
        assertError("ui.grid({columns = 0})", "t:1: grid.columns must be between 1 and 50")
    }

    func testImagesCanBeTapped() throws {
        let image = try show("ui.image({symbol = 'star', on_tap = function(i) print(i.symbol) end})")
        try lua.send(.tap(image.id))
        XCTAssertEqual(output.text, "star\n")
    }

    func testChart() throws {
        let chart = try show("""
            ui.chart({style = "bar", values = {3, 5.5}, labels = {"Mon", "Tue"}, series = {
              {title = "Max", color = "red", style = "line", values = {{1, 2}, {"x", 4}}},
              {values = {}},
            }})
            """)
        XCTAssertEqual(chart.chartSeries, [
            LuaChartSeries(style: "bar", points: [.init(x: .name("Mon"), y: 3), .init(x: .name("Tue"), y: 5.5)]),
            LuaChartSeries(title: "Max", color: "red", style: "line",
                           points: [.init(x: .number(1), y: 2), .init(x: .name("x"), y: 4)]),
            LuaChartSeries(style: "bar"),
        ])
        // Scripts get back what they gave, as a copy.
        XCTAssertEqual(try lua.execute("""
            local v = w.values
            v[1] = 100
            return w.values[1], w.series[1].values[1][2], w.series[1].title, w.labels[2]
            """), [.integer(3), .integer(2), .string("Max"), .string("Tue")])
        assertError("w.values = {1, 'a'}",
                    "t:1: chart.values must be a list of numbers, or of pairs such as {x, y}, got table")
        assertError("w.values = {0/0}",
                    "t:1: chart.values must be a list of numbers, or of pairs such as {x, y}, got table")
        assertError("w.series = {{values = {1}, style = 'pie'}}",
                    "t:1: chart.series must be a list of tables whose 'style' is one of 'line', 'bar', 'scatter', "
                    + "got table")
    }

    func testMap() throws {
        let map = try show("""
            ui.map({
              center = {latitude = -37.8, longitude = 145, accuracy = 5}, distance = 2000,
              markers = {{latitude = -37.81, longitude = 144.96, title = "Library", icon = "book", color = "red"}},
              on_select = function(event) print(event.index, event.marker.title, event.widget.type) end,
              on_tap = function(event) print(event.place.latitude, event.place.longitude) end,
            })
            """)
        XCTAssertEqual(map.center?.latitude, -37.8)
        XCTAssertEqual(map.markers, [LuaMapMarker(latitude: -37.81, longitude: 144.96, title: "Library",
                                                  icon: "book", color: "red")])
        try lua.send(.select(map.id, index: 1))
        try lua.send(.select(map.id, index: 2))
        try lua.send(.place(map.id, latitude: 1.5, longitude: 2.5))
        XCTAssertEqual(output.text, "1\tLibrary\tmap\n1.5\t2.5\n")
        assertError("w.center = {latitude = 100, longitude = 0}",
                    "t:1: map.center must be a table with a 'latitude' and a 'longitude', got table")
    }

    func testMapLines() throws {
        let map = try show("""
            ui.map({lines = {
              {points = {{latitude = 1, longitude = 2, title = "A"}, {latitude = 3.5, longitude = -4}},
               color = "orange", line_width = 6},
              {points = {}},
            }})
            """)
        XCTAssertEqual(map.mapLines, [
            LuaMapLine(points: [.init(latitude: 1, longitude: 2), .init(latitude: 3.5, longitude: -4)],
                       color: "orange", width: 6),
            LuaMapLine(points: []),
        ])
        // Scripts get a copy.
        XCTAssertEqual(try lua.execute("""
            w.lines[1].points[1].latitude = 50
            return w.lines[1].points[1].latitude, w.lines[1].line_width, #w.lines
            """), [.integer(1), .integer(6), .integer(2)])
        for (lines, expected) in [
            ("5", "tables with 'points' and optional 'color' and 'line_width', got number"),
            ("{{latitude = 1, longitude = 2}}", "tables whose 'points' are a list of places, got table"),
            ("{{points = {{1, 2}}}}", "tables whose 'points' each have a 'latitude' and a 'longitude', got table"),
            ("{{points = {}, line_width = 0}}", "tables whose 'line_width' is a number above 0, got table"),
            ("{{points = {}, color = 'reddish'}}", "tables whose 'color' is a color, got table"),
        ] {
            assertError("w.lines = \(lines)", "t:1: map.lines must be a list of \(expected)")
        }
    }

    func testWebMessages() throws {
        let page = try show("""
            ui.webview({html = "", on_message = function(event)
              local m = event.message
              print(type(m), type(m) == "table" and m.list[2] or m, event.widget == w, event.elapsed >= 0)
            end})
            """)
        XCTAssertTrue(page.has("on_message"))
        try lua.send(.webMessage(page.id, json: #"{"list":[1,"two"]}"#))
        try lua.send(.webMessage(page.id, json: #""Hi""#))
        try lua.send(.webMessage(page.id, json: "1767351738123"))
        try lua.send(.webMessage(page.id, json: "false"))
        try lua.send(.webMessage(page.id, json: nil))
        XCTAssertEqual(output.text, """
            table\ttwo\ttrue\ttrue
            string\tHi\ttrue\ttrue
            number\t1767351738123\ttrue\ttrue
            boolean\tfalse\ttrue\ttrue
            nil\tnil\ttrue\ttrue

            """)
        try lua.execute("w.on_message = nil")
        try lua.send(.webMessage(page.id, json: "1"))
    }

    func testVideo() throws {
        let video = try show("ui.video({file = 'a.mov', playing = true, on_end = function(v) print(v.playing) end})")
        XCTAssertEqual(video.boolean("playing"), true)
        // The person's pause is known to the script, but is not its doing.
        try lua.send(.playing(video.id, false))
        try lua.send(.videoEnded(video.id))
        XCTAssertEqual(output.text, "false\n")
        XCTAssertEqual(host.screen?.children.first?.revision, video.revision)
        try lua.execute("w.playing = true")
        XCTAssertEqual(host.screen?.children.first?.revision, video.revision + 1)
    }

    func testWebviewAndQRCode() throws {
        XCTAssertEqual(try show("ui.webview({html = '<b>Hi</b>'})").string("html"), "<b>Hi</b>")
        XCTAssertEqual(try show("ui.qrcode({text = 'Hi', correction = 'high'})").string("correction"), "high")
    }

    /// The tour in Examples, which the app's interface tests look at.
    func testElementsExample() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/elements.lua")
        try lua.execute(try String(contentsOf: file, encoding: .utf8), chunkName: "elements.lua")
        let charts = try XCTUnwrap(host.screen)
        XCTAssertEqual(charts.children.filter { $0.type == "chart" }.last?.chartSeries.last?.points.first,
                       LuaChartSeries.Point(x: .name("Mon"), y: 12))
        for button in charts.children where button.type == "button" { try lua.send(.tap(button.id)) }
    }

    // MARK: Canvas widgets

    private let size = LuaCanvasSize(width: 100, height: 50, scale: 2)

    func testCanvasDrawsWhenItsSizeIsKnown() throws {
        let canvas = try show("""
            ui.canvas({on_draw = function(frame)
              graphics.circle({center = {10, 10}, radius = 5})
              print(frame.dt, frame.widget.type, graphics.width(), graphics.height())
            end})
            """)
        XCTAssertEqual(output.text, "")
        XCTAssertEqual(host.pictures, [])
        try lua.send(.canvasWidgetSized(canvas.id, size))
        XCTAssertEqual(output.text, "0\tcanvas\t100\t50\n")
        XCTAssertEqual(host.pictures, [canvas.id])
        XCTAssertEqual(box.renderer.sizes.values.map(\.width), [200])
        // Back on the screen with the same size: the picture is still there.
        try lua.send(.canvasWidgetSized(canvas.id, size))
        XCTAssertEqual(host.pictures.count, 2)
        try lua.execute("w:redraw()")
        XCTAssertEqual(host.pictures.count, 3)
        XCTAssertEqual(output.text, "0\tcanvas\t100\t50\n0\tcanvas\t100\t50\n")
    }

    func testCanvasFramesTellTheTimeBetweenThem() throws {
        let canvas = try show("ui.canvas({frame_rate = 30, on_draw = function(frame) print(frame.dt) end})")
        try lua.send(.canvasWidgetFrame(canvas.id, time: 1))  // too early to draw
        try lua.send(.canvasWidgetSized(canvas.id, size))
        try lua.send(.canvasWidgetFrame(canvas.id, time: 1.125))
        try lua.send(.canvasWidgetFrame(canvas.id, time: 60))
        XCTAssertEqual(output.text, "0\n0.125\n0.25\n")
        assertError("w.frame_rate = 500", "t:1: canvas.frame_rate must be between 1 and 60")
    }

    func testDrawingOnACanvasBeforeItIsShown() throws {
        let canvas = try show("ui.canvas():draw(function() print('drawn', graphics.width()) end)")
        XCTAssertEqual(output.text, "")
        try lua.send(.canvasWidgetSized(canvas.id, size))
        XCTAssertEqual(output.text, "drawn\t100\n")
        // A new size keeps the picture when nothing draws it anew.
        try lua.send(.canvasWidgetSized(canvas.id, LuaCanvasSize(width: 80, height: 50, scale: 2)))
        XCTAssertEqual(output.text, "drawn\t100\n")
        let newest = try XCTUnwrap(box.renderer.commands.keys.max())
        XCTAssertTrue(box.renderer.commands[newest]!.contains { if case .image = $0 { return true } else { return false } })
    }

    func testCanvasErrors() throws {
        assertError("ui.label():redraw()", "t:1: only a canvas has 'redraw'")
        assertError("ui.canvas():draw(5)", "t:1: widget:draw: 'draw' must be a function, not 5")
        let canvas = try show("ui.canvas({on_draw = function() error('oops') end})")
        XCTAssertThrowsError(try lua.send(.canvasWidgetSized(canvas.id, size)))
        lua = try makeLua(libraries: [.standard, .ui])
        assertError("ui.canvas():redraw()", "t:1: ui.canvas needs the 'graphics' library")
    }

    func testTheHomeScreenRefusesThem() throws {
        lua = try LuaInterpreter(configuration: LuaConfiguration(interface: host, widgets: NoWidgets()))
        XCTAssertThrowsError(try lua.execute("widgets.show(ui.chart({values = {1}}))"))
    }
}

private struct NoWidgets: LuaHomeWidgetHost {
    func update(_ update: LuaHomeWidgetUpdate) throws {}
}

private final class OutputBox: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = ""
    var text: String { lock.withLock { buffer } }
    func append(_ text: String) { lock.withLock { buffer += text } }
}
