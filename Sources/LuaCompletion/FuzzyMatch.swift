/// Scores how well a candidate matches what was typed.
public enum FuzzyMatch {
    /// A score, higher is better, or nil when `query` does not match.
    ///
    /// The query's characters must appear in order in the candidate, and the
    /// first one must start the candidate or one of its words (after `_` or
    /// at a capital letter). Exact prefixes score best, then case-insensitive
    /// prefixes, then matches on word starts, then other subsequences.
    public static func score(_ candidate: String, query: String) -> Int? {
        if query.isEmpty { return 0 }
        let c = Array(candidate)
        let q = Array(query)
        guard q.count <= c.count else { return nil }
        if candidate.hasPrefix(query) { return 1000 - (c.count - q.count) }
        let lowerC = c.map { Character($0.lowercased()) }
        let lowerQ = q.map { Character($0.lowercased()) }
        if lowerC.starts(with: lowerQ) { return 900 - (c.count - q.count) }

        func isWordStart(_ i: Int) -> Bool {
            i == 0 || c[i - 1] == "_" || c[i - 1] == "." || c[i - 1] == ":"
                || (c[i].isUppercase && !c[i - 1].isUppercase)
                || (c[i].isNumber && !c[i - 1].isNumber)
        }

        // Greedy match that prefers word starts.
        var score = 600
        var ci = 0
        var lastMatch = -1
        for (qi, character) in lowerQ.enumerated() {
            var found: Int?
            // Prefer the next word start holding the character.
            var j = ci
            while j < c.count {
                if lowerC[j] == character && isWordStart(j) { found = j; break }
                j += 1
            }
            // Else the next plain occurrence, if it follows the last match.
            if found == nil || (qi > 0 && lastMatch + 1 < c.count && lowerC[lastMatch + 1] == character) {
                if qi > 0, lastMatch + 1 < c.count, lowerC[lastMatch + 1] == character {
                    found = lastMatch + 1
                } else if found == nil {
                    j = ci
                    while j < c.count && lowerC[j] != character { j += 1 }
                    if j < c.count { found = j }
                }
            }
            guard let match = found else { return nil }
            if qi == 0 && !isWordStart(match) { return nil }
            if qi > 0 {
                if match == lastMatch + 1 { score += 0 } else if isWordStart(match) { score -= 10 } else { score -= 40 }
            }
            lastMatch = match
            ci = match + 1
        }
        return max(1, score - (c.count - q.count))
    }
}
