import CLua
import Foundation

/// The regular expression engine behind the `regex` library:
/// NSRegularExpression (ICU syntax) on every platform, so that patterns
/// behave the same on macOS, iOS and Linux.
enum RegexEngine {
    private static let installation: Void = {
        luart_set_regex_engine(regexSearch)
    }()

    /// Installs the engine for every interpreter. Idempotent.
    static func install() {
        _ = installation
    }
}

/// Compiled patterns, shared by all interpreters.
private final class RegexCache: @unchecked Sendable {
    private struct Key: Hashable {
        let pattern: String
        let flags: UInt32
    }

    private let lock = NSLock()
    private var entries: [Key: NSRegularExpression] = [:]
    private let capacity = 128

    func regex(_ pattern: String, flags: UInt32) throws -> NSRegularExpression {
        let key = Key(pattern: pattern, flags: flags)
        lock.lock()
        let cached = entries[key]
        lock.unlock()
        if let cached { return cached }
        var options: NSRegularExpression.Options = []
        if flags & UInt32(LUART_REGEX_CASELESS) != 0 { options.insert(.caseInsensitive) }
        if flags & UInt32(LUART_REGEX_MULTILINE) != 0 { options.insert(.anchorsMatchLines) }
        if flags & UInt32(LUART_REGEX_DOTALL) != 0 { options.insert(.dotMatchesLineSeparators) }
        if flags & UInt32(LUART_REGEX_EXTENDED) != 0 { options.insert(.allowCommentsAndWhitespace) }
        // NSRegularExpression refuses an empty pattern, which matches everywhere.
        let regex = try NSRegularExpression(pattern: pattern.isEmpty ? "(?:)" : pattern, options: options)
        lock.lock()
        if entries.count >= capacity { entries.removeAll(keepingCapacity: true) }
        entries[key] = regex
        lock.unlock()
        return regex
    }
}

private let cache = RegexCache()

private func duplicate(_ message: String) -> UnsafeMutablePointer<CChar>? {
    message.withCString { strdup($0) }
}

private let regexSearch: luart_regex_fn = { pattern, patternLength, flags, subject, subjectLength,
                                           start, maxMatches, result in
    guard let result else { return }
    let patternText = String(decoding: UnsafeRawBufferPointer(start: pattern, count: patternLength),
                             as: UTF8.self)
    let regex: NSRegularExpression
    do {
        regex = try cache.regex(patternText, flags: flags)
    } catch {
        result.pointee.error = duplicate("not a valid regular expression")
        return
    }
    let text = String(decoding: UnsafeRawBufferPointer(start: subject, count: subjectLength),
                      as: UTF8.self)

    // UTF-8 byte offset of each UTF-16 offset (the engine's unit), and the
    // UTF-16 offset of the starting byte.
    var byteOffset: [Int] = []
    byteOffset.reserveCapacity(subjectLength + 1)
    var bytes = 0
    var startUnit = -1
    for scalar in text.unicodeScalars {
        if startUnit < 0 && bytes >= start { startUnit = byteOffset.count }
        let units = scalar.utf16.count
        for _ in 0..<units { byteOffset.append(bytes) }
        bytes += scalar.utf8.count
    }
    byteOffset.append(bytes)
    if startUnit < 0 { startUnit = byteOffset.count - 1 }

    let groups = regex.numberOfCaptureGroups
    var ranges: [Int] = []
    var count = 0
    let searchRange = NSRange(location: startUnit, length: byteOffset.count - 1 - startUnit)
    regex.enumerateMatches(in: text, options: [], range: searchRange) { match, _, stop in
        guard let match else { return }
        for group in 0...groups {
            let range = match.range(at: group)
            if range.location == NSNotFound {
                ranges.append(-1)
                ranges.append(-1)
            } else {
                ranges.append(byteOffset[range.location])
                ranges.append(byteOffset[range.location + range.length])
            }
        }
        count += 1
        if maxMatches > 0 && count >= maxMatches { stop.pointee = true }
    }

    result.pointee.groups = groups
    result.pointee.matches = count
    guard count > 0 else { return }
    guard let buffer = malloc(ranges.count * MemoryLayout<Int>.stride)?
        .bindMemory(to: Int.self, capacity: ranges.count) else { return }
    for (i, value) in ranges.enumerated() { buffer[i] = value }
    // size_t imports as Int: -1 is LUART_REGEX_NONE.
    result.pointee.ranges = buffer
}
