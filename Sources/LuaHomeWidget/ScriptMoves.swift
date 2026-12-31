import Foundation
import LuaRuntime

/// Remembers where renamed and moved scripts went. Shortcuts and widgets keep
/// the name a script had when it was chosen for them; this finds the script
/// by that name afterwards.
public struct ScriptMoves: Sendable {
    /// The file with the moves: old names and the scripts' names now.
    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    /// The name that the script once named `name` has now. A script in
    /// `directory` that is named `name` comes first; without any, the answer
    /// is `name` itself.
    public func current(_ name: String, in directory: URL) -> String {
        guard !Self.exists(name, in: directory), let new = load()[name], Self.exists(new, in: directory) else {
            return name
        }
        return new
    }

    /// Notes that scripts got new names.
    public func record(_ moves: [(from: String, to: String)]) throws {
        let new = Dictionary(moves.map { ($0.from, $0.to) }, uniquingKeysWith: { $1 })
        var names = load().mapValues { new[$0] ?? $0 }
        for (from, to) in new { names[from] = to }
        // Those names are the scripts' own now.
        for to in new.values { names[to] = nil }
        try save(names)
    }

    /// Notes that there is a new script `name`, which old uses of the name
    /// mean from now on.
    public func forget(_ name: String) throws {
        var names = load()
        guard names.removeValue(forKey: name) != nil else { return }
        try save(names)
    }

    /// Notes that scripts were deleted, so that later scripts with their
    /// names do not get their old uses.
    public func forget(deleted scripts: [String]) throws {
        let names = load()
        let kept = names.filter { !scripts.contains($0.value) }
        if kept.count < names.count { try save(kept) }
    }

    private static func exists(_ name: String, in directory: URL) -> Bool {
        guard let url = HomeWidgetHost.file(name, in: directory) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    private func load() -> [String: String] {
        guard let data = try? Data(contentsOf: file) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    private func save(_ names: [String: String]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(names).write(to: file, options: .atomic)
    }
}

extension LuaConfiguration {
    /// Lets a script that is in a folder of the scripts folder find its files
    /// and modules there, wherever the folder is: relative paths start in it,
    /// and `require` looks in it before the scripts folder.
    public mutating func startInFolder(ofScript name: String, in directory: URL) {
        let folder = (name as NSString).deletingLastPathComponent
        guard !folder.isEmpty else { return }
        workingDirectory = directory.appendingPathComponent(folder)
        moduleDirectories.insert(directory.appendingPathComponent(folder), at: 0)
    }
}
