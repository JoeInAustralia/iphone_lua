import Foundation
import XCTest
import LuaMetadata
@testable import LuaCompletion

private let catalog = try! Catalog.standard()

/// Completes at `|` in `source`.
private func complete(_ source: String, explicit: Bool = false, modules: ModuleSource? = nil) -> CompletionResult {
    let caret = (source as NSString).range(of: "|").location
    let text = (source as NSString).replacingCharacters(in: NSRange(location: caret, length: 1), with: "")
    return CompletionEngine(catalog: catalog, modules: modules).complete(text: text, cursor: caret, explicit: explicit)
}

private func labels(_ source: String, explicit: Bool = false, modules: ModuleSource? = nil) -> [String] {
    complete(source, explicit: explicit, modules: modules).items.map(\.label)
}

private struct Modules: ModuleSource {
    var files: [String: String]
    var moduleNames: [String] { files.keys.sorted() }
    func source(ofModule name: String) -> String? { files[name] }
}

final class LexerTests: XCTestCase {
    func testTokens() {
        let tokens = LuaLexer.tokens(in: "local s = \"a\\\"b\" .. [[x]] -- c\nx = 1.5e-3 ... t:m()")
        XCTAssertEqual(tokens.map(\.text), ["local", "s", "=", "\"a\\\"b\"", "..", "[[x]]", "-- c", "x", "=", "1.5e-3", "...", "t", ":", "m", "(", ")"])
        XCTAssertEqual(tokens[0].kind, .keyword)
        XCTAssertEqual(tokens[3].kind, .string)
        XCTAssertEqual(tokens[3].stringContents, "a\\\"b")
        XCTAssertEqual(tokens[5].stringContents, "x")
        XCTAssertEqual(tokens[6].kind, .comment)
    }

    func testUnfinishedCode() {
        let tokens = LuaLexer.tokens(in: "print(\"abc\nx --[[ open")
        XCTAssertEqual(tokens.map(\.text), ["print", "(", "\"abc", "x", "--[[ open"])
        XCTAssertFalse(tokens[2].isTerminated)
        XCTAssertFalse(tokens[4].isTerminated)
    }

    func testUTF16Offsets() {
        let tokens = LuaLexer.tokens(in: "s = \"é😀\" x")
        XCTAssertEqual(tokens.last?.range, 10..<11)
    }
}

final class DocumentIndexTests: XCTestCase {
    func testScopes() {
        let text = """
        local a = 1
        local function f(x, y)
          local inner = x
          return inner
        end
        for i, v in ipairs(t) do
          print(i)
        end
        g = 2
        """
        let index = DocumentIndex(text: text)
        func visible(at marker: String) -> Set<String> {
            let offset = (text as NSString).range(of: marker).location
            return Set(index.visibleSymbols(at: offset).map(\.name))
        }
        XCTAssertEqual(visible(at: "return inner"), ["a", "f", "x", "y", "inner", "g"])
        XCTAssertEqual(visible(at: "print(i)"), ["a", "f", "i", "v", "g"])
        XCTAssertEqual(visible(at: "g = 2"), ["a", "f", "g"])
        XCTAssertEqual(index.symbol(named: "f", at: text.utf16.count)?.value.signature?.parameters.map(\.name), ["x", "y"])
        XCTAssertEqual(index.symbol(named: "g", at: 0)?.kind, .global)
    }

    func testIfElseScopes() {
        let text = "if c then local a = 1 elseif d then local b = 2 else local e = 3 end -- here"
        let index = DocumentIndex(text: text)
        let elseOffset = (text as NSString).range(of: "e = 3").location
        XCTAssertEqual(index.visibleSymbols(at: elseOffset + 6).map(\.name), ["e"])
        XCTAssertEqual(index.visibleSymbols(at: text.utf16.count).map(\.name), [])
    }

