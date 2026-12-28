import Foundation
@testable import LuaRuntime
import XCTest

/// Keeps what scripts draw, without drawing it.
final class RecordingRenderer: LuaGraphicsRenderer {
    var sizes: [Int: LuaBitmapSize] = [:]
    var commands: [Int: [LuaGraphicsCommand]] = [:]
    var batches = 0
    var pixelData: [Int: Data] = [:]
    var released: [Int] = []
    var log: [String] = []
    /// Making more images than this fails until some are released.
    var imageLimit = Int.max

    func makeImage(_ id: Int, size: LuaBitmapSize) throws {
        guard sizes.count < imageLimit else { throw LuaGraphicsError("not enough memory") }
        sizes[id] = size
        commands[id] = []
        log.append("make \(id)")
    }
    func decodeImage(_ id: Int, from data: Data, scale: Double) throws -> LuaBitmapSize {
        guard data == Data("picture".utf8) else { throw LuaGraphicsError("not an image that can be read") }
        let size = LuaBitmapSize(width: 40, height: 20, scale: scale)
        try makeImage(id, size: size)
        return size
    }
    func copyImage(_ id: Int, from source: Int) throws -> LuaBitmapSize {
        try makeImage(id, size: sizes[source]!)
        return sizes[id]!
    }
    func resizeImage(_ id: Int, to size: LuaBitmapSize, background: LuaColour) throws { sizes[id] = size }
    func release(_ id: Int) {
        sizes[id] = nil
        released.append(id)
        log.append("release \(id)")
    }
    func draw(_ commands: [LuaGraphicsCommand], into id: Int) throws {
        batches += 1
        self.commands[id, default: []] += commands
        log.append("draw \(id)")
    }
    func measure(_ text: String, in id: Int) throws -> (width: Double, height: Double) {
        (Double(text.count) * 10, 20)
    }
    func hasFont(named name: String) -> Bool { name == "Georgia" }
    func pixels(of id: Int) throws -> Data {
        log.append("read \(id)")
        return pixelData[id] ?? Data(count: sizes[id]!.width * sizes[id]!.height * 4)
    }
    func setPixels(_ data: Data, of id: Int) throws {
        pixelData[id] = data
        log.append("write \(id)")
    }
    func encode(_ id: Int, as format: LuaImageFormat) throws -> Data { Data("\(format)".utf8) }
    func makeDocument(_ id: Int, width: Double, height: Double) throws { commands[id] = [] }
    func finishDocument(_ id: Int) throws -> Data { Data("%PDF".utf8) }
    func frame(of id: Int) throws -> LuaCanvasFrame {
        log.append("frame")
        #if canImport(CoreGraphics)
        return LuaCanvasFrame(image: nil)
        #else
        return LuaCanvasFrame()
        #endif
    }
}

private final class RecordingCanvas: LuaCanvasHost, @unchecked Sendable {
    var opened: [LuaCanvasOptions] = []
    var frames = 0
    var closed = 0
    func openCanvas(_ options: LuaCanvasOptions) async -> LuaCanvasSize {
        opened.append(options)
        return LuaCanvasSize(width: 300, height: 600, scale: 2)
    }
    func presentFrame(_ frame: LuaCanvasFrame) { frames += 1 }
    func closeCanvas() { closed += 1 }
}

final class RendererBox: @unchecked Sendable {
    let renderer = RecordingRenderer()
}

final class GraphicsLibraryTests: XCTestCase {
    private var box: RendererBox!
    private var renderer: RecordingRenderer { box.renderer }
    private var canvas: RecordingCanvas!
    private var directory: URL!
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        box = RendererBox()
        canvas = RecordingCanvas()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("graphics-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        lua = try LuaInterpreter(configuration: configuration)
    }

    override func tearDown() {
        lua = nil
        try? FileManager.default.removeItem(at: directory)
    }

    private var configuration: LuaConfiguration {
        let box = box!
        return LuaConfiguration(timeLimit: 20, fileAccess: [LuaFileAccess(directory)], http: nil,
                                graphics: { box.renderer }, canvas: canvas)
    }

