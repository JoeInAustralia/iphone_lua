import LuaCompletion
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
        settings.blockDisplay.placement = .right
        settings.blockDisplay.armsReachCode = true
        settings.blockDisplay.showsMarkers = false
        settings.blockDisplay.style = .lines
        let reloaded = EditorSettings(defaults: defaults)
        XCTAssertEqual(reloaded.blockDisplay.placement, .right)
        XCTAssertTrue(reloaded.blockDisplay.armsReachCode)
        XCTAssertEqual(reloaded.blockDisplay.showsMarkers, false)
        XCTAssertEqual(reloaded.blockDisplay.style, .lines)
    }

    func testFixIndentationKeepsCaretBesideItsText() {
        let editor = EditorController()
        editor.textView.text = "if a then\nx()\nend"
        editor.textView.selectedRange = NSRange(location: 11, length: 0)  // after `x`
        editor.fixIndentation()
        XCTAssertEqual(editor.textView.text, "if a then\n  x()\nend")
        XCTAssertEqual(editor.textView.selectedRange.location, 13)
    }

    private func markerEditor(_ text: String) -> (EditorController, [String: LuaBlockStructure.Block]) {
        let editor = EditorController()
        editor.textView.frame = CGRect(x: 0, y: 0, width: 320, height: 600)
        editor.textView.text = text
        editor.blockMarkers.textDidChange()
        let string = text as NSString
        var blocks: [String: LuaBlockStructure.Block] = [:]
        for block in editor.blockMarkers.structure.blocks where block.isKeywordBlock {
            // Name each block by its line's first words, e.g. "if a".
            let line = string.substring(from: block.opener.lowerBound).prefix { $0 != "\n" }
            blocks[String(line.prefix(4))] = block
        }
        return (editor, blocks)
    }

    func testEachLevelHasOneColumnAndOuterMarkersEncloseInnerOnes() {
        let text = """
            function f()
              if a then
            x()
                for i = 1, 2 do
                  y()
                end
              end
            end
            do
              while b do
                z()
              end
            end
            """
        let (editor, blocks) = markerEditor(text)
        for placement in BlockDisplay.Placement.allCases {
            var display = BlockDisplay()
            display.placement = placement
            editor.blockDisplay = display
            let x = { (name: String) in editor.blockMarkers.markerPosition(for: blocks[name]!).x }
            let margin = { (name: String) in editor.blockMarkers.markerPosition(for: blocks[name]!).margin }
            // Same level, same column, however each block is indented.
            XCTAssertEqual(x("func"), x("do"), "\(placement)")
            XCTAssertEqual(x("if a"), x("whil"), "\(placement)")
            // All arms stop at one margin.
            XCTAssertEqual(margin("func"), margin("for "), "\(placement)")
            if placement == .right {
                XCTAssertGreaterThan(x("func"), x("if a"))
                XCTAssertGreaterThan(x("if a"), x("for "))
                XCTAssertLessThan(margin("for "), x("for "))
            } else {
                XCTAssertLessThan(x("func"), x("if a"))
                XCTAssertLessThan(x("if a"), x("for "))
                XCTAssertGreaterThan(margin("for "), x("for "))
                // The strip is outside the grey gutter, before the code.
                XCTAssertGreaterThanOrEqual(x("func"), editor.textView.gutterWidth)
                XCTAssertEqual(editor.textView.gutterTrailingPadding, 6)
            }
        }
    }

    func testArmsCanReachIntoTheCode() {
        let text = "do\n    if a then\n      x()\n    end\nend"
        let (editor, blocks) = markerEditor(text)
        let ifBlock = blocks["if a"]!
        let margin = editor.blockMarkers.markerPosition(for: ifBlock).margin
        // By default, arms stop at the margin.
        XCTAssertEqual(editor.blockMarkers.armEnd(forLineAt: ifBlock.opener.lowerBound, margin: margin), margin)
        var display = BlockDisplay()
        display.armsReachCode = true
        editor.blockDisplay = display
        let margin2 = editor.blockMarkers.markerPosition(for: ifBlock).margin
        let start = editor.blockMarkers.armEnd(forLineAt: ifBlock.opener.lowerBound, margin: margin2)
        let end = editor.blockMarkers.armEnd(forLineAt: ifBlock.closer!.lowerBound, margin: margin2)
        // `if` and its `end` are indented by 4: the arms go 4 characters in,
        // stopping just short of the keyword.
        let width = ("M" as NSString).size(withAttributes: [.font: editor.textView.theme.font]).width
        XCTAssertGreaterThan(start, margin2 + 3 * width)
        XCTAssertLessThan(start, margin2 + 1 + 4 * width)
        XCTAssertEqual(start, end, accuracy: 0.01)
        // Unindented lines: the arm stops at the margin.
        let outer = blocks["do"]!
        XCTAssertEqual(editor.blockMarkers.armEnd(forLineAt: outer.opener.lowerBound, margin: margin2), margin2)
    }
}