    func testFields() {
        let text = """
        local Player = { name = "x", speed = 2, pos = { x = 0, y = 0 }, jump = function(self, height) end }
        function Player:move(dx, dy) end
        function Player.new(name) end
        Player.score = 0
        """
        let index = DocumentIndex(text: text)
        XCTAssertEqual(index.fields(of: "Player").map(\.name), ["name", "speed", "pos", "jump", "move", "new", "score"])
        XCTAssertEqual(index.fields(of: "Player.pos").map(\.name), ["x", "y"])
        let move = index.fields(of: "Player").first { $0.name == "move" }
        XCTAssertEqual(move?.isMethod, true)
        XCTAssertEqual(move?.value.signature?.parameters.map(\.name), ["dx", "dy"])
    }

    func testModuleReturn() {
        XCTAssertEqual(DocumentIndex(text: "local M = {}\nfunction M.f() end\nreturn M").returnedName, "M")
    }
}

final class CompletionTests: XCTestCase {
    func testKeywordsGlobalsAndTemplates() {
        let items = complete("pri|").items
        XCTAssertEqual(items.first?.label, "print")
        XCTAssertEqual(items.first?.snippet, "print(${1:...})")

        let forItems = complete("fo|").items
        XCTAssertTrue(forItems.contains { $0.kind == .template && $0.snippet.hasPrefix("for ${1:i} = ") })
        XCTAssertTrue(forItems.contains { $0.kind == .keyword && $0.label == "for" })
        // At the start of a line the templates come before the keyword.
        XCTAssertEqual(forItems.first?.kind, .template)
    }

    func testNoCompletionsInStringsOrComments() {
        XCTAssertTrue(labels("print(\"pri|\")").isEmpty)
        XCTAssertTrue(labels("-- pri|").isEmpty)
        XCTAssertTrue(labels("--[[ pri| ]]").isEmpty)
        XCTAssertTrue(labels("x = 12|").isEmpty)
    }

    func testEmptyPrefixNeedsExplicitRequest() {
        XCTAssertTrue(labels("x = |").isEmpty)
        XCTAssertFalse(labels("x = |", explicit: true).isEmpty)
    }

    func testLibraryMembers() {
        let items = complete("string.f|").items
        XCTAssertEqual(items.map(\.label).prefix(2), ["find", "format"])
        let find = items[0]
        XCTAssertEqual(find.snippet, "find(${1:s}, ${2:pattern}${3:, ${4:init}${5:, ${6:plain}}})")
        XCTAssertEqual(find.parameters[2]?.name, "pattern")
        XCTAssertEqual(find.parameters[4]?.name, "init")
        XCTAssertTrue(find.detail?.contains("→") ?? false)
        XCTAssertTrue(labels("math.|").contains("pi"))
    }

    func testLocalsAndUserFunctions() {
        let source = """
        local count = 0
        local function addScore(player, points) end
        co|
        """
        XCTAssertEqual(labels(source).first, "count")
        let items = complete("local function addScore(player, points) end\nadd|").items
        XCTAssertEqual(items.first?.snippet, "addScore(${1:player}, ${2:points})")
        // A local is not offered at its own declaration.
        XCTAssertFalse(labels("local counter|").contains("counter"))
    }

    func testOutOfScopeLocalsAreNotOffered() {
        XCTAssertFalse(labels("do local hidden = 1 end\nhid|").contains("hidden"))
    }

    func testTableFields() {
        let source = """
        local Player = { name = "x", pos = { x = 0 } }
        function Player:move(dx, dy) end
        Player.|
        """
        XCTAssertEqual(Set(labels(source)), ["name", "pos", "move"])
        XCTAssertEqual(labels("local Player = { pos = { x = 0 } }\nPlayer.pos.|"), ["x"])
        let method = complete("local P = {}\nfunction P:move(dx, dy) end\nP:|").items
        XCTAssertEqual(method.first?.snippet, "move(${1:dx}, ${2:dy})")
        let dotted = complete("local P = {}\nfunction P:move(dx, dy) end\nP.mo|").items
        XCTAssertEqual(dotted.first?.snippet, "move(${1:self}, ${2:dx}, ${3:dy})")
    }

