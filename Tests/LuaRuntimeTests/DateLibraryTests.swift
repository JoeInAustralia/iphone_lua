import XCTest
import LuaRuntime

final class DateLibraryTests: XCTestCase {
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        lua = try LuaInterpreter()
    }

    private func run(_ code: String) throws -> [LuaValue] {
        try lua.execute(code)
    }

    func testNowAndClock() throws {
        let values = try run("return date.now(), os.time(), date.clock()")
        guard case .number(let now) = values[0], case .integer(let osTime) = values[1] else {
            return XCTFail("\(values)")
        }
        XCTAssertEqual(now, Double(osTime), accuracy: 2)
        XCTAssertEqual(try run("local a = date.clock() local b = date.clock() return b >= a"), [true])
    }

    func testISOFormatting() throws {
        XCTAssertEqual(try run("return date.iso({0, utc = true}), date.iso({1781602400, utc = true}), date.iso({1.25, utc = true})"),
                       ["1970-01-01T00:00:00Z", "2026-06-16T09:33:20Z", "1970-01-01T00:00:01.250Z"])
        // Local time carries the local offset and agrees with os.date.
        XCTAssertEqual(try run("""
            local t = 1781602400
            local s = date.iso(t)
            return s:sub(1, 19) == os.date('%Y-%m-%dT%H:%M:%S', t), s:match('[+-]%d%d:%d%d$') ~= nil
            """), [true, true])
    }

    func testFormat() throws {
        XCTAssertEqual(try run("return date.format({1781602400, format = '%A %d %B %Y, %H:%M', utc = true})"),
                       ["Tuesday 16 June 2026, 09:33"])
        XCTAssertEqual(try run("return date.format({0, format = 'iso', utc = true}), date.format({0, format = '', utc = true})"),
                       ["1970-01-01T00:00:00Z", ""])
        XCTAssertEqual(try run("return date.format({1781602400, format = '%c'}) == os.date('%c', 1781602400)"), [true])
        XCTAssertThrowsError(try run("date.format({0, format = '%Q'})")) { error in
            XCTAssertTrue((error as? LuaError)?.message.contains("invalid conversion '%Q'") == true, "\(error)")
        }
    }

    func testParseISO() throws {
        XCTAssertEqual(try run("""
            return date.parse('2026-06-16T09:33:20Z'), date.parse('2026-06-16T19:33:20+10:00'),
                   date.parse('2026-06-16T04:03:20-0530'), date.parse({'2026-06-16', utc = true}),
                   date.parse({'2026-06-16 09:33', utc = true}), date.parse('2026-06-16T09:33:20.5Z')
            """), [1781602400, 1781602400, 1781602400, 1781568000, 1781602380, 1781602400.5])
        // Without a zone: local time, as os.time understands it.
        XCTAssertEqual(try run("""
            return date.parse('2026-06-16T09:33:20') == os.time({year = 2026, month = 6, day = 16, hour = 9, min = 33, sec = 20})
            """), [true])
        for bad in ["2026-13-01", "2026-02-30", "2026-6-16", "16/06/2026", "2026-06-16T9:33", "2026-06-16Tx"] {
            let values = try run("return date.parse('\(bad)')")
            XCTAssertEqual(values.first, .nil, bad)
            XCTAssertEqual(values.dropFirst(), [.string("'\(bad)' is not an ISO 8601 date"), "invalid_data"])
        }
    }

    func testParseWithFormat() throws {
        XCTAssertEqual(try run("return date.parse({'16/06/2026 09:33', format = '%d/%m/%Y %H:%M', utc = true})"), [1781602380])
        XCTAssertEqual(try run("return date.parse({'16/06/2026 x', format = '%d/%m/%Y', utc = true})"),
                       [nil, "'16/06/2026 x' does not match the format '%d/%m/%Y'", "invalid_data"])
    }

    func testComponentsAndMake() throws {
        XCTAssertEqual(try run("""
            local c = date.components({1781602400, utc = true})
            return c.year, c.month, c.day, c.hour, c.min, c.sec, c.wday, c.yday, c.isdst
            """), [2026, 6, 16, 9, 33, 20, 3, 167, false])
        XCTAssertEqual(try run("""
            return date.make({year = 2026, month = 6, day = 16, hour = 9, min = 33, sec = 20, utc = true}),
                   date.make({year = 2026, utc = true}), date.make({year = 2026, month = 13, day = 1, utc = true})
            """), [1781602400, 1767225600, 1798761600])
        XCTAssertEqual(try run("""
            local t = os.time() return date.make({date = date.components(t)}) == t
            """), [true])
        XCTAssertThrowsError(try run("date.make({month = 1})"))
    }

    func testAdd() throws {
        XCTAssertEqual(try run("""
            local t = date.parse('2026-01-31T10:00:00Z')
            return date.iso({date.add({t, months = 1, utc = true}), utc = true}),
                   date.iso({date.add({t, years = 1, days = 1, utc = true}), utc = true}),
                   date.iso({date.add({t, months = -2, utc = true}), utc = true}),
                   date.iso({date.add({t, weeks = 1, hours = 2, minutes = 30, utc = true}), utc = true}),
                   date.add({t, seconds = 0.5}) - t
            """), ["2026-02-28T10:00:00Z", "2027-02-01T10:00:00Z", "2025-11-30T10:00:00Z",
                   "2026-02-07T12:30:00Z", 0.5])
        XCTAssertEqual(try run("""
            local t = date.parse('2024-02-29T00:00:00Z')
            return date.iso({date.add({t, years = 1, utc = true}), utc = true})
            """), ["2025-02-28T00:00:00Z"])
        // In local time, adding days keeps the clock time across daylight saving changes.
        XCTAssertEqual(try run("""
            local t = date.make({year = 2026, month = 3, day = 1, hour = 9})
            local c = date.components(date.add({t, days = 60}))
            return c.hour, c.day, c.month
            """), [9, 30, 4])
    }

    func testDiffAndStartOf() throws {
        XCTAssertEqual(try run("""
            return date.difference({from = 0, to = 86400 * 3, unit = 'days'}), date.difference({from = 0, to = 90, unit = 'minutes'}), date.difference({from = 60, to = 0})
            """), [3, 1.5, -60])
        XCTAssertEqual(try run("""
            local t = date.parse('2026-06-18T09:33:20Z')   -- a Thursday
            return date.iso({date.start_of({t, unit = 'minute', utc = true}), utc = true}), date.iso({date.start_of({t, unit = 'day', utc = true}), utc = true}),
                   date.iso({date.start_of({t, unit = 'week', utc = true}), utc = true}), date.iso({date.start_of({t, unit = 'month', utc = true}), utc = true}),
                   date.iso({date.start_of({t, unit = 'year', utc = true}), utc = true})
            """), ["2026-06-18T09:33:00Z", "2026-06-18T00:00:00Z", "2026-06-15T00:00:00Z",
                   "2026-06-01T00:00:00Z", "2026-01-01T00:00:00Z"])
        XCTAssertEqual(try run("return date.components(date.start_of({os.time(), unit = 'day'})).hour"), [0])
        XCTAssertThrowsError(try run("date.start_of({0, unit = 'fortnight'})"))
    }

    func testOutOfRange() throws {
        XCTAssertThrowsError(try run("date.iso(1e300)"))
        XCTAssertThrowsError(try run("date.iso(0/0)"))
    }
}
