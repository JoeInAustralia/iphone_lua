import Foundation
import Runestone
import TreeSitterLuaQueries
import TreeSitterLuaRunestone

/// Rewrites a tree-sitter highlights query so that it only uses the
/// predicates Runestone evaluates (`#eq?`, `#match?` and their `#not-`
/// forms). The Lua query uses `#lua-match?` and `#any-of?`. Runestone
/// skips such patterns, and in debug builds records their names in a
/// static array without a lock; two highlighting operations on different
/// threads can then corrupt memory and crash the app.
enum HighlightsQuery {
    /// The Lua highlights query from TreeSitterLanguages, rewritten.
    static var lua: String? {
        (try? String(contentsOf: TreeSitterLuaQueries.Query.highlightsFileURL, encoding: .utf8))
            .map(rewritingUnsupportedPredicates)
    }

    static func rewritingUnsupportedPredicates(_ query: String) -> String {
        var result = query.replacingOccurrences(of: "(#lua-match? ", with: "(#match? ")
        while let start = result.range(of: "(#any-of? ") {
            // Find the closing parenthesis, skipping strings and comments.
            var index = start.upperBound
            var depth = 1
            var inString = false
            var inComment = false
            var tokens = ""
            while index < result.endIndex, depth > 0 {
                let character = result[index]
                if inComment {
                    if character == "\n" { inComment = false; tokens.append(" ") }
                } else if inString {
                    tokens.append(character)
                    if character == "\\" {
                        index = result.index(after: index)
                        if index < result.endIndex { tokens.append(result[index]) }
                    } else if character == "\"" {
                        inString = false
                    }
                } else if character == ";" {
                    inComment = true
                } else if character == "\"" {
                    inString = true
                    tokens.append(character)
                } else if character == "(" {
                    depth += 1
                    tokens.append(character)
                } else if character == ")" {
                    depth -= 1
                    if depth > 0 { tokens.append(character) }
                } else {
                    tokens.append(character)
                }
                index = result.index(after: index)
            }
            guard depth == 0 else { break }
            // tokens: `@capture "a" "b" ...`
            let parts = tokens.split(whereSeparator: { $0.isWhitespace })
            guard let capture = parts.first, capture.hasPrefix("@") else { break }
            let words = parts.dropFirst().map { part -> String in
                let word = part.hasPrefix("\"") && part.hasSuffix("\"") && part.count >= 2
                    ? String(part.dropFirst().dropLast()) : String(part)
                return NSRegularExpression.escapedPattern(for: word)
            }
            let pattern = "^(" + words.joined(separator: "|") + ")$"
            result.replaceSubrange(start.lowerBound..<index, with: "(#match? \(capture) \"\(pattern)\")")
        }
        return result
    }
}

extension TreeSitterLanguage {
    /// Lua, with a highlights query that uses only predicates Runestone
    /// supports. See `HighlightsQuery`.
    static let luaEditor: TreeSitterLanguage = {
        let highlights = HighlightsQuery.lua.map { TreeSitterLanguage.Query(string: $0) }
        let injections = TreeSitterLanguage.Query(contentsOf: TreeSitterLuaQueries.Query.injectionsFileURL)
        return TreeSitterLanguage(TreeSitterLanguage.lua.languagePointer,
                                  highlightsQuery: highlights, injectionsQuery: injections)
    }()
}