    func testStringMethods() {
        let items = complete("local s = \"abc\"\ns:up|").items
        XCTAssertEqual(items.first?.label, "upper")
        XCTAssertEqual(items.first?.snippet, "upper()")
        XCTAssertEqual(complete("local s = 'x'\ns:fi|").items.first?.snippet,
                       "find(${1:pattern}${2:, ${3:init}${4:, ${5:plain}}})")
        XCTAssertTrue(labels("(\"abc\"):|").contains("upper"))
    }

    func testTypedMethods() {
        // io.open returns file?, so f has file methods.
        let items = labels("local f = io.open(\"x\")\nf:|")
        XCTAssertTrue(items.contains("read"))
        XCTAssertTrue(items.contains("close"))
    }

    func testAliasesAndModules() {
        XCTAssertTrue(labels("local s = string\ns.|").contains("format"))
        let modules = Modules(files: ["util": "local M = {}\nfunction M.clamp(x, lo, hi) end\nM.version = 1\nreturn M"])
        XCTAssertEqual(Set(labels("local util = require(\"util\")\nutil.|", modules: modules)), ["clamp", "version"])
        XCTAssertEqual(labels("require(\"u|\")", modules: modules), ["util"])
        let context = complete("require \"ut|\"", modules: modules).context
        XCTAssertEqual(context.position, .moduleName)
        XCTAssertEqual(context.replacement, 9..<11)
    }

    func testDeclarations() {
        XCTAssertEqual(labels("local fu|"), ["function"])
        XCTAssertTrue(labels("for pri|").isEmpty)
        XCTAssertTrue(labels("function pri|").isEmpty)
        XCTAssertTrue(labels("local a, pri|").isEmpty)
    }

    func testReplacementCoversWholeWord() {
        let result = complete("x = pr|int")
        XCTAssertEqual(result.context.prefix, "pr")
        XCTAssertEqual(result.context.replacement, 4..<9)
    }

    func testFuzzyMatching() {
        XCTAssertNotNil(FuzzyMatch.score("concat", query: "cc"))
        XCTAssertNotNil(FuzzyMatch.score("addScore", query: "aS"))
        XCTAssertNotNil(FuzzyMatch.score("player_score", query: "ps"))
        XCTAssertNil(FuzzyMatch.score("print", query: "rint"))
        XCTAssertGreaterThan(FuzzyMatch.score("print", query: "pr")!, FuzzyMatch.score("pairs", query: "pr")!)
        XCTAssertGreaterThan(FuzzyMatch.score("Print", query: "Pr")!, FuzzyMatch.score("print", query: "Pr")!)
    }

    func testArgumentSuggestions() throws {
        let engine = CompletionEngine(catalog: catalog)
        let item = complete("string.f|").items[0]
        let expansion = try Snippet(parsing: item.snippet).expand()
        let session = try XCTUnwrap(SnippetSession(expansion: expansion, at: 0, parameters: item.parameters))
        XCTAssertEqual(session.currentField.parameter?.name, "s")
        let text = "local name = 'x'\n"
        let suggestions = engine.argumentSuggestions(for: session.currentField, text: text, cursor: text.utf16.count)
        XCTAssertTrue(suggestions.contains { $0.label == "name" })
        XCTAssertEqual(CompletionEngine.hint(for: Parameter(name: "init", type: "integer", description: "Where to start.",
                                                              optional: true, default: "1")),
                       "init: integer (optional, default 1) — Where to start.")
    }

