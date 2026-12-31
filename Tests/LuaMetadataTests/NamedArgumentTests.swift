import XCTest
import LuaMetadata

/// The rules for the arguments of the app's own libraries, which say how
/// arguments are passed and what they are called: Docs/function-metadata.md.
final class NamedArgumentTests: XCTestCase {
    private let catalog = try! Catalog.standard()

    private struct Function {
        var name: String
        var signature: Signature
    }

    private var functions: [Function] {
        catalog.libraries.filter { $0.origin == .bundled }.flatMap { library in
            library.entries.flatMap { entry in entry.signatures.map { Function(name: entry.name, signature: $0) } }
        }
    }

    func testEveryFunctionNamesItsArguments() {
        XCTAssertGreaterThan(functions.count, 300)
        for function in functions where !function.signature.parameters.isEmpty {
            XCTAssertNotNil(function.signature.arguments, function.name)
        }
    }

    /// One word for one thing, in every library.
    func testNames() {
        let instead = [
            "fn": "on_event or a name of its own", "callback": "on_event or a name of its own", "func": "on_event",
            "options": "arguments of their own", "opts": "arguments of their own", "flags": "a boolean for each",
            "colour": "color", "centre": "center", "kind": "type", "n": "limit or count", "init": "start", "w": "width", "h": "height",
            "wait_time": "timeout", "duration": "seconds", "lat": "latitude", "lon": "longitude", "lng": "longitude",
        ]
        for library in catalog.libraries where library.origin == .bundled {
            for parameter in library.shared.values.joined() {
                XCTAssertNil(instead[parameter.name], "\(library.name): \(parameter.name)")
            }
        }
        for function in functions {
            for parameter in function.signature.parameters {
                XCTAssertNil(instead[parameter.name],
                             "\(function.name): call '\(parameter.name)' \(instead[parameter.name] ?? "") instead")
                XCTAssertNotNil(parameter.name.range(of: #"^([a-z][a-z0-9_]*|\.\.\.)$"#, options: .regularExpression),
                                "\(function.name): \(parameter.name)")
            }
        }
    }

    /// `seconds` lasts, `timeout` waits, `delay` comes before and `interval`
    /// between.
    func testTimes() {
        for function in functions {
            for parameter in function.signature.parameters where ["seconds", "timeout", "delay", "interval", "rate"].contains(parameter.name) {
                XCTAssertTrue(["number", "integer"].contains(parameter.type), "\(function.name): \(parameter.name) is \(parameter.type)")
            }
        }
    }

    /// Functions are named by when they are called.
    func testCallbacks() {
        let others: Set<String> = ["call", "change", "draw", "run", "allow", "replacement"]
        for function in functions {
            for parameter in function.signature.parameters where parameter.type.contains("function") {
                XCTAssertTrue(parameter.name.hasPrefix("on_") || others.contains(parameter.name),
                              "\(function.name): \(parameter.name)")
                if parameter.name == "call" {
                    XCTAssertTrue(["ui.after", "ui.every"].contains(function.name), function.name)
                }
            }
        }
    }

    /// Only a thing that is acted on can go without a name.
    func testListsHaveNames() {
        for function in functions where function.signature.arguments == .named {
            guard let first = function.signature.parameters.first, first.subject else { continue }
            XCTAssertFalse(first.type == "table" || first.type.hasSuffix("[]"),
                           "\(function.name): a table alone is the arguments, so '\(first.name)' needs its name")
        }
    }

    func testCallsShowTheirNames() throws {
        func call(_ name: String) throws -> (label: String, template: String) {
            let signature = try XCTUnwrap(catalog.entry(named: name)?.signatures.first)
            return (signature.parameterLabel, signature.argumentSnippet())
        }
        let write = try call("files.write")
        XCTAssertEqual(write.template, "{${1:path}, data = ${2:data}}")
        XCTAssertTrue(write.label.hasPrefix("{path, data = …"), write.label)
        XCTAssertEqual(try call("files.read").template, "${1:path}")
        XCTAssertEqual(try call("json.encode").template, "${1:value}")
        XCTAssertEqual(try call("json.encode").label, "value [, {indent = …}]")
    }
}
