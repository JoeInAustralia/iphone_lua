import CLua
import Foundation

/// What a module says about itself, in the comment that its source starts with:
///
/// ```lua
/// -- module: joe.tides
/// -- version: 1.2
/// ```
///
/// `require` gives such a module its own globals, stored values, timers,
/// notifications and folder.
public struct LuaModuleInfo: Sendable, Equatable {
    public var name: String
    public var version: String?

    /// `nil` when the source does not give a name.
    public init?(source: String) {
        var info = luart_module_info()
        // The comment is at the start, and sources can be long.
        var start = source
        start.makeContiguousUTF8()
        start.utf8.withContiguousStorageIfAvailable { bytes in
            bytes.withMemoryRebound(to: CChar.self) {
                luart_module_header($0.baseAddress, min($0.count, 4096), &info)
            }
        }
        func text<T>(_ field: T) -> String {
            withUnsafeBytes(of: field) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
        name = text(info.name)
        guard !name.isEmpty else { return nil }
        let version = text(info.version)
        self.version = version.isEmpty ? nil : version
    }

    /// The path that `require` looks for it at: `joe/tides.lua`.
    public var path: String { name.replacingOccurrences(of: ".", with: "/") + ".lua" }
    /// Other paths where `require` finds it, as it says its name.
    public var otherPaths: [String] { Self.otherPaths(of: name) }

    public static func otherPaths(of name: String) -> [String] {
        guard let last = name.split(separator: ".").last, last.count < name.count else { return [] }
        return ["\(last).lua", "\(last)/init.lua"]
    }
}
