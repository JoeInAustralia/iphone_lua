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

    func testExamplesOfBundledLibrariesAreValidLua() throws {
        let lua = try LuaInterpreter()
        for library in try Catalog.standard().libraries where library.origin == .bundled {
            for entry in library.entries {
                for example in entry.examples {
                    XCTAssertNoThrow(try lua.execute("local function _() \(example.code)\nend"), entry.name)
                }
            }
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

#if canImport(CoreGraphics)
/// A canvas that nobody sees.
private struct HiddenCanvas: LuaCanvasHost {
    func openCanvas(_ options: LuaCanvasOptions) async -> LuaCanvasSize {
        LuaCanvasSize(width: 300, height: 600, scale: 2)
    }
    func presentFrame(_ frame: LuaCanvasFrame) {}
    func closeCanvas() {}
}

extension BundledLibraryTests {
    /// The examples of the graphics library really draw, frames included.
    func testGraphicsExamplesRun() throws {
        let catalog = try Catalog.standard()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("graphics-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for entry in catalog.library(named: "graphics")!.entries {
            for example in entry.examples where !example.code.contains("http.") {
                let lua = try LuaInterpreter(configuration: LuaConfiguration(
                    timeLimit: 20, fileAccess: [LuaFileAccess(directory)], canvas: HiddenCanvas()))
                do {
                    try lua.execute(example.code, chunkName: entry.name)
                    try lua.send(.touch(1, .began, x: 10, y: 10))
                    try lua.send(.touch(1, .moved, x: 20, y: 20))
                    try lua.send(.frame(time: 0))
                    try lua.send(.frame(time: 0.1))
                } catch {
                    XCTFail("\(entry.name): \(example.code)\n\(error)")
                }
            }
        }
    }
}
#endif
