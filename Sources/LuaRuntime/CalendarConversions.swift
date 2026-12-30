import Foundation

/// The calendars of the `calendar` library, by the names that scripts know
/// them by. All of the arithmetic is Foundation's.
enum LuaCalendar {
    /// Foundation also has `ethiopicAmeteAlem`, which is the Ethiopic calendar
    /// with other year numbers and does not work everywhere, and since iOS 26
    /// Indian regional calendars, which can have a day twice.
    private static let always: [(name: String, identifier: Calendar.Identifier)] = [
        ("buddhist", .buddhist), ("chinese", .chinese), ("coptic", .coptic), ("ethiopic", .ethiopicAmeteMihret),
        ("gregorian", .gregorian), ("hebrew", .hebrew), ("indian", .indian), ("islamic", .islamic),
        ("islamic_civil", .islamicCivil), ("islamic_tabular", .islamicTabular),
        ("islamic_umm_al_qura", .islamicUmmAlQura), ("japanese", .japanese), ("persian", .persian),
        ("minguo", .republicOfChina),
    ]

    /// Newer ones, which this system may lack.
    static let sinceIOS26 = ["dangi", "vietnamese"]

    static let all: [(name: String, identifier: Calendar.Identifier)] = {
        var list = always
        #if compiler(>=6.2)
        if #available(iOS 26, macOS 26, *) {
            list += [("dangi", .dangi), ("vietnamese", .vietnamese)].filter { isKnown($0.1) }
        }
        #endif
        return list.sorted { $0.name < $1.name }
    }()

    /// Where the system lacks a calendar's rules, Foundation quietly answers
    /// with Gregorian dates.
    private static func isKnown(_ identifier: Calendar.Identifier) -> Bool {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.component(.month, from: Date(timeIntervalSince1970: 0)) != 1
    }

    /// Other spellings of the months, without spaces and marks.
    private static let hebrewSpellings: [String: Int] = [
        "tishrei": 1, "cheshvan": 2, "marcheshvan": 2, "marheshvan": 2, "chislev": 3, "teves": 4, "tebeth": 4,
        "shvat": 5, "shebat": 5, "adar1": 6, "adara": 6, "adarrishon": 6, "adar2": 7, "adarb": 7, "adarsheni": 7,
        "nissan": 8, "iyyar": 9, "tammuz": 11, "menachemav": 12,
    ]
    private static let islamicSpellings: [String: Int] = [
        "rabialawwal": 3, "rabialthani": 4, "rabialakhir": 4, "jumadaalawwal": 5, "jumadaalula": 5,
        "jumadaalthani": 6, "jumadaalakhirah": 6, "shaaban": 8, "ramadhan": 9, "dhualqadah": 11,
        "dhualhijjah": 12,
    ]

    static func spellings(_ identifier: Calendar.Identifier) -> [String: Int] {
        switch identifier {
        case .hebrew: return hebrewSpellings
        case .islamic, .islamicCivil, .islamicTabular, .islamicUmmAlQura: return islamicSpellings
        default: return [:]
        }
    }

    /// A name without case, accents, spaces, and marks such as the one in
    /// "Shaʻban".
    static func plain(_ name: String) -> String {
        let folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        return String(String.UnicodeScalarView(folded.unicodeScalars.filter {
            $0.properties.isAlphabetic && $0.properties.generalCategory != .modifierLetter
                || $0.properties.numericType != nil
        }))
    }
}

/// Answers one call of the `calendar` library.
struct CalendarService {
    /// What the script asked for cannot be, such as an unknown calendar.
    private struct Mistake: LocalizedError {
        var errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    /// There is no such date. Scripts get nil and the message.
    private struct Missing: Error {
        var message: String
        init(_ message: String) { self.message = message }
    }

    private static let outOfRange = "the date is out of range (years 1 to 9999)"

    private let name: String
    private let calendar: Calendar

    private init(_ name: String, timeZone: TimeZone, locale: Locale) throws {
        guard let found = LuaCalendar.all.first(where: { $0.name == name }) else {
            if LuaCalendar.sinceIOS26.contains(name) { throw Mistake("the \(name) calendar needs iOS 26") }
            throw Mistake("there is no calendar '\(name)' (use \(LuaCalendar.all.map(\.name).joined(separator: ", ")))")
        }
        self.name = name
        var calendar = Calendar(identifier: found.identifier)
        calendar.timeZone = timeZone
        calendar.locale = locale
        self.calendar = calendar
    }

    static func handle(_ call: String, _ request: [String: Any]) throws -> Answer {
        if call == "names" { return Answer(value: LuaCalendar.all.map(\.name)) }
        do {
            return Answer(value: ["value": try value(call, request)])
        } catch let missing as Missing {
            return Answer(value: ["missing": missing.message])
        }
    }

