import Foundation
import XCTest
@testable import LuaCompletion

final class BlockStructureTests: XCTestCase {
    /// The text of each part of a block, in order.
    private func words(_ block: LuaBlockStructure.Block?, in text: String) -> [String] {
        guard let block else { return [] }
        let string = text as NSString
        return block.parts.map { string.substring(with: NSRange(location: $0.lowerBound, length: $0.count)) }
    }

    private func location(of word: String, in text: String, occurrence: Int = 1) -> Int {
        let string = text as NSString
        var range = NSRange(location: 0, length: 0)
        for _ in 0..<occurrence {
            let start = range.upperBound
            range = string.range(of: word, range: NSRange(location: start, length: string.length - start))
        }
        return range.location
    }

    func testMatchesKeywordBlocks() {
        let text = """
            local function f(n)
              if n < 2 then
                return n
              elseif n > 9 then
                return 9
              else
                while true do break end
              end
              for i = 1, 3 do print(i) end
              repeat n = n - 1 until n == 0
              do local x = 1 end
            end
            """
        let structure = LuaBlockStructure(text: text)
        XCTAssertTrue(structure.unmatchedClosers.isEmpty)
        let keywordBlocks = structure.blocks.filter(\.isKeywordBlock)
        XCTAssertEqual(keywordBlocks.map(\.kind), [.function, .if, .while, .for, .repeat, .do])
        XCTAssertEqual(keywordBlocks.map(\.depth), [0, 1, 2, 1, 1, 1])
        XCTAssertTrue(keywordBlocks.allSatisfy { $0.closer != nil })

        let ifBlock = structure.block(at: location(of: "if", in: text))
        XCTAssertEqual(words(ifBlock, in: text), ["if", "then", "elseif", "then", "else", "end"])
        let whileBlock = structure.block(at: location(of: "while", in: text))
        XCTAssertEqual(words(whileBlock, in: text), ["while", "do", "end"])
        let repeatBlock = structure.block(at: location(of: "until", in: text) + 2)
        XCTAssertEqual(words(repeatBlock, in: text), ["repeat", "until"])

        // The last `end` closes the function.
        let lastEnd = (text as NSString).range(of: "end", options: .backwards).location
        let function = structure.block(at: lastEnd + 3)
        XCTAssertEqual(function?.kind, .function)
        XCTAssertEqual(function?.opener.lowerBound, location(of: "function", in: text))
    }

    func testCaretTouchingTwoTokens() {
        let text = "f(function() end)"
        let structure = LuaBlockStructure(text: text)
        // Caret between `end` and `)`: inside neither, just after `end`.
        let caret = location(of: "end", in: text) + 3
        XCTAssertEqual(structure.block(at: caret)?.kind, .function)
        // Caret after `)`.
        XCTAssertEqual(structure.block(at: caret + 1)?.kind, .parentheses)
        // Caret not on a block token.
        XCTAssertNil(structure.block(at: 0))
    }

    func testIgnoresKeywordsInStringsAndComments() {
        let text = """
            -- if this were code it would need an end
            local s = "function end"
            do end
            """
        let structure = LuaBlockStructure(text: text)
        XCTAssertEqual(structure.blocks.map(\.kind), [.do])
        XCTAssertTrue(structure.unmatchedClosers.isEmpty)
    }

    func testUnfinishedCode() {
        let text = """
            function f()
              if x then
                print(
            end
            end
            """
        let structure = LuaBlockStructure(text: text)
        // The `if` is closed by the first `end` despite the open bracket,
        // the function by the second.
        let function = structure.blocks.first { $0.kind == .function }
        let ifBlock = structure.blocks.first { $0.kind == .if }
        XCTAssertEqual(ifBlock?.closer?.lowerBound, location(of: "end", in: text))
        XCTAssertEqual(function?.closer?.lowerBound, location(of: "end", in: text, occurrence: 2))
        XCTAssertNil(structure.blocks.last { $0.kind == .parentheses }?.closer)

        let extra = LuaBlockStructure(text: "do end end until")
        XCTAssertEqual(extra.unmatchedClosers, [7..<10, 11..<16])

        let open = LuaBlockStructure(text: "while x do")
        XCTAssertEqual(open.blocks.first?.closer, nil)
        XCTAssertEqual(open.blocks.first?.middles, [8..<10])
    }
}
