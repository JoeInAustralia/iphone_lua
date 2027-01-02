import Foundation

/// A set of libraries, with lookup and search across them.
public struct Catalog: Sendable {
    /// The libraries, in the order given.
    public let libraries: [LibraryDescription]
    private let entryIndex: [String: Location]
    /// Every declared type, by name.
    public let types: [String: TypeDescription]

    private struct Location: Sendable {
        let library: Int
        let entry: Int
    }

    /// Makes a catalog. When two entries have the same name the first one
    /// is found by lookup; `validate()` reports the duplicate.
    public init(libraries: [LibraryDescription]) {
        self.libraries = libraries
        var index: [String: Location] = [:]
        var types: [String: TypeDescription] = [:]
        for (l, library) in libraries.enumerated() {
            for (e, entry) in library.entries.enumerated() where index[entry.name] == nil {
                index[entry.name] = Location(library: l, entry: e)
            }
            for type in library.types where types[type.name] == nil {
                types[type.name] = type
            }
        }
        self.entryIndex = index
        self.types = types
    }

    /// A catalog with `library` added after the others, or in place of a
    /// library of the same name.
    public func adding(_ library: LibraryDescription) -> Catalog {
        var libraries = self.libraries
        if let existing = libraries.firstIndex(where: { $0.name == library.name }) {
            libraries[existing] = library
        } else {
            libraries.append(library)
        }
        return Catalog(libraries: libraries)
    }

    // MARK: Loading

    /// Decodes one library file.
    public static func decodeLibrary(from data: Data) throws -> LibraryDescription {
        try JSONDecoder().decode(LibraryDescription.self, from: data)
    }

