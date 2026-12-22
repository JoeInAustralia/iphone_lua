import Foundation

/// A colour of the `graphics` library: sRGB, 0 to 255 for each component.
public struct LuaColour: Sendable, Equatable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8
    public var alpha: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8 = 255) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// From `0xRRGGBBAA`.
    public init(rgba: UInt32) {
        self.init(red: UInt8(rgba >> 24), green: UInt8(rgba >> 16 & 0xFF), blue: UInt8(rgba >> 8 & 0xFF),
                  alpha: UInt8(rgba & 0xFF))
    }

    public static let black = LuaColour(red: 0, green: 0, blue: 0)
}

/// How a shape is painted.
public struct LuaPaint: Sendable, Equatable {
    /// `nil` for the current colour (`setColour`).
    public var colour: LuaColour?
    /// `nil` for the current line width (`setLineWidth`).
    public var lineWidth: Double?
    /// Drawn as a line along the shape's edge rather than filled.
    public var isOutline: Bool

    public init(colour: LuaColour? = nil, lineWidth: Double? = nil, isOutline: Bool = false) {
        self.colour = colour
        self.lineWidth = lineWidth
        self.isOutline = isOutline
    }
}

public struct LuaPoint: Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }
}

public struct LuaRect: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(_ x: Double, _ y: Double, _ width: Double, _ height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public enum LuaLineCap: UInt8, Sendable { case butt, round, square }
public enum LuaLineJoin: UInt8, Sendable { case miter, round, bevel }
public enum LuaBlendMode: UInt8, Sendable {
    case normal, add, multiply, screen, overlay, darken, lighten, difference, erase, copy
}
public enum LuaTextAlignment: UInt8, Sendable { case left, center, right }
public enum LuaTextPosition: UInt8, Sendable { case top, middle, baseline, bottom }

public struct LuaFont: Sendable, Equatable {
    /// `system`, `monospaced`, or the name of a font or font family.
    public var name: String
    public var size: Double
    public var isBold: Bool
    public var isItalic: Bool

    public init(name: String = "system", size: Double = 17, isBold: Bool = false, isItalic: Bool = false) {
        self.name = name
        self.size = size
        self.isBold = isBold
        self.isItalic = isItalic
    }
}

/// One step of a drawing by the `graphics` library. Coordinates are in
/// points from the top left, y downwards; angles are in radians, clockwise
/// on the screen.
public enum LuaGraphicsCommand: Sendable, Equatable {
    /// Fills the whole target (within the clip), replacing what was there.
    case clear(LuaColour)
    case line(from: LuaPoint, to: LuaPoint, LuaPaint)
    case polygon([LuaPoint], isClosed: Bool, LuaPaint)
    case rect(LuaRect, cornerRadius: Double, LuaPaint)
    case ellipse(center: LuaPoint, radiusX: Double, radiusY: Double, LuaPaint)
    /// A closed arc is a sector: it includes the lines to the centre.
    case arc(center: LuaPoint, radius: Double, from: Double, to: Double, isClosed: Bool, LuaPaint)
    case text(String, at: LuaPoint, colour: LuaColour?)
    /// `source` is the part of the image to draw, or `nil` for all of it.
    case image(id: Int, source: LuaRect?, destination: LuaRect)

    case setColour(LuaColour)
    case setLineWidth(Double)
    case setLineCap(LuaLineCap)
    case setLineJoin(LuaLineJoin)
    /// Lengths on and off, alternately; empty for a solid line.
    case setDash([Double])
    case setAlpha(Double)
    case setBlendMode(LuaBlendMode)
    case setFont(LuaFont)
    case setTextAlignment(LuaTextAlignment, LuaTextPosition)
    /// Whether edges, and images drawn at another size, are smooth.
    case setSmoothing(Bool)

    /// Saves the style, transformation and clip for `restore`.
    case save
    case restore
    /// Undoes every `save`, transformation and clip, keeping the style.
    case reset
    /// Returns everything to how a new target starts.
    case resetAll
    case translate(Double, Double)
    case rotate(Double)
    case scale(Double, Double)
    case clip(LuaRect, cornerRadius: Double)
    /// Starts a new page of a document, resetting everything.
    case beginPage
}

extension LuaGraphicsCommand {
    struct Malformed: Error {}

    /// Reads the commands that graphics.c writes.
    static func decode(_ data: Data) throws -> [LuaGraphicsCommand] {
        try data.withUnsafeBytes { bytes in
            var reader = Reader(bytes: bytes)
            var commands: [LuaGraphicsCommand] = []
            commands.reserveCapacity(bytes.count / 32)
            while !reader.isAtEnd {
                commands.append(try reader.command())
            }
            return commands
        }
    }

    private struct Reader {
        let bytes: UnsafeRawBufferPointer
        var offset = 0

        var isAtEnd: Bool { offset >= bytes.count }

        mutating func value<T: BitwiseCopyable>(_ type: T.Type) throws -> T {
            let size = MemoryLayout<T>.size
            guard bytes.count - offset >= size else { throw Malformed() }
            defer { offset += size }
            return bytes.loadUnaligned(fromByteOffset: offset, as: type)
        }

        mutating func byte() throws -> UInt8 { try value(UInt8.self) }
        mutating func number() throws -> Double { try value(Double.self) }
        mutating func count() throws -> Int { Int(try value(UInt32.self)) }
        mutating func colour() throws -> LuaColour { LuaColour(rgba: try value(UInt32.self)) }
        mutating func point() throws -> LuaPoint { LuaPoint(try number(), try number()) }
        mutating func rect() throws -> LuaRect { LuaRect(try number(), try number(), try number(), try number()) }

        mutating func string(_ count: Int) throws -> String {
            guard bytes.count - offset >= count else { throw Malformed() }
            defer { offset += count }
            return String(decoding: bytes[offset..<(offset + count)], as: UTF8.self)
        }

        mutating func choice<T: RawRepresentable>(_ type: T.Type) throws -> T where T.RawValue == UInt8 {
            guard let value = T(rawValue: try byte()) else { throw Malformed() }
            return value
        }

        /// The flags and paint that start every shape.
        mutating func paint() throws -> (LuaPaint, isClosed: Bool) {
            let flags = try byte()
            let colour = flags & 1 != 0 ? try colour() : nil
            let width = flags & 2 != 0 ? try number() : nil
            return (LuaPaint(colour: colour, lineWidth: width, isOutline: flags & 4 != 0), flags & 8 != 0)
        }

        mutating func command() throws -> LuaGraphicsCommand {
            switch try byte() {
            case 1:
                return .clear(try colour())
            case 2:
                let (paint, _) = try paint()
                return .line(from: try point(), to: try point(), paint)
            case 3:
                let (paint, isClosed) = try paint()
                let count = try count()
                guard (bytes.count - offset) / 16 >= count else { throw Malformed() }
                var points: [LuaPoint] = []
                points.reserveCapacity(count)
                for _ in 0..<count { points.append(try point()) }
                return .polygon(points, isClosed: isClosed, paint)
            case 4:
                let (paint, _) = try paint()
                return .rect(try rect(), cornerRadius: try number(), paint)
            case 5:
                let (paint, _) = try paint()
                return .ellipse(center: try point(), radiusX: try number(), radiusY: try number(), paint)
            case 6:
                let (paint, isClosed) = try paint()
                return .arc(center: try point(), radius: try number(), from: try number(), to: try number(),
                            isClosed: isClosed, paint)
            case 7:
                let (paint, _) = try paint()
                let point = try point()
                return .text(try string(try count()), at: point, colour: paint.colour)
            case 8:
                let id = try count()
                let source = try rect()
                return .image(id: id, source: source.width < 0 ? nil : source, destination: try rect())
            case 20: return .setColour(try colour())
            case 21: return .setLineWidth(try number())
            case 22: return .setLineCap(try choice(LuaLineCap.self))
            case 23: return .setLineJoin(try choice(LuaLineJoin.self))
            case 24:
                let count = Int(try byte())
                var lengths: [Double] = []
                for _ in 0..<count { lengths.append(try number()) }
                return .setDash(lengths)
            case 25: return .setAlpha(try number())
            case 26: return .setBlendMode(try choice(LuaBlendMode.self))
            case 27:
                let size = try number()
                let style = try byte()
                return .setFont(LuaFont(name: try string(try count()), size: size,
                                        isBold: style & 1 != 0, isItalic: style & 2 != 0))
            case 28: return .setTextAlignment(try choice(LuaTextAlignment.self), try choice(LuaTextPosition.self))
            case 29: return .setSmoothing(try byte() != 0)
            case 40: return .save
            case 41: return .restore
            case 42: return .reset
            case 43: return .resetAll
            case 44: return .translate(try number(), try number())
            case 45: return .rotate(try number())
            case 46: return .scale(try number(), try number())
            case 47: return .clip(try rect(), cornerRadius: try number())
            case 48: return .beginPage
            default: throw Malformed()
            }
        }
    }
}
