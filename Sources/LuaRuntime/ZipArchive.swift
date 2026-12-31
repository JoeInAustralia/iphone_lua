import CLua
import Foundation

/// A zip archive: what is in it, and its files. Opening one checks that its
/// names all lead inside the folder it is unpacked in, and that it is not
/// larger than anything a person would send, so it is safe to unpack.
public struct LuaZipArchive: Sendable {
    /// A file or folder in an archive.
    public struct Entry: Sendable, Equatable {
        /// The path in the archive, such as `images/cat.jpg`, without a `/` at
        /// the end of folders.
        public var name: String
        public var isDirectory: Bool
        public var size: Int
        public var compressedSize: Int
        public var modified: Date

        fileprivate var method: Int
        fileprivate var checksum: UInt32
        fileprivate var isEncrypted: Bool
        /// Where the file's own header is.
        fileprivate var offset: Int
    }

    /// Something to put into a new archive.
    public struct Item: Sendable {
        public var name: String
        /// The file, or `nil` for a folder.
        public var file: URL?

        public init(name: String, file: URL?) {
            self.name = name
            self.file = file
        }
    }

    /// Limits for archives, both read and made. Some small archives unpack to
    /// more than a phone holds.
    public static let maximumEntries = 10_000
    public static let maximumSize = 1024 * 1024 * 1024
    /// The largest file that `data(of:)` reads into memory.
    static let maximumDataSize = 64 * 1024 * 1024

    private static let chunk = 64 * 1024

    public let url: URL
    public let entries: [Entry]

    // MARK: Reading

