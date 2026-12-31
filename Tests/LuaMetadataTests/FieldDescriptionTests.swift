import XCTest
import LuaMetadata
import LuaRuntime

/// The tables that the app's functions return and give to callbacks.
final class FieldDescriptionTests: XCTestCase {
    private let catalog = try! Catalog.standard()
    private var bundled: [LibraryDescription] { catalog.libraries.filter { $0.origin == .bundled } }

    func testCallbacksSayWhatTheyGet() {
        for entry in bundled.flatMap(\.entries) {
            for parameter in entry.signatures.flatMap(\.parameters) where parameter.type.contains("function") {
                XCTAssertFalse(parameter.calledWith.isEmpty, "\(entry.name): \(parameter.name)")
            }
        }
    }

    /// Only tables with the script's own contents have no fields.
    func testResultsHaveFields() {
        var plain: [String] = []
        for entry in bundled.flatMap(\.entries) {
            for value in entry.signatures.flatMap(\.returns)
            where (try? TypeExpression(parsing: value.type))?.names.contains("table") == true { plain.append(entry.name) }
        }
        XCTAssertEqual(plain.sorted(), ["database:first", "database:query", "json.array", "json.object", "phone:ask",
                                        "request:json"])
    }

    func testFieldsAreDescribed() {
        for type in bundled.flatMap(\.types) {
            for field in type.fields {
                XCTAssertFalse(field.description?.isEmpty ?? true, "\(type.name): \(field.name)")
            }
        }
    }

    /// `when` names first arguments that some function offers.
    func testConditionsAreFirstArguments() {
        let offered = Set(bundled.flatMap(\.entries).flatMap(\.signatures).compactMap(\.parameters.first)
            .flatMap(\.suggestions).map { $0.insert.trimmingCharacters(in: ["\""]) })
        for type in bundled.flatMap(\.types) {
            for field in type.fields {
                XCTAssertEqual(Set(field.when).subtracting(offered), [], "\(type.name): \(field.name)")
            }
        }
        for parameter in bundled.flatMap(\.entries).flatMap(\.signatures).flatMap(\.parameters) {
            XCTAssertEqual(Set(parameter.calledWith.flatMap(\.when)).subtracting(offered), [], parameter.name)
        }
    }

    func testTablesForTheCatalog() {
        XCTAssertEqual(catalog.tables(in: ["vision.body[]?"]).map(\.name), ["vision.body", "vision.body_joints"])
        XCTAssertEqual(catalog.tables(in: ["graphics.touch", "ui.touch"]).map(\.name), ["graphics.touch", "ui.touch"])
        XCTAssertEqual(catalog.tables(in: ["accessory"]).map(\.name), ["accessory"], "which has accessories in it")
        XCTAssertEqual(catalog.tables(in: ["widget", "string", "table?"]).map(\.name), [])
    }

    func testMistakesAreFound() throws {
        let library = LibraryDescription(name: "test", origin: .user, summary: "Test.", types: [
            TypeDescription(name: "event", luaType: "table", summary: "Test.", fields: [
                Field(name: "x", type: "number", when: ["a"]), Field(name: "x", type: "string", when: ["b"]),
                Field(name: "y", type: "number"), Field(name: "y", type: "nothing"), Field(name: "1", type: "any"),
            ]),
        ], entries: [
            Entry(name: "test.f", kind: .function, summary: "Test.", signatures: [Signature(parameters: [
                Parameter(name: "a", type: "function", calledWith: [CallbackValue(type: "other")]),
                Parameter(name: "b", type: "string", calledWith: [CallbackValue(type: "event")]),
            ])]),
        ])
        XCTAssertEqual(catalog.adding(library).validate().map(\.message), [
            "type event, field y: bad type nothing", "type event, field y: defined twice",
            "type event, field 1: not a valid name",
            "signature, parameter a, called with: unknown type other", "signature, parameter b: only a function is called",
        ])
        XCTAssertEqual(try Catalog.decodeLibrary(from: Catalog.encode(library)), library)
    }

    /// What some functions that need nothing of the phone really give.
    func testResultsAreAsDescribed() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("fields-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let lua = try LuaInterpreter(configuration: LuaConfiguration(
            libraries: .all, fileAccess: [LuaFileAccess(directory)]))
        for (type, code) in [
            ("date.parts", "return date.components(0)"),
            ("calendar.date", "return calendar.components({\"hebrew\", time = 0})"),
            ("calendar.month", "return calendar.months({\"gregorian\", year = 2026})[1]"),
            ("calendar.span", "return calendar.difference({\"gregorian\", from = 0, to = 1e9})"),
            ("files.details", "files.write({\"a.txt\", data = \"a\"}) return files.info(\"a.txt\")"),
            ("zip.entry", "zip.create({\"a.zip\", files = {\"a.txt\"}}) return zip.list(\"a.zip\")[1]"),
        ] {
            let result = try lua.execute("""
                local result, names = (function() \(code) end)(), {}
                for name in pairs(result) do names[#names + 1] = name end
                return table.concat(names, " ")
                """)
            guard case .string(let text)? = result.first else { return XCTFail("nothing for \(type)") }
            let given = Set(text.split(separator: " ").map(String.init))
            let fields = catalog.fields(ofType: type)
            XCTAssertEqual(given.subtracting(fields.map(\.name)), [], "\(type): not described")
            XCTAssertEqual(Set(fields.filter { !$0.optional }.map(\.name)).subtracting(given), [], "\(type): missing")
        }
    }
}
