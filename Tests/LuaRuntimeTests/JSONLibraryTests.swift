import XCTest
import LuaRuntime

final class JSONLibraryTests: XCTestCase {
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        lua = try LuaInterpreter()
    }

    private func run(_ code: String) throws -> [LuaValue] {
        try lua.execute(code)
    }

    func testEncodesScalars() throws {
        XCTAssertEqual(try run("""
            return json.encode(nil), json.encode(true), json.encode(false), json.encode(42),
                   json.encode(-1.5), json.encode(1.0), json.encode(0.1), json.encode("hi"),
                   json.encode(json.null), json.encode(math.maxinteger)
            """),
            ["null", "true", "false", "42", "-1.5", "1.0", "0.1", "\"hi\"", "null", "9223372036854775807"])
    }

    func testEncodesStringsWithEscapes() throws {
        XCTAssertEqual(try run(#"return json.encode('a"b\\c\n\t\1/é✓')"#),
                       [.string(#""a\"b\\c\n\t\u0001/é✓""#)])
    }

    func testEncodesArraysAndObjectsWithSortedKeys() throws {
        XCTAssertEqual(try run("return json.encode({1, 2, {3}})"), ["[1,2,[3]]"])
        XCTAssertEqual(try run("return json.encode({b = 1, a = {c = true}, [10] = 'x'})"),
                       [#"{"10":"x","a":{"c":true},"b":1}"#])
        XCTAssertEqual(try run("return json.encode({[1] = 'a', [3] = 'c'})"), [#"{"1":"a","3":"c"}"#])
        XCTAssertEqual(try run("return json.encode({}), json.encode(json.array()), json.encode(json.object({}))"),
                       ["{}", "[]", "{}"])
        XCTAssertEqual(try run("return json.encode(json.array({1, 2}))"), ["[1,2]"])
    }

    func testPrettyPrinting() throws {
        XCTAssertEqual(try run("return json.encode({name = 'x', list = {1, 2}, empty = {}}, {indent = 2})"),
                       [.string("""
                        {
                          "empty": {},
                          "list": [
                            1,
                            2
                          ],
                          "name": "x"
                        }
                        """)])
        XCTAssertEqual(try run("return json.encode({1}, {indent = '\\t'})"), ["[\n\t1\n]"])
        XCTAssertEqual(try run("return json.encode({1}, {indent = true})"), ["[\n  1\n]"])
    }

    func testEncodeErrors() throws {
        for (code, message) in [
            ("json.encode(print)", "cannot encode a function"),
            ("local t = {} t.self = t json.encode(t)", "contains itself"),
            ("json.encode(0/0)", "cannot encode nan"),
            ("json.encode(1/0)", "cannot encode infinity"),
            ("json.encode({[true] = 1})", "boolean keys"),
            ("json.encode('\\255')", "not valid UTF-8"),
        ] {
            XCTAssertThrowsError(try run(code), code) { error in
                XCTAssertTrue((error as? LuaError)?.message.contains(message) == true, "\(code): \(error)")
            }
        }
    }

    func testSharedSubtablesAreNotCycles() throws {
        XCTAssertEqual(try run("local t = {1} return json.encode({t, t})"), ["[[1],[1]]"])
    }

    func testDecodesValues() throws {
        XCTAssertEqual(try run("""
            local v = json.decode(' {"a": [1, 2.5, -3e2, true, false, null, "x\\\\u00e9\\\\ud83d\\\\ude00"], "b": {}} ')
            return v.a[1], v.a[2], v.a[3], v.a[4], v.a[5], v.a[6] == json.null, v.a[7], #v.a,
                   math.type(v.a[1]), math.type(v.a[3]), next(v.b)
            """),
            [1, 2.5, -300.0, true, false, true, "xé😀", 7, "integer", "float", nil])
    }

    func testBigIntegersBecomeFloats() throws {
        XCTAssertEqual(try run("return math.type(json.decode('9223372036854775808'))"), ["float"])
        XCTAssertEqual(try run("return json.decode('-9223372036854775808')"), [.integer(Int64.min)])
    }

    func testRoundTripKeepsEmptyArraysAndObjects() throws {
        let text = #"{"a":[],"b":{},"c":[{}],"d":null}"#
        XCTAssertEqual(try run("return json.encode(json.decode('\(text)'))"), [.string(text)])
    }

    func testDecodeErrorsReturnNilAndMessage() throws {
        for (text, message) in [
            ("", "expected a value at the end"),
            ("[1,]", "unexpected character at line 1, column 4 (near ']')"),
            ("{\"a\" 1}", "expected ':'"),
            ("[1] x", "unexpected text after the value"),
            ("\"abc", "unfinished string"),
            ("01", "unexpected text"),
            ("[\n  tru]", "line 2, column 3"),
            ("\"\\x\"", "bad escape"),
            ("1.", "bad number"),
        ] {
            let values = try run("return json.decode([==[\(text)]==])")
            XCTAssertEqual(values.first, .nil, text)
            XCTAssertTrue(values.dropFirst().first?.description.contains(message) == true,
                          "\(text): \(values)")
        }
    }

    func testDeepNestingIsRefused() throws {
        let values = try run("return json.decode(string.rep('[', 10000))")
        XCTAssertEqual(values.first, .nil)
        XCTAssertTrue(values.last?.description.contains("too deeply nested") == true, "\(values)")
        XCTAssertThrowsError(try run("local t = {} for i = 1, 1000 do t = {t} end return json.encode(t)"))
    }

    func testNullIsUnchangeable() throws {
        XCTAssertEqual(try run("return tostring(json.null), type(json.null)"), ["null", "table"])
        XCTAssertThrowsError(try run("json.null.x = 1"))
    }

    func testRequireReturnsTheLibrary() throws {
        XCTAssertEqual(try run("return require('json') == json"), [true])
    }

    func testNotOpenedWhenNotSelected() throws {
        let lua = try LuaInterpreter(configuration: LuaConfiguration(libraries: .standard))
        XCTAssertEqual(try lua.execute("return json"), [nil])
    }
}
