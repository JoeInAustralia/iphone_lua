import XCTest
@testable import LuaEditor

final class HighlightsQueryTests: XCTestCase {
    func testRewritesUnsupportedPredicates() {
        let query = """
        ((identifier) @constant
         (#lua-match? @constant "^[A-Z][A-Z_0-9]*$"))
        (function_call
          (identifier) @function.builtin
          (#any-of? @function.builtin
            ;; built-in functions
            "print" "pairs"
            "x.y"))
        (comment) @comment
        """
        let result = HighlightsQuery.rewritingUnsupportedPredicates(query)
        XCTAssertFalse(result.contains("lua-match"))
        XCTAssertFalse(result.contains("any-of"))
        XCTAssertTrue(result.contains(#"(#match? @constant "^[A-Z][A-Z_0-9]*$"))"#))
        XCTAssertTrue(result.contains(#"(#match? @function.builtin "^(print|pairs|x\.y)$"))"#))
        XCTAssertTrue(result.hasSuffix("(comment) @comment"))
    }

    func testBundledLuaQueryHasNoUnsupportedPredicates() throws {
        let result = try XCTUnwrap(HighlightsQuery.lua)
        let predicates = result.components(separatedBy: "(#").dropFirst().map {
            String($0.prefix { $0 != " " && $0 != "\n" })
        }
        XCTAssertFalse(predicates.isEmpty)
        for predicate in predicates {
            XCTAssertTrue(["eq?", "not-eq?", "match?", "not-match?"].contains(predicate), predicate)
        }
    }
}
