import XCTest
import LuaRuntime

final class RegexLibraryTests: XCTestCase {
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        lua = try LuaInterpreter()
    }

    private func run(_ code: String) throws -> [LuaValue] {
        try lua.execute(code)
    }

    private func assertError(_ code: String, contains text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try run(code), file: file, line: line) { error in
            XCTAssertTrue((error as? LuaError)?.message.contains(text) == true, "\(error)", file: file, line: line)
        }
    }

    func testFind() throws {
        XCTAssertEqual(try run(#"return regex.find({'order 66 and 99', pattern = '\\d+'})"#), [7, 8])
        XCTAssertEqual(try run(#"return regex.find({'order 66 and 99', pattern = '\\d+', start = 9})"#), [14, 15])
        XCTAssertEqual(try run(#"return regex.find({'order 66 and 99', pattern = '(\\w+) (\\d+)'})"#), [1, 8, "order", "66"])
        XCTAssertEqual(try run(#"return regex.find({'abc', pattern = 'x'})"#), [nil])
        XCTAssertEqual(try run(#"return regex.find({'abc', pattern = 'a', start = 10}), regex.find({'abc', pattern = 'c', start = -1})"#), [nil, 3, 3])
        XCTAssertEqual(try run(#"return regex.find({'abc', pattern = ''})"#), [1, 0])
    }

    func testPositionsAreBytesWithUnicode() throws {
        // é is 2 bytes, 😀 is 4 bytes and 2 UTF-16 units.
        XCTAssertEqual(try run(#"return regex.find({'é😀x', pattern = 'x'})"#), [7, 7])
        XCTAssertEqual(try run(#"return regex.find({'é😀x', pattern = '😀'})"#), [3, 6])
        XCTAssertEqual(try run(#"return regex.match({'é😀x', pattern = '.', start = 3})"#), ["😀"])
        // A start inside a character moves to the next character.
        XCTAssertEqual(try run(#"return regex.find({'é😀x', pattern = '.', start = 2})"#), [3, 6])
    }

    func testMatch() throws {
        XCTAssertEqual(try run(#"return regex.match({'2026-06-16', pattern = '(\\d+)-(\\d+)-(\\d+)'})"#), ["2026", "06", "16"])
        XCTAssertEqual(try run(#"return regex.match({'Hello World', pattern = 'w\\w+', ignore_case = true})"#), ["World"])
        XCTAssertEqual(try run(#"return regex.match({'ab', pattern = '(x)?b'})"#), [nil])
        XCTAssertEqual(try run(#"return select('#', regex.match({'ab', pattern = '(x)?b'})), regex.match({'ab', pattern = '(x)?(b)'})"#),
                       [1, nil, "b"])
    }

    func testFlags() throws {
        XCTAssertEqual(try run(#"return regex.test({'ABC', pattern = 'abc'}), regex.test({'ABC', pattern = 'abc', ignore_case = true})"#), [false, true])
        XCTAssertEqual(try run(#"return regex.match({'a\nb', pattern = '^b$'}), regex.match({'a\nb', pattern = '^b$', multiline = true})"#), [nil, "b"])
        XCTAssertEqual(try run(#"return regex.match({'a\nb', pattern = 'a.b'}), regex.match({'a\nb', pattern = 'a.b', dot_all = true})"#), [nil, "a\nb"])
        XCTAssertEqual(try run(#"return regex.match({'ab', pattern = 'a b # comment', free_spacing = true})"#), ["ab"])
        assertError("regex.test({'a', pattern = 'a', flags = 'i'})", contains: "unknown argument 'flags'")
    }

    func testGmatch() throws {
        XCTAssertEqual(try run(#"""
            local out = {}
            for word in regex.gmatch({'one two  three', pattern = '\\w+'}) do out[#out + 1] = word end
            return table.concat(out, ',')
            """#), ["one,two,three"])
        XCTAssertEqual(try run(#"""
            local out = {}
            for k, v in regex.gmatch({'a=1, b=22', pattern = '(\\w)=(\\d+)'}) do out[#out + 1] = k .. v end
            return table.concat(out, ',')
            """#), ["a1,b22"])
        XCTAssertEqual(try run(#"""
            local n = 0 for _ in regex.gmatch({'abc', pattern = ''}) do n = n + 1 end return n
            """#), [4])
    }

    func testGsub() throws {
        XCTAssertEqual(try run(#"return regex.gsub({'2026-06-16', pattern = '(\\d+)-(\\d+)-(\\d+)', replacement = '$3/$2/$1'})"#), ["16/06/2026", 1])
        XCTAssertEqual(try run(#"return regex.gsub({'a b c', pattern = '\\s', replacement = '_', limit = 1})"#), ["a_b c", 1])
        XCTAssertEqual(try run(#"return regex.gsub({'a b c', pattern = '\\s', replacement = '_', limit = 0})"#), ["a b c", 0])
        XCTAssertEqual(try run(#"return regex.gsub({'cost 5', pattern = '\\d', replacement = '$$$0'})"#), ["cost $5", 1])
        XCTAssertEqual(try run(#"return regex.gsub({'abcdefghijk', pattern = '(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)(k)', replacement = '${11}$1'})"#), ["ka", 1])
        XCTAssertEqual(try run(#"return regex.gsub({'hello world', pattern = '\\w+', replacement = function(m) return m.text:upper() end})"#), ["HELLO WORLD", 2])
        XCTAssertEqual(try run(#"return regex.gsub({'x=1 y=2', pattern = '(\\w)=(\\d)', replacement = function(m) return m[2] .. m[1] end})"#), ["1x 2y", 2])
        XCTAssertEqual(try run(#"return regex.gsub({'$a $b', pattern = '\\$(\\w)', replacement = {a = 'A'}})"#), ["A $b", 2])
        XCTAssertEqual(try run(#"return regex.gsub({'abc', pattern = '', replacement = '-'})"#), ["-a-b-c-", 4])
        XCTAssertEqual(try run(#"return regex.gsub({'é😀', pattern = '😀', replacement = 'x'})"#), ["éx", 1])
        assertError(#"regex.gsub({'a', pattern = 'a', replacement = '$2'})"#, contains: "invalid capture $2")
        assertError(#"regex.gsub({'a', pattern = 'a', replacement = '$x'})"#, contains: "invalid use of '$'")
        assertError(#"regex.gsub({'a', pattern = 'a', replacement = function() return {} end})"#, contains: "invalid replacement value")
    }

    func testSplit() throws {
        XCTAssertEqual(try run(#"return table.concat(regex.split({'a, b,c ,d', separator = '\\s*,\\s*'}), '|')"#), ["a|b|c|d"])
        XCTAssertEqual(try run(#"return table.concat(regex.split({'a,b,c', separator = ',', limit = 2}), '|')"#), ["a|b,c"])
        XCTAssertEqual(try run(#"return #regex.split({'', separator = ','}), #regex.split({',', separator = ','})"#), [1, 2])
    }

    func testEscape() throws {
        XCTAssertEqual(try run(#"return regex.escape('1+1=2? (yes) [a] $5.00 é')"#),
                       [.string(#"1\+1\=2\? \(yes\) \[a\] \$5\.00 é"#)])
        XCTAssertEqual(try run(#"return regex.test({'price: $5.00', pattern = regex.escape('$5.00')}), regex.test({'$5x00', pattern = regex.escape('$5.00')})"#),
                       [true, false])
    }

    func testErrors() throws {
        assertError("regex.find({'a', pattern = '('})", contains: "invalid pattern '('")
        assertError("regex.find({'\\255', pattern = 'a'})", contains: "not valid UTF-8")
    }

    func testCompiledPatternsAreSharedSafely() throws {
        let interpreters = try (0..<4).map { _ in try LuaInterpreter() }
        DispatchQueue.concurrentPerform(iterations: 4) { i in
            let result = try? interpreters[i].execute(#"""
                local n = 0
                for k = 1, 200 do
                  n = n + select(2, regex.gsub({'a1b2c3', pattern = '\\d', replacement = '#'}))
                  regex.test({'x' .. k, pattern = 'x' .. k})
                end
                return n
                """#)
            XCTAssertEqual(result, [600])
        }
    }
}
