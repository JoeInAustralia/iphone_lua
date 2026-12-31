import XCTest
import LuaRuntime

/// What becomes of `code`: "no error", or the reason and the code of a failure
/// that the function at its end returned, as "reason [code]". Throws the
/// script's errors.
func outcome(_ lua: LuaInterpreter, _ code: String) throws -> String {
    let start = code.firstIndex { !$0.isNewline } ?? code.startIndex
    let wanted = code[..<start] + "local a, b, c = " + code[start...] + "\nreturn a, b, c"
    let isCall = LuaInterpreter.syntaxError(inEntry: String(wanted)) == nil
    let values = try lua.execute(isCall ? String(wanted) : code, chunkName: "main")
    if isCall, values.count == 3, values[0] == .nil, case .string(let reason) = values[1],
       case .string(let failure) = values[2] {
        return "\(reason) [\(failure)]"
    }
    return "no error"
}

/// The message of an error at `place`; or a failure, which has no place.
func located(_ place: String, _ expected: String) -> String {
    expected.hasSuffix("]") ? expected : place + expected
}

/// The call returns `nil`, a reason that contains `text`, and `code`.
func assertFailure(_ lua: LuaInterpreter, _ call: String, _ code: LuaFailureCode, contains text: String,
                   file: StaticString = #filePath, line: UInt = #line) {
    do {
        let found = try outcome(lua, call)
        XCTAssertTrue(found.hasSuffix("[\(code.rawValue)]") && found.contains(text), "\(call): \(found)", file: file, line: line)
    } catch {
        XCTFail("\(call): \(error)", file: file, line: line)
    }
}
