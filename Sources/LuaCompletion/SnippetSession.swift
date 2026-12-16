import LuaMetadata

extension Snippet.Expansion {
    /// The expansion laid out for insertion on a line indented by
    /// `indentation`: each line after the first gets that indentation, and
    /// each tab in the snippet becomes `indentUnit`. Stop ranges move with
    /// the text.
    public func indented(by indentation: String, unit indentUnit: String) -> Snippet.Expansion {
        let source = Array(text.utf16)
        var output: [UInt16] = []
        output.reserveCapacity(source.count)
        // map[i] is where offset i of the old text ends up.
        var map = [Int](repeating: 0, count: source.count + 1)
        let newline = Array("\n".utf16) + Array(indentation.utf16)
        let tab = Array(indentUnit.utf16)
        for (i, unit) in source.enumerated() {
            map[i] = output.count
            if unit == 0x0A {
                output += newline
            } else if unit == 0x09 {
                output += tab
            } else {
                output.append(unit)
            }
        }
        map[source.count] = output.count
        let stops = self.stops.map { stop in
            Snippet.Stop(index: stop.index,
                         ranges: stop.ranges.map { map[$0.lowerBound]..<map[$0.upperBound] },
                         choices: stop.choices)
        }
        return Snippet.Expansion(text: String(decoding: output, as: UTF16.self), stops: stops)
    }
}

/// The placeholders of one inserted snippet, kept up to date as the text
/// changes, and which of them is selected.
public struct SnippetSession: Sendable {
    public struct Field: Sendable, Equatable {
        public var index: Int
        /// Linked copies; the first is the one selected.
        public var ranges: [Range<Int>]
        public var choices: [String]?
        /// The function parameter the field is for, if any.
        public var parameter: Parameter?
        /// Gone because the text around it was replaced.
        public var isRemoved = false
        /// The text the field held when inserted.
        public var initialLength: Int
    }

    public private(set) var fields: [Field]
    /// Index into `fields` of the selected one.
    public private(set) var current = 0

    /// Starts a session for `expansion` inserted at `location`, or returns
    /// nil when it has no placeholders other than the final position.
    public init?(expansion: Snippet.Expansion, at location: Int, parameters: [Int: Parameter] = [:]) {
        fields = expansion.stops.map { stop in
            let ranges = stop.ranges.map { ($0.lowerBound + location)..<($0.upperBound + location) }
            return Field(index: stop.index, ranges: ranges, choices: stop.choices,
                         parameter: parameters[stop.index], initialLength: ranges.first?.count ?? 0)
        }
        guard fields.count > 1 else { return nil }
    }

    public var currentField: Field { fields[current] }
    /// What to select for the current field.
    public var selection: Range<Int> { fields[current].ranges[0] }
    /// The final position, where the caret goes at the end.
    public var finalPosition: Int { fields[fields.count - 1].ranges[0].lowerBound }
    /// Whether the current field is the final position.
    public var isAtEnd: Bool { current == fields.count - 1 }
    public var hasPrevious: Bool { fields[..<current].contains { !$0.isRemoved } }

    /// Moves to the next field. Returns false when that is the final
    /// position, which ends the session.
    public mutating func next() -> Bool {
        var i = current + 1
        while i < fields.count - 1 && fields[i].isRemoved { i += 1 }
        current = min(i, fields.count - 1)
        return !isAtEnd
    }

    /// Moves to the previous field still in the text.
    public mutating func previous() {
        var i = current - 1
        while i >= 0 && fields[i].isRemoved { i -= 1 }
        if i >= 0 { current = i }
    }

    /// Updates the fields for a change: `range` of the old text replaced by
    /// `length` UTF-16 units. Returns false when the change is outside the
    /// selected field, which ends the session.
    public mutating func update(replacing range: Range<Int>, length: Int) -> Bool {
        let inside = fields[current].ranges.contains { range.lowerBound >= $0.lowerBound && range.upperBound <= $0.upperBound }
        guard inside else { return false }
        for f in fields.indices {
            let grows = f == current
            for r in fields[f].ranges.indices {
                let (moved, removed) = Self.move(fields[f].ranges[r], for: range, length: length, grows: grows)
                fields[f].ranges[r] = moved
                if removed { fields[f].isRemoved = true }
            }
        }
        return true
    }