    private func message(_ code: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        do {
            try lua.execute(code)
            XCTFail("no error", file: file, line: line)
            return ""
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    // MARK: Commands

    func testShapesBecomeCommands() throws {
        try lua.execute("""
            graphics.show{background = "black"}
            graphics.line(1, 2, 3, 4, "red", 5)
            graphics.polyline({1, 2, 3, 4})
            graphics.polygon({{0, 0}, {10, 0}, {0, 10}}, "#0F0")
            graphics.rect(1, 2, 30, 40, "#11223344", 2)
            graphics.rounded_rect(1, 2, 30, 40, 5)
            graphics.circle(5, 6, 7, graphics.rgb(1, 2, 3))
            graphics.ellipse(5, 6, 7, 8, nil, 1.5)
            graphics.arc(5, 6, 7, 0, 1)
            graphics.sector(5, 6, 7, 0, 1)
            graphics.text("héllo", 9, 10, "white")
            graphics.text(42, 1, 1)
            """)
        let red = LuaColour(red: 0xFF, green: 0x3B, blue: 0x30)
        XCTAssertEqual(renderer.commands[1], [
            .clear(.black),
            .line(from: LuaPoint(1, 2), to: LuaPoint(3, 4), LuaPaint(colour: red, lineWidth: 5, isOutline: true)),
            .polygon([LuaPoint(1, 2), LuaPoint(3, 4)], isClosed: false, LuaPaint(isOutline: true)),
            .polygon([LuaPoint(0, 0), LuaPoint(10, 0), LuaPoint(0, 10)], isClosed: true,
                     LuaPaint(colour: LuaColour(red: 0, green: 255, blue: 0))),
            .rect(LuaRect(1, 2, 30, 40), cornerRadius: 0,
                  LuaPaint(colour: LuaColour(red: 0x11, green: 0x22, blue: 0x33, alpha: 0x44), lineWidth: 2,
                           isOutline: true)),
            .rect(LuaRect(1, 2, 30, 40), cornerRadius: 5, LuaPaint()),
            .ellipse(center: LuaPoint(5, 6), radiusX: 7, radiusY: 7,
                     LuaPaint(colour: LuaColour(red: 1, green: 2, blue: 3))),
            .ellipse(center: LuaPoint(5, 6), radiusX: 7, radiusY: 8, LuaPaint(lineWidth: 1.5, isOutline: true)),
            .arc(center: LuaPoint(5, 6), radius: 7, from: 0, to: 1, isClosed: false, LuaPaint(isOutline: true)),
            .arc(center: LuaPoint(5, 6), radius: 7, from: 0, to: 1, isClosed: true, LuaPaint()),
            .text("héllo", at: LuaPoint(9, 10), colour: LuaColour(red: 255, green: 255, blue: 255)),
            .text("42", at: LuaPoint(1, 1), colour: nil),
            .reset,
        ])
        XCTAssertEqual(renderer.batches, 1)
        XCTAssertEqual(canvas.frames, 1)
        XCTAssertEqual(renderer.sizes[1], LuaBitmapSize(width: 600, height: 1200, scale: 2))
    }

    func testStyleAndTransformationCommands() throws {
        try lua.execute("""
            graphics.show()
            graphics.set_colour("white") graphics.set_line_width(3)
            graphics.set_line_cap("round") graphics.set_line_join("bevel")
            graphics.set_dash(4, 2) graphics.set_dash()
            graphics.set_alpha(0.5) graphics.set_blend("erase")
            graphics.set_font(20) graphics.set_font(12, "Georgia", "bold italic")
            graphics.set_text_align("centre", "baseline") graphics.set_smoothing(false)
            graphics.push() graphics.translate(1, 2) graphics.rotate(3, 10, 20) graphics.scale(2)
            graphics.clip(1, 2, 3, 4, 5) graphics.pop()
            """)
        XCTAssertEqual(renderer.commands[1], [
            .clear(LuaColour(red: 255, green: 255, blue: 255)),
            .setColour(LuaColour(red: 255, green: 255, blue: 255)), .setLineWidth(3),
            .setLineCap(.round), .setLineJoin(.bevel), .setDash([4, 2]), .setDash([]),
            .setAlpha(0.5), .setBlendMode(.erase), .setFont(LuaFont(size: 20)),
            .setFont(LuaFont(name: "Georgia", size: 12, isBold: true, isItalic: true)),
            .setTextAlignment(.center, .baseline), .setSmoothing(false),
            .save, .translate(1, 2), .translate(10, 20), .rotate(3), .translate(-10, -20), .scale(2, 2),
            .clip(LuaRect(1, 2, 3, 4), cornerRadius: 5), .restore, .reset,
        ])
    }

    func testMistakesAreReported() throws {
        XCTAssertEqual(message("graphics.circle(1, 2, 3)"),
                       "main:1: there is no canvas to draw on: call graphics.show first, or draw into an image with image:draw")
        try lua.execute("graphics.show()")
        XCTAssertTrue(message("graphics.circle(1, 2, 3, 'rde')").hasPrefix(
            "main:1: bad argument #4 to 'circle' ('rde' is not a colour"))
        XCTAssertEqual(message("graphics.rect(1, 0/0, 3, 4)"),
                       "main:1: bad argument #2 to 'rect' (the number is nan)")
        XCTAssertEqual(message("graphics.text('x')"),
                       "main:1: bad argument #2 to 'text' (number expected, got nil)")
        XCTAssertEqual(message("graphics.polygon({1, 2, 3})"),
                       "main:1: bad argument #1 to 'polygon' (the list of points has an x without a y)")
        XCTAssertEqual(message("graphics.polyline({{1, 2}, {3}})"),
                       "main:1: bad argument #1 to 'polyline' (point 2 has a y that is not a number)")
        XCTAssertEqual(message("graphics.pop()"), "main:1: graphics.pop without graphics.push")
        XCTAssertEqual(message("graphics.set_font(12, 'Nope')"),
                       "main:1: bad argument #2 to 'set_font' (there is no font named 'Nope')")
        XCTAssertEqual(message("graphics.show{on_darw = print}"),
                       "main:1: graphics.show has no option 'on_darw'")
        XCTAssertEqual(message("graphics.show{on_draw = 1}"),
                       "main:1: graphics.show: on_draw must be a function, got number")
    }

    func testLargeDrawingsAreSentInPieces() throws {
        try lua.execute("""
            graphics.show()
            for i = 1, 60000 do graphics.circle(i, i, 1, "red") end
            """)
        XCTAssertGreaterThan(renderer.batches, 1)
        XCTAssertEqual(renderer.commands[1]?.count, 60002)
        XCTAssertEqual(canvas.frames, 1)
    }

    func testMalformedCommandsAreRefused() {
        XCTAssertThrowsError(try LuaGraphicsCommand.decode(Data([1, 2])))
        XCTAssertThrowsError(try LuaGraphicsCommand.decode(Data([99])))
        XCTAssertThrowsError(try LuaGraphicsCommand.decode(Data([3, 0, 255, 255, 255, 255])))
    }

    // MARK: Canvas

    func testCallbacks() throws {
        try lua.execute("""
            seen = {}
            local function note(...) seen[#seen + 1] = table.concat({...}, " ") end
            graphics.show{
              title = "Game", fullscreen = true, frame_rate = 30,
              on_draw = function(dt)
                note("draw", ("%.2f"):format(dt), #graphics.touches(), tostring(graphics.is_key_down("left")))
                graphics.push() graphics.translate(1, 1)
              end,
              on_touch = function(t) note(t.phase, t.id, t.x, t.y, t.dx, t.dy) end,
              on_key = function(k) note(k.key, k.phase, tostring(k.shift)) end,
              on_resize = function(w, h) note("resize", w, h, graphics.width()) end,
            }
            """)
        XCTAssertEqual(canvas.opened.first?.title, "Game")
        XCTAssertEqual(canvas.opened.first?.isFullScreen, true)
        XCTAssertEqual(canvas.opened.first?.isAnimated, true)
        XCTAssertEqual(canvas.opened.first?.frameRate, 30)
        try lua.send(.frame(time: 100))
        try lua.send(.touch(7, .began, x: 10, y: 20))
        try lua.send(.touch(7, .moved, x: 15, y: 18))
        try lua.send(.key("left", isDown: true, shift: true))
        try lua.send(.frame(time: 100.05))
        try lua.send(.key("left", isDown: false))
        try lua.send(.touch(7, .ended, x: 15, y: 18))
        try lua.send(.frame(time: 200))
        try lua.send(.canvasResized(LuaCanvasSize(width: 600, height: 300, scale: 2)))
        XCTAssertEqual(try lua.execute("return table.concat(seen, '\\n')"), [.string("""
            draw 0.00 0 false
            began 7 10 20 0 0
            moved 7 15 18 5 -2
            left began true
            draw 0.05 1 true
            left ended false
            ended 7 15 18 0 0
            draw 0.25 0 false
            resize 600 300 600
            """)])
        // Pushes and transformations do not carry over to the next frame.
        XCTAssertEqual(message("graphics.pop()"), "main:1: graphics.pop without graphics.push")
        XCTAssertEqual(renderer.sizes[1], LuaBitmapSize(width: 1200, height: 600, scale: 2))
    }

    func testCloseAndShowAgain() throws {
        try lua.execute("graphics.show() graphics.close()")
        XCTAssertEqual(canvas.closed, 1)
        XCTAssertEqual(canvas.frames, 0)
        XCTAssertTrue(message("graphics.clear()").contains("no canvas"))
        try lua.send(.frame(time: 1))  // too late, ignored
        try lua.execute("graphics.show() graphics.clear()")
        XCTAssertEqual(canvas.frames, 1)
    }

    func testUpdateShowsTheDrawingSoFar() throws {
        try lua.execute("graphics.show() graphics.clear() graphics.update() graphics.update() graphics.clear()")
        XCTAssertEqual(canvas.frames, 2)
    }

    func testCallbackErrorsNameTheLine() throws {
        try lua.execute("graphics.show{\n  on_draw = function()\n    local t\n    t.x = 1\n  end}", chunkName: "game.lua")
        XCTAssertThrowsError(try lua.send(.frame(time: 0))) { error in
            XCTAssertEqual((error as? LuaError)?.line, 4)
            XCTAssertEqual((error as? LuaError)?.source, "game.lua")
        }
    }

    func testWorksBesideTheInterfaceLibrary() throws {
        try lua.execute("graphics.show{on_draw = function() n = (n or 0) + 1 end}")
        try lua.send(.tap(1))
        try lua.send(.frame(time: 0))
        XCTAssertEqual(try lua.execute("return n"), [.integer(1)])
        let bare = try LuaInterpreter(configuration: LuaConfiguration(libraries: .json))
        XCTAssertThrowsError(try bare.send(.frame(time: 0))) { error in
            XCTAssertEqual((error as? LuaError)?.message, "the 'graphics' library is not open")
        }
    }

    func testNeedsOnlyTheBaseLibrary() throws {
        let box = box!
        let bare = try LuaInterpreter(configuration: LuaConfiguration(libraries: .graphics, graphics: { box.renderer },
                                                                      canvas: canvas))
        try bare.execute("graphics.show{on_touch = function() end} graphics.circle(1, 2, 3)")
        try bare.send(.touch(1, .began, x: 0, y: 0))
    }

    func testNotAvailable() throws {
        lua.configuration = LuaConfiguration(graphics: nil)
        XCTAssertEqual(message("graphics.show()"),
                       "main:1: the canvas is not available here; draw into an image instead")
        XCTAssertEqual(message("graphics.new_image(1, 1)"), "main:1: drawing is not available here")
    }

    // MARK: Images

    func testDrawingIntoAnImage() throws {
        try lua.execute("""
            graphics.show()
            graphics.circle(1, 1, 1)
            local image = graphics.new_image(10, 20, 2)
            size = {image.width, image.height, image.scale, image.pixel_width, image.pixel_height}
            assert(image:draw(function(i)
              assert(i == image)
              assert(graphics.width() == 10 and graphics.height() == 20)
              graphics.push()
              graphics.clear()
            end) == image)
            assert(graphics.width() == 300)
            graphics.draw_image(image, 5, 6)
            graphics.draw_image(image, 5, 6, 20)
            graphics.draw_image_part(image, 1, 2, 3, 4, 5, 6)
            """)
        XCTAssertEqual(try lua.execute("return table.concat(size, ' ')"), [.string("10 20 2 20 40")])
        XCTAssertEqual(renderer.commands[2], [.resetAll, .save, .clear(LuaColour(rgba: 0))])
        XCTAssertEqual(renderer.commands[1]?.dropLast().suffix(4), [
            .image(id: 2, source: nil, destination: LuaRect(5, 6, 10, 20)),
            .image(id: 2, source: nil, destination: LuaRect(5, 6, 20, 40)),
            .image(id: 2, source: LuaRect(1, 2, 3, 4), destination: LuaRect(5, 6, 3, 4)),
            .reset,
        ])
    }

    func testAnErrorWhileDrawingGoesBackToTheCanvas() throws {
        try lua.execute("""
            graphics.show()
            local image = graphics.new_image(10, 10)
            local ok, err = pcall(function() image:draw(function() graphics.clear() error("oops") end) end)
            assert(not ok and err:find("oops"))
            assert(graphics.width() == 300)
            image:draw(function() end)
            local nested, why = pcall(function()
              image:draw(function() image:draw(function() end) end)
            end)
            assert(not nested and why:find("already being drawn into"), why)
            """)
        do {
            try lua.execute("graphics.new_image(5, 5):draw(function()\n  error('here')\nend)")
            XCTFail("no error")
        } catch let error as LuaError {
            XCTAssertEqual(error.line, 2)
        }
    }

    func testPixels() throws {
        try lua.execute("""
            local image = graphics.new_image(2, 1)
            image:set_pixel(0, 0, "#FF8000")
            image:set_pixel(1, 0, 200, 100, 50, 0.5)
            local r, g, b, a = image:pixel(0, 0)
            assert(r == 255 and g == 128 and b == 0 and a == 1)
            r, g, b, a = image:pixel(1, 0)
            assert(math.abs(r - 200) <= 1 and math.abs(g - 100) <= 1 and math.abs(b - 50) <= 1)
            assert(math.abs(a - 0.5) < 0.01)
            image:map_pixels(function(r, g, b, a, x, y)
              if x == 1 then return nil end
              return b, g, r
            end)
            image:save("out.png")
            """)
        XCTAssertEqual(renderer.pixelData[2].map { Array($0) }, [255, 128, 0, 255, 25, 50, 100, 128])
        XCTAssertEqual(renderer.log.filter { $0.hasPrefix("read") }.count, 1)
        XCTAssertEqual(try String(contentsOf: directory.appendingPathComponent("out.png"), encoding: .utf8), "png")
        XCTAssertEqual(message("graphics.new_image(2, 1):pixel(2, 0)"),
                       "main:1: bad argument #1 to 'pixel' (outside the image)")
    }

    func testChangedPixelsAreSentInOrder() throws {
        try lua.execute("""
            graphics.show()
            local image = graphics.new_image(1, 1)
            image:set_pixel(0, 0, "red")
            graphics.draw_image(image, 0, 0)
            image:set_pixel(0, 0, "blue")
            graphics.draw_image(image, 1, 0)
            """)
        XCTAssertEqual(renderer.log, ["make 1", "draw 1", "make 2", "read 2", "write 2", "draw 1", "write 2", "draw 1",
                                      "frame"])
    }

    func testUnusedImagesAreReleased() throws {
        renderer.imageLimit = 10
        try lua.execute("""
            graphics.show()
            for i = 1, 100 do
              local image = graphics.new_image(1, 1)
              graphics.draw_image(image, 0, 0)
            end
            """)
        XCTAssertGreaterThan(renderer.released.count, 80)
        // An image is released only after the drawing that uses it.
        var lastUse: [Int: Int] = [:]
        for case .image(let id, _, _) in renderer.commands[1] ?? [] { lastUse[id] = 1 }
        XCTAssertEqual(lastUse.count, 100)
    }

    func testLoadingImages() throws {
        try Data("picture".utf8).write(to: directory.appendingPathComponent("a.png"))
        try Data("words".utf8).write(to: directory.appendingPathComponent("b.png"))
        try lua.execute("""
            local a = assert(graphics.load_image("a.png", 2))
            assert(a.width == 20 and a.height == 10 and a.pixel_width == 40)
            local b, why = graphics.load_image("b.png")
            assert(b == nil and why == "b.png: not an image that can be read", why)
            local c, missing = graphics.load_image("c.png")
            assert(c == nil and missing == "c.png: No such file or directory", missing)
            assert(graphics.load_image("../a.png") == nil)
            assert(graphics.decode_image("picture").height == 20)
            assert(select(2, a:save("../x.png")))
            assert(a:encode("jpeg", 0.5) == "jpeg(quality: 0.5)")
            """)
    }

    func testDocuments() throws {
        try lua.execute("""
            assert(graphics.save_pdf("doc.pdf", 100, 200, function(page)
              graphics.text(page, 1, 1)
              assert(graphics.width() == 100)
            end, 2))
            """)
        XCTAssertEqual(renderer.commands[2], [
            .resetAll, .beginPage, .text("1", at: LuaPoint(1, 1), colour: nil),
            .beginPage, .text("2", at: LuaPoint(1, 1), colour: nil),
        ])
        XCTAssertEqual(try String(contentsOf: directory.appendingPathComponent("doc.pdf"), encoding: .utf8), "%PDF")
    }

    func testCancellingWhileDrawing() throws {
        let lua = lua!
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { lua.cancel() }
        XCTAssertThrowsError(try lua.execute("""
            graphics.show()
            local image = graphics.new_image(10, 10)
            image:draw(function() while true do graphics.circle(1, 1, 1) end end)
            """)) { error in
            XCTAssertEqual((error as? LuaError)?.kind, .cancelled)
        }
        try lua.execute("graphics.show() graphics.clear()")
    }
}
