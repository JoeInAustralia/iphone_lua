/// What changed between two versions of a text, in UTF-16 units.
public struct TextChange: Equatable, Sendable {
    /// The range of the old text that was replaced.
    public var range: Range<Int>
    /// The length of the text that replaced it.
    public var length: Int

    public init(range: Range<Int>, length: Int) {
        self.range = range
        self.length = length
    }

    /// The smallest single change that turns `old` into `new`. When several
    /// fit, as when a character is typed next to the same character, the
    /// one ending at `caret` (in the new text) is chosen.
    public static func between(_ old: [UInt16], _ new: [UInt16], caret: Int? = nil) -> TextChange? {
        guard old != new else { return nil }
        let limit = min(old.count, new.count)
        var prefix = 0
        while prefix < limit && old[prefix] == new[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < limit - prefix && old[old.count - 1 - suffix] == new[new.count - 1 - suffix] { suffix += 1 }
        // A simple insertion or deletion can sit in several places; slide it
        // left towards the caret.
        if let caret {
            let inserted = new.count - suffix - prefix
            let removed = old.count - suffix - prefix
            if removed == 0 {
                while prefix > 0 && prefix + inserted > caret && new[prefix - 1] == new[prefix - 1 + inserted] {
                    prefix -= 1
                    suffix += 1
                }
            } else if inserted == 0 {
                while prefix > 0 && prefix > caret && old[prefix - 1] == old[prefix - 1 + removed] {
                    prefix -= 1
                    suffix += 1
                }
            }
        }
        return TextChange(range: prefix..<(old.count - suffix), length: new.count - suffix - prefix)
    }
}