    func testEveryStandardFunctionHasConsistentStops() throws {
        for entry in catalog.entries where entry.kind == .function || entry.kind == .method {
            for signature in entry.signatures {
                let expansion = try Snippet(parsing: "f(" + signature.argumentSnippet() + ")").expand()
                let stops = signature.parameterStops()
                for stop in expansion.stops where stop.index != 0 {
                    let parameter = try XCTUnwrap(stops[stop.index], "\(entry.name) stop \(stop.index)")
                    let range = stop.ranges[0]
                    let text = (expansion.text as NSString).substring(with: NSRange(location: range.lowerBound, length: range.count))
                    // A point is written with its parts, as in {x, y}.
                    if ["x", "y", "width", "height"].contains(text) { continue }
                    XCTAssertTrue(text.hasSuffix(signature.parameters[parameter].name) || text.contains(signature.parameters[parameter].name),
                                  "\(entry.name): stop \(stop.index) is \(text)")
                }
            }
        }
    }
}

final class SnippetSessionTests: XCTestCase {
    private func session(_ snippet: String, at location: Int = 0) throws -> SnippetSession {
        try XCTUnwrap(SnippetSession(expansion: try Snippet(parsing: snippet).expand(), at: location))
    }

    func testNavigation() throws {
        var s = try session("f(${1:a}, ${2:b})$0", at: 10)
        XCTAssertEqual(s.selection, 12..<13)
        XCTAssertTrue(s.next())
        XCTAssertEqual(s.selection, 15..<16)
        XCTAssertFalse(s.next())
        XCTAssertEqual(s.finalPosition, 17)
        s.previous()
        XCTAssertEqual(s.selection, 15..<16)
    }

    func testTypingMovesLaterFields() throws {
        var s = try session("f(${1:a}, ${2:b})")
        // Replace "a" with "hello".
        XCTAssertTrue(s.update(replacing: 2..<3, length: 5))
        XCTAssertEqual(s.selection, 2..<7)
        XCTAssertTrue(s.next())
        XCTAssertEqual(s.selection, 9..<10)
        // Typing into an emptied field grows it.
        XCTAssertTrue(s.update(replacing: 9..<10, length: 0))
        XCTAssertEqual(s.selection, 9..<9)
        XCTAssertTrue(s.update(replacing: 9..<9, length: 1))
        XCTAssertEqual(s.selection, 9..<10)
        // An edit elsewhere ends the session.
        XCTAssertFalse(s.update(replacing: 0..<0, length: 1))
    }

    func testDeletingOptionalArgumentsRemovesNestedFields() throws {
        var s = try session("find(${1:s}, ${2:p}${3:, ${4:init}${5:, ${6:plain}}})")
        XCTAssertTrue(s.next())
        XCTAssertTrue(s.next())
        XCTAssertEqual(s.currentField.index, 3)
        let range = s.selection
        XCTAssertTrue(s.update(replacing: range, length: 0))
        XCTAssertFalse(s.next())
        XCTAssertEqual(s.finalPosition, "find(s, p)".utf16.count)
    }

    func testLinkedEdits() throws {
        let s = try session("local ${1:ok}, ${2:r} = pcall(f)\nif not ${1:ok} then end")
        let edits = try XCTUnwrap(s.linkedEdits(replacing: 6..<8, with: "done"))
        XCTAssertEqual(edits.count, 2)
        var text = s.fields.isEmpty ? "" : "local ok, r = pcall(f)\nif not ok then end"
        var copy = s
        for edit in edits {
            text = (text as NSString).replacingCharacters(in: NSRange(location: edit.range.lowerBound, length: edit.range.count), with: edit.text)
            XCTAssertTrue(copy.update(replacing: edit.range, length: edit.text.utf16.count))
        }
        XCTAssertEqual(text, "local done, r = pcall(f)\nif not done then end")
        XCTAssertEqual(copy.currentField.ranges, [6..<10, 32..<36])
    }

