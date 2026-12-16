import Foundation
import XCTest
@testable import LuaMetadata

final class TypeExpressionTests: XCTestCase {
    func testParsesAndPrints() throws {
        let cases = [
            "string": "string",
            "string|number": "string|number",
            " integer ? ": "integer?",
            "string[]": "string[]",
            "(string|number)[]": "(string|number)[]",
            "(file|nil)?": "(file|nil)?",
            "graphics.Colour": "graphics.Colour",
        ]
        for (input, output) in cases {
            XCTAssertEqual(try TypeExpression(parsing: input).description, output, input)
        }
    }

    func testStructure() throws {
        XCTAssertEqual(try TypeExpression(parsing: "string[]|nil"),
                       .union([.array(.named("string")), .named("nil")]))
        XCTAssertEqual(try TypeExpression(parsing: "table|string[]").names, ["table", "string"])
        XCTAssertTrue(try TypeExpression(parsing: "string?").allowsNil)
        XCTAssertTrue(try TypeExpression(parsing: "any").allowsNil)
        XCTAssertFalse(try TypeExpression(parsing: "string|number").allowsNil)
    }

    func testRejectsBadExpressions() {
        for bad in ["", "|", "string|", "string[", "(string", "1abc", "string number", "a..b"] {
            XCTAssertThrowsError(try TypeExpression(parsing: bad), bad)
        }
    }
}

final class SnippetTests: XCTestCase {
    func testPlaceholdersAndFinalStop() throws {
        let expansion = try Snippet(parsing: "f(${1:a}, ${2:b})").expand()
        XCTAssertEqual(expansion.text, "f(a, b)")
        XCTAssertEqual(expansion.stops.map(\.index), [1, 2, 0])
        XCTAssertEqual(expansion.stops[0].ranges, [2..<3])
        XCTAssertEqual(expansion.stops[1].ranges, [5..<6])
        XCTAssertEqual(expansion.stops[2].ranges, [7..<7])
    }

    func testExplicitFinalStopAndTabstops() throws {
        let expansion = try Snippet(parsing: "if $1 then\n\t$0\nend").expand()
        XCTAssertEqual(expansion.text, "if  then\n\t\nend")
        XCTAssertEqual(expansion.stops.map(\.index), [1, 0])
        XCTAssertEqual(expansion.stops[0].ranges, [3..<3])
        XCTAssertEqual(expansion.stops[1].ranges, [10..<10])
    }

    func testNestedPlaceholders() throws {
        let expansion = try Snippet(parsing: "f(${1:s}${2:, ${3:init}})").expand()
        XCTAssertEqual(expansion.text, "f(s, init)")
        XCTAssertEqual(expansion.stops[1].ranges, [3..<9])
        XCTAssertEqual(expansion.stops[2].ranges, [5..<9])
    }

    func testLinkedPlaceholders() throws {
        let expansion = try Snippet(parsing: "local ${1:ok} = 1\nif ${1} then end").expand()
        XCTAssertEqual(expansion.text, "local ok = 1\nif ok then end")
        XCTAssertEqual(expansion.stops[0].ranges, [6..<8, 16..<18])
    }

    func testChoicesAndVariables() throws {
        let snippet = try Snippet(parsing: "seek(${1|\"set\",\"cur\"|}) $TM_SELECTED_TEXT ${NAME:x}")
        let expansion = snippet.expand { $0 == "TM_SELECTED_TEXT" ? "sel" : nil }
        XCTAssertEqual(expansion.text, "seek(\"set\") sel x")
        XCTAssertEqual(expansion.stops[0].choices, ["\"set\"", "\"cur\""])
    }

