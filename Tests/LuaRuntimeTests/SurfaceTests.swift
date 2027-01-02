import CLua
import Foundation
import XCTest
@testable import LuaRuntime

/// Height and normal maps, from made-up distances and photos.
final class SurfaceTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("surface-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func make(_ camera: FakeCamera) throws -> LuaInterpreter {
        let sensing = LuaSensing(motion: nil, microphone: FakeMicrophone(), camera: camera, started: 0)
        return try LuaInterpreter(configuration: LuaConfiguration(
            timeLimit: 60, fileAccess: [LuaFileAccess(directory)], sensing: sensing))
    }

    private func message(_ lua: LuaInterpreter, _ code: String) -> String {
        do {
            return try outcome(lua, code)
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    // MARK: Scenes

    /// A tilted wall, 30 cm away, with a ball 6 mm high sticking out.
    private func wall(width: Int = 200, height: Int = 150, tilt: Double = 0.3, noise: Double = 0,
                      gap: ClosedRange<Int>? = nil) -> LuaDepthMap {
        let focal = 250.0, center = (Double(width - 1) / 2, Double(height - 1) / 2)
        var seed: UInt64 = 5
        var distances = [Float]()
        for y in 0..<height {
            for x in 0..<width {
                let u = (Double(x) - center.0) / focal, v = (Double(y) - center.1) / focal
                // Where the ray meets the plane z = 0.3 + tilt x, and then the bump on it.
                var z = 0.3 / (1 - tilt * u)
                let r = hypot(Double(x) - center.0, Double(y) - center.1) / 30
                // Along the plane's normal, which a ray crosses at an angle.
                if r < 1 { z -= 0.006 * (1 - r * r) * (1 + tilt * tilt).squareRoot() / (1 - tilt * u) }
                _ = v
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                z += noise * (Double(seed >> 40) / Double(1 << 24) - 0.5)
                distances.append(gap.map { $0.contains(x) && (10..<20).contains(y) } == true ? .nan : Float(z))
            }
        }
        return LuaDepthMap(width: width, height: height, distances: distances, focalLength: focal)
    }

    /// Heights in pixels: gentle waves and a ridge.
    private func bumps(_ x: Double, _ y: Double) -> Double {
        3 * sin(x / 9) * cos(y / 7) + 4 * exp(-pow((x - 60) / 8, 2))
    }

    /// A matt surface with a pattern, lit from `angle` and `height` degrees,
    /// by a lamp that is brighter on its own side.
    private func photo(_ width: Int, _ height: Int, _ angle: Double, _ up: Double, strength: Double,
                       falloff: Double = 0) -> LuaPhotoLight {
        let a = angle * .pi / 180, e = up * .pi / 180
        let light = (sin(a) * cos(e), cos(a) * cos(e), sin(e))
        var values = [Float]()
        for y in 0..<height {
            for x in 0..<width {
                let x0 = Double(x), y0 = Double(y)
                let p = bumps(x0 + 0.5, y0) - bumps(x0 - 0.5, y0), q = bumps(x0, y0 + 0.5) - bumps(x0, y0 - 0.5)
                let shade = (-p * light.0 + q * light.1 + light.2) / (1 + p * p + q * q).squareRoot()
                let side = (x0 / Double(width) - 0.5) * sin(a) - (y0 / Double(height) - 0.5) * cos(a)
                let paint = (x / 10 + y / 10) % 2 == 0 ? 0.9 : 0.7
                values.append(Float(max(shade, 0) * strength * paint * (1 + falloff * side)))
            }
        }
        return LuaPhotoLight(width: width, height: height, values: values)
    }

    // MARK: Files

    /// Reads the files that relief.c writes; returns the samples.
    private func png(_ name: String) throws -> (width: Int, height: Int, bits: Int, samples: [Int]) {
        let bytes = [UInt8](try Data(contentsOf: directory.appendingPathComponent(name)))
        XCTAssertEqual(Array(bytes[0..<8]), [137, 80, 78, 71, 13, 10, 26, 10])
        func number(_ at: Int) -> Int { bytes[at..<(at + 4)].reduce(0) { $0 << 8 | Int($1) } }
        var at = 8, packed = [UInt8](), names = [String]()
        while at < bytes.count {
            let length = number(at)
            let name = String(decoding: bytes[(at + 4)..<(at + 8)], as: UTF8.self)
            names.append(name)
            if name == "IDAT" { packed += bytes[(at + 8)..<(at + 8 + length)] }
            let sum = Array(bytes[(at + 4)..<(at + 8 + length)])
            XCTAssertEqual(Int(luart_crc32(0, sum, sum.count)), number(at + 8 + length))
            at += length + 12
        }
        XCTAssertEqual(names, ["IHDR", "IDAT", "IEND"])
        let width = number(16), height = number(20), bits = Int(bytes[24]), channels = bytes[25] == 2 ? 3 : 1
        let pixel = channels * bits / 8, row = width * pixel + 1
        // Without zlib's header.
        let body = Array(packed.dropFirst(2))
        var raw = [UInt8](repeating: 0, count: row * height)
        var taken = body.count, made = raw.count
        let stream = luart_deflate_new(0)
        defer { luart_deflate_free(stream) }
        XCTAssertGreaterThanOrEqual(luart_deflate_run(stream, body, &taken, &raw, &made, 1), 0)
        XCTAssertEqual(made, raw.count)
        var samples = [Int]()
        for y in 0..<height {
            XCTAssertEqual(raw[y * row], 1)
            for i in (y * row + 1 + pixel)..<((y + 1) * row) { raw[i] = raw[i] &+ raw[i - pixel] }
            var i = y * row + 1
            while i < (y + 1) * row {
                samples.append(bits == 16 ? Int(raw[i]) << 8 | Int(raw[i + 1]) : Int(raw[i]))
                i += bits / 8
            }
        }
        return (width, height, bits, samples)
    }

    // MARK: Depth

    func testHeightsAboveATiltedWall() throws {
        let camera = FakeCamera()
        camera.depth = wall(noise: 0.0004, gap: 20...40)
        let lua = try make(camera)
        let result = try lua.execute("""
            s = assert(camera.depth({camera = "front", frames = 12}))
            local range = s:height_range({smooth = 1})
            local function mm(x, y) return s:height_at({x, y}) * 1000 end
            assert(math.abs(mm(0.5, 0.5) - 6) < 0.4, mm(0.5, 0.5))
            assert(math.abs(mm(0.05, 0.1)) < 0.4 and math.abs(mm(0.95, 0.9)) < 0.4)
            assert(math.abs(mm(0.15, 0.1)) < 0.4, "the gap is filled")
            assert(math.abs(range.highest - 0.006) < 0.0005 and math.abs(range.lowest) < 0.0005, range.highest)
            assert(math.abs(range.difference - (range.highest - range.lowest)) < 1e-9)
            -- Tilted: the right is farther, and lower.
            local sloped = s:height_range({flatten = false})
            assert(sloped.difference > 0.05, sloped.difference)
            return s.pixel_width, s.pixel_height, s.is_measured, s:distance_at({0.15, 0.1}),
              math.abs(s:distance_at({0.5, 0.5}) - 0.294) < 0.001, s:distance_at({0, 0.5}) < s:distance_at({1, 0.5})
            """)
        XCTAssertEqual(result, [.integer(200), .integer(150), .boolean(true), .nil, .boolean(true), .boolean(true)])
        XCTAssertEqual(camera.log, ["depth front 12"], "the camera itself stays off")
    }

    func testMaps() throws {
        let camera = FakeCamera()
        camera.depth = wall(tilt: 0)
        let lua = try make(camera)
        XCTAssertEqual(try lua.execute("""
            s = assert(camera.depth())
            return s:save_height_map("h.png"), s:save_height_map({"scaled.png", black = 0, white = 0.012}),
              s:save_normal_map("n.png"), s:save_normal_map({"flipped.png", flip_green = true, strength = 2})
            """), [.string("h.png"), .string("scaled.png"), .string("n.png"), .string("flipped.png")])
        let map = try png("h.png")
        XCTAssertEqual([map.width, map.height, map.bits, map.samples.count], [200, 150, 16, 30000])
        XCTAssertEqual(map.samples[75 * 200 + 100], 65535, accuracy: 300)
        XCTAssertEqual(map.samples[0], 0, accuracy: 300)
        XCTAssertGreaterThan(Set(map.samples).count, 256, "gentle slopes have no steps")
        XCTAssertEqual(try png("scaled.png").samples[75 * 200 + 100], 32768, accuracy: 400)

        let normals = try png("n.png"), flipped = try png("flipped.png")
        XCTAssertEqual([normals.bits, normals.samples.count], [8, 90000])
        func normal(_ map: [Int], _ x: Int, _ y: Int) -> [Int] { Array(map[((y * 200 + x) * 3)..<((y * 200 + x) * 3 + 3)]) }
        for value in normal(normals.samples, 5, 5).prefix(2) { XCTAssertEqual(value, 128, accuracy: 1) }
        XCTAssertEqual(normal(normals.samples, 5, 5)[2], 255, accuracy: 1)
        // The bump's right side faces right, and its top faces up.
        XCTAssertGreaterThan(normal(normals.samples, 120, 75)[0], 150)
        XCTAssertLessThan(normal(normals.samples, 80, 75)[0], 105)
        XCTAssertGreaterThan(normal(normals.samples, 100, 55)[1], 150)
        XCTAssertLessThan(normal(normals.samples, 100, 95)[1], 105)
        XCTAssertLessThan(normal(flipped.samples, 100, 55)[1], 105)
        XCTAssertGreaterThan(normal(flipped.samples, 120, 75)[0], normal(normals.samples, 120, 75)[0])
        // At this spot the slope is 2/3 x 6 mm per radius: 30 pixels of 0.3 m / 250.
        let slope = 2 * (20.0 / 30) * 0.006 / (30 * 0.3 / 250), size = (1 + slope * slope).squareRoot()
        XCTAssertEqual(Double(normal(normals.samples, 120, 75)[0]), (slope / size + 1) / 2 * 255, accuracy: 4)
    }

    func testDepthFailuresAndArea() throws {
        let camera = FakeCamera()
        let lua = try make(camera)
        XCTAssertEqual(message(lua, "camera.depth()"), "this iPhone has no LiDAR scanner [unsupported]")
        XCTAssertEqual(camera.log, ["depth back 30"])
        XCTAssertTrue(message(lua, "camera.depth({camera = 'left'})").hasPrefix("main:1: there is no camera 'left'"))
        XCTAssertEqual(message(lua, "camera.depth({frames = 0})"), "main:1: 'frames' must be from 1 to 300, not 0")
        camera.depth = LuaDepthMap(width: 20, height: 10, distances: [Float](repeating: 0, count: 200), focalLength: 20)
        XCTAssertTrue(message(lua, "camera.depth()").hasSuffix("[failed]"))
        camera.depth = wall()
        try lua.execute("camera.set({camera = 'front'})")
        XCTAssertEqual(try lua.execute("""
            local s = camera.depth({area = {x = 0.25, y = 0.25, width = 0.5, height = 0.5}})
            return s.pixel_width, s.pixel_height, math.abs(s:distance_at({0.5, 0.5}) - 0.294) < 0.001
            """), [.integer(100), .integer(76), .boolean(true)])
        XCTAssertEqual(camera.log.last, "depth front 30")
        XCTAssertEqual(message(lua, "camera.depth():save_height_map('a.jpg')"),
                       "main:1: surface:save_height_map: 'path': the name must end in .png")
        XCTAssertEqual(message(lua, "camera.depth():save_height_map('../a.png')").suffix(19), "[permission_denied]")
        XCTAssertTrue(message(lua, "camera.depth():height_at({2, 0})").contains("must be from 0 to 1"))
        XCTAssertTrue(message(lua, "camera.depth().height_range()").contains("with a colon"))
        camera.isAllowed = false
        XCTAssertTrue(message(lua, "camera.depth()").hasSuffix("[permission_denied]"))
    }

    func testDepthMapsAndSums() throws {
        let map = LuaDepthMap(width: 3, height: 2, distances: [1, 2, 3, 4, 5, 6], focalLength: 9, centerX: 2, centerY: 0)
        let turned = map.rotated(by: 90)
        XCTAssertEqual([turned.width, turned.height], [2, 3])
        XCTAssertEqual(turned.distances, [4, 1, 5, 2, 6, 3])
        // The center is at the same value, 3.
        XCTAssertEqual([turned.centerX, turned.centerY], [1, 2])
        XCTAssertEqual(turned.rotated(by: 270), map)

        let sum = try XCTUnwrap(LuaDepthSum(width: 2, height: 2))
        // Rows are padded.
        for row in [[1, 2, 9, .nan, 1, 9], [3, .nan, 9, .nan, 2, 9], [2, 0, 9, .infinity, 3, 9]] as [[Float]] {
            row.withUnsafeBytes { sum.add($0.baseAddress!, bytesPerRow: 12) }
        }
        XCTAssertEqual(sum.frames, 3)
        XCTAssertEqual(sum.average, [2, 0, 0, 2])
    }

    // MARK: Photos

    /// How alike the shape of a height map and the real one are, from -1 to
    /// 1, and how many times as high the map's is.
    private func compare(_ samples: [Int], _ width: Int, _ height: Int, _ difference: Double) -> (Double, Double) {
        // Flatten the real one in the simplest way: it has no slope to speak of.
        let real = (0..<(width * height)).map { bumps(Double($0 % width), Double($0 / width)) }
        let found = samples.map { Double($0) / 65535 * difference }
        let a = real.reduce(0, +) / Double(real.count), b = found.reduce(0, +) / Double(found.count)
        var ab = 0.0, aa = 0.0, bb = 0.0
        for (x, y) in zip(real, found) {
            ab += (x - a) * (y - b)
            aa += (x - a) * (x - a)
            bb += (y - b) * (y - b)
        }
        return (ab / (aa * bb).squareRoot(), ab / aa)
    }

    func testReliefFromPhotos() throws {
        // An odd size, and a power of two.
        for (width, height) in [(135, 101), (128, 128)] {
            for count in [3, 6] {
                let camera = FakeCamera()
                var photos = [String](), lights = [String]()
                for i in 0..<count {
                    let angle = 360 * Double(i) / Double(count) + 20, name = "p\(i).jpg"
                    try Data([1]).write(to: directory.appendingPathComponent(name))
                    // Each with its own exposure.
                    camera.photos[name] = photo(width, height, angle, 50, strength: 0.4 + 0.1 * Double(i % 3),
                                                falloff: 0.3)
                    photos.append("'\(name)'")
                    lights.append("{angle = \(angle), height = 50}")
                }
                let lua = try make(camera)
                let result = try lua.execute("""
                    local s = assert(camera.relief({photos = {\(photos.joined(separator: ", "))},
                      lights = {\(lights.joined(separator: ", "))}, width = \(width) / 1000}))
                    assert(s:save_height_map("h.png"))
                    assert(s.is_measured and s:distance_at({0.5, 0.5}) == nil)
                    return s:height_range().difference * 1000
                    """)
                guard case .number(let difference)? = result.first else { return XCTFail("\(result)") }
                let map = try png("h.png")
                XCTAssertEqual([map.width, map.height], [width, height])
                let (likeness, scale) = compare(map.samples, width, height, difference)
                XCTAssertGreaterThan(likeness, 0.97, "\(width) \(count)")
                XCTAssertEqual(scale, 1, accuracy: 0.12, "\(width) \(count)")
            }
        }
    }

    func testReliefFailures() throws {
        let camera = FakeCamera()
        for (i, angle) in [0.0, 90, 180].enumerated() {
            try Data([1]).write(to: directory.appendingPathComponent("\(i).jpg"))
            camera.photos["\(i).jpg"] = photo(40, 30, angle, 45, strength: 0.5)
        }
        try Data([1]).write(to: directory.appendingPathComponent("text.jpg"))
        let lua = try make(camera)
        try lua.execute("""
            function relief(photos, angles, more)
              local options = {photos = photos, lights = {}}
              for i, angle in ipairs(angles) do options.lights[i] = {angle = angle, height = 45} end
              for key, value in pairs(more or {}) do options[key] = value end
              return camera.relief(options)
            end
            all = {"0.jpg", "1.jpg", "2.jpg"}
            """)
        XCTAssertEqual(try lua.execute("local s = assert(relief(all, {0, 90, 180})) return s.is_measured, s.pixel_width"),
                       [.boolean(false), .integer(40)])
        XCTAssertEqual(camera.log.last, "read 1024 0.0")
        try lua.execute("assert(relief(all, {0, 90, 180}, {size = 500, area = {x = 0.5}}))")
        XCTAssertEqual(camera.log.last, "read 500 0.5")
        XCTAssertTrue(message(lua, "relief(all, {0, 0, 1})").hasSuffix("[invalid_data]"))
        XCTAssertTrue(message(lua, "relief({'0.jpg', '1.jpg', 'none.jpg'}, {0, 90, 180})").hasSuffix("[not_found]"))
        XCTAssertEqual(message(lua, "relief({'0.jpg', '1.jpg', 'text.jpg'}, {0, 90, 180})"),
                       "text.jpg: not a picture that can be read [invalid_data]")
        XCTAssertTrue(message(lua, "return relief({'0.jpg'}, {0})").contains("must be from 3 to 16 photos, not 1"))
        XCTAssertTrue(message(lua, "return relief(all, {0, 90})").contains("for each of the 3 photos"))
        XCTAssertEqual(message(lua, "camera.relief({photos = all, lights = {{angle = 1}, {}, {}}})"),
                       "main:1: light 1 must be a table such as {angle = 90, height = 45}")
        camera.photos["2.jpg"] = photo(30, 40, 180, 45, strength: 0.5)
        XCTAssertEqual(message(lua, "relief(all, {0, 90, 180})"), "2.jpg: not the same shape as 0.jpg [invalid_data]")
        camera.photos["2.jpg"] = LuaPhotoLight(width: 40, height: 30, values: [Float](repeating: 0, count: 1200))
        XCTAssertEqual(message(lua, "relief(all, {0, 90, 180})"), "photo 3 is too dark [invalid_data]")
    }

    #if canImport(ImageIO)
    /// Photos store brightness the way eyes see it; 188 of 255 is half the
    /// light.
    func testReadingPhotos() throws {
        let url = directory.appendingPathComponent("photo.png")
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        // Black, but half the light at the top left and white at the bottom right.
        context.setFillColor(CGColor(colorSpace: space, components: [0, 0, 0, 1])!)
        context.fill(CGRect(x: 0, y: 0, width: 200, height: 100))
        let half: CGFloat = 188 / 255
        context.setFillColor(CGColor(colorSpace: space, components: [half, half, half, 1])!)
        context.fill(CGRect(x: 0, y: 50, width: 100, height: 50))
        context.setFillColor(CGColor(colorSpace: space, components: [1, 1, 1, 1])!)
        context.fill(CGRect(x: 100, y: 0, width: 100, height: 50))
        // Lying on its side: to be turned clockwise by 90 degrees.
        for (orientation, size) in [(1, [100, 50]), (6, [50, 100])] {
            let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(file, context.makeImage()!,
                                       [kCGImagePropertyOrientation: orientation] as CFDictionary)
            XCTAssertTrue(CGImageDestinationFinalize(file))
            let whole = try LuaPhotoLight(contentsOf: url, area: LuaPictureBox(left: 0, top: 0, width: 1, height: 1), size: 100)
            XCTAssertEqual([whole.width, whole.height], size)
            func light(_ x: Double, _ y: Double) -> Float {
                whole.values[Int(y * Double(whole.height)) * whole.width + Int(x * Double(whole.width))]
            }
            XCTAssertEqual(light(0.25, 0.25), orientation == 1 ? 0.5 : 0, accuracy: 0.02)
            XCTAssertEqual(light(0.75, 0.25), orientation == 1 ? 0 : 0.5, accuracy: 0.02)
            XCTAssertEqual(light(orientation == 1 ? 0.75 : 0.25, 0.75), 1, accuracy: 0.02)
        }
        let part = try LuaPhotoLight(contentsOf: url, area: LuaPictureBox(left: 0.5, top: 0, width: 0.5, height: 0.5), size: 100)
        XCTAssertEqual([part.width, part.height], [50, 100].map { $0 * 1 })
        XCTAssertEqual(part.values[50 * 50 + 25], 0.5, accuracy: 0.02)
        try Data("text".utf8).write(to: url)
        XCTAssertThrowsError(try LuaPhotoLight(contentsOf: url, area: LuaPictureBox(left: 0, top: 0, width: 1, height: 1), size: 9))
    }
    #endif
}
#if canImport(ImageIO)
import ImageIO
#endif
