import Foundation
import LuaRuntime
#if canImport(ImageIO)
import ImageIO
#endif

/// Takes what a running script shows with the `widgets` library into a
/// store, with the images it needs.
public final class HomeWidgetHost: LuaHomeWidgetHost, @unchecked Sendable {
    public let action: String?
    private let script: String?
    private let store: HomeWidgetStore
    private let scriptsDirectory: URL
    private let onUpdate: @Sendable (String) -> Void
    private let lock = NSLock()
    private var updated = false

    /// - Parameters:
    ///   - script: The running script's name in `scriptsDirectory`, or `nil`
    ///     for code that is not one of the scripts.
    ///   - onUpdate: Called with the script's name after each update.
    public init(script: String?, action: String? = nil, store: HomeWidgetStore, scriptsDirectory: URL,
                onUpdate: @escaping @Sendable (String) -> Void = { _ in }) {
        self.script = script
        self.action = action
        self.store = store
        self.scriptsDirectory = scriptsDirectory
        self.onUpdate = onUpdate
    }

    /// Whether the script has shown anything.
    public var didUpdate: Bool {
        lock.lock()
        defer { lock.unlock() }
        return updated
    }

    /// Whether the script has shown anything since the last call.
    public func takeUpdate() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        defer { updated = false }
        return updated
    }

    public func update(_ update: LuaHomeWidgetUpdate) throws {
        guard var name = update.script ?? script else {
            throw LuaServiceError("say whose widgets these are, as in script = \"name.lua\"")
        }
        if update.script != nil {
            if !name.lowercased().hasSuffix(".lua") { name += ".lua" }
            guard let url = Self.file(name, in: scriptsDirectory), FileManager.default.fileExists(atPath: url.path) else {
                throw LuaServiceError("there is no script named \(name)", .notFound)
            }
        }
        var update = update
        for index in update.entries.indices {
            update.entries[index].view = try update.entries[index].view.map(withImages)
            update.entries[index].small = try update.entries[index].small.map(withImages)
            update.entries[index].medium = try update.entries[index].medium.map(withImages)
            update.entries[index].large = try update.entries[index].large.map(withImages)
        }
        try store.save(update, for: name)
        lock.lock()
        updated = true
        lock.unlock()
        onUpdate(name)
    }

    /// `widget` with its image files read into it: the extension that draws
    /// it cannot reach them.
    private func withImages(_ widget: LuaWidget) throws -> LuaWidget {
        var widget = widget
        widget.children = try widget.children.map(withImages)
        guard widget.type == "image" else { return widget }
        var data: Data?
        if let file = widget.string("file") {
            guard let url = Self.file(file, in: scriptsDirectory, from: script), let contents = try? Data(contentsOf: url) else {
                throw LuaServiceError("\(file): there is no such image file in the scripts folder", .notFound)
            }
            data = contents
        } else if let text = widget.string("data") {
            data = Data(base64Encoded: text)
        }
        guard let data else { return widget }
        guard let small = Self.scaledDown(data) else { throw LuaServiceError("an image could not be read", .invalidData) }
        widget.properties["file"] = nil
        widget.properties["data"] = .string(small.base64EncodedString())
        return widget
    }

    /// The file at `path` in `directory`, or `nil` when it leads outside. A
    /// path in `script` starts in the script's folder.
    static func file(_ path: String, in directory: URL, from script: String? = nil) -> URL? {
        let base = directory.standardizedFileURL.resolvingSymlinksInPath().path
        let url = path.hasPrefix("/") ? URL(fileURLWithPath: path)
            : directory.appendingPathComponent(((script ?? "") as NSString).deletingLastPathComponent)
                .appendingPathComponent(path)
        let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
        return resolved.path.hasPrefix(base.hasSuffix("/") ? base : base + "/") ? resolved : nil
    }

    /// iOS refuses widgets with images much larger than they show.
    static let maximumPixels = 800

    /// The image as it is when it is small enough, and scaled down
    /// otherwise; `nil` when it is not an image.
    static func scaledDown(_ data: Data) -> Data? {
        #if canImport(ImageIO)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        guard max(width, height) > maximumPixels else { return data }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let hasAlpha = properties[kCGImagePropertyHasAlpha] as? Bool ?? false
        let output = NSMutableData()
        let type = (hasAlpha ? "public.png" : "public.jpeg") as CFString
        guard let destination = CGImageDestinationCreateWithData(output, type, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
        #else
        return data
        #endif
    }
}