    func testEscapes() throws {
        XCTAssertEqual(try Snippet(parsing: #"a \$1 \} \\ $ {}"#).plainText, #"a $1 } \ $ {}"#)
        let tricky = "x$y}\\"
        XCTAssertEqual(try Snippet(parsing: "${1:" + Snippet.escape(tricky) + "}").plainText, tricky)
    }

    func testUTF16Offsets() throws {
        let expansion = try Snippet(parsing: "é😀${1:x}").expand()
        XCTAssertEqual(expansion.stops[0].ranges, [3..<4])
    }

    func testRejectsBadSnippets() {
        for bad in ["${1:abc", "${", "${x/a/b/}", "${1|a,b", "${1?}"] {
            XCTAssertThrowsError(try Snippet(parsing: bad), bad)
        }
    }
}

final class TemplateTests: XCTestCase {
    let find = Entry(name: "string.find", kind: .function, summary: "Find.", signatures: [
        Signature(parameters: [
            Parameter(name: "s", type: "string"),
            Parameter(name: "pattern", type: "string"),
            Parameter(name: "init", type: "integer", optional: true, default: "1"),
            Parameter(name: "plain", type: "boolean", optional: true),
        ], returns: [ReturnValue(type: "integer?"), ReturnValue(type: "integer?")]),
    ])

    func testNestedOptionalArguments() throws {
        let snippet = find.snippet()
        XCTAssertEqual(snippet, "string.find(${1:s}, ${2:pattern}${3:, ${4:init}${5:, ${6:plain}}})")
        let expansion = try Snippet(parsing: snippet).expand()
        XCTAssertEqual(expansion.text, "string.find(s, pattern, init, plain)")
        XCTAssertEqual(expansion.stops.map(\.index), [1, 2, 3, 4, 5, 6, 0])
    }

    func testOtherOptionalStyles() {
        XCTAssertEqual(find.snippet(optionalArguments: .omit), "string.find(${1:s}, ${2:pattern})")
        XCTAssertEqual(find.snippet(optionalArguments: .all),
                       "string.find(${1:s}, ${2:pattern}, ${3:init}, ${4:plain})")
    }

    func testLeadingOptionalArgument() {
        let entry = Entry(name: "f", kind: .function, summary: "F.", signatures: [
            Signature(parameters: [Parameter(name: "a", type: "any", optional: true),
                                   Parameter(name: "b", type: "any", optional: true)]),
        ])
        XCTAssertEqual(entry.snippet(), "f(${1:a${2:, ${3:b}}})")
        XCTAssertEqual(entry.callLabel(), "f([a [, b]])")
    }

    func testLabels() {
        XCTAssertEqual(find.callLabel(), "string.find(s, pattern [, init [, plain]])")
        XCTAssertEqual(find.signatures[0].returnLabel, "integer?, integer?")
    }

    func testMethodsUseTheReceiver() {
        let read = Entry(name: "file:read", kind: .method, summary: "Read.", signatures: [
            Signature(parameters: [Parameter(name: "...", type: "string", variadic: true)]),
        ])
        XCTAssertEqual(read.snippet(), "file:read(${1:...})")
        XCTAssertEqual(read.snippet(receiver: "f"), "f:read(${1:...})")
        XCTAssertEqual(read.snippet(optionalArguments: .omit), "file:read()")
        XCTAssertEqual(read.shortName, "read")
        XCTAssertEqual(read.owner, "file")
    }

    func testTemplatesUseTheirSnippet() {
        let template = Entry(name: "while-do", kind: .template, summary: "Loop.",
                             trigger: "while", snippet: "while ${1:condition} do\n\t$0\nend")
        XCTAssertEqual(template.snippet(), "while ${1:condition} do\n\t$0\nend")
        XCTAssertNil(template.owner)
    }
}

final class ArgumentCheckTests: XCTestCase {
    func testChecksTypesAndCounts() throws {
        let catalog = try Catalog.standard()
        XCTAssertNil(catalog.checkArguments([.string("abc"), .string("b")], toFunction: "string.find"))
        XCTAssertNil(catalog.checkArguments([.integer, .string("b"), .float(2), .nil], toFunction: "string.find"))
        XCTAssertEqual(catalog.checkArguments([.string("abc")], toFunction: "string.find")?.description,
                       "bad argument #2 to 'find' (string expected, got no value)")
        XCTAssertEqual(catalog.checkArguments([.string("a"), .string("b"), .float(1.5)], toFunction: "string.find")?.description,
                       "bad argument #3 to 'find' (integer expected, got number)")
        XCTAssertEqual(catalog.checkArguments([.string("a"), .table], toFunction: "string.find")?.position, 2)
    }

    func testCoercionsLikeLua() throws {
        let catalog = try Catalog.standard()
        XCTAssertNil(catalog.checkArguments([.string("2.5")], toFunction: "math.floor"))
        XCTAssertNotNil(catalog.checkArguments([.string("x")], toFunction: "math.floor"))
        XCTAssertNil(catalog.checkArguments([.string("a"), .string("3")], toFunction: "string.rep"))
    }

    func testOverloadsAndVariadics() throws {
        let catalog = try Catalog.standard()
        XCTAssertNil(catalog.checkArguments([], toFunction: "math.random"))
        XCTAssertNil(catalog.checkArguments([.integer, .integer], toFunction: "math.random"))
        XCTAssertNil(catalog.checkArguments([.integer, .integer, .integer], toFunction: "string.char"))
        XCTAssertEqual(catalog.checkArguments([.integer, .table], toFunction: "string.char")?.position, 2)
        XCTAssertNil(catalog.checkArguments([.table, .integer, .string("x")], toFunction: "table.insert"))
    }

    func testDeclaredTypes() throws {
        let catalog = try Catalog.standard()
        XCTAssertNil(catalog.checkArguments([.userdata(typeName: "file")], toFunction: "io.close"))
        XCTAssertNil(catalog.checkArguments([.userdata(typeName: nil)], toFunction: "io.close"))
        XCTAssertNotNil(catalog.checkArguments([.userdata(typeName: "image")], toFunction: "io.close"))
    }
}

final class CatalogFormatTests: XCTestCase {
    func testRoundTrip() throws {
        let catalog = try Catalog.standard()
        for library in catalog.libraries {
            let data = try Catalog.encode(library)
            XCTAssertEqual(try Catalog.decodeLibrary(from: data), library, library.name)
        }
    }

    func testRejectsNewerFormat() {
        let json = #"{"format": 99, "name": "x", "origin": "user", "summary": "x", "entries": []}"#
        XCTAssertThrowsError(try Catalog.decodeLibrary(from: Data(json.utf8)))
    }

    func testValidationFindsMistakes() throws {
        let json = #"""
        {
          "format": 1, "name": "demo", "origin": "user", "summary": "Demo.",
          "entries": [
            {"name": "demo.a", "kind": "function", "summary": "A.", "signatures": [
              {"parameters": [
                {"name": "x", "type": "number", "optional": true},
                {"name": "y", "type": "colour"},
                {"name": "z", "type": "string|", "default": "1"}
              ]}
            ]},
            {"name": "demo.a", "kind": "value", "summary": "Again.", "type": "number"},
            {"name": "b", "kind": "function", "summary": "B.", "signatures": []},
            {"name": "demo.c", "kind": "value", "summary": "C."},
            {"name": "thing:m", "kind": "method", "summary": "M.", "signatures": [{}]},
            {"name": "t", "kind": "template", "summary": "T.", "snippet": "${1:x", "seeAlso": ["nothing"]}
          ]
        }
        """#
        let catalog = Catalog(libraries: [try Catalog.decodeLibrary(from: Data(json.utf8))])
        let messages = catalog.validate().map(\.description)
        let expected = [
            "demo: demo.a: signature, parameter y: unknown type colour",
            "demo: demo.a: signature, parameter y: a required parameter cannot follow an optional one",
            "demo: demo.a: signature, parameter z: only optional parameters have defaults",
            "demo: demo.a: defined more than once",
            "demo: b: should be named demo.b",
            "demo: b: a function needs at least one signature",
            "demo: demo.c: a value needs a type",
            "demo: thing:m: unknown type thing",
            "demo: t: a template needs a trigger",
            "demo: t: seeAlso: no entry named nothing",
        ]
        for message in expected {
            XCTAssertTrue(messages.contains(message), "missing: \(message)\nall: \(messages)")
        }
        XCTAssertTrue(messages.contains { $0.hasPrefix("demo: demo.a: signature, parameter z: invalid type expression") }, "\(messages)")
        XCTAssertTrue(messages.contains { $0.hasPrefix("demo: t: snippet: invalid snippet") }, "\(messages)")
    }
}
