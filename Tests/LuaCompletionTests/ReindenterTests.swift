import XCTest
@testable import LuaCompletion

final class ReindenterTests: XCTestCase {
    func testIndentsBlocks() {
        let messy = """
            local function grade(score)
            if score >= 90 then
                  return "A"
               elseif score >= 70 then
            return "B"
            else
            for i = 1, 3 do
            print(i)
                    end
            end
              end
            repeat
            x = x - 1
            until x == 0
            """
        let tidy = """
            local function grade(score)
              if score >= 90 then
                return "A"
              elseif score >= 70 then
                return "B"
              else
                for i = 1, 3 do
                  print(i)
                end
              end
            end
            repeat
              x = x - 1
            until x == 0
            """
        XCTAssertEqual(LuaReindenter.reindent(messy), tidy)
        XCTAssertEqual(LuaReindenter.reindent(tidy), tidy)
    }

    func testBracketsAndCallbacks() {
        let messy = """
            local t = {
            1,
            f({
            a = 1,
            }),
            }
            run(function()
            print("x")
            end)
            """
        let tidy = """
            local t = {
              1,
              f({
                a = 1,
              }),
            }
            run(function()
              print("x")
            end)
            """
        XCTAssertEqual(LuaReindenter.reindent(messy), tidy)
    }

    func testLeavesLongStringsAndCommentsAlone() {
        let text = """
            if x then
            local s = [[
               keep  this
            end ]] print(s)
            --[[ a
                 comment ]]
                print(1)
            \t
            end
            """
        let expected = """
            if x then
              local s = [[
               keep  this
            end ]] print(s)
              --[[ a
                 comment ]]
              print(1)

            end
            """
        XCTAssertEqual(LuaReindenter.reindent(text, indentWidth: 2), expected)
    }

    func testKeywordsInStringsDoNotCount() {
        XCTAssertEqual(LuaReindenter.reindent("print('do')\n  x = 1"), "print('do')\nx = 1")
        XCTAssertEqual(LuaReindenter.reindent("end\n  end\nx"), "end\nend\nx")
    }
}