    private static func move(_ r: Range<Int>, for edit: Range<Int>, length: Int, grows: Bool) -> (Range<Int>, Bool) {
        let lo = edit.lowerBound, hi = edit.upperBound
        let delta = length - edit.count
        if hi < r.lowerBound || (hi == r.lowerBound && (lo < hi || !grows)) {
            return ((r.lowerBound + delta)..<(r.upperBound + delta), false)
        }
        if lo > r.upperBound || (lo == r.upperBound && !grows) {
            return (r, false)
        }
        if lo >= r.lowerBound && hi <= r.upperBound {
            return (r.lowerBound..<(r.upperBound + delta), false)
        }
        if lo <= r.lowerBound && hi >= r.upperBound {
            // The whole field was replaced from outside it.
            return (lo..<lo, true)
        }
        if lo < r.lowerBound {
            let start = lo + length
            return (start..<max(start, r.upperBound + delta), false)
        }
        return (r.lowerBound..<max(r.lowerBound, lo), false)
    }

    /// For typing `text` over `range` inside the selected field when it has
    /// linked copies: the same edit in every copy, last first, so they can
    /// be made one after another. Nil when there is nothing to link.
    public func linkedEdits(replacing range: Range<Int>, with text: String) -> [(range: Range<Int>, text: String)]? {
        let field = fields[current]
        guard field.ranges.count > 1, field.index != 0,
              let primary = field.ranges.first(where: { range.lowerBound >= $0.lowerBound && range.upperBound <= $0.upperBound })
        else { return nil }
        let start = range.lowerBound - primary.lowerBound
        let end = range.upperBound - primary.lowerBound
        let edits = field.ranges.map { r in ((r.lowerBound + start)..<(r.lowerBound + min(end, r.count)), text) }
        return edits.sorted { $0.0.lowerBound > $1.0.lowerBound }.map { (range: $0.0, text: $0.1) }
    }
}

/// Snippets inserted inside each other's placeholders, innermost last.
public struct SnippetNavigator: Sendable {
    public private(set) var sessions: [SnippetSession] = []

    public init() {}

    public var isActive: Bool { !sessions.isEmpty }
    public var current: SnippetSession? { sessions.last }
    public var currentField: SnippetSession.Field? { sessions.last?.currentField }
    public var hasPrevious: Bool { sessions.last?.hasPrevious ?? false }

    /// Starts navigating a newly inserted snippet. Returns what to select.
    public mutating func begin(_ session: SnippetSession) -> Range<Int> {
        sessions.append(session)
        return session.selection
    }

    /// Moves to the next placeholder and returns what to select: a field,
    /// or the caret position where the innermost snippet ends.
    public mutating func next() -> Range<Int>? {
        guard var session = sessions.popLast() else { return nil }
        if session.next() {
            sessions.append(session)
            return session.selection
        }
        let end = session.finalPosition
        return end..<end
    }

    public mutating func previous() -> Range<Int>? {
        guard var session = sessions.popLast() else { return nil }
        session.previous()
        sessions.append(session)
        return session.selection
    }

    /// Updates every snippet for a change to the text. Snippets the change
    /// falls outside of end, with those inside them.
    public mutating func update(replacing range: Range<Int>, length: Int) {
        var kept: [SnippetSession] = []
        for var session in sessions {
            guard session.update(replacing: range, length: length) else { break }
            kept.append(session)
        }
        sessions = kept
    }

    public func linkedEdits(replacing range: Range<Int>, with text: String) -> [(range: Range<Int>, text: String)]? {
        sessions.last?.linkedEdits(replacing: range, with: text)
    }

    public mutating func cancel() {
        sessions = []
    }
}
