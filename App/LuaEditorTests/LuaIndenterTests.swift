import XCTest
@testable import LuaEditor

final class LuaIndenterTests: XCTestCase {
    /// Applies the return key at `|` in `source` and returns the result, with
    /// `|` marking the caret.
    private func pressReturn(_ source: String) -> String {
        let caret = (source as NSString).range(of: "|").location
        let text = (source as NSString).replacingCharacters(in: NSRange(location: caret, length: 1), with: "")
        let edit = LuaIndenter.lineBreak(in: text, selection: NSRange(location: caret, length: 0))
        let result = (text as NSString).replacingCharacters(in: edit.range, with: edit.text)
        return (result as NSString).replacingCharacters(in: NSRange(location: edit.caretLocation, length: 0), with: "|")
    }

    func testKeepsIndentation() {
        XCTAssertEqual(pressReturn("  print(1)|"), "  print(1)\n  |")
        XCTAssertEqual(pressReturn("x = 1|"), "x = 1\n|")
    }

    func testIndentsAfterBlockOpeners() {
        XCTAssertEqual(pressReturn("if x then|"), "if x then\n  |")
        XCTAssertEqual(pressReturn("for i = 1, 10 do|"), "for i = 1, 10 do\n  |")
        XCTAssertEqual(pressReturn("  local function f(a, b)|"), "  local function f(a, b)\n    |")
        XCTAssertEqual(pressReturn("repeat|"), "repeat\n  |")
        XCTAssertEqual(pressReturn("local t = {|"), "local t = {\n  |")
        XCTAssertEqual(pressReturn("pcall(function()|"), "pcall(function()\n  |")
    }

    func testDoesNotIndentAfterClosedBlocks() {
        XCTAssertEqual(pressReturn("if x then return end|"), "if x then return end\n|")
        XCTAssertEqual(pressReturn("local t = {1, 2}|"), "local t = {1, 2}\n|")
        XCTAssertEqual(pressReturn("print('then do (')|"), "print('then do (')\n|")
        XCTAssertEqual(pressReturn("x = 1 -- then|"), "x = 1 -- then\n|")
    }

    func testOutdentsClosingLines() {
        XCTAssertEqual(pressReturn("if x then\n  print(x)\n  end|"), "if x then\n  print(x)\nend\n|")
        XCTAssertEqual(pressReturn("if x then\n  end|"), "if x then\nend\n|")
        XCTAssertEqual(pressReturn("if x then\n  a()\n  else|"), "if x then\n  a()\nelse\n  |")
        XCTAssertEqual(pressReturn("if x then\n  a()\n  elseif y then|"), "if x then\n  a()\nelseif y then\n  |")
        XCTAssertEqual(pressReturn("repeat\n  a()\n\n  until done|"), "repeat\n  a()\n\nuntil done\n|")
    }

    func testDoesNotOutdentAlreadyOutdentedLines() {
        XCTAssertEqual(pressReturn("if x then\n  a()\nend|"), "if x then\n  a()\nend\n|")
    }

    func testSplitsBracketPairs() {
        XCTAssertEqual(pressReturn("local t = {|}"), "local t = {\n  |\n}")
        XCTAssertEqual(pressReturn("  f(|)"), "  f(\n    |\n  )")
    }

    func testReplacesSelection() {
        let edit = LuaIndenter.lineBreak(in: "if x then abc", selection: NSRange(location: 9, length: 4))
        XCTAssertEqual(edit, LuaIndenter.Edit(range: NSRange(location: 9, length: 4), text: "\n  ", caretLocation: 12))
    }
}

final class LineRangeTests: XCTestCase {
    func testRangeOfLine() {
        let text = "a\nbc\n\nd"
        XCTAssertEqual(EditorController.range(ofLine: 1, in: text), NSRange(location: 0, length: 1))
        XCTAssertEqual(EditorController.range(ofLine: 2, in: text), NSRange(location: 2, length: 2))
        XCTAssertEqual(EditorController.range(ofLine: 3, in: text), NSRange(location: 5, length: 0))
        XCTAssertEqual(EditorController.range(ofLine: 4, in: text), NSRange(location: 6, length: 1))
        XCTAssertNil(EditorController.range(ofLine: 5, in: text))
    }
}
