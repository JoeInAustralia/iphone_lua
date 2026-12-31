#if canImport(CoreGraphics) && canImport(CoreText) && canImport(ImageIO)
import CoreGraphics
import CoreText
import Foundation
import ImageIO

/// Draws the `graphics` library's commands with Core Graphics, on the
/// thread that runs the script.
final class CoreGraphicsRenderer: LuaGraphicsRenderer {
    /// Images may take this much memory together, in bytes.
    static let memoryLimit = 384 * 1024 * 1024
    /// Larger pictures are made smaller when they are loaded.
    private static let longestDecodedSide = 8192

    private var surfaces: [Int: Surface] = [:]
    private var fonts = FontCache()

    private func surface(_ id: Int) throws -> Surface {
        guard let surface = surfaces[id] else { throw LuaGraphicsError("the image no longer exists") }
        return surface
    }

    private func bitmap(_ id: Int) throws -> Bitmap {
        guard let bitmap = try surface(id) as? Bitmap else { throw LuaGraphicsError("a document has no pixels") }
        return bitmap
    }

    /// Makes a bitmap to take the place of image `id`.
    private func newBitmap(_ size: LuaBitmapSize, for id: Int) throws -> Bitmap {
        let used = surfaces.reduce(0) { $1.key == id ? $0 : $0 + $1.value.memory }
        guard size.width > 0, size.height > 0, size.scale > 0,
              used + size.width * size.height * 4 <= Self.memoryLimit,
              let bitmap = Bitmap(size) else {
            throw LuaGraphicsError("not enough memory for an image of \(size.width) x \(size.height) pixels", .failed)
        }
        return bitmap
    }

    // MARK: Images

    func makeImage(_ id: Int, size: LuaBitmapSize) throws {
        surfaces[id] = try newBitmap(size, for: id)
    }

