import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Makes a renderer for an interpreter.
public typealias LuaGraphicsFactory = @Sendable () -> any LuaGraphicsRenderer

/// The renderer of the system: Core Graphics on Apple platforms.
public enum LuaSystemGraphics {
    public static var factory: LuaGraphicsFactory? {
        #if canImport(CoreGraphics) && canImport(CoreText) && canImport(ImageIO)
        return { CoreGraphicsRenderer() }
        #else
        return nil
        #endif
    }
}

/// A problem that scripts see as an error message.
public struct LuaGraphicsError: LocalizedError, Equatable {
    public var message: String
    public var code: LuaFailureCode?

    public init(_ message: String, _ code: LuaFailureCode? = nil) {
        self.message = message
        self.code = code
    }

    public var errorDescription: String? { message }
}

/// The size of a bitmap in pixels, and the pixels in a point.
public struct LuaBitmapSize: Sendable, Equatable {
    public var width: Int
    public var height: Int
    public var scale: Double

    public init(width: Int, height: Int, scale: Double = 1) {
        self.width = width
        self.height = height
        self.scale = scale
    }
}

public enum LuaImageFormat: Sendable, Equatable {
    case png
    /// `quality` is from 0 to 1.
    case jpeg(quality: Double)
}

/// Does the drawing of the `graphics` library, into images and documents
/// that it keeps by id. The canvas is an image too.
///
/// One interpreter owns a renderer and calls it from one thread at a time.
/// Errors are reported to the script.
public protocol LuaGraphicsRenderer: AnyObject {
    /// Makes a clear image, in place of any with the same id.
    func makeImage(_ id: Int, size: LuaBitmapSize) throws
    /// Makes an image from the contents of an image file.
    func decodeImage(_ id: Int, from data: Data, scale: Double) throws -> LuaBitmapSize
    /// Makes an image that is a copy of another.
    func copyImage(_ id: Int, from source: Int) throws -> LuaBitmapSize
    /// Changes an image's size, keeping the picture at the top left, its
    /// style, and filling the rest with `background`.
    func resizeImage(_ id: Int, to size: LuaBitmapSize, background: LuaColor) throws
    /// Frees an image or document.
    func release(_ id: Int)

    func draw(_ commands: [LuaGraphicsCommand], into id: Int) throws
    /// The size of text in the current font of an image or document.
    func measure(_ text: String, in id: Int) throws -> (width: Double, height: Double)
    func hasFont(named name: String) -> Bool

    /// The pixels, 4 bytes each (blue, green, red, alpha, with the colors
    /// multiplied by the alpha), rows from the top without gaps.
    func pixels(of id: Int) throws -> Data
    func setPixels(_ data: Data, of id: Int) throws
    func encode(_ id: Int, as format: LuaImageFormat) throws -> Data

    /// Starts a PDF document with pages of this size, in points.
    func makeDocument(_ id: Int, width: Double, height: Double) throws
    /// Ends the document and returns the PDF file's contents.
    func finishDocument(_ id: Int) throws -> Data

    /// The image as it is now, to show on the screen.
    func frame(of id: Int) throws -> LuaCanvasFrame
}

// MARK: - The canvas

/// What a script asks for with `graphics.show`.
public struct LuaCanvasOptions: Sendable, Equatable {
    public var title: String
    /// The canvas's starting color, which suits the space around it too.
    public var background: LuaColor
    /// Without the title bar, over the whole screen.
    public var isFullScreen: Bool
    /// Whether the script draws frames (`on_draw`), and how many a second.
    public var isAnimated: Bool
    public var frameRate: Double

    public init(title: String = "", background: LuaColor = LuaColor(red: 255, green: 255, blue: 255),
                isFullScreen: Bool = false, isAnimated: Bool = false, frameRate: Double = 60) {
        self.title = title
        self.background = background
        self.isFullScreen = isFullScreen
        self.isAnimated = isAnimated
        self.frameRate = frameRate
    }
}

/// The size of the canvas on the screen, in points, and its pixels per
/// point.
public struct LuaCanvasSize: Sendable, Equatable {
    public var width: Double
    public var height: Double
    public var scale: Double