    private static func value(_ call: String, _ request: [String: Any]) throws -> Any {
        var timeZone = TimeZone.current
        if let id = request["timezone"] as? String {
            guard let found = TimeZone(identifier: id) else {
                throw Mistake("there is no time zone '\(id)' (use a name such as Australia/Sydney or UTC)")
            }
            timeZone = found
        }
        // British order: 20 Tevet 5787.
        var locale = Locale(identifier: "en_GB")
        if let language = request["language"] as? String {
            locale = Locale(identifier: language)
            guard let code = locale.language.languageCode, code.isISOLanguage else {
                throw Mistake("there is no language '\(language)' (use a code such as en, he or zh-Hans)")
            }
        }
        let service = try CalendarService(request["calendar"] as? String ?? "", timeZone: timeZone, locale: locale)
        let given = HostBridge.number(request["time"]) ?? Date().timeIntervalSince1970
        let time = Date(timeIntervalSince1970: given)
        let fields = request["fields"] as? [String: Any] ?? [:]
        switch call {
        case "components":
            return service.components(time)
        case "make":
            return try seconds(service.date(fields))
        case "convert":
            let other = try CalendarService(request["to"] as? String ?? "", timeZone: timeZone, locale: locale)
            let date = try service.date(fields)
            _ = try seconds(date)
            return other.components(date)
        case "format":
            return service.format(time, request["style"] as? String ?? "long")
        case "months":
            return try service.months(year: whole(request["year"]))
        case "next":
            return try seconds(service.next(fields, after: time))
        case "add":
            let amounts = request["amounts"] as? [String: Any] ?? [:]
            let change = DateComponents(year: whole(amounts["years"]), month: whole(amounts["months"]),
                                        day: (whole(amounts["days"]) ?? 0) + 7 * (whole(amounts["weeks"]) ?? 0))
            // Foundation gets whole seconds, so that fractions stay exact.
            let start = given.rounded(.down)
            guard let end = service.calendar.date(byAdding: change, to: Date(timeIntervalSince1970: start)) else {
                throw Mistake(outOfRange)
            }
            return try seconds(end, and: given - start + (HostBridge.number(request["seconds"]) ?? 0))
        case "difference":
            let end = Date(timeIntervalSince1970: HostBridge.number(request["to"]) ?? 0)
            let parts = service.calendar.dateComponents([.year, .month, .day], from: time, to: end)
            return ["years": parts.year ?? 0, "months": parts.month ?? 0, "days": parts.day ?? 0]
        default:
            throw Mistake("unknown calendar call '\(call)'")
        }
    }

    private static func whole(_ value: Any?) -> Int? { HostBridge.number(value).map { Int($0) } }

    /// A time as scripts have it, whole where it can be.
    private static func seconds(_ date: Date, and more: Double = 0) throws -> Any {
        let time = date.timeIntervalSince1970 + more
        guard time >= -62_135_596_800, time <= 253_402_300_799 else { throw Mistake(outOfRange) }
        return time == time.rounded() ? Int(time) as Any : time
    }

    // MARK: Reading dates

    private func formatter(_ pattern: String? = nil) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = calendar.locale
        formatter.timeZone = calendar.timeZone
        if let pattern { formatter.dateFormat = pattern }
        return formatter
    }

    private func format(_ time: Date, _ style: String) -> String {
        // An empty pattern would mean the formatter's own.
        if style.isEmpty { return "" }
        let styles: [String: DateFormatter.Style] = ["short": .short, "medium": .medium, "long": .long, "full": .full]
        guard let known = styles[style] else { return formatter(style).string(from: time) }
        let formatter = formatter()
        formatter.dateStyle = known
        formatter.timeStyle = .none
        return formatter.string(from: time)
    }

    private func day(_ time: Date) -> DateComponents {
        calendar.dateComponents([.era, .year, .month, .day], from: time)
    }

    private func components(_ time: Date) -> [String: Any] {
        let parts = calendar.dateComponents([.era, .year, .month, .day, .hour, .minute, .second, .weekday], from: time)
        var fields: [String: Any] = [
            "era": parts.era ?? 0, "year": parts.year ?? 0, "month": parts.month ?? 0, "day": parts.day ?? 0,
            "hour": parts.hour ?? 0, "min": parts.minute ?? 0, "sec": parts.second ?? 0,
            "wday": parts.weekday ?? 0, "yday": calendar.ordinality(of: .day, in: .year, for: time) ?? 0,
            "isdst": calendar.timeZone.isDaylightSavingTime(for: time),
            "leap_month": parts.isLeapMonth ?? false,
            "month_name": formatter("LLLL").string(from: time), "weekday": formatter("EEEE").string(from: time),
        ]
        // Some calendars' eras have only made-up names, such as "ERA1" or "78".
        let era = formatter("G").string(from: time)
        if !era.contains(where: \.isNumber) { fields["era_name"] = era }
        return fields
    }

    // MARK: Making dates