    public init(contentsOf url: URL) throws {
        self.url = url
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw LuaServiceError("\(url.lastPathComponent): No such file or directory", .notFound)
        }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        do {
            entries = try Self.directory(of: file)
        } catch let error as LuaServiceError {
            throw error.with(message: "\(url.lastPathComponent): \(error.message)")
        }
    }

    private static let damaged = LuaServiceError("this is not a zip archive, or it is damaged", .invalidData)

    /// Reads the list of files, which is at the archive's end.
    private static func directory(of file: FileHandle) throws -> [Entry] {
        let end = Int(try file.seekToEnd())
        let tailStart = max(0, end - 65_557)
        let tail = try read(file, at: tailStart, count: end - tailStart)
        guard tail.count >= 22, let last = stride(from: tail.count - 22, through: 0, by: -1).first(where: {
            tail.number(4, at: $0) == 0x0605_4b50 && $0 + 22 + tail.number(2, at: $0 + 20) <= tail.count
        }) else { throw damaged }
        var count = tail.number(2, at: last + 10)
        var size = tail.number(4, at: last + 12)
        var offset = tail.number(4, at: last + 16)
        var directoryEnd = tailStart + last
        // Large archives have another record, which a third points to.
        if last >= 20, tail.number(4, at: last - 20) == 0x0706_4b50 {
            let position = try tail.large(at: last - 12)
            let record = try read(file, at: position, count: 56)
            guard record.number(4, at: 0) == 0x0606_4b50 else { throw damaged }
            count = try record.large(at: 32)
            size = try record.large(at: 40)
            offset = try record.large(at: 48)
            directoryEnd = position
        }
        guard count <= maximumEntries else {
            throw LuaServiceError("it holds more than \(maximumEntries) files", .unsupported)
        }
        guard size <= directoryEnd, offset <= directoryEnd - size else { throw damaged }
        // Something may be in front of the archive.
        let shift = directoryEnd - size - offset
        let list = try read(file, at: directoryEnd - size, count: size)
        var entries: [Entry] = []
        var position = 0
        for _ in 0..<count {
            guard let entry = try entry(in: list, at: &position, shift: shift, limit: directoryEnd - size) else { continue }
            entries.append(entry)
        }
        try check(entries)
        return entries
    }

    private static func entry(in list: Data, at position: inout Int, shift: Int, limit: Int) throws -> Entry? {
        let start = position
        guard start + 46 <= list.count, list.number(4, at: start) == 0x0201_4b50 else { throw damaged }
        let nameLength = list.number(2, at: start + 28)
        let extraLength = list.number(2, at: start + 30)
        position = start + 46 + nameLength + extraLength + list.number(2, at: start + 32)
        guard position <= list.count else { throw damaged }
        let system = list.number(2, at: start + 4) >> 8
        let flags = list.number(2, at: start + 8)
        var compressed = list.number(4, at: start + 20)
        var size = list.number(4, at: start + 24)
        var offset = list.number(4, at: start + 42)
        // Numbers that do not fit are among the extra fields.
        var extra = start + 46 + nameLength
        let extraEnd = extra + extraLength
        while extra + 4 <= extraEnd {
            let length = list.number(2, at: extra + 2)
            let fieldEnd = extra + 4 + length
            guard fieldEnd <= extraEnd else { break }
            if list.number(2, at: extra) == 1 {
                var place = extra + 4
                func next(_ value: Int) throws -> Int {
                    guard value == 0xFFFF_FFFF else { return value }
                    guard place + 8 <= fieldEnd else { throw damaged }
                    defer { place += 8 }
                    return try list.large(at: place)
                }
                size = try next(size)
                compressed = try next(compressed)
                offset = try next(offset)
            }
            extra = fieldEnd
        }
        guard compressed <= limit, offset <= limit - shift else { throw damaged }

        let bytes = list.subdata(in: start + 46..<start + 46 + nameLength)
        var name = String(data: bytes, encoding: .utf8) ?? oldText(bytes)
        // Some programs for Windows write its own kind of path.
        if system == 0 || system == 10 { name = name.replacingOccurrences(of: "\\", with: "/") }
        let isUnix = system == 3 || system == 19
        let kind = isUnix ? list.number(2, at: start + 40) & 0o170000 : 0
        guard kind == 0 || kind == 0o100000 || kind == 0o040000 else {
            throw LuaServiceError("\(name) is a link, which could lead outside the folder", .invalidData)
        }
        let parts = name.split(separator: "/", omittingEmptySubsequences: true).filter { $0 != "." }
        guard !name.hasPrefix("/"), !parts.contains(".."), !name.contains("\0") else {
            throw LuaServiceError("\(name) would be outside the folder", .invalidData)
        }
        guard !parts.isEmpty else { return nil }
        return Entry(name: parts.joined(separator: "/"), isDirectory: name.hasSuffix("/") || kind == 0o040000,
                     size: size, compressedSize: compressed,
                     modified: date(list.number(2, at: start + 14), list.number(2, at: start + 12)),
                     method: list.number(2, at: start + 10), checksum: UInt32(list.number(4, at: start + 16)),
                     isEncrypted: flags & 1 != 0, offset: offset + shift)
    }

    /// Each name must be there once, and nothing may be inside a file.
    private static func check(_ entries: [Entry]) throws {
        var total = 0
        var kinds: [String: Bool] = [:]
        for entry in entries {
            guard entry.size <= maximumSize - total else {
                throw LuaServiceError("it unpacks to more than \(maximumSize >> 30) GB", .unsupported)
            }
            total += entry.size
            guard kinds.updateValue(entry.isDirectory, forKey: entry.name) == nil else {
                throw LuaServiceError("\(entry.name) is in it twice", .invalidData)
            }
        }
        for entry in entries {
            var parent = entry.name[...]
            while let slash = parent.lastIndex(of: "/") {
                parent = parent[..<slash]
                guard kinds[String(parent)] != false else {
                    throw LuaServiceError("\(parent) is both a file and a folder in it", .invalidData)
                }
            }
        }
    }

    /// Reads a file, in pieces.
    private func read(_ entry: Entry, keepGoing: () -> Bool, _ take: (Data) throws -> Void) throws {
        let name = "\(url.lastPathComponent): \(entry.name)"
        guard !entry.isEncrypted else {
            throw LuaServiceError("\(name) is protected with a password, which is not supported", .unsupported)
        }
        guard entry.method == 0 || entry.method == 8 else {
            throw LuaServiceError("\(name) is compressed in a way that is not supported", .unsupported)
        }
        let damaged = LuaServiceError("\(name) is damaged", .invalidData)
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let header = try Self.read(file, at: entry.offset, count: 30)
        guard header.number(4, at: 0) == 0x0403_4b50 else { throw damaged }
        try file.seek(toOffset: UInt64(entry.offset + 30 + header.number(2, at: 26) + header.number(2, at: 28)))
        let stream = entry.method == 8 ? luart_deflate_new(0) : nil
        guard entry.method == 0 || stream != nil else { throw LuaServiceError("not enough memory", .failed) }
        defer { luart_deflate_free(stream) }

        var left = entry.compressedSize
        var made = 0
        var checksum: UInt32 = 0
        var isAtEnd = false
        func give(_ data: Data) throws {
            made += data.count
            // What it says about its size was checked, so it must be true.
            guard made <= entry.size else { throw damaged }
            checksum = data.checksum(after: checksum)
            try take(data)
        }
        while left > 0, !isAtEnd {
            guard keepGoing() else { throw Stopped() }
            guard let input = try file.read(upToCount: min(left, Self.chunk)), !input.isEmpty else { throw damaged }
            left -= input.count
            guard let stream else {
                try give(input)
                continue
            }
            isAtEnd = try Self.run(stream, input, finish: false, damaged: damaged) { data in
                guard keepGoing() else { throw Stopped() }
                try give(data)
            }
        }
        guard made == entry.size, checksum == entry.checksum, stream == nil || isAtEnd || entry.compressedSize == 0 else {
            throw damaged
        }
    }

    /// The contents of a file, which must not be too large for memory.
    func data(of entry: Entry, keepGoing: () -> Bool = { true }) throws -> Data {
        guard entry.size <= Self.maximumDataSize else {
            throw LuaServiceError("\(entry.name) is too large to read into memory; unpack the archive instead", .unsupported)
        }
        var result = Data()
        try read(entry, keepGoing: keepGoing) { result.append($0) }
        return result
    }

    /// Writes the archive's files into an empty folder, by the names that
    /// `place` gives, or not at all for `nil`.
    public func extract(to folder: URL, keepGoing: () -> Bool = { true },
                        place: (Entry) -> String? = { $0.name }) throws {
        for entry in entries {
            guard let name = place(entry) else { continue }
            let target = folder.appendingPathComponent(name, isDirectory: entry.isDirectory)
            try FileManager.default.createDirectory(
                at: entry.isDirectory ? target : target.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !entry.isDirectory { try write(entry, to: target, keepGoing: keepGoing) }
        }
    }

    /// Writes a file of the archive to a new file.
    fileprivate func write(_ entry: Entry, to target: URL, keepGoing: () -> Bool) throws {
        try Data().write(to: target, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: target)
        defer { try? output.close() }
        try read(entry, keepGoing: keepGoing) { try output.write(contentsOf: $0) }
    }

    // MARK: Writing

    /// Everything in a folder, with names that start with `prefix`. Links are
    /// left out, as they may lead elsewhere, and so are hidden files unless
    /// `hidden` is true.
    public static func items(in folder: URL, prefix: String, hidden: Bool = false) throws -> [Item] {
        var items = prefix.isEmpty ? [] : [Item(name: prefix, file: nil)]
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() {
            guard hidden || !name.hasPrefix("."), !name.hasPrefix(partialPrefix) else { continue }
            let url = folder.appendingPathComponent(name)
            let path = prefix.isEmpty ? name : prefix + "/" + name
            switch try FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType {
            case .typeDirectory?: items += try Self.items(in: url, prefix: path, hidden: hidden)
            case .typeRegular?: items.append(Item(name: path, file: url))
            default: break
            }
        }
        return items
    }

    /// Makes an archive, in a new file.
    public static func create(at url: URL, items: [Item], keepGoing: () -> Bool = { true }) throws {
        guard items.count <= maximumEntries else {
            throw LuaServiceError("an archive cannot hold more than \(maximumEntries) files", .unsupported)
        }
        try Data().write(to: url, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: url)
        defer { try? output.close() }
        var list = Data()
        var position = 0
        var total = 0
        func write(_ data: Data) throws {
            try output.write(contentsOf: data)
            position += data.count
        }
        for item in items {
            let start = position
            let name = Data((item.file == nil ? item.name + "/" : item.name).utf8)
            guard name.count <= 0xFFFF else { throw LuaServiceError("\(item.name): the name is too long", .writeFailed) }
            var modified = Date()
            if let file = item.file,
               let date = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date {
                modified = date
            }
            var size = 0
            var checksum: UInt32 = 0
            /// What the file's header and the list have in common.
            func fields(compressed: Int) -> Data {
                var data = Data()
                data.add(2, 20)       // the version that can read it
                data.add(2, 0x0800)   // the name is UTF-8
                data.add(2, item.file == nil ? 0 : 8)
                data.add(4, dosTime(modified))
                data.add(4, Int(checksum))
                data.add(4, compressed)
                data.add(4, size)
                data.add(2, name.count)
                data.add(2, 0)
                return data
            }
            func header(compressed: Int) -> Data {
                var data = Data()
                data.add(4, 0x0403_4b50)
                return data + fields(compressed: compressed)
            }
            try write(header(compressed: 0) + name)
            let dataStart = position
            if let file = item.file {
                let input = try FileHandle(forReadingFrom: file)
                defer { try? input.close() }
                guard let stream = luart_deflate_new(1) else { throw LuaServiceError("not enough memory", .failed) }
                defer { luart_deflate_free(stream) }
                let failure = LuaServiceError("\(item.name) could not be compressed", .writeFailed)
                var isAtEnd = false
                while !isAtEnd {
                    guard keepGoing() else { throw Stopped() }
                    let data = try input.read(upToCount: chunk) ?? Data()
                    size += data.count
                    guard size <= maximumSize - total else {
                        throw LuaServiceError("an archive cannot hold more than \(maximumSize >> 30) GB", .unsupported)
                    }
                    checksum = data.checksum(after: checksum)
                    isAtEnd = try run(stream, data, finish: data.isEmpty, damaged: failure, write)
                }
                total += size
            }
            let end = position
            if item.file != nil {
                // Now that the sizes are known.
                try output.seek(toOffset: UInt64(start))
                try output.write(contentsOf: header(compressed: end - dataStart))
                try output.seek(toOffset: UInt64(end))
            }
            list.add(4, 0x0201_4b50)
            list.add(2, 3 << 8 | 20)  // made on Unix
            list.append(fields(compressed: end - dataStart))
            list.add(2, 0)
            list.add(2, 0)
            list.add(2, 0)
            list.add(4, item.file == nil ? 0o040755 << 16 | 0x10 : 0o100644 << 16)
            list.add(4, start)
            list.append(name)
        }
        let listStart = position
        try write(list)
        var end = Data()
        end.add(4, 0x0605_4b50)
        end.add(4, 0)
        end.add(2, items.count)
        end.add(2, items.count)
        end.add(4, list.count)
        end.add(4, listStart)
        end.add(2, 0)
        try write(end)
        try output.synchronize()
    }

    /// Unfinished files and folders have names that start with this.
    fileprivate static let partialPrefix = ".partial-"

    /// A new hidden name in a folder, for something unfinished.
    static func partial(in folder: URL) -> URL {
        folder.appendingPathComponent(partialPrefix + UUID().uuidString)
    }

    // MARK: Pieces

    private static func read(_ file: FileHandle, at offset: Int, count: Int) throws -> Data {
        guard offset >= 0, count >= 0 else { throw damaged }
        guard count > 0 else { return Data() }
        try file.seek(toOffset: UInt64(offset))
        guard let data = try file.read(upToCount: count), data.count == count else { throw damaged }
        return data
    }

    /// Passes data through zlib. Returns whether that is the end.
    private static func run(_ stream: OpaquePointer, _ input: Data, finish: Bool, damaged: LuaServiceError,
                            _ take: (Data) throws -> Void) throws -> Bool {
        var used = 0
        while true {
            var output = Data(count: chunk)
            var taken = input.count - used
            var made = chunk
            let status = input.withUnsafeBytes { source in
                output.withUnsafeMutableBytes { target in
                    // An empty input has no address, which zlib accepts.
                    luart_deflate_run(stream, source.bindMemory(to: UInt8.self).baseAddress.map { $0 + used }, &taken,
                                      target.bindMemory(to: UInt8.self).baseAddress, &made, finish ? 1 : 0)
                }
            }
            guard status >= 0 else { throw damaged }
            used += taken
            if made > 0 { try take(output.prefix(made)) }
            if status == 1 { return true }
            // Room was left, so there is nothing more to come of this input.
            if made < chunk, used == input.count { return false }
            if made == 0, taken == 0 { throw damaged }
        }
    }

    /// Names from before Unicode: the characters of the first PCs.
    private static func oldText(_ bytes: Data) -> String {
        #if canImport(Darwin)
        let encoding = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.dosLatinUS.rawValue))
        if let text = String(data: bytes, encoding: String.Encoding(rawValue: encoding)) { return text }
        #endif
        return String(data: bytes, encoding: .isoLatin1) ?? String(decoding: bytes, as: UTF8.self)
    }

    private static func date(_ day: Int, _ time: Int) -> Date {
        let parts = DateComponents(year: 1980 + day >> 9, month: max(1, day >> 5 & 15), day: max(1, day & 31),
                                   hour: time >> 11, minute: time >> 5 & 63, second: (time & 31) * 2)
        return Calendar(identifier: .gregorian).date(from: parts) ?? Date(timeIntervalSince1970: 0)
    }

    /// The time in the low half, the day in the high one.
    private static func dosTime(_ date: Date) -> Int {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year = min(max((parts.year ?? 1980) - 1980, 0), 127)
        let day = year << 9 | (parts.month ?? 1) << 5 | (parts.day ?? 1)
        return day << 16 | (parts.hour ?? 0) << 11 | (parts.minute ?? 0) << 5 | (parts.second ?? 0) / 2
    }
}

