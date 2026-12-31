import Foundation

/// Разрешение на пребывание: Шенген, виза или безвизовый срок. Числа вписывает человек из визы или с сайта посольства.
struct StayRule: Codable, Hashable, Identifiable {
    static let schengen = "SCHENGEN"
    var id = UUID()
    /// Код страны или «SCHENGEN».
    var code: String
    var days: Int
    /// За сколько дней считается предел. nil: на один въезд.
    var window: Int?
    /// Последний день действия визы.
    var until: String?
    var source = ""

    var title: String { code == Self.schengen ? L("Шенген") : Atlas.name(code) }
    var flag: String { code == Self.schengen ? "🇪🇺" : Atlas.flag(code) }
    func covers(_ c: String?) -> Bool { guard let c else { return false }; return code == Self.schengen ? Schengen.zone.contains(c) : c == code }
}

enum Limits {
    struct Result: Equatable {
        var used: Int
        /// Сколько ещё можно: внутри страны после сегодняшнего дня, снаружи при въезде сегодня.
        var left: Int
        /// Последний разрешённый день.
        var last: String?
        var inside: Bool
        /// Срок упирается в конец визы, а не в число дней.
        var byVisa = false
    }
    private static let utc = TimeZone(secondsFromGMT: 0)!
    private static func n(_ s: String) -> Int { DayText.days(from: "2000-01-01", to: s) }
    private static func s(_ n: Int) -> String { DayText.text(DayText.date("2000-01-01", tz: utc, plus: n), tz: utc) }
    private static func set(_ stays: [Stay]) -> Set<Int> {
        var d = Set<Int>()
        for x in stays { let a = n(x.from), b = n(x.to); if b >= a, b - a < 1500 { d.formUnion(a...b) } }
        return d
    }

    /// Дни в стране по всем поездкам, визитам и снимкам. Дома дни не считаются.
    static func stays(_ r: StayRule, _ j: [Journey], own: [Stay], home: String?) -> [Stay] {
        j.filter { r.covers($0.code) && $0.code != home }.map { Stay(from: $0.from, to: $0.to) } + (r.code == StayRule.schengen ? own : [])
    }

    static func check(_ r: StayRule, _ stays: [Stay], today: String) -> Result {
        let t = n(today), days = set(stays).filter { $0 <= t }, inside = days.contains(t)
        var used = 0, last = t - 1
        if let w = r.window {
            used = days.reduce(0) { $0 + ($1 > t - w ? 1 : 0) }
            var plan = days.filter { $0 < t }
            for d in t..<(t + r.days) {
                plan.insert(d)
                if plan.reduce(0, { $0 + ($1 > d - w && $1 <= d ? 1 : 0) }) > r.days { break }
                last = d
            }
        } else {
            var d = t
            while days.contains(d) { used += 1; d -= 1 }
            last = t + r.days - max(1, used)
        }
        var visa = false
        if let u = r.until, n(u) < last { last = max(n(u), t - 1); visa = true }
        return Result(used: used, left: max(0, inside ? last - t : last - t + 1), last: last >= t ? s(last) : nil, inside: inside, byVisa: visa)
    }

    /// Сколько дней будущей поездки окажется лишними.
    static func over(_ r: StayRule, _ stays: [Stay], from: String, to: String) -> Int {
        let a = n(from), b = n(to)
        guard b >= a, b - a < 1500 else { return 0 }
        var plan = set(stays).filter { $0 < a }, extra = 0
        for d in a...b {
            plan.insert(d)
            let used = r.window.map { w in plan.reduce(0) { $0 + ($1 > d - w && $1 <= d ? 1 : 0) } } ?? (d - a + 1)
            if used > r.days || (r.until.map { n($0) < d } ?? false) { extra += 1 }
        }
        return extra
    }
}

/// Пересечение границы, которое заметил телефон.
struct Crossing: Codable, Hashable, Identifiable {
    enum State: String, Codable { case asked, stamped, skipped }
    var id = UUID()
    var code: String
    var from: String
    var to: String
    var state = State.asked
}

enum Borders {
    /// Записывает страну на сегодня. Возвращает новую запись, если о ней надо спросить.
    static func note(_ l: inout [Crossing], code: String, date: String, home: String?) -> Crossing? {
        if let i = l.indices.last, l[i].code == code { if date > l[i].to { l[i].to = date }; return nil }
        // Дом не указан: первая замеченная страна, скорее всего, он и есть, о ней не спрашиваем.
        let x = Crossing(code: code, from: date, to: date, state: code == home || (home == nil && l.isEmpty) ? .skipped : .asked)
        l.append(x)
        if l.count > 80 { l.removeFirst(l.count - 80) }
        return x.state == .asked ? x : nil
    }
}