    /// The number of a month given as a number or a name.
    private func month(_ value: Any?) throws -> Int? {
        guard let name = value as? String else { return Self.whole(value) }
        let wanted = LuaCalendar.plain(name)
        var english = calendar
        english.locale = Locale(identifier: "en_GB")
        for calendar in [english, calendar] {
            for names in [calendar.monthSymbols, calendar.standaloneMonthSymbols, calendar.shortMonthSymbols] {
                guard let index = names.firstIndex(where: { LuaCalendar.plain($0) == wanted }) else { continue }
                // After the Hebrew months comes the name that Adar has in leap years.
                return calendar.identifier == .hebrew && index == 13 ? 7 : index + 1
            }
        }
        if let number = LuaCalendar.spellings(calendar.identifier)[wanted] { return number }
        var months = english.monthSymbols
        if calendar.identifier == .hebrew, months.count > 13 { months.insert(months.remove(at: 13), at: 7) }
        throw Mistake("there is no month '\(name)' in the \(self.name) calendar (use \(months.joined(separator: ", ")))")
    }

    /// The moment with exactly these parts, or nil. Foundation would take the
    /// 31st of a month of 30 days for the 1st of the next.
    private func exact(_ wanted: DateComponents) -> Date? {
        guard let date = calendar.date(from: wanted) else { return nil }
        let found = day(date)
        guard found.era == wanted.era, found.year == wanted.year, found.month == wanted.month,
              found.day == wanted.day, found.isLeapMonth ?? false == wanted.isLeapMonth ?? false else { return nil }
        return date
    }

    private func wanted(_ fields: [String: Any]) throws -> DateComponents {
        var parts = DateComponents(month: try month(fields["month"]) ?? 1, day: Self.whole(fields["day"]) ?? 1,
                                   hour: Self.whole(fields["hour"]) ?? 0, minute: Self.whole(fields["min"]) ?? 0,
                                   second: Self.whole(fields["sec"]) ?? 0)
        parts.isLeapMonth = fields["leap_month"] as? Bool ?? false
        for (name, value, limit) in [("hour", parts.hour!, 23), ("min", parts.minute!, 59), ("sec", parts.second!, 59)]
        where !(0...limit).contains(value) {
            throw Mistake("field '\(name)' must be from 0 to \(limit), not \(value)")
        }
        return parts
    }

    private func date(_ fields: [String: Any]) throws -> Date {
        var parts = try wanted(fields)
        parts.year = Self.whole(fields["year"])
        parts.era = Self.whole(fields["era"]) ?? day(Date()).era
        if let date = exact(parts) { return date }
        throw Missing(missing(parts, given: fields["month"]))
    }

    private func missing(_ parts: DateComponents, given: Any?) -> String {
        let month = given as? String ?? "\(parts.month!)"
        let kind = parts.isLeapMonth == true ? "leap month" : "month"
        return "the \(name) year \(parts.year!) has no day \(parts.day!) in \(kind) \(month)"
    }

    private func next(_ fields: [String: Any], after: Date) throws -> Date {
        let parts = try wanted(fields)
        let today = calendar.startOfDay(for: after)
        // Leap months, and days that months seldom have, can take many years
        // to come round.
        for years in 0...200 {
            guard let someDay = calendar.date(byAdding: .year, value: years, to: today) else { break }
            // Japanese eras begin in the middle of a year, whose numbers then
            // differ before and after.
            for place in [someDay, lastDay(of: someDay)] {
                var candidate = parts
                let year = day(place)
                candidate.era = year.era
                candidate.year = year.year
                if let date = exact(candidate), calendar.startOfDay(for: date) >= today { return date }
            }
        }
        throw Missing("the \(name) calendar has no such day in the next 200 years")
    }

    private func lastDay(of date: Date) -> Date {
        guard name == "japanese", let year = calendar.dateInterval(of: .year, for: date) else { return date }
        return year.end.addingTimeInterval(-3600)
    }

    // MARK: Months

    private func months(year: Int?) throws -> [[String: Any]] {
        let now = day(Date())
        var wanted = DateComponents(era: now.era, year: year ?? now.year, hour: 12)
        wanted.isLeapMonth = false
        guard var date = firstDay(wanted) else { throw Missing("the \(name) calendar has no year \(wanted.year!)") }
        var list: [[String: Any]] = []
        var this = day(date)
        while this.era == wanted.era, this.year == wanted.year {
            let start = date, month = this
            var days = 0
            repeat {
                days += 1
                guard let next = calendar.date(byAdding: .day, value: 1, to: date), next > date else {
                    throw Mistake(Self.outOfRange)
                }
                date = next
                this = day(date)
            } while this.month == month.month && this.isLeapMonth == month.isLeapMonth && this.year == month.year
                && this.era == month.era
            list.append(["month": month.month ?? 0, "name": formatter("LLLL").string(from: start), "days": days,
                         "leap_month": month.isLeapMonth ?? false,
                         "start": try Self.seconds(calendar.startOfDay(for: start))])
        }
        return list
    }

    /// The first day of a year: that of its first month, but for the first
    /// year of a Japanese era.
    private func firstDay(_ year: DateComponents) -> Date? {
        var parts = year
        for month in 1...12 {
            for day in 1...31 {
                parts.month = month
                parts.day = day
                if let date = exact(parts) { return date }
                if name != "japanese" { return nil }
            }
        }
        return nil
    }
}