    public init(width: Double, height: Double, scale: Double) {
        self.width = width
        self.height = height
        self.scale = scale
    }
}

/// A picture of the canvas.
public struct LuaCanvasFrame: @unchecked Sendable {
    #if canImport(CoreGraphics)
    public var image: CGImage?

    public init(image: CGImage?) { self.image = image }
    #else
    public init() {}
    #endif
}

/// The app's side of the `graphics` library's canvas.
///
/// Methods are called on the interpreter's thread, during an execution.
/// Touches, keys, frames and changes of size go back to the script with
/// `LuaInterpreter.send(_:)`, never from inside these methods.
public protocol LuaCanvasHost: Sendable {
    /// Puts an empty canvas on the screen (or changes the options of the
    /// one there) and returns its size once it is known.
    func openCanvas(_ options: LuaCanvasOptions) async -> LuaCanvasSize
    /// Shows a new picture. Must return promptly.
    func presentFrame(_ frame: LuaCanvasFrame)
    /// The script called `graphics.close()`.
    func closeCanvas()
}

// MARK: - Events

extension LuaInterfaceEvent {
    public enum TouchPhase: String, Sendable {
        case began, moved, ended, cancelled
    }

    private static func canvas(_ name: String, _ fields: [String: LuaWidgetValue]) -> Self {
        var event = Self(fields.merging(["event": .string(name)]) { a, _ in a })
        event.library = "graphics"
        return event
    }

    /// It is time to draw a frame: calls `on_draw`. `time` is in seconds
    /// from any fixed moment.
    public static func frame(time: Double) -> Self {
        canvas("frame", ["time": .number(time)])
    }

    /// A finger (or the mouse) touched, moved on or left the canvas. `id`
    /// stays the same from `began` to `ended` and is not used again.
    public static func touch(_ id: Int, _ phase: TouchPhase, x: Double, y: Double) -> Self {
        touch(LuaTouch(id: id, phase: phase, x: x, y: y))
    }

    /// The same, with all that is known of the touch.
    public static func touch(_ touch: LuaTouch) -> Self {
        canvas("touch", touch.fields.merging(["id": .number(Double(touch.id))]) { a, _ in a })
    }

    /// A key of a hardware keyboard went down or up. `key` names it, as in
    /// `a`, `space` or `left`; `text` is what it types.
    public static func key(_ key: String, isDown: Bool, text: String = "", shift: Bool = false,
                           control: Bool = false, option: Bool = false, command: Bool = false) -> Self {
        canvas("key", ["key": .string(key), "phase": .string(isDown ? "began" : "ended"), "text": .string(text),
                       "shift": .boolean(shift), "control": .boolean(control), "option": .boolean(option),
                       "command": .boolean(command)])
    }

    /// The canvas has a new size: calls `on_resize`.
    public static func canvasResized(_ size: LuaCanvasSize) -> Self {
        canvas("resize", ["width": .number(size.width), "height": .number(size.height),
                          "scale": .number(size.scale)])
    }

    /// Events with the same key may replace an earlier one still waiting
    /// to be delivered. `nil` when each must be delivered.
    public var coalescingKey: String? {
        switch name {
        case "timer", "change", "search", "size", "draw", "playing": return "\(name) \(widgetID ?? 0)"
        case "frame", "resize": return name
        case "reading": return "\(library) \(widgetID ?? 0)"
        case "touch" where fields["phase"] == .string("moved"): 
            // On a picture `id` is the widget, on the canvas the touch.
            return "\(library) touch \(widgetID ?? 0) \(Int(fields["touch"]?.number ?? 0))"
        default: return nil
        }
    }
}

// MARK: - Requests

/// Answers the `graphics` library's requests. Holds an interpreter's
/// renderer, made when a script first draws.
final class GraphicsService: @unchecked Sendable {
    // Used only while the interpreter's lock is held.
    var factory: LuaGraphicsFactory?
    var canvas: (any LuaCanvasHost)?
    /// Shows the pictures of `canvas` widgets.
    var interface: (any LuaInterfaceHost)?
    private var renderer: (any LuaGraphicsRenderer)?

