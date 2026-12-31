import XCTest
import LuaMetadata
@testable import LuaCompletion

/// The names and values of arguments, offered inside a call.
final class ArgumentCompletionTests: XCTestCase {
    private let catalog = try! Catalog.standard()

    private func items(_ source: String) -> [CompletionItem] {
        let caret = (source as NSString).range(of: "|").location
        let text = source.replacingOccurrences(of: "|", with: "")
        return CompletionEngine(catalog: catalog).complete(text: text, cursor: caret, explicit: true).items
    }

    /// The names of arguments on offer.
    private func names(_ source: String) -> [String] {
        items(source).filter { $0.kind == .parameter && $0.snippet.contains(" = ") }.map(\.label)
    }

    func testNamesInsideTheTable() {
        XCTAssertEqual(names("graphics.circle({|})").prefix(2), ["center", "radius"])
        XCTAssertTrue(names("graphics.circle({center = {1, 2}, |})").contains("line_width"))
        XCTAssertFalse(names("graphics.circle({center = {1, 2}, |})").contains("center"))
        XCTAssertFalse(names("graphics.circle({center = {1, 2}, |, radius = 3})").contains("radius"))
        XCTAssertEqual(names("graphics.circle({ra|})").first, "radius")
        XCTAssertTrue(names("files.write({\"a.txt\", |").contains("data"), "not finished yet")
    }

    func testPlaceholders() throws {
        let center = try XCTUnwrap(items("graphics.circle({|})").first { $0.label == "center" })
        XCTAssertEqual(center.snippet, "center = {${1:x}, ${2:y}}")
        XCTAssertEqual(center.parameters[2]?.name, "center")
        let radius = try XCTUnwrap(items("graphics.circle(|)").first { $0.label == "radius" })
        XCTAssertEqual(radius.snippet, "{radius = ${1:radius}}", "with the table when there is none")
    }

    func testValues() {
        let values = items("image:set_pixel({at = {1, 2}, colour = |})").map(\.label)
        XCTAssertTrue(values.contains("\"black\""), "\(values.prefix(9))")
        XCTAssertTrue(names("ui.label({text = |})").isEmpty)
    }

    func testWidgetsShareArguments() {
        let names = names("ui.label({|})")
        XCTAssertTrue(names.contains("text"))
        XCTAssertTrue(names.contains("padding"))
        XCTAssertLessThan(names.firstIndex(of: "text")!, names.firstIndex(of: "padding")!)
    }

    func testMethodsAndOptionsAfterAValue() {
        XCTAssertTrue(names("local db = sqlite.open()\ndb:exec({\"select 1\", |})").contains("values"))
        XCTAssertEqual(names("json.encode(data, {|})"), ["indent"])
        XCTAssertEqual(names("json.encode({|})"), [], "that is the value itself")
    }

    func testNowhereElse() {
        for source in ["local t = {|}", "string.rep(|)", "function f({|", "graphics.circle({center = {|}})",
                       "graphics.show({on_draw = function() | end})", "graphics.rgb({|})"] {
            XCTAssertEqual(names(source), [], source)
        }
    }
}
