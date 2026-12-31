#if canImport(CoreGraphics)
import CoreGraphics
import Foundation
import LuaRuntime
import XCTest

/// Draws with Core Graphics and looks at the pixels.
final class CoreGraphicsRendererTests: XCTestCase {
    private var directory: URL!
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("graphics-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        lua = try LuaInterpreter(configuration: LuaConfiguration(timeLimit: 20, fileAccess: [LuaFileAccess(directory)]))
        try lua.execute("""
            -- Makes an image, draws into it, and gives a function that reads a
            -- pixel as "r g b a", rounded to tens to allow for smoothing.
            function picture(w, h, fn, scale)
              local image = graphics.new_image({size = {w, h}, scale = scale})
              image:draw(fn)
              return function(x, y)
                local c = image:pixel({x, y})
                return ("%d %d %d %.1f"):format(c.red, c.green, c.blue, c.alpha)
              end, image
            end
            function same(got, wanted, what)
              if got ~= wanted then
                error((what or "pixel") .. ": expected " .. wanted .. ", got " .. got, 2)
              end
            end
            RED, GREEN, BLUE = "255 0 0 1.0", "0 255 0 1.0", "0 0 255 1.0"
            NONE = "0 0 0 0.0"
            """)
    }

    override func tearDown() {
        lua = nil
        try? FileManager.default.removeItem(at: directory)
    }

    private func check(_ code: String, file: StaticString = #filePath, line: UInt = #line) {
        do {
            try lua.execute(code, chunkName: "test")
        } catch {
            XCTFail("\(error)", file: file, line: line)
        }
    }

    func testOriginIsAtTheTopLeft() {
        check("""
            local at = picture(20, 10, function() graphics.rect({x = 0, y = 0, width = 5, height = 2, colour = "#F00"}) end)
            same(at(0, 0), RED) same(at(4, 1), RED)
            same(at(5, 1), NONE) same(at(4, 2), NONE) same(at(0, 9), NONE)
            """)
    }

    func testShapesFillAndOutline() {
        check("""
            local at = picture(40, 40, function() graphics.circle({center = {20, 20}, radius = 10, colour = "#00F"}) end)
            same(at(20, 20), BLUE) same(at(12, 20), BLUE) same(at(2, 2), NONE) same(at(11, 11), NONE)
            at = picture(40, 40, function() graphics.circle({center = {20, 20}, radius = 10, colour = "#00F", line_width = 4}) end)
            same(at(20, 20), NONE) same(at(10, 20), BLUE)
            at = picture(40, 40, function() graphics.rect({x = 10, y = 10, width = 20, height = 20, colour = "#F00", line_width = 4}) end)
            same(at(20, 20), NONE) same(at(9, 20), RED) same(at(11, 20), RED) same(at(13, 20), NONE)
            at = picture(40, 40, function() graphics.rounded_rect({x = 0, y = 0, width = 40, height = 40, corner_radius = 20, colour = "#F00"}) end)
            same(at(1, 1), NONE) same(at(20, 1), RED)
            at = picture(40, 40, function() graphics.rounded_rect({x = 0, y = 0, width = 10, height = 40, corner_radius = 500, colour = "#F00"}) end)
            same(at(5, 20), RED)
            at = picture(40, 40, function() graphics.polygon({points = {{0, 0}, {40, 0}, {0, 40}}, colour = "#0F0"}) end)
            same(at(5, 5), GREEN) same(at(35, 35), NONE)
            at = picture(40, 40, function() graphics.line({from = {0, 20}, to = {40, 20}, colour = "#0F0", line_width = 4}) end)
            same(at(20, 19), GREEN) same(at(20, 21), GREEN) same(at(20, 25), NONE)
            at = picture(40, 40, function() graphics.ellipse({center = {20, 20}, radii = {18, 5}, colour = "#0F0"}) end)
            same(at(5, 20), GREEN) same(at(20, 5), NONE)
            """)
    }