    /// Encodes a library as formatted JSON.
    public static func encode(_ library: LibraryDescription) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(library)
    }

    /// Loads library files. A directory URL loads every `.json` file in it.
    public static func load(from urls: [URL]) throws -> Catalog {
        var libraries: [LibraryDescription] = []
        for url in urls {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue {
                let files = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
                    .filter { $0.pathExtension == "json" }
                    .sorted { $0.lastPathComponent < $1.lastPathComponent }
                for file in files { libraries.append(try loadLibrary(at: file)) }
            } else {
                libraries.append(try loadLibrary(at: url))
            }
        }
        return Catalog(libraries: libraries.sorted(by: Catalog.libraryOrder))
    }

    private static func loadLibrary(at url: URL) throws -> LibraryDescription {
        do {
            return try decodeLibrary(from: Data(contentsOf: url))
        } catch {
            throw LoadError(file: url.lastPathComponent, underlying: error)
        }
    }

    public struct LoadError: Error, CustomStringConvertible {
        public let file: String
        public let underlying: Error
        public var description: String { "\(file): \(underlying)" }
    }

    /// The URL of the bundled library files: the Lua language and the Lua
    /// standard library.
    public static var bundledLibrariesURL: URL {
        Bundle.module.url(forResource: "Libraries", withExtension: nil)!
    }

    /// The Lua keywords, structural templates and standard library.
    public static func standard() throws -> Catalog {
        try load(from: [bundledLibrariesURL])
    }

    /// Language first, then the base library, then the others by origin and name.
    private static func libraryOrder(_ a: LibraryDescription, _ b: LibraryDescription) -> Bool {
        func rank(_ library: LibraryDescription) -> Int {
            switch library.origin {
            case .language: return 0
            case .standard: return library.name == "_G" ? 1 : 2
            case .bundled: return 3
            case .user: return 4
            }
        }
        return (rank(a), a.name) < (rank(b), b.name)
    }

    // MARK: Lookup

    public func entry(named name: String) -> Entry? {
        entryIndex[name].map { libraries[$0.library].entries[$0.entry] }
    }

    /// Every argument that a call can have, with those that the signature
    /// shares with other functions of the library last.
    public func parameters(of signature: Signature, in entry: Entry) -> [Parameter] {
        signature.parameters + sharedParameters(of: signature, in: entry)
    }

    /// The arguments that a signature shares with other functions, apart
    /// from those that it describes itself.
    public func sharedParameters(of signature: Signature, in entry: Entry) -> [Parameter] {
        guard let name = signature.shared, let shared = library(containing: entry.name)?.shared[name] else { return [] }
        let own = Set(signature.parameters.map(\.name))
        return shared.filter { !own.contains($0.name) }
    }

    public func library(named name: String) -> LibraryDescription? {
        libraries.first { $0.name == name }
    }

    /// The library that defines an entry.
    public func library(containing name: String) -> LibraryDescription? {
        entryIndex[name].map { libraries[$0.library] }
    }

    /// Every entry, in library order.
    public var entries: [Entry] { libraries.flatMap(\.entries) }

    /// The fields of a table (`string` gives `string.find`, ...) or the
    /// methods of a type (`file` gives `file:read`, ...). An empty owner
    /// gives the globals.
    public func members(of owner: String) -> [Entry] {
        entries.filter {
            ($0.kind == .function || $0.kind == .method || $0.kind == .value) && ($0.owner ?? "") == owner
        }
    }

    /// The fields of a type that is a shape or that a library describes.
    /// Those that come from the arguments of a call are not among them.
    public func fields(ofType name: String) -> [Field] {
        TypeExpression.shapeFields[name] ?? types[name]?.fields ?? []
    }

    /// The described types with fields that the type expressions name, and
    /// those that their fields name in turn. Without those that mostly have
    /// the arguments of a call as fields, such as widgets.
    public func tables(in expressions: [String]) -> [TypeDescription] {
        var found: [TypeDescription] = []
        var waiting = expressions
        while !waiting.isEmpty {
            guard let expression = try? TypeExpression(parsing: waiting.removeFirst()) else { continue }
            for name in expression.orderedNames {
                guard let type = types[name], !type.fields.isEmpty, !type.fieldsFromArguments,
                      !found.contains(where: { $0.name == name }) else { continue }
                found.append(type)
                waiting += type.fields.map(\.type)
            }
        }
        return found
    }

    /// Functions that can be called as methods of a string value.
    public var stringMethods: [Entry] { entries.filter(\.stringMethod) }

    /// The categories of a library's entries, in the order they first appear.
    public func categories(in library: LibraryDescription) -> [String] {
        var seen = Set<String>()
        return library.entries.compactMap(\.category).filter { seen.insert($0).inserted }
    }

    // MARK: Search

    /// Entries matching a query, best match first. Names and summaries
    /// rank above matches in the rest of the documentation. For a query
    /// with several words, all of them must occur, but not necessarily
    /// together or in the same field.
    public func search(_ query: String) -> [Entry] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return entries }
        let words = needle.split(whereSeparator: \.isWhitespace).map(String.init)
        var scored: [(score: Int, order: Int, entry: Entry)] = []
        for (order, entry) in entries.enumerated() {
            let name = entry.name.lowercased()
            let short = entry.shortName.lowercased()
            let trigger = entry.trigger?.lowercased()
            let score: Int
            if name == needle || short == needle || trigger == needle {
                score = 0
            } else if short.hasPrefix(needle) || trigger?.hasPrefix(needle) == true {
                score = 1
            } else if name.hasPrefix(needle) {
                score = 2
            } else if name.contains(needle) {
                score = 3
            } else if entry.summary.lowercased().contains(needle) {
                score = 4
            } else {
                let documentation = searchText(of: entry)
                if documentation.contains(needle) {
                    score = 5
                } else if words.allSatisfy({ documentation.contains($0) }) {
                    score = 6
                } else {
                    continue
                }
            }
            scored.append((score, order, entry))
        }
        return scored.sorted { ($0.score, $0.order) < ($1.score, $1.order) }.map(\.entry)
    }

    /// Library introductions have their own search results; a match in an
    /// introduction should open that library, not return every function in it.
    public func searchLibraries(_ query: String) -> [LibraryDescription] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return [] }
        let words = needle.split(whereSeparator: \.isWhitespace).map(String.init)
        let matches: [(score: Int, order: Int, library: LibraryDescription)] = libraries.enumerated().compactMap { order, library in
            guard library.origin != .language else { return nil }
            let name = library.name.lowercased()
            let text = [name, library.summary, library.description ?? ""].joined(separator: "\n").lowercased()
            let score: Int
            if name == needle { score = 0 }
            else if name.hasPrefix(needle) { score = 1 }
            else if text.contains(needle) { score = 2 }
            else if words.allSatisfy({ text.contains($0) }) { score = 3 }
            else { return nil }
            return (score, order, library)
        }
        return matches.sorted { ($0.score, $0.order) < ($1.score, $1.order) }.map(\.library)
    }

    /// The searchable contents of an entry, including shared arguments and
    /// the fields of tables returned by a function or given to a callback.
    private func searchText(of entry: Entry) -> String {
        var parts = [entry.name, entry.shortName, entry.trigger ?? "", entry.summary,
                     entry.description ?? "", entry.category ?? "", entry.type ?? "", entry.unavailable ?? ""]
        var expressions = [entry.type ?? ""]
        for signature in entry.signatures {
            parts.append(signature.summary ?? "")
            for parameter in parameters(of: signature, in: entry) {
                parts += [parameter.name, parameter.type, parameter.description ?? "", parameter.default ?? ""]
                expressions.append(parameter.type)
                expressions += parameter.calledWith.map(\.type)
                for suggestion in parameter.suggestions {
                    parts += [suggestion.insert, suggestion.label ?? "", suggestion.description ?? ""]
                }
            }
            for value in signature.returns {
                parts += [value.name ?? "", value.type, value.description ?? ""]
                expressions.append(value.type)
            }
        }
        for type in tables(in: expressions) {
            parts += [type.name, type.summary]
            for field in type.fields {
                parts += [field.name, field.type, field.description ?? ""]
                parts += field.when
            }
        }
        for example in entry.examples {
            parts += [example.code, example.description ?? "", example.output ?? ""]
        }
        return parts.joined(separator: "\n").lowercased()
    }

    // MARK: Argument checks

    /// Checks arguments to a function or method, by name.
    public func checkArguments(_ arguments: [ArgumentValue], toFunction name: String) -> ArgumentProblem? {
        entry(named: name)?.checkArguments(arguments, types: types)
    }
}
