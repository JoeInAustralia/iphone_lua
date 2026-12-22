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
              local image = graphics.new_image(w, h, scale)
              image:draw(fn)
              return function(x, y)
                local r, g, b, a = image:pixel(x, y)
                return ("%d %d %d %.1f"):format(r, g, b, a)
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
            local at = picture(20, 10, function() graphics.rect(0, 0, 5, 2, "#F00") end)
            same(at(0, 0), RED) same(at(4, 1), RED)
            same(at(5, 1), NONE) same(at(4, 2), NONE) same(at(0, 9), NONE)
            """)
    }

    func testShapesFillAndOutline() {
        check("""
            local at = picture(40, 40, function() graphics.circle(20, 20, 10, "#00F") end)
            same(at(20, 20), BLUE) same(at(12, 20), BLUE) same(at(2, 2), NONE) same(at(11, 11), NONE)
            at = picture(40, 40, function() graphics.circle(20, 20, 10, "#00F", 4) end)
            same(at(20, 20), NONE) same(at(10, 20), BLUE)
            at = picture(40, 40, function() graphics.rect(10, 10, 20, 20, "#F00", 4) end)
            same(at(20, 20), NONE) same(at(9, 20), RED) same(at(11, 20), RED) same(at(13, 20), NONE)
            at = picture(40, 40, function() graphics.rounded_rect(0, 0, 40, 40, 20, "#F00") end)
            same(at(1, 1), NONE) same(at(20, 1), RED)
            at = picture(40, 40, function() graphics.rounded_rect(0, 0, 10, 40, 500, "#F00") end)
            same(at(5, 20), RED)
            at = picture(40, 40, function() graphics.polygon({0, 0, 40, 0, 0, 40}, "#0F0") end)
            same(at(5, 5), GREEN) same(at(35, 35), NONE)
            at = picture(40, 40, function() graphics.line(0, 20, 40, 20, "#0F0", 4) end)
            same(at(20, 19), GREEN) same(at(20, 21), GREEN) same(at(20, 25), NONE)
            at = picture(40, 40, function() graphics.ellipse(20, 20, 18, 5, "#0F0") end)
            same(at(5, 20), GREEN) same(at(20, 5), NONE)
            """)
    }

    func testAnglesGoClockwise() {
        check("""
            -- from pointing right to pointing down: the lower right quarter
            local at = picture(40, 40, function() graphics.sector(20, 20, 18, 0, math.pi / 2, "#F00") end)
            same(at(28, 28), RED) same(at(28, 12), NONE) same(at(12, 28), NONE) same(at(12, 12), NONE)
            at = picture(40, 40, function() graphics.sector(20, 20, 18, 0, -math.pi / 2, "#F00") end)
            same(at(28, 12), RED) same(at(28, 28), NONE)
            at = picture(40, 40, function() graphics.arc(20, 20, 15, 0, math.pi, "#F00", 6) end)
            same(at(20, 35), RED) same(at(20, 5), NONE) same(at(20, 20), NONE)
            at = picture(40, 40, function() graphics.sector(20, 20, 18, 0, 100, "#F00") end)
            same(at(12, 12), RED)
            at = picture(40, 40, function()
              graphics.translate(20, 20) graphics.rotate(math.pi / 2)
              graphics.rect(5, -2, 10, 4, "#F00")
            end)
            same(at(20, 30), RED) same(at(30, 20), NONE)
            at = picture(40, 40, function()
              graphics.rotate(math.pi, 20, 20)
              graphics.rect(0, 0, 10, 10, "#F00")
            end)
            same(at(35, 35), RED) same(at(5, 5), NONE)
            """)
    }

    func testPushPopScaleAndClip() {
        check("""
            local at = picture(40, 40, function()
              graphics.set_colour("#F00")
              graphics.push()
              graphics.scale(2)
              graphics.clip(0, 0, 5, 5)
              graphics.set_colour("#00F")
              graphics.rect(0, 0, 20, 20)
              graphics.pop()
              graphics.rect(30, 30, 5, 5)
            end)
            same(at(9, 9), BLUE) same(at(11, 11), NONE) same(at(32, 32), RED)
            """)
    }

    func testClearIgnoresTransformationsAndReplaces() {
        check("""
            local at = picture(10, 10, function()
              graphics.clear("#F00")
              graphics.translate(5, 5) graphics.rotate(1)
              graphics.set_alpha(0.1)
              graphics.clear("#00F8")
            end)
            same(at(0, 0), "0 0 255 0.5") same(at(9, 9), "0 0 255 0.5")
            """)
    }

    func testTransparencyAndBlending() {
        check("""
            local at = picture(10, 10, function()
              graphics.clear("#F00") graphics.set_blend("add") graphics.rect(0, 0, 10, 10, "#0F0")
            end)
            same(at(5, 5), "255 255 0 1.0")
            at = picture(10, 10, function()
              graphics.clear("#F00") graphics.set_blend("erase") graphics.rect(0, 0, 5, 10, "black")
            end)
            same(at(2, 5), NONE) same(at(7, 5), RED)
            at = picture(10, 10, function()
              graphics.set_alpha(0.5) graphics.rect(0, 0, 10, 10, "#F00")
            end)
            same(at(5, 5), "255 0 0 0.5")
            """)
    }

    func testDashes() {
        check("""
            local at = picture(40, 10, function()
              graphics.set_dash(10, 10)
              graphics.line(0, 5, 40, 5, "#F00", 4)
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
                for x = x0, x1 - 1 do n = n + select(4, image:pixel(x, y)) end
              end
              return n
            end
            local width, height
            local _, image = picture(100, 100, function()
              graphics.set_font(80, "Helvetica")
              width, height = graphics.text_size("L")
              graphics.text("L", 20, 0)
            end)
            assert(width > 30 and width < 60, width)
            assert(height > 70 and height < 110, height)
            local right = 20 + width // 1 | 0
            local middle = (20 + right) // 2
            assert(ink(image, middle, 50, right, 90) > ink(image, middle, 5, right, 45) + 50, "upside down")
            assert(ink(image, 0, 0, 18, 100) == 0, "left of the text")

            _, image = picture(100, 100, function()
              graphics.set_font(40, "Helvetica")
              graphics.set_text_align("right", "bottom")
              graphics.text("HH", 50, 50, "#F00")
            end)
            assert(ink(image, 0, 0, 50, 50) > 100)
            assert(ink(image, 52, 0, 100, 100) == 0 and ink(image, 0, 51, 100, 100) == 0)

            picture(10, 10, function()
              local w1, h1 = graphics.text_size("ab")
              local w2, h2 = graphics.text_size("ab\\nabcd")
              assert(w2 > w1 and math.abs(h2 - 2 * h1) < 0.01)
              graphics.set_font(20, "monospaced", "bold")
              assert(graphics.text_size("ii") == graphics.text_size("WW"))
              graphics.set_font(20, "system", "bold italic")
              graphics.text("x", 0, 0)
              assert(not pcall(graphics.set_font, 20, "No Such Font"))
              graphics.set_font(20, "Georgia")
            end)
            """)
    }

    func testImages() {
        check("""
            local _, tile = picture(10, 10, function()
              graphics.rect(0, 0, 10, 5, "#F00")    -- red over blue
              graphics.rect(0, 5, 10, 5, "#00F")
            end)
            local at = picture(60, 40, function()
              graphics.set_smoothing(false)
              graphics.draw_image(tile, 0, 0)
              graphics.draw_image(tile, 20, 0, 20)
              graphics.draw_image(tile, 10, 40, 10, -10)          -- upside down
              graphics.draw_image_part(tile, 0, 5, 10, 5, 50, 0)  -- the blue half
              graphics.draw_image_part(tile, 0, 5, 10, 10, 50, 20)  -- half outside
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
            local at, image = picture(10, 10, function() graphics.rect(5, 5, 5, 5, "#F00") end, 3)
            assert(image.pixel_width == 30)
            same(at(15, 15), RED) same(at(14, 14), NONE)
            same(picture(10, 10, function() graphics.draw_image(image, 0, 0) end)(7, 7), RED)
            """)
    }

    func testChangedPixelsAreDrawn() {
        check("""
            local image = graphics.new_image(4, 4)
            image:set_pixel(1, 2, "#0F0")
            local copy
            local at = picture(4, 4, function()
              graphics.draw_image(image, 0, 0)
              copy = graphics.snapshot()
              graphics.clear("#F00")
            end)
            same(at(1, 2), RED)
            local r, g, b = copy:pixel(1, 2)
            assert(r == 0 and g == 255 and b == 0, "the snapshot keeps the older picture")
            """)
    }

    func testSavingAndLoading() throws {
        check("""
            local _, image = picture(20, 10, function()
              graphics.rect(0, 0, 10, 10, "#F00")
            end)
            assert(image:save("a.png")) assert(image:save("a.jpg", 1))
            local png = assert(graphics.load_image("a.png"))
            assert(png.width == 20 and png.height == 10)
            assert(png:pixel(5, 5) == 255 and select(4, png:pixel(15, 5)) == 0)
            local jpg = assert(graphics.load_image("a.jpg"))
            local r, g, b, a = jpg:pixel(15, 5)
            assert(r > 245 and g > 245 and b > 245 and a == 1, "transparent parts are white")
            r, g, b = jpg:pixel(3, 5)
            assert(r > 230 and g < 30 and b < 30)
            assert(graphics.decode_image(png:encode()).width == 20)
            assert(graphics.decode_image("nonsense") == nil)
            """)
    }

    func testDocuments() throws {
        check("""
            assert(graphics.save_pdf("doc.pdf", 200, 100, function(page)
              graphics.clear("#00F")
              graphics.push()
              graphics.translate(10, 10)
              graphics.rect(0, 0, 20, 20, page == 1 and "#F00" or "#0F0")
              graphics.text("Page " .. page, 0, 40)
            end, 2))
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
            for i = 1, 40 do graphics.new_image(4000, 4000) end
            local kept = {}
            local ok, why = pcall(function()
              for i = 1, 40 do kept[i] = graphics.new_image(4000, 4000) end
            end)
            assert(not ok and why:find("not enough memory"), why)
            """)
    }

    func testDrawingAFrameIsFast() throws {
        // A frame of a busy game on an iPhone's screen. Drawing at 60 frames
        // a second leaves 16 ms; the limit is loose for slow test machines.
        let started = Date()
        check("""
            local image = graphics.new_image(393, 760, 3)
            for frame = 1, 30 do
              image:draw(function()
                graphics.clear("black")
                for i = 1, 300 do
                  graphics.circle(i * 37 % 393, i * 91 % 760, 8, graphics.hsb(i, 1, 1))
                end
                graphics.text("Score 100", 20, 20, "white")
              end)
            end
            """)
        let perFrame = Date().timeIntervalSince(started) / 30
        print("Graphics frame: \(perFrame * 1000) ms")
        XCTAssertLessThan(perFrame, 0.25)
    }
}
#endif