    func decodeImage(_ id: Int, from data: Data, scale: Double) throws -> LuaBitmapSize {
        let unreadable = LuaGraphicsError("not an image that can be read", .invalidData)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0, height > 0 else { throw unreadable }
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let image: CGImage?
        if orientation == 1 && max(width, height) <= Self.longestDecodedSide {
            image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        } else {
            // Photos are often stored sideways, with a note of which way up
            // they go.
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: min(max(width, height), Self.longestDecodedSide),
            ] as CFDictionary)
        }
        guard let image else { throw unreadable }
        let size = LuaBitmapSize(width: image.width, height: image.height, scale: scale)
        let bitmap = try newBitmap(size, for: id)
        bitmap.replaceContents(with: image, background: nil)
        surfaces[id] = bitmap
        return size
    }

    func copyImage(_ id: Int, from source: Int) throws -> LuaBitmapSize {
        let original = try bitmap(source)
        guard let image = original.image else { throw LuaGraphicsError("not enough memory for the image", .failed) }
        let copy = try newBitmap(original.size, for: id)
        copy.replaceContents(with: image, background: nil)
        surfaces[id] = copy
        return original.size
    }

    func resizeImage(_ id: Int, to size: LuaBitmapSize, background: LuaColor) throws {
        let old = try bitmap(id)
        let new = try newBitmap(size, for: id)
        new.style = old.style
        if let image = old.image { new.replaceContents(with: image, background: background) }
        surfaces[id] = new
    }

    func release(_ id: Int) {
        surfaces[id] = nil
    }

    func pixels(of id: Int) throws -> Data {
        try bitmap(id).pixels()
    }

    func setPixels(_ data: Data, of id: Int) throws {
        try bitmap(id).setPixels(data)
    }

    func encode(_ id: Int, as format: LuaImageFormat) throws -> Data {
        let failure = LuaGraphicsError("could not encode the image", .failed)
        let bitmap = try bitmap(id)
        var image = bitmap.image
        var type = "public.png"
        var options: [CFString: Any] = [:]
        if case .jpeg(let quality) = format {
            // JPEG has no transparency: what shows through is white.
            let opaque = try newBitmap(bitmap.size, for: id)
            if let picture = image {
                opaque.replaceContents(with: picture, background: LuaColor(red: 255, green: 255, blue: 255))
            }
            image = opaque.image
            type = "public.jpeg"
            options[kCGImageDestinationLossyCompressionQuality] = quality
        }
        let data = NSMutableData()
        guard let image,
              let destination = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else { throw failure }
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw failure }
        return data as Data
    }

    func frame(of id: Int) throws -> LuaCanvasFrame {
        LuaCanvasFrame(image: try bitmap(id).image)
    }

    // MARK: Documents

    func makeDocument(_ id: Int, width: Double, height: Double) throws {
        guard let document = Document(width: width, height: height) else {
            throw LuaGraphicsError("could not make the document", .failed)
        }
        surfaces[id] = document
    }

    func finishDocument(_ id: Int) throws -> Data {
        guard let document = try surface(id) as? Document else { throw LuaGraphicsError("not a document") }
        surfaces[id] = nil
        return document.finish()
    }

    // MARK: Text

    func hasFont(named name: String) -> Bool {
        fonts.exists(name)
    }

    func measure(_ text: String, in id: Int) throws -> (width: Double, height: Double) {
        let layout = TextLayout(text, font: fonts.font(try surface(id).style.font))
        return (layout.width, layout.height)
    }

    // MARK: Drawing

    func draw(_ commands: [LuaGraphicsCommand], into id: Int) throws {
        let surface = try surface(id)
        // Each batch of drawing leaves temporary objects behind.
        autoreleasepool {
            for command in commands { draw(command, on: surface) }
        }
        surface.contentsChanged()
    }

    private func draw(_ command: LuaGraphicsCommand, on surface: Surface) {
        if case .beginPage = command {
            surface.beginPage()
            return
        }
        guard surface.canDraw else { return }
        let context = surface.context
        switch command {
        case .clear(let color):
            surface.clear(color)
        case .line(let from, let to, let paint):
            context.move(to: from.cg)
            context.addLine(to: to.cg)
            surface.paintPath(paint)
        case .polygon(let points, let isClosed, let paint):
            context.addLines(between: points.map(\.cg))
            if isClosed { context.closePath() }
            surface.paintPath(paint)
        case .rect(let rect, let radius, let paint):
            context.addPath(roundedRect(rect.cg, radius))
            surface.paintPath(paint)
        case .ellipse(let center, let radiusX, let radiusY, let paint):
            context.addEllipse(in: CGRect(x: center.x - radiusX, y: center.y - radiusY,
                                          width: radiusX * 2, height: radiusY * 2))
            surface.paintPath(paint)
        case .arc(let center, let radius, let from, let to, let isClosed, let paint):
            let turn = 2 * Double.pi
            let delta = min(max(to - from, -turn), turn)
            let path = CGMutablePath()
            // Made from degrees, so not exact.
            let isWhole = abs(delta) > turn - 1e-9
            if isClosed && !isWhole { path.move(to: center.cg) }
            path.addRelativeArc(center: center.cg, radius: radius, startAngle: from, delta: delta)
            if isClosed { path.closeSubpath() }
            context.addPath(path)
            surface.paintPath(paint)
        case .text(let text, let point, let color):
            drawText(text, at: point, color: color, on: surface)
        case .image(let id, let source, let destination):
            if let image = surfaces[id] as? Bitmap {
                drawImage(image, source: source, destination: destination, on: surface)
            }

        case .setColor(let color): surface.style.color = color
        case .setLineWidth(let width): surface.style.lineWidth = width
        case .setLineCap(let cap): surface.style.lineCap = cap
        case .setLineJoin(let join): surface.style.lineJoin = join
        case .setDash(let lengths): surface.style.dash = lengths
        case .setAlpha(let alpha): surface.style.alpha = alpha
        case .setBlendMode(let mode): surface.style.blendMode = mode
        case .setFont(let font): surface.style.font = font
        case .setTextAlignment(let across, let down):
            surface.style.textAlignment = across
            surface.style.textPosition = down
        case .setSmoothing(let isOn): surface.style.isSmooth = isOn

        case .save: surface.save()
        case .restore: surface.restore()
        case .reset: surface.reset()
        case .resetAll:
            surface.reset()
            surface.style = Style()
        case .translate(let x, let y): context.translateBy(x: x, y: y)
        case .rotate(let angle): context.rotate(by: angle)
        case .scale(let x, let y): context.scaleBy(x: x, y: y)
        case .clip(let rect, let radius):
            context.addPath(roundedRect(rect.cg, radius))
            context.clip()
        case .beginPage: break
        }
    }

    private func roundedRect(_ rect: CGRect, _ radius: Double) -> CGPath {
        let rect = rect.standardized
        let radius = min(CGFloat(radius), rect.width / 2, rect.height / 2)
        if radius <= 0 { return CGPath(rect: rect, transform: nil) }
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    private func drawText(_ text: String, at point: LuaPoint, color: LuaColor?, on surface: Surface) {
        let style = surface.style
        let layout = TextLayout(text, font: fonts.font(style.font))
        var baseline = point.y
        switch style.textPosition {
        case .top: baseline += layout.ascent
        case .middle: baseline += layout.ascent - layout.height / 2
        case .baseline: break
        case .bottom: baseline += layout.ascent - layout.height
        }
        let context = surface.context
        surface.apply()
        context.setFillColor((color ?? style.color).cg)
        // Text is drawn upwards unless it is turned over, as y goes down.
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for line in layout.lines {
            var x = point.x
            switch style.textAlignment {
            case .left: break
            case .center: x -= line.width / 2
            case .right: x -= line.width
            }
            context.textPosition = CGPoint(x: x, y: baseline)
            CTLineDraw(line.line, context)
            baseline += layout.lineHeight
        }
    }

    private func drawImage(_ bitmap: Bitmap, source: LuaRect?, destination: LuaRect, on surface: Surface) {
        guard var image = bitmap.image else { return }
        var destination = destination.cg  // the size may be negative: mirrored
        if let source {
            let scale = CGFloat(bitmap.size.scale)
            let wanted = CGRect(x: source.x * scale, y: source.y * scale,
                                width: source.width * scale, height: source.height * scale)
            // Only the part that is inside the image, in its place.
            let part = wanted.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard !part.isEmpty, let cropped = image.cropping(to: part) else { return }
            image = cropped
            let across = destination.size.width / wanted.width, down = destination.size.height / wanted.height
            destination = CGRect(origin: CGPoint(x: destination.origin.x + (part.minX - wanted.minX) * across,
                                                 y: destination.origin.y + (part.minY - wanted.minY) * down),
                                 size: CGSize(width: part.width * across, height: part.height * down))
        }
        let size = destination.size
        guard size.width != 0, size.height != 0 else { return }
        let context = surface.context
        surface.apply()
        context.interpolationQuality = surface.style.isSmooth ? .default : .none
        context.saveGState()
        context.translateBy(x: destination.origin.x, y: destination.origin.y)
        // Images too are drawn upwards unless they are turned over.
        context.scaleBy(x: size.width < 0 ? -1 : 1, y: size.height < 0 ? 1 : -1)
        context.draw(image, in: CGRect(x: 0, y: -abs(size.height), width: abs(size.width), height: abs(size.height)))
        context.restoreGState()
    }
}