private extension Data {
    /// The number of 1 to 4 bytes at `offset`, which must be inside.
    func number(_ count: Int, at offset: Int) -> Int {
        (0..<count).reduce(0) { $0 | Int(self[startIndex + offset + $1]) << (8 * $1) }
    }

    /// One of 8 bytes, which no honest archive needs all of.
    func large(at offset: Int) throws -> Int {
        let high = number(4, at: offset + 4)
        guard high < 1 << 20 else { throw LuaServiceError("the archive is damaged", .invalidData) }
        return high << 32 | number(4, at: offset)
    }

    mutating func add(_ count: Int, _ value: Int) {
        for index in 0..<count { append(UInt8(truncatingIfNeeded: value >> (8 * index))) }
    }

    func checksum(after checksum: UInt32) -> UInt32 {
        withUnsafeBytes { luart_crc32(checksum, $0.bindMemory(to: UInt8.self).baseAddress, $0.count) }
    }
}

/// The `zip` library. zip.c has made sure that the script may use the files.
enum ZipService {
    static func handle(_ call: String, _ request: [String: Any], keepGoing: () -> Bool) throws -> Answer {
        let url = URL(fileURLWithPath: request["path"] as? String ?? "")
        if call == "create" { return try create(url, request, keepGoing: keepGoing) }
        let archive = try LuaZipArchive(contentsOf: url)
        switch call {
        case "list":
            return Answer(value: archive.entries.map { entry -> [String: Any] in
                ["name": entry.name, "type": entry.isDirectory ? "directory" : "file", "size": entry.size,
                 "compressed_size": entry.compressedSize, "modified": Int(entry.modified.timeIntervalSince1970)]
            })
        case "read":
            let name = request["file"] as? String ?? ""
            guard let entry = archive.entries.first(where: { $0.name == name && !$0.isDirectory }) else {
                return .failure("\(url.lastPathComponent): there is no file \(name) in it", .notFound)
            }
            return Answer(payload: try archive.data(of: entry, keepGoing: keepGoing))
        case "extract":
            return try extract(archive, request, keepGoing: keepGoing)
        default:
            return .failure("unknown zip call '\(call)'")
        }
    }

