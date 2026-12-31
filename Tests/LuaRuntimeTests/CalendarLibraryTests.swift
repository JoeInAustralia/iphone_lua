import Foundation
import XCTest
@testable import LuaRuntime

private final class CalendarHost: LuaInterfaceHost, @unchecked Sendable {
    private let lock = NSLock()
    private var layers: [LuaInterfaceLayer] = []
    var screen: LuaWidget? { lock.withLock { layers.first?.currentStack.first } }
    func show(_ layers: [LuaInterfaceLayer]) { lock.withLock { self.layers = layers } }
    func present(_ dialog: LuaDialog) async -> LuaDialogResponse { LuaDialogResponse(button: 1) }
    func startTimer(id: Int, interval: TimeInterval, repeats: Bool) {}
    func cancelTimer(id: Int) {}
    func close() {}
}

private extension LuaWidget {
    /// The first widget of this type, depth first.
    func find(_ type: String) -> LuaWidget? {
        self.type == type ? self : children.lazy.compactMap { $0.find(type) }.first
    }
}

final class CalendarLibraryTests: XCTestCase {
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        lua = try LuaInterpreter()
        // Days as text, all in UTC.
        try lua.execute("""
            function day(text) return assert(date.parse({text, utc = true})) end
            function text(time) return time and date.iso({time, utc = true}):sub(1, 10) end
            function make(id, y, m, d) return text(assert(calendar.make({id, year = y, month = m, day = d, timezone = "UTC"}))) end
            """)
    }

    private func run(_ code: String) throws -> [LuaValue] { try lua.execute(code, chunkName: "main") }

    private func message(_ code: String) -> String {
        do {
            _ = try run(code)
            return "no error"
        } catch {
            return (error as? LuaError)?.message ?? "\(error)"
        }
    }

    func testNames() throws {
        guard case .string(let list)? = try run("return table.concat(calendar.names(), ' ')").first else {
            return XCTFail("no names")
        }
        XCTAssertTrue(list.hasPrefix("buddhist chinese coptic "), list)
        XCTAssertEqual(try run("""
            for _, name in ipairs(calendar.names()) do
              local now = calendar.components(name)
              assert(calendar.make({name, date = now}) == math.floor(date.now()) or calendar.make({name, date = now}) == math.floor(date.now()) - 1, name)
              assert(#calendar.months(name) >= 12, name)
            end
            """), [])
    }

    /// Dates known from elsewhere.
    func testKnownDates() throws {
        XCTAssertEqual(try run("""
            return make("hebrew", 5787, "Tishri", 1), make("hebrew", 5787, "Nisan", 15), make("hebrew", 5708, "Iyar", 5),
                   make("persian", 1406, 1, 1), make("islamic_umm_al_qura", 1447, "Ramadan", 1),
                   make("coptic", 1743, 1, 1), make("ethiopic", 2019, 1, 1), make("buddhist", 2570, 1, 1),
                   make("minguo", 116, 1, 1), make("indian", 1949, 1, 1), make("gregorian", 2028, 2, 29)
            """), ["2026-09-12", "2027-04-22", "1948-05-14", "2027-03-21", "2026-02-18", "2026-09-11", "2026-09-11",
                   "2027-01-01", "2027-01-01", "2027-03-22", "2028-02-29"])
    }

    func testComponents() throws {
        XCTAssertEqual(try run("""
            local c = calendar.components({"hebrew", time = day("2027-03-23") + 3723.5, timezone = "UTC"})
            return c.year, c.month, c.month_name, c.day, c.hour, c.min, c.sec, c.weekday, c.wday, c.yday, c.isdst, c.leap_month
            """), [5787, 7, "Adar II", 14, 1, 2, 3, "Tuesday", 3, 193, false, false])
        XCTAssertEqual(try run("""
            local c = calendar.components({"hebrew", time = day("2027-03-23"), timezone = "UTC", language = "he"})
            local j = calendar.components({"japanese", time = day("2027-03-23"), timezone = "UTC"})
            return c.month_name, j.era_name, j.year, calendar.components("coptic").era_name
            """), ["אדר ב׳", "Reiwa", 9, nil])
        // The same moment is another day elsewhere.
        XCTAssertEqual(try run("""
            local t = day("2026-12-30") + 20 * 3600
            return calendar.components({"hebrew", time = t, timezone = "UTC"}).day,
                   calendar.components({"hebrew", time = t, timezone = "Australia/Sydney"}).day
            """), [20, 21])
        // As the date library has it.
        XCTAssertEqual(try run("""
            local t = date.now()
            local a, b = date.components(t), calendar.components({"gregorian", time = t})
            for key, value in pairs(a) do assert(b[key] == value, key) end
            return b.era_name
            """), ["AD"])
    }

    func testEveryDayComesBack() throws {
        XCTAssertEqual(try run("""
            for _, name in ipairs(calendar.names()) do
              for t = day("2025-01-01"), day("2028-12-31"), 13 * 86400 do
                local c = calendar.components({name, time = t, timezone = "UTC"})
                assert(calendar.make({name, date = c, timezone = "UTC"}) == t, name)
              end
            end
            """), [])
    }

    func testMonthNames() throws {
        XCTAssertEqual(try run("""
            local function month(id, year, name, language)
              local c, why = calendar.convert({from = id, year = year, month = name, to = id, timezone = "UTC", language = language})
              return c and c.month or why
            end
            return month("hebrew", 5787, "tishrei"), month("hebrew", 5787, "Cheshvan"), month("hebrew", 5787, "Sh'vat"),
                   month("hebrew", 5787, "Adar I"), month("hebrew", 5787, "Adar 1"), month("hebrew", 5787, "Adar II"),
                   month("hebrew", 5787, "ADAR"), month("hebrew", 5786, "Adar"), month("hebrew", 5786, "Adar II"),
                   month("hebrew", 5786, "Adar I"),
                   month("hebrew", 5787, "ניסן", "he"), month("islamic_civil", 1448, "Shaaban"),
                   month("islamic_civil", 1448, "Rabi I"), month("gregorian", 2026, "Dec")
            """), [1, 2, 5, 6, 6, 7, 7, 7, 7, "the hebrew year 5786 has no day 1 in month Adar I", 8, 8, 3, 12])
        XCTAssertEqual(message("calendar.make({'hebrew', year = 5787, month = 'March'})"),
                       "main:1: there is no month 'March' in the hebrew calendar (use Tishri, Heshvan, Kislev, Tevet, "
                       + "Shevat, Adar I, Adar, Adar II, Nisan, Iyar, Sivan, Tamuz, Av, Elul)")
    }

    func testDatesThatAreNot() throws {
        XCTAssertEqual(try run("return calendar.make({'hebrew', year = 5786, month = 6})"),
                       [nil, "the hebrew year 5786 has no day 1 in month 6"])
        XCTAssertEqual(try run("return calendar.make({'gregorian', year = 2027, month = 2, day = 29})"),
                       [nil, "the gregorian year 2027 has no day 29 in month 2"])
        XCTAssertEqual(try run("return calendar.convert({from = 'chinese', year = 43, month = 6, leap_month = true, to = 'gregorian'})"),
                       [nil, "the chinese year 43 has no day 1 in leap month 6"])
    }

    func testLeapMonths() throws {
        XCTAssertEqual(try run("""
            local names = {}
            for i, month in ipairs(calendar.months({"chinese", year = 42, timezone = "UTC"})) do
              names[i] = month.month .. (month.leap_month and "+" or "")
            end
            return table.concat(names, " "),
                   text(calendar.make({"chinese", year = 42, month = 6, leap_month = true, timezone = "UTC"})),
                   calendar.components({"chinese", time = day("2025-08-01"), timezone = "UTC"}).leap_month,
                   text(calendar.next({"chinese", month = 6, leap_month = true, after = day("2025-01-01"), timezone = "UTC"}))
            """), ["1 2 3 4 5 6 6+ 7 8 9 10 11 12", "2025-07-25", true, "2025-07-25"])
    }

    func testMonths() throws {
        XCTAssertEqual(try run("""
            local lines = {}
            for i, m in ipairs(calendar.months({"hebrew", year = 5787, timezone = "UTC"})) do
              lines[i] = m.month .. " " .. m.name .. " " .. m.days .. " " .. text(m.start)
            end
            return table.concat(lines, "\\n")
            """), ["""
            1 Tishri 30 2026-09-12
            2 Heshvan 30 2026-10-12
            3 Kislev 30 2026-11-11
            4 Tevet 29 2026-12-11
            5 Shevat 30 2027-01-09
            6 Adar I 30 2027-02-08
            7 Adar II 29 2027-03-10
            8 Nisan 30 2027-04-08
            9 Iyar 29 2027-05-08
            10 Sivan 30 2027-06-06
            11 Tamuz 29 2027-07-06
            12 Av 30 2027-08-04
            13 Elul 29 2027-09-03
            """])
        // Reiwa began on 1 May 2019.
        XCTAssertEqual(try run("""
            local list = calendar.months({"japanese", year = 1, timezone = "UTC"})
            return #list, list[1].month, text(list[1].start), calendar.months({"japanese", year = 1, timezone = "UTC"})[8].days
            """), [8, 5, "2019-05-01", 31])
        XCTAssertEqual(try run("return calendar.months({'chinese', year = 99})"), [nil, "the chinese calendar has no year 99"])
    }

    func testNext() throws {
        XCTAssertEqual(try run("""
            local function next_day(id, month, d, after)
              return text(calendar.next({id, month = month, day = d, after = day(after), timezone = "UTC"}))
            end
            return next_day("hebrew", "Adar", 14, "2026-12-30"), next_day("hebrew", "Adar", 14, "2027-03-23"),
                   next_day("hebrew", "Adar", 14, "2027-03-24"), next_day("hebrew", "Adar I", 1, "2027-06-01"),
                   next_day("gregorian", 2, 29, "2026-12-30"), next_day("chinese", 1, 1, "2026-12-30"),
                   next_day("japanese", 5, 3, "2019-04-01"), next_day("japanese", 4, 3, "2019-04-01"),
                   next_day("islamic_umm_al_qura", "Ramadan", 1, "2025-12-30")
            """), ["2027-03-23", "2027-03-23", "2028-03-12", "2030-02-04", "2028-02-29", "2027-02-06", "2019-05-03",
                   "2019-04-03", "2026-02-18"])
        XCTAssertEqual(try run("return calendar.next({'gregorian', month = 2, day = 30})"),
                       [nil, "the gregorian calendar has no such day in the next 200 years"])
        // Every year in its turn, in calendars whose years are not equally long.
        XCTAssertEqual(try run("""
            for _, id in ipairs{"hebrew", "chinese", "islamic_civil"} do
              local t = day("2000-01-01")
              for _ = 1, 60 do
                local after = calendar.next({id, month = 1, day = 1, after = t + 86400, timezone = "UTC"})
                assert(t == day("2000-01-01") or date.diff({from = t, to = after, unit = "days"}) < 386, id)
                t = after
              end
            end
            """), [])
    }

    func testAddAndDifference() throws {
        XCTAssertEqual(try run("""
            local function add(id, from, amounts)
              amounts[1], amounts.time, amounts.timezone = id, day(from), "UTC"
              return text(calendar.add(amounts))
            end
            return add("hebrew", "2014-05-04", {years = 13}),
                   add("hebrew", "2026-12-30", {months = 3}), add("hebrew", "2026-12-30", {months = -3}),
                   add("persian", "2026-12-30", {weeks = 1, days = 1}), add("gregorian", "2027-01-31", {months = 1}),
                   calendar.add({"hebrew", time = 0.25, hours = 1, minutes = -1, seconds = 0.5}), calendar.add({"hebrew", time = 5})
            """), ["2027-05-11", "2027-03-29", "2026-10-01", "2027-01-07", "2027-02-28", 3540.75, 5])
        // 20 Tevet and three months is 20 Adar II, as Adar I is one of them.
        XCTAssertEqual(try run("""
            local d = calendar.difference({"hebrew", from = day("2014-05-04"), to = day("2027-05-13"), timezone = "UTC"})
            local back = calendar.difference({"gregorian", from = day("2027-05-13"), to = day("2027-04-10"), timezone = "UTC"})
            return d.years, d.months, d.days, back.years, back.months, back.days
            """), [13, 0, 2, 0, -1, -3])
    }

    func testFormat() throws {
        XCTAssertEqual(try run("""
            local t = day("2026-12-30")
            return calendar.format({"hebrew", time = t, style = "long", timezone = "UTC"}), calendar.format({"hebrew", time = t, style = "EEEE d 'of' MMMM", timezone = "UTC"}),
                   calendar.format({"hebrew", time = t, style = "", timezone = "UTC"}),
                   calendar.format({"hebrew", time = t, style = "long", timezone = "UTC", language = "he"})
            """), ["20 Tevet 5787", "Wednesday 20 of Tevet", "", "כ׳ בטבת תשפ״ז"])
        XCTAssertEqual(try run("return calendar.format('hebrew') == calendar.format({'hebrew', time = date.now(), style = 'long'})"), [true])
    }

    func testMistakes() {
        for (code, expected) in [
            "calendar.format('jewish')": "there is no calendar 'jewish' (use buddhist, ",
            "calendar.format()": "calendar.format: 'calendar' is missing",
            "calendar.format({'hebrew', time = '5'})": "calendar.format: 'time' must be a number, not a string",
            "calendar.components({'hebrew', time = 1e300})": "'time' is out of range (years 1 to 9999)",
            "calendar.components({'hebrew', time = 0/0})": "'time' is out of range (years 1 to 9999)",
            "calendar.components({'hebrew', time = 0, zone = 'UTC'})": "calendar.components: unknown argument 'zone'",
            "calendar.components({'hebrew', time = 0, timezone = 'Mars'})":
                "there is no time zone 'Mars' (use a name such as Australia/Sydney or UTC)",
            "calendar.format({'hebrew', time = 0, style = 'long', language = 'klingonese'})":
                "there is no language 'klingonese' (use a code such as en, he or zh-Hans)",
            "calendar.make({'hebrew', month = 1})": "calendar.make: 'year' is missing",
            "calendar.make({'hebrew', year = 5787.5})": "calendar.make: 'year' must be a whole number, not 5787.5",
            "calendar.make({'hebrew', year = 5787, moon = 1})": "calendar.make: unknown argument 'moon'",
            "calendar.make({'hebrew', year = 5787, hour = 24})": "field 'hour' must be from 0 to 23, not 24",
            "calendar.make({'hebrew', year = 50000})": "the date is out of range (years 1 to 9999)",
            "calendar.next({'hebrew', day = 1})": "calendar.next: 'month' is missing",
            "calendar.next({'hebrew', year = 1, month = 1})":
                "calendar.next: unknown argument 'year'",
            "calendar.add({'hebrew', time = 0, years = 9000})": "the date is out of range (years 1 to 9999)",
            "calendar.add({'hebrew', time = 0, fortnights = 1})": "calendar.add: unknown argument 'fortnights'",
            "calendar.add({'hebrew', time = 0, months = 0.5})": "calendar.add: 'months' must be a whole number, not 0.5",
        ] {
            let found = message(code)
            XCTAssertTrue(found.hasPrefix("main:1: " + expected), "\(code): \(found)")
        }
    }

    /// Works without anything else, as in widgets.
    func testAlone() throws {
        let alone = try LuaInterpreter(configuration: LuaConfiguration(libraries: [.calendar]))
        XCTAssertEqual(try alone.execute("return calendar.format({'hebrew', time = 0, style = 'long', timezone = 'UTC'})"),
                       ["23 Tevet 5730"])
    }

    /// Examples/calendars.lua shows today and follows the date picker.
    func testExample() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/calendars.lua")
        guard let source = try? String(contentsOf: file, encoding: .utf8) else {
            throw XCTSkip("the sources are not on this device")
        }
        let host = CalendarHost()
        let lua = try LuaInterpreter(configuration: LuaConfiguration(interface: host))
        try lua.execute(source, chunkName: "calendars.lua")
        let picker = try XCTUnwrap(host.screen?.find("datepicker"))
        // Noon in Greenwich, which is the same day in most of the world.
        try lua.send(.change(picker.id, .number(1_798_632_000)))
        let sections = try XCTUnwrap(host.screen?.find("form")).children
        XCTAssertEqual(sections[1].children.first?.string("detail"), "20 Tevet 5787")
        XCTAssertEqual(sections[2].children.first?.string("title"), "Chinese New Year")
        XCTAssertEqual(sections[2].children.count, 7)
    }
}
