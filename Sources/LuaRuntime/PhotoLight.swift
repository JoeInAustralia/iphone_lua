import Foundation
#if canImport(ImageIO)
import CoreGraphics
import ImageIO
#endif

// Reads photos for `camera.relief`, which needs the light itself: pictures
// store brightness the way eyes see it.

extension LuaPhotoLight {
    /// The part of a photo that `area` holds, in fractions of it, the right
    /// way up and with a longer side of at most `size` pixels.
    init(contentsOf url: URL, area: LuaPictureBox, size: Int) throws {
        #if canImport(ImageIO)
        self = try autoreleasepool { try Self.read(url, area, size) }
        #else
        throw LuaServiceError("photos cannot be read here", .unsupported)
        #endif
    }

    #if canImport(ImageIO)
    private static func read(_ url: URL, _ area: LuaPictureBox, _ size: Int) throws -> LuaPhotoLight {
        let unreadable = LuaServiceError("not a picture that can be read", .invalidData)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let sensorWidth = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let sensorHeight = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue else {
            throw unreadable
        }
        // From 5 on, the picture is stored lying on its side.
        let isTurned = ((properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1) >= 5
        let width = isTurned ? sensorHeight : sensorWidth, height = isTurned ? sensorWidth : sensorHeight
        // So that the part, not the whole, gets the size that is asked for.
        let partWidth = width * area.width, partHeight = height * area.height
        let scale = min(Double(size) / max(partWidth, partHeight, 1), 1)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int((max(width, height) * scale).rounded(.up)),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw unreadable }
        let columns = max(Int((partWidth * scale).rounded()), 1), rows = max(Int((partHeight * scale).rounded()), 1)
        var values = [Float](repeating: 0, count: columns * rows)
        let isDrawn = values.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.linearGray),
                  let context = CGContext(data: buffer.baseAddress, width: columns, height: rows, bitsPerComponent: 32,
                                          bytesPerRow: columns * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue
                                              | CGBitmapInfo.floatComponents.rawValue
                                              | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
            context.interpolationQuality = .high
            let whole = CGSize(width: width * scale, height: height * scale)
            // Core Graphics counts from the bottom.
            context.draw(image, in: CGRect(x: -area.left * whole.width,
                                           y: Double(rows) - (1 - area.top) * whole.height,
                                           width: whole.width, height: whole.height))
            return true
        }
        guard isDrawn else { throw LuaServiceError("the picture cannot be read now", .failed) }
        return LuaPhotoLight(width: columns, height: rows, values: values)
    }
    #endif
}