// MARK: - Surfaces

private struct Style {
    var color = LuaColor.black
    var lineWidth = 1.0
    var lineCap = LuaLineCap.butt
    var lineJoin = LuaLineJoin.miter
    var dash: [Double] = []
    var alpha = 1.0
    var blendMode = LuaBlendMode.normal
    var font = LuaFont()
    var textAlignment = LuaTextAlignment.left
    var textPosition = LuaTextPosition.top
    var isSmooth = true
}

/// Something to draw on. The context's lowest saved state is the one it
/// was made with; `base` is applied over it.
private class Surface {
    let context: CGContext
    /// From points down from the top left to the context's own coordinates.
    private let base: CGAffineTransform
    /// Everything, in the context's own coordinates.
    private let bounds: CGRect
    var style = Style()
    private var saved: [Style] = []

    init(context: CGContext, base: CGAffineTransform, bounds: CGRect) {
        self.context = context
        self.base = base
        self.bounds = bounds
    }

    var memory: Int { 0 }
    var canDraw: Bool { true }
    func contentsChanged() {}
    func beginPage() {}

    /// Sets up the coordinates, once there is something to draw on.
    func start() {
        context.saveGState()
        context.concatenate(base)
    }

    /// Goes back to the context's own coordinates.
    func unwind() {
        for _ in saved { context.restoreGState() }
        saved.removeAll()
        context.restoreGState()
    }