    private static func create(_ url: URL, _ request: [String: Any], keepGoing: () -> Bool) throws -> Answer {
        let manager = FileManager.default
        let overwrites = request["overwrite"] as? Bool == true
        if let problem = obstacle(at: url, overwrites: overwrites) { return .failure(problem) }
        var items: [LuaZipArchive.Item] = []
        for item in request["items"] as? [[String: Any]] ?? [] {
            let source = URL(fileURLWithPath: item["path"] as? String ?? "")
            let given = item["name"] as? String ?? ""
            var isDirectory: ObjCBool = false
            guard manager.fileExists(atPath: source.path, isDirectory: &isDirectory) else {
                return .failure("\(given): No such file or directory", .notFound)
            }
            let parts = given.split(separator: "/").filter { $0 != "." }
            // The names in an archive cannot lead out of a folder.
            let isInside = !given.hasPrefix("/") && !parts.contains("..")
            let name = isInside ? parts.joined(separator: "/") : source.lastPathComponent
            if isDirectory.boolValue {
                items += try LuaZipArchive.items(in: source, prefix: name, hidden: true)
            } else {
                items.append(.init(name: name, file: source))
            }
        }
        // An older version of the archive may be in the folder.
        items.removeAll { $0.file?.path == url.path }
        var names: Set<String> = []
        for item in items where !names.insert(item.name).inserted {
            return .failure("there would be two of \(item.name) in the archive")
        }
        let partial = LuaZipArchive.partial(in: url.deletingLastPathComponent())
        defer { try? manager.removeItem(at: partial) }
        try LuaZipArchive.create(at: partial, items: items, keepGoing: keepGoing)
        try put(partial, at: url)
        return Answer()
    }

