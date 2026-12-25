import Foundation

struct VisaCheck: Codable, Hashable {
    enum Answer: String, Codable, CaseIterable { case free = L("Не нужна"), need = L("Нужна"), arrival = L("По прибытии"), online = L("Онлайн") }
    var answer: Answer
    var source: String = ""
    var date: String
}

/// Правило 90 дней из любых 180. День въезда и день выезда считаются.
enum Schengen {
    /// 29 стран Шенгенской зоны.
    static let zone: Set<String> = ["AT", "BE", "BG", "HR", "CZ", "DK", "EE", "FI", "FR", "DE", "GR", "HU", "IS", "IT", "LV", "LI", "LT", "LU", "MT", "NL", "NO", "PL", "PT", "RO", "SK", "SI", "ES", "SE", "CH"]
    static let eu: Set<String> = zone.subtracting(["IS", "LI", "NO", "CH"]).union(["CY", "IE"])

    struct Result: Equatable {
        /// Использовано дней в окне, которое кончается выбранной датой.
        var used: Int
        /// Первый лишний день среди записанных поездок.
        var firstOver: String?
        /// Сколько дней подряд можно пробыть, если въехать в выбранную дату.
        var canStay: Int
        /// Последний разрешённый день такой поездки.
        var until: String?
    }

    private static let utc = TimeZone(secondsFromGMT: 0)!
    private static func n(_ s: String) -> Int { DayText.days(from: "2000-01-01", to: s) }
    private static func s(_ n: Int) -> String { DayText.text(DayText.date("2000-01-01", tz: utc, plus: n), tz: utc) }

    static func check(_ stays: [Stay], on date: String) -> Result {
        var days = Set<Int>()
        for x in stays { let a = n(x.from), b = n(x.to); if b >= a, b - a < 1000 { days.formUnion(a...b) } }
        func count(_ set: Set<Int>, _ d: Int) -> Int { set.reduce(0) { $0 + (($1 > d - 180 && $1 <= d) ? 1 : 0) } }
        let over = days.sorted().first { count(days, $0) > 90 }
        let start = n(date)
        var plan = days.filter { $0 < start }, can = 0
        for d in start..<(start + 400) {
            plan.insert(d)
            if count(plan, d) > 90 { break }
            can += 1
            if can >= 90 { break }
        }
        return Result(used: count(days, start), firstOver: over.map(s), canStay: can, until: can > 0 ? s(start + can - 1) : nil)
    }
}

enum Passport {
    enum Problem: Equatable { case expiresEarly(String), tooOld, expired }
    /// Правила ЕС: действителен ещё 3 месяца после выезда, выдан не раньше чем за 10 лет до въезда.
    static func check(issued: String?, expires: String?, start: String, end: String) -> [Problem] {
        var r: [Problem] = []
        if let e = expires {
            let need = shift(end, months: 3)
            if e < end { r.append(.expired) } else if e < need { r.append(.expiresEarly(need)) }
        }
        if let i = issued, shift(i, months: 120) < start { r.append(.tooOld) }
        return r
    }
    static func shift(_ s: String, months: Int) -> String {
        let utc = TimeZone(secondsFromGMT: 0)!
        return DayText.text(DayText.calendar(utc).date(byAdding: .month, value: months, to: DayText.date(s, tz: utc)) ?? .distantPast, tz: utc)
    }
}
