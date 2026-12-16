import XCTest
import LuaMetadata
import LuaRuntime

final class BundledLibraryTests: XCTestCase {
    /// Every function and value of the bundled libraries is described, and
    /// every description names something the interpreter has.
    func testDescribesExactlyWhatTheInterpreterHas() throws {
        let catalog = try Catalog.standard()
        let bundled = catalog.libraries.filter { $0.origin == .bundled }
        XCTAssertFalse(bundled.isEmpty)
        let lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: .all))
        for library in bundled {
            let listing = try lua.execute("""
                local names = {}
                for k in pairs(\(library.name)) do names[#names + 1] = "\(library.name)." .. k end
                return table.concat(names, "\\n")
                """)
            guard case .string(let text)? = listing.first else { return XCTFail("no listing") }
            let actual = Set(text.split(separator: "\n").map(String.init))
            let described = Set(library.entries.filter { [.function, .value].contains($0.kind) }.map(\.name))
            XCTAssertEqual(actual.subtracting(described).sorted(), [], "\(library.name): not described")
            XCTAssertEqual(described.subtracting(actual).sorted(), [], "\(library.name): described but missing")
        }
    }

    func testBundledLibrariesHaveExamples() throws {
        let catalog = try Catalog.standard()
        for library in catalog.libraries where library.origin == .bundled {
            for entry in library.entries {
                XCTAssertFalse(entry.examples.isEmpty, "\(entry.name) has no example")
            }
        }
    }
}
