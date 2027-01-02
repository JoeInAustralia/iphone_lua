import Foundation

/// The values in a file of the `storage` library, for the app to show and
/// delete. Works through the library, so that it waits its turn when scripts
/// change them at the same time.
public struct LuaStoredValues: Sendable {
    /// A value, by its name.
    public struct Item: Sendable, Equatable, Identifiable, Decodable {
        /// What it is called in the file, for `remove`.
        public var key: String
        /// Text as it is, anything else as JSON.
        public var text: String
        public var id: String { key }

        /// The module in the script whose value it is, or `nil` when it is the
        /// script's.
        public var module: String? { parts.map { String($0[1]) } }
        /// The name that the script or the module gave it.
        public var name: String { parts.map { String($0[2]) } ?? key }

        /// As in storage.c: a mark, the module, a mark and the name.
        private var parts: [Substring]? {
            let parts = key.split(separator: "\u{1F}", maxSplits: 2, omittingEmptySubsequences: false)
            return key.hasPrefix("\u{1F}") && parts.count == 3 ? parts : nil
        }
    }

    /// The file, as in `LuaConfiguration.storageURL`.
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// Whether there may be any, without reading them.
    private var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    /// All values, sorted by name: the script's, then those of its modules.
    public func items() throws -> [Item] {
        guard exists else { return [] }
        let result = try run("""
            local items = json.array({})
            for i, key in ipairs(assert(storage.keys())) do
              local value = storage.get(key)
              items[i] = {key = key, text = type(value) == "string" and value or json.encode(value, {indent = 2})}
            end
            return json.encode(items)
            """)
        guard case .string(let text)? = result.first else { return [] }
        let items = try JSONDecoder().decode([Item].self, from: Data(text.utf8))
        return items.filter { $0.module == nil } + items.filter { $0.module != nil }
    }

    public func remove(_ key: String) throws {
        guard exists else { return }
        _ = try run("assert(storage.remove(shortcuts.input()))", input: key)
    }

    public func removeAll() throws {
        guard exists else { return }
        _ = try run("assert(storage.clear())")
    }

    private func run(_ code: String, input: String? = nil) throws -> [LuaValue] {
        var configuration = LuaConfiguration(
            libraries: [.json, .storage, .shortcuts], storageURL: url, http: nil, clipboard: nil,
            notifications: nil, shortcutInput: input, graphics: nil)
        configuration.showsAllStorage = true
        return try LuaInterpreter(configuration: configuration).execute(code, chunkName: "storage")
    }
}