    func save() {
        context.saveGState()
        saved.append(style)
    }

    func restore() {
        guard let last = saved.popLast() else { return }
        context.restoreGState()
        style = last
    }

    func reset() {
        unwind()
        start()
    }

    func clear(_ color: LuaColor) {
        context.saveGState()
        context.concatenate(context.ctm.inverted())
        context.setAlpha(1)
        context.setBlendMode(clearBlendMode)
        context.setFillColor(color.cg)
        context.fill(bounds)
        context.restoreGState()
    }

    var clearBlendMode: CGBlendMode { .copy }

    /// Gives the context the style that all drawing uses.
    func apply() {
        context.setAlpha(style.alpha)
        context.setBlendMode(style.blendMode.cg)
        context.setShouldAntialias(style.isSmooth)
    }

    /// Fills or strokes the context's path.
    func paintPath(_ paint: LuaPaint) {
        apply()
        let color = (paint.color ?? style.color).cg
        guard paint.isOutline else {
            context.setFillColor(color)
            context.fillPath()
            return
        }
        let width = paint.lineWidth ?? style.lineWidth
        guard width > 0 else {
            context.beginPath()
            return
        }
        context.setStrokeColor(color)
        context.setLineWidth(width)
        context.setLineCap(style.lineCap.cg)
        context.setLineJoin(style.lineJoin.cg)
        context.setLineDash(phase: 0, lengths: style.dash.map { CGFloat($0) })
        context.strokePath()
    }
}

private final class Bitmap: Surface {
    let size: LuaBitmapSize
    private var cached: CGImage?

    init?(_ size: LuaBitmapSize) {
        // The order of the bytes is the one screens take without conversion.
        let format = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: size.width, height: size.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space, bitmapInfo: format),
              context.data != nil else { return nil }
        context.setShouldSmoothFonts(false)
        self.size = size
        super.init(context: context,
                   base: CGAffineTransform(a: size.scale, b: 0, c: 0, d: -size.scale, tx: 0, ty: CGFloat(size.height)),
                   bounds: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        start()
    }

    override var memory: Int { size.width * size.height * 4 }

    override func contentsChanged() { cached = nil }

    /// The picture as it is now. Later drawing does not change it.
    var image: CGImage? {
        if cached == nil { cached = context.makeImage() }
        return cached
    }

    /// Draws an image pixel for pixel at the top left.
    func replaceContents(with image: CGImage, background: LuaColor?) {
        if let background { clear(background) }
        context.saveGState()
        context.concatenate(context.ctm.inverted())
        context.setAlpha(1)
        context.setBlendMode(background == nil ? .copy : .normal)
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: size.height - image.height, width: image.width, height: image.height))
        context.restoreGState()
        contentsChanged()
    }

    func pixels() -> Data {
        guard let source = context.data else { return Data() }
        context.flush()
        let row = size.width * 4
        var data = Data(count: row * size.height)
        data.withUnsafeMutableBytes { bytes in
            for y in 0..<size.height {
                memcpy(bytes.baseAddress! + y * row, source + y * context.bytesPerRow, row)
            }
        }
        return data
    }

    func setPixels(_ data: Data) throws {
        let row = size.width * 4
        guard let target = context.data, data.count == row * size.height else {
            throw LuaGraphicsError("the pixels do not fit the image")
        }
        context.flush()
        data.withUnsafeBytes { bytes in
            for y in 0..<size.height {
                memcpy(target + y * context.bytesPerRow, bytes.baseAddress! + y * row, row)
            }
        }
        contentsChanged()
    }
}

/// A PDF document. Nothing can be drawn before its first page.
private final class Document: Surface {
    private let data: NSMutableData
    private var hasPage = false