    private static let canvasID = 1

    func handle(_ call: String, _ request: [String: Any], payload: Data?,
                keepGoing: () -> Bool) throws -> Answer {
        let id = Int(HostBridge.number(request["id"]) ?? 0)
        func number(_ name: String) -> Double { HostBridge.number(request[name]) ?? 0 }
        var bitmapSize: LuaBitmapSize {
            LuaBitmapSize(width: Int(number("pixel_width")), height: Int(number("pixel_height")),
                          scale: number("scale"))
        }

        switch call {
        case "show":
            guard let canvas else {
                return .failure("the canvas is not available here; draw into an image instead", .unavailable)
            }
            let options = LuaCanvasOptions(title: request["title"] as? String ?? "",
                                           background: LuaColor(rgba: UInt32(number("background"))),
                                           isFullScreen: request["fullscreen"] as? Bool ?? false,
                                           isAnimated: request["animated"] as? Bool ?? false,
                                           frameRate: number("frame_rate"))
            _ = try existingRenderer()  // fails before anything is shown
            let size = try HostBridge.wait(keepGoing: keepGoing) { await canvas.openCanvas(options) }
            return Answer(value: ["width": size.width, "height": size.height, "scale": size.scale])
        case "close":
            self.renderer?.release(Self.canvasID)
            canvas?.closeCanvas()
            return Answer()
        case "release":
            (payload ?? Data()).withUnsafeBytes { bytes in
                for offset in stride(from: 0, to: bytes.count - 3, by: 4) {
                    self.renderer?.release(Int(bytes.loadUnaligned(fromByteOffset: offset, as: Int32.self)))
                }
            }
            return Answer()
        default:
            break
        }

        let renderer: any LuaGraphicsRenderer = try existingRenderer()
        switch call {
        case "draw":
            let commands: [LuaGraphicsCommand]
            do {
                commands = try LuaGraphicsCommand.decode(payload ?? Data())
            } catch {
                return .failure("unreadable drawing commands")
            }
            try renderer.draw(commands, into: id)
            return Answer()
        case "present":
            canvas?.presentFrame(try renderer.frame(of: id))
            return Answer()
        case "show_image":
            interface?.showPicture(try renderer.frame(of: id), inWidget: Int(number("widget")))
            return Answer()
        case "new":
            try renderer.makeImage(id, size: bitmapSize)
            return Answer()
        case "resize":
            try renderer.resizeImage(id, to: bitmapSize, background: LuaColor(rgba: UInt32(number("background"))))
            return Answer()
        case "decode":
            return answer(try renderer.decodeImage(id, from: payload ?? Data(), scale: number("scale")))
        case "copy":
            return answer(try renderer.copyImage(id, from: Int(number("source"))))
        case "measure":
            let size = try renderer.measure(String(decoding: payload ?? Data(), as: UTF8.self), in: id)
            return Answer(value: ["width": size.width, "height": size.height])
        case "has_font":
            return Answer(value: renderer.hasFont(named: String(decoding: payload ?? Data(), as: UTF8.self)))
        case "read_pixels":
            return Answer(payload: try renderer.pixels(of: id))
        case "write_pixels":
            try renderer.setPixels(payload ?? Data(), of: id)
            return Answer()
        case "encode":
            let isPNG = request["format"] as? String == "png"
            return Answer(payload: try renderer.encode(id, as: isPNG ? .png : .jpeg(quality: number("quality"))))
        case "new_pdf":
            try renderer.makeDocument(id, width: number("width"), height: number("height"))
            return Answer()
        case "finish_pdf":
            return Answer(payload: try renderer.finishDocument(id))
        default:
            return .failure("unknown graphics call '\(call)'")
        }
    }

    private func answer(_ size: LuaBitmapSize) -> Answer {
        Answer(value: ["width": size.width, "height": size.height])
    }

    private func existingRenderer() throws -> any LuaGraphicsRenderer {
        if let renderer { return renderer }
        guard let factory else { throw LuaGraphicsError("drawing is not available here", .unavailable) }
        let new = factory()
        renderer = new
        return new
    }
}