    func testAnglesGoClockwise() {
        check("""
            -- from pointing right to pointing down: the lower right quarter
            local at = picture(40, 40, function() graphics.sector({center = {20, 20}, radius = 18, start_angle = 0, end_angle = math.pi / 2, colour = "#F00"}) end)
            same(at(28, 28), RED) same(at(28, 12), NONE) same(at(12, 28), NONE) same(at(12, 12), NONE)
            at = picture(40, 40, function() graphics.sector({center = {20, 20}, radius = 18, start_angle = 0, end_angle = -math.pi / 2, colour = "#F00"}) end)
            same(at(28, 12), RED) same(at(28, 28), NONE)
            at = picture(40, 40, function() graphics.arc({center = {20, 20}, radius = 15, start_angle = 0, end_angle = math.pi, colour = "#F00", line_width = 6}) end)
            same(at(20, 35), RED) same(at(20, 5), NONE) same(at(20, 20), NONE)
            at = picture(40, 40, function() graphics.sector({center = {20, 20}, radius = 18, start_angle = 0, end_angle = 100, colour = "#F00"}) end)
            same(at(12, 12), RED)
            at = picture(40, 40, function()
              graphics.translate({20, 20}) graphics.rotate(math.pi / 2)
              graphics.rect({x = 5, y = -2, width = 10, height = 4, colour = "#F00"})
            end)
            same(at(20, 30), RED) same(at(30, 20), NONE)
            at = picture(40, 40, function()
              graphics.rotate({math.pi, around = {20, 20}})
              graphics.rect({x = 0, y = 0, width = 10, height = 10, colour = "#F00"})
            end)
            same(at(35, 35), RED) same(at(5, 5), NONE)
            """)
    }

    func testPushPopScaleAndClip() {
        check("""
            local at = picture(40, 40, function()
              graphics.set_colour("#F00")
              graphics.push()
              graphics.scale({2})
              graphics.clip({x = 0, y = 0, width = 5, height = 5})
              graphics.set_colour("#00F")
              graphics.rect({x = 0, y = 0, width = 20, height = 20})
              graphics.pop()
              graphics.rect({x = 30, y = 30, width = 5, height = 5})
            end)
            same(at(9, 9), BLUE) same(at(11, 11), NONE) same(at(32, 32), RED)
            """)
    }

    func testClearIgnoresTransformationsAndReplaces() {
        check("""
            local at = picture(10, 10, function()
              graphics.clear("#F00")
              graphics.translate({5, 5}) graphics.rotate(1)
              graphics.set_alpha(0.1)
              graphics.clear("#00F8")
            end)
            same(at(0, 0), "0 0 255 0.5") same(at(9, 9), "0 0 255 0.5")
            """)
    }

    func testTransparencyAndBlending() {
        check("""
            local at = picture(10, 10, function()
              graphics.clear("#F00") graphics.set_blend("add") graphics.rect({x = 0, y = 0, width = 10, height = 10, colour = "#0F0"})
            end)
            same(at(5, 5), "255 255 0 1.0")
            at = picture(10, 10, function()
              graphics.clear("#F00") graphics.set_blend("erase") graphics.rect({x = 0, y = 0, width = 5, height = 10, colour = "black"})
            end)
            same(at(2, 5), NONE) same(at(7, 5), RED)
            at = picture(10, 10, function()
              graphics.set_alpha(0.5) graphics.rect({x = 0, y = 0, width = 10, height = 10, colour = "#F00"})
            end)
            same(at(5, 5), "255 0 0 0.5")
            """)
    }

    func testDashes() {
        check("""
            local at = picture(40, 10, function()
              graphics.set_dash({10, 10})
              graphics.line({from = {0, 5}, to = {40, 5}, colour = "#F00", line_width = 4})
            end)
            same(at(5, 5), RED) same(at(15, 5), NONE) same(at(25, 5), RED)
            """)
    }