/// Поездки таблицей: для визовой анкеты, налогов или себя.
enum Ledger {
    struct Row: Equatable, Identifiable { var id: String { from + code + name }; var from: String; var to: String; var code: String; var name: String; var days: Int; var source: String }

    static func rows(_ j: [Journey], from: String, to: String, covers: (String) -> Bool = { _ in true }) -> [Row] {
        j.compactMap { x -> Row? in
            guard let c = x.code, covers(c), x.from <= to, x.to >= from else { return nil }
            let a = max(x.from, from), b = min(x.to, to)
            let s = switch x.kind { case .trip: L("поездка"); case .visit: L("визит"); case .photos: L("по снимкам") }
            return Row(from: a, to: b, code: c, name: x.name, days: DayText.days(from: a, to: b) + 1, source: s)
        }.sorted { ($0.from, $0.code) < ($1.from, $1.code) }
    }
    /// Дни по странам. Один день в двух поездках одной страны считается раз.
    static func totals(_ r: [Row]) -> [(code: String, days: Int)] {
        var d: [String: Set<Int>] = [:]
        for x in r { let a = DayText.days(from: "2000-01-01", to: x.from); d[x.code, default: []].formUnion(a..<(a + x.days)) }
        return d.map { ($0.key, $0.value.count) }.sorted { ($1.days, $0.code) < ($0.days, $1.code) }
    }
    /// Таблица, которую открывают Excel, Numbers и Google Таблицы.
    static func csv(_ r: [Row], en: Bool = Lang.en) -> String {
        func q(_ s: String) -> String {
            // Знак равенства в начале Excel принял бы за формулу.
            let t = s.first.map { "=+-@".contains($0) } == true ? "'" + s : s
            return t.contains(where: { ";\"\n".contains($0) }) ? "\"" + t.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : t
        }
        return "\u{FEFF}" + ([heads(en) + [en ? "Code" : "Код"]] + r.map { [$0.from, $0.to, "\($0.days)", land($0.code, en), $0.name, $0.code] }).map { $0.map(q).joined(separator: ";") }.joined(separator: "\r\n") + "\r\n"
    }
    /// Для анкеты нужен английский, даже если приложение на русском.
    static func heads(_ en: Bool) -> [String] { en ? ["Entry", "Exit", "Days", "Country", "Trip"] : ["Въезд", "Выезд", "Дней", "Страна", "Поездка"] }
    static func land(_ c: String, _ en: Bool) -> String { Locale(identifier: en ? "en" : "ru").localizedString(forRegionCode: c) ?? c }
}

/// Год в путешествиях.
struct YearSum: Equatable {
    struct Best: Equatable { var name: String; var value: Double }
    var year: Int
    var countries: [String] = []
    /// Страны, где раньше не был.
    var fresh: [String] = []
    var days = 0
    var trips = 0
    var km = 0.0
    var longest: Best?
    var furthest: Best?
    /// Дни не дома по месяцам.
    var months = [Int](repeating: 0, count: 12)

    static func make(_ year: Int, _ j: [Journey], days map: [String: String], home: Home?) -> YearSum {
        var r = YearSum(year: year)
        let y = String(year), a = y + "-01-01", b = y + "-12-31"
        let own = j.filter { $0.code == nil || $0.code != home?.code }, mine = own.filter { $0.from <= b && $0.to >= a }
        var count: [String: Int] = [:], first: [String: String] = [:]
        for (d, c) in map where c != home?.code {
            if d < first[c] ?? "9999" { first[c] = d }
            guard d.hasPrefix(y) else { continue }
            count[c, default: 0] += 1; r.days += 1
            r.months[max(0, min(11, DayText.parts(d).1 - 1))] += 1
        }
        r.countries = count.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        r.fresh = r.countries.filter { first[$0]?.hasPrefix(y) == true }
        r.trips = Set(mine.map(\.kind)).count
        r.longest = mine.map { Best(name: $0.name, value: Double(DayText.days(from: max($0.from, a), to: min($0.to, b)) + 1)) }.max { $0.value < $1.value }
        if let h = home {
            // Километры относим к году, в котором поездка началась.
            let far = mine.compactMap { x in x.coord.map { (x, Planner.distance(h.coord, $0)) } }
            r.km = Stats.km(far.map(\.0).filter { $0.from >= a }, h)
            r.furthest = far.max { $0.1 < $1.1 }.map { Best(name: $0.0.name, value: $0.1) }
        }
        return r
    }
    static func years(_ map: [String: String], home: String?) -> [Int] { Set(map.filter { $0.value != home }.keys.compactMap { Int($0.prefix(4)) }).sorted(by: >) }
}
