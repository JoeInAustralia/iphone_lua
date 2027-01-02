import Foundation
import XCTest
import LuaMetadata
import LuaRuntime

/// Collects what an interpreter prints.
private final class Output: @unchecked Sendable {
    private let lock = NSLock()
    private var text = ""

    var handler: LuaInterpreter.OutputHandler {
        { [self] stream, chunk in
            guard stream == .standardOutput else { return }
            lock.lock()
            text += chunk
            lock.unlock()
        }
    }

    var value: String {
        lock.lock()
        defer { lock.unlock() }
        return text
    }
}

final class StandardLibraryTests: XCTestCase {
    func testBundledLibrariesAreValid() throws {
        let catalog = try Catalog.standard()
        XCTAssertEqual(catalog.libraries.map(\.name),
                       ["lua", "_G", "coroutine", "debug", "io", "math", "os", "package", "string", "table", "utf8",
                        "app", "bluetooth", "bonjour", "calendar", "camera", "clipboard", "crypto", "date", "files", "graphics", "haptics", "homekit",
                        "http", "json", "location", "mqtt", "music", "nearby", "notifications", "regex", "secrets", "sensors",
                        "shortcuts", "smart_home", "socket", "sound", "speech", "sqlite", "storage", "timers", "trigger", "ui",
                        "vision", "webserver", "websocket", "widgets", "zip"])
        let issues = catalog.validate()
        XCTAssertTrue(issues.isEmpty, issues.map(\.description).joined(separator: "\n"))
    }