    func testTextIsUprightAndAligned() {
        check("""
            -- 'L' has its foot at the bottom right.
            local function ink(image, x0, y0, x1, y1)
              local n = 0
              for y = y0, y1 - 1 do
                for x = x0, x1 - 1 do n = n + image:pixel({x, y}).alpha end
              end
              return n
            end
            local width, height
            local _, image = picture(100, 100, function()
              graphics.set_font({"Helvetica", size = 80})
              local size = graphics.text_size("L")
              width, height = size.width, size.height
              graphics.text({"L", at = {20, 0}})
            end)
            assert(width > 30 and width < 60, width)
            assert(height > 70 and height < 110, height)
            local right = 20 + width // 1 | 0
            local middle = (20 + right) // 2
            assert(ink(image, middle, 50, right, 90) > ink(image, middle, 5, right, 45) + 50, "upside down")
            assert(ink(image, 0, 0, 18, 100) == 0, "left of the text")

            _, image = picture(100, 100, function()
              graphics.set_font({"Helvetica", size = 40})
              graphics.set_text_align({horizontal = "right", vertical = "bottom"})
              graphics.text({"HH", at = {50, 50}, colour = "#F00"})
            end)
            assert(ink(image, 0, 0, 50, 50) > 100)
            assert(ink(image, 52, 0, 100, 100) == 0 and ink(image, 0, 51, 100, 100) == 0)

            picture(10, 10, function()
              local one = graphics.text_size("ab")
              local two = graphics.text_size("ab\\nabcd")
              assert(two.width > one.width and math.abs(two.height - 2 * one.height) < 0.01)
              graphics.set_font({"monospaced", size = 20, style = "bold"})
              assert(graphics.text_size("ii").width == graphics.text_size("WW").width)
              graphics.set_font({"system", size = 20, style = "bold italic"})
              graphics.text({"x", at = {0, 0}})
              assert(not pcall(graphics.set_font, {"No Such Font", size = 20}))
              graphics.set_font({"Georgia", size = 20})
            end)
            """)
    }

    func testImages() {
        check("""
            local _, tile = picture(10, 10, function()
              graphics.rect({x = 0, y = 0, width = 10, height = 5, colour = "#F00"})    -- red over blue
              graphics.rect({x = 0, y = 5, width = 10, height = 5, colour = "#00F"})
            end)
            local at = picture(60, 40, function()
              graphics.set_smoothing(false)
              graphics.draw_image({tile, at = {0, 0}})
              graphics.draw_image({tile, at = {20, 0}, width = 20})
              graphics.draw_image({tile, at = {10, 40}, width = 10, height = -10})          -- upside down
              graphics.draw_image_part({tile, part = {x = 0, y = 5, width = 10, height = 5}, at = {50, 0}})  -- the blue half
              graphics.draw_image_part({tile, part = {x = 0, y = 5, width = 10, height = 10}, at = {50, 20}})  -- half outside
            end)
            same(at(5, 2), RED, "upright") same(at(5, 7), BLUE, "upright") same(at(5, 12), NONE)
            same(at(35, 8), RED, "enlarged") same(at(35, 18), BLUE, "enlarged")
            same(at(15, 32), BLUE, "mirrored") same(at(15, 38), RED, "mirrored")
            same(at(55, 2), BLUE, "part") same(at(55, 7), NONE, "part")
            same(at(55, 22), BLUE, "part outside") same(at(55, 27), NONE, "part outside")
            """)
    }

    func testImageScale() {
        check("""
            local at, image = picture(10, 10, function() graphics.rect({x = 5, y = 5, width = 5, height = 5, colour = "#F00"}) end, 3)
            assert(image.pixel_width == 30)
            same(at(15, 15), RED) same(at(14, 14), NONE)
            same(picture(10, 10, function() graphics.draw_image({image, at = {0, 0}}) end)(7, 7), RED)
            """)
    }

