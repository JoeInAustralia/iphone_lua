import Runestone
import XCTest
@testable import LuaEditor

@MainActor
final class BlockMarkersTests: XCTestCase {
    private func highlights(_ text: String, caret: Int, display: BlockDisplay = BlockDisplay()) -> [NSRange] {
        let editor = EditorController()
        editor.blockDisplay = display
        editor.textView.text = text
        editor.blockMarkers.textDidChange()
        editor.textView.selectedRange = NSRange(location: caret, length: 0)
        editor.blockMarkers.selectionDidChange()
        return editor.textView.highlightedRanges
            .filter { $0.id.hasPrefix(BlockMarkersController.highlightPrefix) }
            .map(\.range)
    }

    func testCaretOnEndHighlightsItsStart() {
        let text = "if x then\n  y()\nend"
        let expected = [NSRange(location: 0, length: 2), NSRange(location: 5, length: 4),
                        NSRange(location: 16, length: 3)]
        XCTAssertEqual(highlights(text, caret: 19), expected)
        XCTAssertEqual(highlights(text, caret: 1), expected)
        // Inside `y()`: the brackets.
        XCTAssertEqual(highlights(text, caret: 14), [NSRange(location: 13, length: 1), NSRange(location: 14, length: 1)])
        // Not on a block token.
        XCTAssertEqual(highlights(text, caret: 3), [])
    }

    func testHighlightingCanBeTurnedOff() {
        var display = BlockDisplay()
        display.highlightsMatches = false
        XCTAssertEqual(highlights("do end", caret: 0, display: display), [])
    }

    func testUnmatchedEndIsHighlighted() {
        XCTAssertEqual(highlights("x = 1\nend", caret: 9), [NSRange(location: 6, length: 3)])
    }

    func testSettingsPersist() {
        let defaults = UserDefaults(suiteName: "BlockMarkersTests")!
        defaults.removePersistentDomain(forName: "BlockMarkersTests")
        let settings = EditorSettings(defaults: defaults)
        XCTAssertEqual(settings.blockDisplay, BlockDisplay())
        settings.blockDisplay.placement = .gutter
        settings.blockDisplay.showsMarkers = false
        settings.blockDisplay.style = .lines
        let reloaded = EditorSettings(defaults: defaults)
        XCTAssertEqual(reloaded.blockDisplay.placement, .gutter)
        XCTAssertEqual(reloaded.blockDisplay.showsMarkers, false)
        XCTAssertEqual(reloaded.blockDisplay.style, .lines)
    }

    func testIndentationPlacementFallsBackForUnderIndentedBlocks() {
        let editor = EditorController()
        let text = "if a then\n  x()\nend\n  while b do\ny()\n  end"
        editor.textView.text = text
        editor.blockMarkers.textDidChange()
        let columns = editor.blockMarkers.indentColumns
        XCTAssertEqual(columns[0], .some(0))
        // `y()` is left of `while`: drawn in the gutter instead.
        let whileStart = (text as NSString).range(of: "while").location
        XCTAssertEqual(columns[whileStart], .some(nil))
    }

    func testFixIndentationKeepsCaretBesideItsText() {
        let editor = EditorController()
        editor.textView.text = "if a then\nx()\nend"
        editor.textView.selectedRange = NSRange(location: 11, length: 0)  // after `x`
        editor.fixIndentation()
        XCTAssertEqual(editor.textView.text, "if a then\n  x()\nend")
        XCTAssertEqual(editor.textView.selectedRange.location, 13)
    }

    func testIndentationPlacementFallsBackForWrappedLines() {
        let editor = EditorController()
        editor.textView.frame = CGRect(x: 0, y: 0, width: 320, height: 600)
        let long = String(repeating: "x", count: 200)
        let text = "do\n  if a then\n    y = 1\n  end\n  if b then\n    s = '\(long)'\n  end\nend"
        editor.textView.text = text
        editor.blockMarkers.textDidChange()
        let columns = editor.blockMarkers.indentColumns
        let string = text as NSString
        let first = string.range(of: "if a").location
        let second = string.range(of: "if b").location
        XCTAssertEqual(columns[first], .some(2))
        // Its long line wraps and would cross the marker.
        XCTAssertEqual(columns[second], .some(nil))
        // The `do` around it follows it to the gutter, so that its marker
        // still encloses the inner one.
        XCTAssertEqual(columns[0], .some(nil))
    }

    func testOuterMarkersEncloseInnerOnes() {
        let editor = EditorController()
        editor.textView.frame = CGRect(x: 0, y: 0, width: 320, height: 600)
        let text = "function f()\n  if a then\n    for i = 1, 2 do\n  x()\n    end\n  end\nend\ndo\n  y()\nend"
        editor.textView.text = text
        editor.blockMarkers.textDidChange()
        let string = text as NSString
        let blocks = editor.blockMarkers.structure.blocks.filter(\.isKeywordBlock)
        // `x()` is left of `for`, so `for`, `if` and `function` all use the
        // gutter; the separate `do` block keeps its place.
        for name in ["function", "if", "for"] {
            XCTAssertEqual(editor.blockMarkers.indentColumns[string.range(of: name).location], .some(nil), name)
        }
        XCTAssertEqual(editor.blockMarkers.indentColumns[string.range(of: "do\n  y").location], .some(0))
        // In every placement, an outer marker is further from the text than
        // the markers inside it.
        for placement in BlockDisplay.Placement.allCases {
            var display = BlockDisplay()
            display.placement = placement
            editor.blockDisplay = display
            let x = { (name: String) in
                editor.blockMarkers.markerPosition(for: blocks.first { string.substring(with: NSRange(location: $0.opener.lowerBound, length: $0.opener.count)) == name }!).x
            }
            if placement == .right {
                XCTAssertGreaterThan(x("function"), x("if"), "\(placement)")
                XCTAssertGreaterThan(x("if"), x("for"), "\(placement)")
            } else {
                XCTAssertLessThan(x("function"), x("if"), "\(placement)")
                XCTAssertLessThan(x("if"), x("for"), "\(placement)")
            }
        }
    }
}
