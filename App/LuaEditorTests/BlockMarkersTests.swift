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
        settings.blockDisplay.side = .left
        settings.blockDisplay.showsMarkers = false
        settings.blockDisplay.style = .lines
        let reloaded = EditorSettings(defaults: defaults)
        XCTAssertEqual(reloaded.blockDisplay.side, .left)
        XCTAssertEqual(reloaded.blockDisplay.showsMarkers, false)
        XCTAssertEqual(reloaded.blockDisplay.style, .lines)
    }
}