    func testNestedSnippets() throws {
        var navigator = SnippetNavigator()
        let outer = try session("f(${1:a}, ${2:b})")
        XCTAssertEqual(navigator.begin(outer), 2..<3)
        // Accept `g(${1:x})` in place of `a`.
        navigator.update(replacing: 2..<3, length: 4)
        let inner = try session("g(${1:x})", at: 2)
        XCTAssertEqual(navigator.begin(inner), 4..<5)
        XCTAssertEqual(navigator.sessions.count, 2)
        // Next leaves the inner call after its `)`, then goes to `b`.
        XCTAssertEqual(navigator.next(), 6..<6)
        XCTAssertEqual(navigator.sessions.count, 1)
        XCTAssertEqual(navigator.next(), 8..<9)
    }

    func testIndentedExpansion() throws {
        let expansion = try Snippet(parsing: "if ${1:c} then\n\t$0\nend").expand().indented(by: "  ", unit: "  ")
        XCTAssertEqual(expansion.text, "if c then\n    \n  end")
        XCTAssertEqual(expansion.stops.last?.ranges, [14..<14])
    }

    func testTextChange() {
        func change(_ a: String, _ b: String, caret: Int? = nil) -> TextChange? {
            TextChange.between(Array(a.utf16), Array(b.utf16), caret: caret)
        }
        XCTAssertEqual(change("abc", "abXc"), TextChange(range: 2..<2, length: 1))
        XCTAssertEqual(change("aa", "aaa", caret: 1), TextChange(range: 0..<0, length: 1))
        XCTAssertEqual(change("aa", "aaa"), TextChange(range: 2..<2, length: 1))
        XCTAssertEqual(change("abc", "ac"), TextChange(range: 1..<2, length: 0))
        XCTAssertNil(change("x", "x"))
    }
}

final class CompletionPerformanceTests: XCTestCase {
    func testLargeDocumentIsQuick() {
        var text = ""
        for i in 0..<1500 {
            text += "local value\(i) = { x = \(i), name = \"item\" }\nfunction value\(i):update(dt)\n  if self.x > 0 then print(self.x) end\nend\n"
        }
        text += "val"
        let engine = CompletionEngine(catalog: catalog)
        // Processor time, not time on the clock: a busy CI simulator can keep
        // the test waiting for seconds.
        let start = clock()
        let result = engine.complete(text: text, cursor: text.utf16.count)
        let seconds = Double(clock() - start) / Double(CLOCKS_PER_SEC)
        XCTAssertFalse(result.items.isEmpty)
        // 6,000 lines; generous for debug builds on slow machines.
        XCTAssertLessThan(seconds, 2)
        print("Completion on 6,000 lines took \(seconds) s")
    }
}

final class ConsoleEntryCompletionTests: XCTestCase {
    func testTopLevelLocals() {
        func locals(_ text: String) -> [String] { DocumentIndex.topLevelLocals(in: text).sorted() }
        XCTAssertEqual(locals("local a, b = 1, 2"), ["a", "b"])
        XCTAssertEqual(locals("local function f(x) local y = x return y end"), ["f"])
        XCTAssertEqual(locals("local x <const> = 1 -- one"), ["x"])
        XCTAssertEqual(locals("if true then local y = 1 end"), [])
        XCTAssertEqual(locals("for i = 1, 3 do local z = i end"), [])
        XCTAssertEqual(locals("x = 1 print(x)"), [])
    }

    func testCompletesNamesFromEarlierCode() {
        let engine = CompletionEngine(catalog: catalog)
        let script = "do\nlocal hiddenValue = 1\nfunction hiddenly() end\nplayer = { health = 3 }\nend"
        var result = engine.complete(text: "print(hid", cursor: 9, after: script)
        XCTAssertEqual(result.items.map(\.label), ["hiddenly"])
        XCTAssertEqual(result.context.replacement, 6..<9)
        result = engine.complete(text: "player.", cursor: 7, after: script)
        XCTAssertEqual(result.items.map(\.label), ["health"])
        XCTAssertEqual(result.context.replacement, 7..<7)
        result = engine.complete(text: "x", cursor: 1, after: "s = [[unfinished")
        XCTAssertGreaterThanOrEqual(result.context.replacement.lowerBound, 0)
    }
}