    /// Every function and value the interpreter has is described, and every
    /// description names something the interpreter has.
    func testDescribesExactlyWhatTheInterpreterHas() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: .standard))
        let listing = try lua.execute("""
            local libs = {"coroutine", "debug", "io", "math", "os", "package", "string", "table", "utf8"}
            local isLib, names = {}, {}
            for _, name in ipairs(libs) do isLib[name] = true end
            for k in pairs(_G) do
              if not isLib[k] then names[#names + 1] = k end
            end
            for _, lib in ipairs(libs) do
              for k in pairs(_G[lib]) do names[#names + 1] = lib .. "." .. k end
            end
            for k in pairs(getmetatable(io.stdin).__index) do names[#names + 1] = "file:" .. k end
            return table.concat(names, "\\n")
            """)
        guard case .string(let text)? = listing.first else { return XCTFail("no listing") }
        let actual = Set(text.split(separator: "\n").map(String.init))

        let catalog = try Catalog.standard()
        let standard = Set(catalog.libraries.filter { $0.origin != .bundled }.map(\.name))
        let described = Set(catalog.entries.filter {
            [.function, .method, .value].contains($0.kind) && standard.contains(catalog.library(containing: $0.name)!.name)
        }.map(\.name))

        XCTAssertEqual(actual.subtracting(described).sorted(), [], "not described")
        XCTAssertEqual(described.subtracting(actual).sorted(), [], "described but missing")
    }

    /// Every parameter says what it is for.
    func testEveryParameterIsDescribed() throws {
        for entry in try Catalog.standard().entries {
            for signature in entry.signatures {
                for parameter in signature.parameters {
                    XCTAssertFalse((parameter.description ?? "").isEmpty,
                                   "\(entry.name): parameter \(parameter.name) has no description")
                }
            }
        }
    }

    /// Examples that state their output print exactly that.
    func testExamplesPrintTheirOutput() throws {
        let catalog = try Catalog.standard()
        var checked = 0
        for entry in catalog.entries {
            for example in entry.examples {
                guard let expected = example.output else { continue }
                let output = Output()
                // A fresh directory for the files library, and in-memory storage.
                let directory = FileManager.default.temporaryDirectory
                    .appendingPathComponent("LuaMetadataTests-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: directory) }
                let lua = try LuaInterpreter(configuration: LuaConfiguration(timeLimit: 5, fileAccess: [LuaFileAccess(directory)]),
                                             output: output.handler)
                do {
                    _ = try lua.execute(example.code, chunkName: entry.name)
                    XCTAssertEqual(output.value, expected, "\(entry.name): \(example.code)")
                } catch {
                    XCTFail("\(entry.name): \(example.code)\n\(error)")
                }
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 75)
    }

    /// Unavailable entries are the ones the runtime replaces with errors.
    func testUnavailableEntriesRaiseErrors() throws {
        let catalog = try Catalog.standard()
        let unavailable = catalog.entries.filter { $0.unavailable != nil }.map(\.name).sorted()
        XCTAssertEqual(unavailable, ["debug.sethook", "io.popen", "os.execute",
                                     "package.loadlib"])
        let lua = try LuaInterpreter()
        for name in unavailable {
            XCTAssertThrowsError(try lua.execute("\(name)('x')"), name) { error in
                let message = (error as? LuaError)?.message ?? ""
                XCTAssertTrue(message.contains("not supported") || message.contains("not available"),
                              "\(name): \(error)")
            }
        }
    }

    func testStringMethodsWork() throws {
        let catalog = try Catalog.standard()
        let lua = try LuaInterpreter()
        let methods = catalog.stringMethods.map(\.shortName)
        XCTAssertTrue(methods.contains("upper"))
        for name in methods {
            XCTAssertEqual(try lua.execute("return type(('x').\(name))"), [.string("function")], name)
        }
    }

    func testLookupAndSearch() throws {
        let catalog = try Catalog.standard()
        XCTAssertEqual(catalog.entry(named: "string.find")?.kind, .function)
        XCTAssertEqual(catalog.library(containing: "file:read")?.name, "io")
        XCTAssertEqual(catalog.types["file"]?.luaType, "userdata")
        XCTAssertTrue(catalog.members(of: "math").contains { $0.name == "math.pi" })
        XCTAssertTrue(catalog.members(of: "").contains { $0.name == "print" })
        XCTAssertFalse(catalog.members(of: "").contains { $0.kind == .keyword })
        XCTAssertEqual(catalog.members(of: "file").count, 7)

        XCTAssertEqual(catalog.search("find").first?.name, "string.find")
        XCTAssertEqual(catalog.search("insert").first?.name, "table.insert")
        let loops = catalog.search("for").prefix(8).map(\.name)
        XCTAssertTrue(loops.contains("for") && loops.contains("for-numeric"), "\(loops)")
        XCTAssertTrue(catalog.search("square root").contains { $0.name == "math.sqrt" })
        XCTAssertEqual(catalog.categories(in: catalog.library(named: "string")!).first, "Characters")
    }

    func testEveryFunctionSnippetExpands() throws {
        let catalog = try Catalog.standard()
        for entry in catalog.entries where entry.kind != .value {
            for index in entry.signatures.indices.isEmpty ? [0] : Array(entry.signatures.indices) {
                let expansion = try Snippet(parsing: entry.snippet(signature: index)).expand()
                XCTAssertFalse(expansion.text.isEmpty, entry.name)
                XCTAssertEqual(expansion.stops.last?.index, 0, entry.name)
            }
        }
        XCTAssertEqual(catalog.entry(named: "table.sort")?.snippet(),
                       "table.sort(${1:list}${2:, ${3:comp}})")
    }

    func testAddingAUserLibrary() throws {
        let json = #"""
        {"format": 1, "name": "shapes", "origin": "user", "summary": "Shapes.",
         "entries": [{"name": "shapes.area", "kind": "function", "summary": "Area.",
                      "signatures": [{"parameters": [{"name": "r", "type": "number"}],
                                      "returns": [{"type": "number"}]}]}]}
        """#
        let catalog = try Catalog.standard().adding(try Catalog.decodeLibrary(from: Data(json.utf8)))
        XCTAssertEqual(catalog.libraries.last?.name, "shapes")
        XCTAssertEqual(catalog.entry(named: "shapes.area")?.snippet(), "shapes.area(${1:r})")
        XCTAssertEqual(catalog.validate(), [])
    }
}
