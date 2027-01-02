import XCTest
@testable import LuaMetadata

final class CatalogSearchTests: XCTestCase {
    private func catalog() -> Catalog {
        let entry = Entry(name: "demo.inspect", kind: .function, category: "Pictures",
                          summary: "Inspect a picture.", description: "Recognizes handwriting.",
                          signatures: [Signature(
                            shared: "common",
                            parameters: [
                                Parameter(name: "confidence", type: "number", description: "Minimum certainty.",
                                          suggestions: [Suggestion(insert: "0.95", label: "Strict")]),
                                Parameter(name: "on_event", type: "function", calledWith: [
                                    CallbackValue(type: "demo.reading")
                                ])
                            ],
                            returns: [ReturnValue(type: "string", description: "Extracted words.")]
                          )],
                          examples: [Example(code: "demo.inspect({confidence = 0.95})",
                                             output: "hello world", description: "A sample invocation.")])
        let exact = Entry(name: "demo.confidence", kind: .function, summary: "Get a number.")
        let prefix = Entry(name: "demo.confidence_level", kind: .function, summary: "Get another number.")
        return Catalog(libraries: [
            LibraryDescription(name: "demo", origin: .bundled, summary: "Picture utilities.",
                               description: "Works without the internet, including on a widget.",
                               types: [TypeDescription(name: "demo.reading", luaType: "table", summary: "A reading.",
                                                       fields: [Field(name: "certainty_score", type: "number",
                                                                      description: "Quality of recognition.")])],
                               shared: ["common": [Parameter(name: "timeout", type: "number")]],
                               entries: [entry, prefix, exact])
        ])
    }

    func testSearchesExistingDocumentation() {
        let catalog = catalog()
        for query in ["handwriting", "certainty", "strict", "timeout", "extracted words",
                      "certainty_score", "quality of recognition", "hello world",
                      "sample invocation", "pictures", "confidence = 0.95"] {
            XCTAssertEqual(catalog.search(query).first?.name, "demo.inspect", query)
        }
    }

    func testSearchesMultipleWordsAcrossFields() {
        let catalog = catalog()
        XCTAssertEqual(catalog.search("HANDWRITING timeout").map(\.name), ["demo.inspect"])
        XCTAssertEqual(catalog.search("timeout completely-unrelated").map(\.name), [])
        XCTAssertEqual(catalog.search(" \n ").count, 3)
    }

    func testPrioritizesNamesOverDocumentation() {
        XCTAssertEqual(catalog().search("confidence").map(\.name),
                       ["demo.confidence", "demo.confidence_level", "demo.inspect"])
    }

    func testSearchesLibraryIntroductionsSeparately() {
        let catalog = catalog()
        XCTAssertEqual(catalog.searchLibraries("without the internet").map(\.name), ["demo"])
        XCTAssertEqual(catalog.searchLibraries("widget picture").map(\.name), ["demo"])
        XCTAssertTrue(catalog.search("without the internet").isEmpty)
        XCTAssertTrue(catalog.searchLibraries("nonexistent").isEmpty)
        XCTAssertTrue(catalog.searchLibraries("").isEmpty)
    }
}
