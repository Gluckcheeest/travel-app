import Foundation

/// Даты на языке приложения.
enum RuDate {
    private static func f(_ d: Date, _ tz: TimeZone, _ format: String) -> String {
        let x = DateFormatter()
        x.locale = Lang.locale; x.timeZone = tz; x.dateFormat = format
        return x.string(from: d)
    }
    static func weekday(_ d: Date, _ tz: TimeZone) -> String { let s = f(d, tz, "EEEE"); return s.prefix(1).uppercased() + s.dropFirst() }
    /// У поездки без дат вместо числа номер дня.
    private static func number(_ d: Date, _ tz: TimeZone) -> String? {
        let s = DayText.text(d, tz: tz)
        return s.hasPrefix("2099") ? L("День \(DayText.days(from: Trip.someday, to: s) + 1)") : nil
    }
    static func short(_ d: Date, _ tz: TimeZone) -> String { if let n = number(d, tz) { return n }; let s = f(d, tz, "EE d"); return s.prefix(1).uppercased() + s.dropFirst() }
    static func long(_ d: Date, _ tz: TimeZone) -> String { number(d, tz) ?? f(d, tz, "d MMMM") }
    static func range(_ t: Trip) -> String {
        if t.undated { return L("\(Fmt.plural(t.days.count, L("день"), L("дня"), L("дней"))), без дат") }
        let a = t.date(ofDay: 0), b = t.date(ofDay: t.days.count - 1)
        if t.days.count == 1 { return long(a, t.timeZone) }
        let same = f(a, t.timeZone, "MMyyyy") == f(b, t.timeZone, "MMyyyy")
        return (same ? f(a, t.timeZone, "d") : long(a, t.timeZone)) + (same ? "–" : " – ") + long(b, t.timeZone)
    }
}