    /// Unpacks all of it before anything goes to its place, so that a damaged
    /// archive or a full disk changes nothing.
    private static func extract(_ archive: LuaZipArchive, _ request: [String: Any],
                                keepGoing: () -> Bool) throws -> Answer {
        let manager = FileManager.default
        let folder = URL(fileURLWithPath: request["folder"] as? String ?? "", isDirectory: true)
        let overwrites = request["overwrite"] as? Bool == true
        let targets = (request["targets"] as? [String] ?? []).map { URL(fileURLWithPath: $0) }
        guard targets.count == archive.entries.count else {
            return .failure("\(archive.url.lastPathComponent): it changed meanwhile", .busy)
        }
        for (entry, target) in zip(archive.entries, targets) {
            if entry.isDirectory {
                var isDirectory: ObjCBool = false
                if manager.fileExists(atPath: target.path, isDirectory: &isDirectory), !isDirectory.boolValue {
                    return .failure("\(entry.name): there is a file with this name", .alreadyExists)
                }
            } else if let problem = obstacle(at: target, overwrites: overwrites) {
                return .failure(problem.with(message: "\(entry.name): \(problem.message)"))
            }
        }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let partial = LuaZipArchive.partial(in: folder)
        defer { try? manager.removeItem(at: partial) }
        try manager.createDirectory(at: partial, withIntermediateDirectories: false)
        try archive.extract(to: partial, keepGoing: keepGoing)
        for (entry, target) in zip(archive.entries, targets) {
            try manager.createDirectory(at: entry.isDirectory ? target : target.deletingLastPathComponent(),
                                        withIntermediateDirectories: true)
            if !entry.isDirectory { try put(partial.appendingPathComponent(entry.name), at: target) }
        }
        return Answer()
    }

    /// Why no file can be put there.
    private static func obstacle(at url: URL, overwrites: Bool) -> LuaServiceError? {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return nil }
        if isDirectory.boolValue { return LuaServiceError("\(url.lastPathComponent) is a folder", .alreadyExists) }
        return overwrites ? nil
            : LuaServiceError("\(url.lastPathComponent) is already there (overwrite = true replaces it)", .alreadyExists)
    }

    /// Moves a finished file to its place in one step, replacing any other.
    private static func put(_ file: URL, at target: URL) throws {
        guard rename(file.path, target.path) == 0 else {
            let error = errno
            throw LuaServiceError("\(target.lastPathComponent): \(String(cString: strerror(error)))",
                                  LuaServiceError.posix(Int(error)) ?? .writeFailed)
        }
    }
}