    func testChangedPixelsAreDrawn() {
        check("""
            local image = graphics.new_image({size = {4, 4}})
            image:set_pixel({at = {1, 2}, colour = "#0F0"})
            local copy
            local at = picture(4, 4, function()
              graphics.draw_image({image, at = {0, 0}})
              copy = graphics.snapshot()
              graphics.clear("#F00")
            end)
            same(at(1, 2), RED)
            local c = copy:pixel({1, 2})
            assert(c.red == 0 and c.green == 255 and c.blue == 0, "the snapshot keeps the older picture")
            """)
    }

    func testSavingAndLoading() throws {
        check("""
            local _, image = picture(20, 10, function()
              graphics.rect({x = 0, y = 0, width = 10, height = 10, colour = "#F00"})
            end)
            assert(image:save("a.png")) assert(image:save({"a.jpg", quality = 1}))
            local png = assert(graphics.load_image("a.png"))
            assert(png.width == 20 and png.height == 10)
            assert(png:pixel({5, 5}).red == 255 and png:pixel({15, 5}).alpha == 0)
            local jpg = assert(graphics.load_image("a.jpg"))
            local c = jpg:pixel({15, 5})
            assert(c.red > 245 and c.green > 245 and c.blue > 245 and c.alpha == 1, "transparent parts are white")
            c = jpg:pixel({3, 5})
            assert(c.red > 230 and c.green < 30 and c.blue < 30)
            assert(graphics.decode_image(png:encode()).width == 20)
            assert(graphics.decode_image("nonsense") == nil)
            """)
    }

    func testDocuments() throws {
        check("""
            assert(graphics.save_pdf({"doc.pdf", size = {200, 100}, draw = function(page)
              graphics.clear("#00F")
              graphics.push()
              graphics.translate({10, 10})
              graphics.rect({x = 0, y = 0, width = 20, height = 20, colour = page == 1 and "#F00" or "#0F0"})
              graphics.text({"Page " .. page, at = {0, 40}})
            end, pages = 2}))
            """)
        let url = directory.appendingPathComponent("doc.pdf")
        let document = try XCTUnwrap(CGPDFDocument(url as CFURL))
        XCTAssertEqual(document.numberOfPages, 2)
        let page = try XCTUnwrap(document.page(at: 2))
        XCTAssertEqual(page.getBoxRect(.mediaBox).size, CGSize(width: 200, height: 100))
        // The square is near the top left of the page.
        let context = try XCTUnwrap(CGContext(data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 800,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.drawPDFPage(page)
        let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        func colour(_ x: Int, _ y: Int) -> [UInt8] { (0..<3).map { bytes[y * 800 + x * 4 + $0] } }
        XCTAssertGreaterThan(colour(20, 20)[1], 200)
        XCTAssertLessThan(colour(20, 20)[2], 60)
        XCTAssertGreaterThan(colour(20, 80)[2], 200)
    }

    func testMemoryIsLimited() {
        check("""
            -- Far more than the limit, but only one at a time is in use.
            for i = 1, 40 do graphics.new_image({size = {4000, 4000}}) end
            local kept = {}
            local ok, why = pcall(function()
              for i = 1, 40 do kept[i] = graphics.new_image({size = {4000, 4000}}) end
            end)
            assert(not ok and why:find("not enough memory"), why)
            """)
    }

    func testDrawingAFrameIsFast() throws {
        // A frame of a busy game on an iPhone's screen. Drawing at 60 frames
        // a second leaves 16 ms; the limit is loose for slow test machines.
        let started = Date()
        check("""
            local image = graphics.new_image({size = {393, 760}, scale = 3})
            for frame = 1, 30 do
              image:draw(function()
                graphics.clear("black")
                for i = 1, 300 do
                  graphics.circle({center = {i * 37 % 393, i * 91 % 760}, radius = 8, colour = graphics.hsb({i, 1, 1})})
                end
                graphics.text({"Score 100", at = {20, 20}, colour = "white"})
              end)
            end
            """)
        let perFrame = Date().timeIntervalSince(started) / 30
        print("Graphics frame: \(perFrame * 1000) ms")
        XCTAssertLessThan(perFrame, 0.25)
    }
}
#endif
