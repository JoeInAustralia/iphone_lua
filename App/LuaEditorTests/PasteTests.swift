import Runestone
import UIKit
import XCTest
@testable import LuaEditor

/// Pastes a whole program into the editor, on screen and with the keyboard
/// up, as when a script is copied from elsewhere.
@MainActor
final class PasteTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
    }

    private func editor(_ text: String, width: CGFloat = 390, height: CGFloat = 330) throws -> EditorController {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let editor = EditorController()
        let controller = UIViewController()
        window.rootViewController = controller
        window.isHidden = false
        window.makeKey()
        editor.textView.frame = CGRect(x: 0, y: 60, width: width, height: height)
        controller.view.addSubview(editor.textView)
        self.window = window
        editor.textView.text = text
        editor.completion.reset()
        editor.blockMarkers.textDidChange()
        editor.textView.becomeFirstResponder()
        settle()
        return editor
    }

    /// Lets layout, drawing and background highlighting happen.
    private func settle(_ seconds: TimeInterval = 0.4) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }

    /// The responder that the Paste command goes to.
    private func paste(_ text: String, into editor: EditorController) throws {
        UIPasteboard.general.string = text
        let input = try XCTUnwrap(editor.textView.subviews.first { $0 is UITextInput })
        input.paste(nil)
        settle()
    }

    private func check(pasting text: String, over old: String, selection: NSRange, height: CGFloat = 330,
                       file: StaticString = #filePath, line: UInt = #line) throws {
        let editor = try editor(old, height: height)
        editor.textView.selectedRange = selection
        settle(0.1)
        try paste(text, into: editor)
        let expected = (old as NSString).replacingCharacters(in: selection, with: text)
        XCTAssertEqual(editor.textView.text, expected, file: file, line: line)
        let caret = selection.location + text.utf16.count
        XCTAssertEqual(editor.textView.selectedRange, NSRange(location: caret, length: 0), file: file, line: line)
        // The caret is on screen.
        let position = try XCTUnwrap(editor.textView.position(from: editor.textView.beginningOfDocument, offset: caret))
        let rect = editor.textView.caretRect(for: position)
        XCTAssertTrue(editor.textView.bounds.intersects(rect), "caret at \(rect), showing \(editor.textView.bounds)",
                      file: file, line: line)
    }

    func testPasteIntoEmptyFile() throws {
        try check(pasting: Self.program, over: "", selection: NSRange(location: 0, length: 0))
        try check(pasting: Self.program + "\n", over: "", selection: NSRange(location: 0, length: 0))
    }

    func testPasteOverEverything() throws {
        let old = EditorController.sampleProgram
        try check(pasting: Self.program, over: old, selection: NSRange(location: 0, length: old.utf16.count))
        try check(pasting: Self.program, over: Self.program, selection: NSRange(location: 0, length: Self.program.utf16.count))
    }

    func testPasteInTheMiddle() throws {
        let old = EditorController.sampleProgram
        try check(pasting: Self.program, over: old, selection: NSRange(location: 60, length: 0))
        try check(pasting: Self.program, over: old, selection: NSRange(location: old.utf16.count, length: 0))
    }

    func testPasteAtManyHeights() throws {
        for height in [CGFloat(150), 420, 700] {
            try check(pasting: Self.program, over: "", selection: NSRange(location: 0, length: 0), height: height)
        }
    }

    func testPasteWrappedLine() throws {
        let long = "-- " + String(repeating: "word ", count: 300)
        try check(pasting: long, over: "", selection: NSRange(location: 0, length: 0))
        try check(pasting: long, over: "x = 1", selection: NSRange(location: 5, length: 0))
    }

    func testPasteWithUnicodeLineSeparators() throws {
        // Some apps copy these in place of line breaks: one very long line.
        let text = Self.program.replacingOccurrences(of: "\n", with: "\u{2028}")
        try check(pasting: text, over: "", selection: NSRange(location: 0, length: 0))
    }

    func testUndoAndRedoLongText() throws {
        let long = "-- " + String(repeating: "word ", count: 300)
        for text in [long, Self.program] {
            let editor = try editor("")
            try paste(text, into: editor)
            let undoManager = try XCTUnwrap(editor.textView.undoManager)
            undoManager.undo()
            settle()
            XCTAssertEqual(editor.textView.text, "")
            undoManager.redo()
            settle()
            XCTAssertEqual(editor.textView.text, text)
            XCTAssertTrue(editor.textView.isAutomaticScrollEnabled)
        }
    }

    /// Asks what the iPhone keyboard asks about the caret's line. Runestone
    /// stops debug builds if the line has not been laid out.
    private func askLikeKeyboard(_ editor: EditorController, at location: Int) throws {
        let input = try XCTUnwrap(editor.textView.subviews.first { $0 is UITextInput } as? UITextInput)
        let position = try XCTUnwrap(input.position(from: input.beginningOfDocument, offset: location))
        for direction in [UITextStorageDirection.forward, .backward] {
            _ = input.tokenizer.isPosition(position, atBoundary: .line, inDirection: .storage(direction))
        }
        _ = input.caretRect(for: position)
    }

    func testKeyboardQueriesAfterPaste() throws {
        let editor = try editor("")
        try paste(Self.program, into: editor)
        try askLikeKeyboard(editor, at: Self.program.utf16.count)
    }

    func testKeyboardQueriesAfterSelectAll() throws {
        let editor = try editor(Self.program)
        let offset = editor.textView.contentOffset
        let input = try XCTUnwrap(editor.textView.subviews.first { $0 is UITextInput })
        input.selectAll(nil)
        settle(0.1)
        XCTAssertEqual(editor.textView.selectedRange, NSRange(location: 0, length: Self.program.utf16.count))
        XCTAssertEqual(editor.textView.contentOffset.y, offset.y, accuracy: 1)
        try askLikeKeyboard(editor, at: Self.program.utf16.count)
    }

    func testKeyboardQueriesAfterShowingLine() throws {
        let editor = try editor(Self.program)
        editor.showLine(116)
        settle()
        try askLikeKeyboard(editor, at: Self.program.utf16.count)
    }

    static let program = #"""
        -- Jewish date, weekday, sunset, and candle lighting and havdalah times
        -- for a location. Data from Hebcal.com (CC BY 4.0).
        --
        -- Input from Shortcuts: a Dictionary with
        --   latitude, longitude   from Get Current Location
        --   timezone              such as Australia/Sydney
        --   israel                optional, true for the Israel holiday schedule
        -- Result: a dictionary. Times are ISO 8601 text.

        -- Used when you run the script in the editor, and for anything
        -- the shortcut leaves out.
        local defaults = {
          latitude = -33.87,
          longitude = 151.21,
          timezone = "Australia/Sydney",
          israel = false,
        }

        local input = shortcuts.input_json() or {}

        local function setting(name)
          local value = input[name]
          if value == nil or value == json.null or value == "" then
            return defaults[name]
          end
          return value
        end

        -- Fetches one Hebcal page and decodes its JSON.
        local function hebcal(page, query)
          query.cfg = "json"
          local response, err = http.get({"https://www.hebcal.com/" .. page,
                                          query = query, timeout = 7})
          if not response then
            error("Could not reach Hebcal: " .. err, 0)
          end
          if not response.ok then
            error("Hebcal " .. page .. " gave status " .. response.status
                  .. ": " .. response.body:sub(1, 200), 0)
          end
          local data, reason = response:json()
          if not data then
            error("Hebcal " .. page .. " did not send JSON: " .. reason, 0)
          end
          return data
        end

        -- A query with the location, plus the given fields.
        local function at_location(fields)
          fields.latitude = setting("latitude")
          fields.longitude = setting("longitude")
          fields.tzid = setting("timezone")
          return fields
        end

        local function day(time)
          return date.format({time, format = "%Y-%m-%d"})
        end

        local now = date.now()
        local today = day(now)

        -- 1. Sunset today.
        local zmanim = hebcal("zmanim", at_location{date = today})
        local sunset = zmanim.times.sunset
        local after_sunset = now >= date.parse(sunset)

        -- 2. The Jewish date, which changes at sunset.
        local jewish = hebcal("converter", {
          g2h = 1,
          date = today,
          gs = after_sunset and "on" or "off",
        })

        -- 3. Candle lighting and havdalah. Starting three days back shows
        -- whether Shabbat or a holiday has already begun.
        local calendar = hebcal("hebcal", at_location{
          v = 1,
          start = day(date.add({now, days = -3})),
          ["end"] = day(date.add({now, days = 8})),
          maj = "on",
          c = "on",
          M = "on",
          i = setting("israel") == true and "on" or "off",
        })

        local resting = false
        local next_candles, next_havdalah
        for _, item in ipairs(calendar.items) do
          if item.category == "candles" or item.category == "havdalah" then
            local is_candles = item.category == "candles"
            if date.parse(item.date) <= now then
              resting = is_candles
            elseif is_candles then
              next_candles = next_candles or item
            else
              next_havdalah = next_havdalah or item
            end
          end
        end

        local result = {
          date = today,
          weekday = date.format({now, format = "%A"}),
          jewish_date = jewish.hd .. " " .. jewish.hm .. " " .. jewish.hy,
          jewish_date_hebrew = jewish.hebrew,
          events = jewish.events or json.array(),
          sunset = sunset,
          after_sunset = after_sunset,
          is_shabbat_or_holiday = resting,
          candle_lighting = next_candles and next_candles.date,
          havdalah = next_havdalah and next_havdalah.date,
        }

        print(json.encode(result, {indent = 2}))
        return result
        """#
}