    init?(width: Double, height: Double) {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: width, height: height)
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        self.data = data
        super.init(context: context, base: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: height), bounds: box)
    }

    override var canDraw: Bool { hasPage }
    override var clearBlendMode: CGBlendMode { .normal }

    override func beginPage() {
        endPage()
        context.beginPDFPage(nil)
        hasPage = true
        style = Style()
        start()
    }

    private func endPage() {
        guard hasPage else { return }
        unwind()
        context.endPDFPage()
        hasPage = false
    }

    func finish() -> Data {
        endPage()
        context.closePDF()
        return data as Data
    }
}

// MARK: - Text

private struct TextLayout {
    struct Line {
        var line: CTLine
        var width: Double
    }

    var lines: [Line]
    var ascent: Double
    var lineHeight: Double

    init(_ text: String, font: CTFont) {
        let attributes = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ] as [NSAttributedString.Key: Any]
        lines = text.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline }).map { part in
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(part), attributes: attributes))
            return Line(line: line, width: CTLineGetTypographicBounds(line, nil, nil, nil))
        }
        ascent = Double(CTFontGetAscent(font))
        lineHeight = ascent + Double(CTFontGetDescent(font)) + Double(CTFontGetLeading(font))
    }

    var width: Double { lines.map(\.width).max() ?? 0 }
    var height: Double { lineHeight * Double(lines.count) }
}

private struct FontCache {
    private var fonts: [String: CTFont] = [:]
    private var known: [String: Bool] = [:]

    mutating func font(_ font: LuaFont) -> CTFont {
        let key = "\(font.name)\n\(font.size)\n\(font.isBold)\n\(font.isItalic)"
        if let cached = fonts[key] { return cached }
        // A script that animates the size of text makes many fonts.
        if fonts.count > 200 { fonts.removeAll() }
        let made = make(font)
        fonts[key] = made
        return made
    }

    private func make(_ font: LuaFont) -> CTFont {
        let size = CGFloat(font.size)
        let plain: CTFont
        switch font.name {
        case "system":
            plain = CTFontCreateUIFontForLanguage(font.isBold ? .emphasizedSystem : .system, size, nil)
                ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        case "monospaced":
            plain = CTFontCreateWithName("Menlo-Regular" as CFString, size, nil)
        default:
            plain = CTFontCreateWithName(font.name as CFString, size, nil)
        }
        var traits: CTFontSymbolicTraits = []
        if font.isBold { traits.insert(.traitBold) }
        if font.isItalic { traits.insert(.traitItalic) }
        if traits.isEmpty { return plain }
        return CTFontCreateCopyWithSymbolicTraits(plain, size, nil, traits, traits) ?? plain
    }

    /// Core Text answers with another font when it does not have one.
    mutating func exists(_ name: String) -> Bool {
        if let answer = known[name] { return answer }
        let font = CTFontCreateWithName(name as CFString, 12, nil)
        let names = [CTFontCopyPostScriptName(font), CTFontCopyFamilyName(font), CTFontCopyFullName(font)]
        let answer = names.contains { ($0 as String).caseInsensitiveCompare(name) == .orderedSame }
        known[name] = answer
        return answer
    }
}

// MARK: - Conversions

private extension LuaPoint {
    var cg: CGPoint { CGPoint(x: x, y: y) }
}

private extension LuaRect {
    /// Keeps a negative size, unlike `CGRect(x:y:width:height:)` read back
    /// through its `width` and `height`.
    var cg: CGRect { CGRect(origin: CGPoint(x: x, y: y), size: CGSize(width: width, height: height)) }
}

private extension LuaColor {
    var cg: CGColor {
        CGColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255,
                alpha: CGFloat(alpha) / 255)
    }
}

private extension LuaLineCap {
    var cg: CGLineCap {
        switch self {
        case .butt: return .butt
        case .round: return .round
        case .square: return .square
        }
    }
}

private extension LuaLineJoin {
    var cg: CGLineJoin {
        switch self {
        case .miter: return .miter
        case .round: return .round
        case .bevel: return .bevel
        }
    }
}

private extension LuaBlendMode {
    var cg: CGBlendMode {
        switch self {
        case .normal: return .normal
        case .add: return .plusLighter
        case .multiply: return .multiply
        case .screen: return .screen
        case .overlay: return .overlay
        case .darken: return .darken
        case .lighten: return .lighten
        case .difference: return .difference
        case .erase: return .destinationOut
        case .copy: return .copy
        }
    }
}
#endif
