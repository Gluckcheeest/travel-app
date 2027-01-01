import Foundation

/// Что известно о снимке из медиатеки. Сам снимок остаётся в «Фото», здесь только ссылка на него.
struct Snap: Codable, Hashable, Identifiable {
    var id: String
    /// Секунды с 1970 года.
    var t: Double
    /// Местный день и минута: по часовому поясу города, где снято.
    var d: String
    var m: Int
    var a: Double?
    var o: Double?
    /// Высота над морем, м.
    var h: Double?
    var town: String?
    var code: String?
    /// Снято за городом, рядом с town.
    var near = false
    var video = false
    var fav = false
    var screen = false
    var coord: Coord? { a.flatMap { a in o.map { Coord(lat: a, lon: $0) } } }
    var year: String { String(d.prefix(4)) }
    var month: String { String(d.prefix(7)) }
    /// Снято из самолёта: в города не идёт.
    var air: Bool { (h ?? 0) > 5500 }
}

enum Snaps {
    struct Raw { var id: String; var time: Date; var coord: Coord?; var alt: Double?; var video: Bool; var fav: Bool; var screen: Bool }

    /// Ставит каждому снимку город, страну и местное время. Без геометки берём пояс соседнего по времени снимка.
    static func place(_ list: [Raw], cities: Cities, country: (Coord) -> String?, progress: ((Double) -> Void)? = nil) -> [Snap] {
        var cache: [String: (String?, String?, Bool, TimeZone)] = [:]
        var last: (Double, TimeZone)?
        var r: [Snap] = []
        r.reserveCapacity(list.count)
        for (i, x) in list.sorted(by: { $0.time < $1.time }).enumerated() {
            var s = Snap(id: x.id, t: x.time.timeIntervalSince1970, d: "", m: 0, video: x.video, fav: x.fav, screen: x.screen)
            var tz = last.map { abs($0.0 - s.t) < 86400 ? $0.1 : .current } ?? .current
            if let c = x.coord, !(c.lat == 0 && c.lon == 0) {
                s.a = c.lat; s.o = c.lon; s.h = x.alt
                let k = String(format: "%.3f,%.3f", c.lat, c.lon)
                let v: (String?, String?, Bool, TimeZone)
                if let y = cache[k] { v = y } else {
                    let t = cities.at(c)
                    // У границы контур страны неточен, поэтому внутри города верим городу.
                    let code = t.map { !$0.near ? $0.town.code : nil } ?? nil
                    v = (t?.town.id, code ?? country(c) ?? t?.town.code, t?.near ?? false, t?.town.tz ?? .current)
                    cache[k] = v
                }
                s.code = v.1; s.near = v.2; tz = v.3
                // Ближайший город за границей не подписываем: «рядом с Русе» в Румынии сбивает.
                if let id = v.0, v.1 == nil || id.hasPrefix(v.1! + "/") { s.town = id }
                last = (s.t, tz)
            }
            s.d = DayText.text(x.time, tz: tz); s.m = DayText.minute(x.time, tz: tz)
            r.append(s)
            if i % 200 == 0 { progress?(Double(i) / Double(max(1, list.count))) }
        }
        return r
    }

    struct TownStat: Identifiable, Hashable {
        var id: String
        var code: String
        var count = 0
        var days: Set<String> = []
        var covers: [String] = []
        /// Заехал ненадолго: один день и меньше четырёх кадров.
        var passing: Bool { days.count == 1 && count < 4 }
    }

    /// Города с числом снимков, самые снятые первыми.
    static func towns(_ s: [Snap]) -> [TownStat] {
        var r: [String: TownStat] = [:]
        for x in s where !x.air && !x.screen {
            guard let k = x.town, let c = x.code else { continue }
            var t = r[k] ?? TownStat(id: k, code: c)
            t.count += 1; t.days.insert(x.d)
            if x.fav { t.covers.insert(x.id, at: 0) } else if !x.video, t.covers.count < 24 { t.covers.append(x.id) }
            r[k] = t
        }
        return r.values.sorted { ($0.count, $1.id) > ($1.count, $0.id) }
    }

    /// Дом: город, где снимали в наибольшее число разных дней.
    static func home(_ s: [Snap]) -> String? { towns(s).max { ($0.days.count, $1.id) < ($1.days.count, $0.id) }?.id }

    struct Halt: Hashable { var town: String; var days: Int; var count: Int; var passing: Bool }
    struct Outing: Identifiable, Hashable {
        var from: String
        var to: String
        var halts: [Halt]
        var codes: [String]
        var ids: [String]
        var videos: Int
        var covers: [String]
        var id: String { from + (codes.first ?? "") }
        var days: Int { DayText.days(from: from, to: to) + 1 }
        /// «Вена, Будапешт и ещё 2»: сначала города, где пробыл дольше, порядок по маршруту.
        func title(_ name: (String) -> String?) -> String {
            let n = named.compactMap { name($0.town) }
            if n.isEmpty { return codes.map(Atlas.name).joined(separator: ", ") }
            let rest = stays.count - n.count
            return n.joined(separator: ", ") + (rest > 0 ? L(" и ещё \(rest)") : "")
        }
        private var stays: [Halt] { let s = halts.filter { !$0.passing }; return s.isEmpty ? halts : s }
        private var named: [Halt] {
            let top = Set(stays.sorted { ($0.days, $0.count) > ($1.days, $1.count) }.prefix(3).map(\.town))
            return stays.filter { top.contains($0.town) }
        }
        /// Страны городов из названия, в том же порядке. Страна, которую только проехали, сюда не попадает.
        func lands(_ code: (String) -> String?) -> [String] {
            let r = named.compactMap { code($0.town) }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            return r.isEmpty ? codes : r
        }
        /// Страна города, где пробыл дольше всего.
        func main(_ code: (String) -> String?) -> String? { named.max { ($0.days, $0.count) < ($1.days, $1.count) }.flatMap { code($0.town) } ?? codes.first }
    }

    /// Поездки: подряд снятое дальше 60 км от дома. Домашний снимок или долгий перерыв заканчивает поездку.
    static func outings(_ s: [Snap], home: Coord?) -> [Outing] {
        guard let home else { return [] }
        var groups: [[Snap]] = [], open = false
        for x in s.sorted(by: { $0.t < $1.t }) where !x.air && !x.screen {
            guard let c = x.coord else { continue }
            guard Planner.distance(c, home) > 60 else { open = false; continue }
            if open, let last = groups.last?.last {
                let gap = DayText.days(from: last.d, to: x.d)
                if gap <= 4 || (gap <= 10 && last.code == x.code) { groups[groups.count - 1].append(x); continue }
            }
            groups.append([x]); open = true
        }
        return groups.filter { $0.count > 2 }.map { g in
            var order: [String] = [], n: [String: Int] = [:], days: [String: Set<String>] = [:], codes: [String] = []
            for x in g {
                if let c = x.code, !codes.contains(c) { codes.append(c) }
                guard let t = x.town else { continue }
                if n[t] == nil { order.append(t) }
                n[t, default: 0] += 1; days[t, default: []].insert(x.d)
            }
            let halts = order.map { t in Halt(town: t, days: days[t]!.count, count: n[t]!, passing: days[t]!.count == 1 && n[t]! < 4) }
            let still = g.filter { !$0.video }
            return Outing(from: g[0].d, to: g[g.count - 1].d, halts: halts, codes: codes, ids: g.map(\.id), videos: g.count - still.count, covers: (still.filter(\.fav) + still).prefix(24).map(\.id))
        }
    }

    /// Снимки этого дня в прошлые годы. span: сколько дней по обе стороны.
    static func memories(_ s: [Snap], today: String, span: Int) -> [(year: String, list: [Snap])] {
        let (y, m, d) = DayText.parts(today), utc = TimeZone(secondsFromGMT: 0)!
        var want: [String: Int] = [:]
        for k in -span...span {
            let x = DayText.text(DayText.date(String(format: "%04d-%02d-%02d", y, m, d), tz: utc, plus: k), tz: utc)
            want[String(x.suffix(5))] = k
        }
        // 29 февраля вспоминаем и в обычный год.
        if want["02-28"] != nil { want["02-29"] = 0 }
        let r = s.filter { !$0.screen && $0.d < today && Int($0.year) ?? y < y && want[String($0.d.suffix(5))] != nil }
        return Dictionary(grouping: r, by: \.year).sorted { $0.key > $1.key }.map { ($0.key, $0.value) }
    }

    /// Даты, которых не могло быть: раньше 1995 года, из будущего или ровно полночь 1 января.
    static func strange(_ s: [Snap], today: String) -> [Snap] {
        let next = DayText.text(DayText.date(today, tz: TimeZone(secondsFromGMT: 0)!, plus: 2), tz: TimeZone(secondsFromGMT: 0)!)
        return s.filter { $0.d < "1995-01-01" || $0.d > next || ($0.d.hasSuffix("-01-01") && $0.m == 0 && $0.a == nil) }
    }

    /// Открытые клетки карты примерно километр на километр.
    struct Cell: Hashable { var y: Int; var x: Int }
    static func cell(_ c: Coord) -> Cell {
        let y = Int(floor(c.lat * 111.2)), k = max(0.05, cos((Double(y) + 0.5) / 111.2 * .pi / 180))
        return Cell(y: y, x: Int(floor(c.lon * 111.32 * k)))
    }
    /// Вокруг снимка открывается круг в километр: видно ведь не только точку под ногами.
    static func open(_ points: [Coord]) -> Set<Cell> {
        var r = Set<Cell>()
        for p in points { let c = cell(p); for a in -1...1 { for b in -1...1 where abs(a) + abs(b) < 2 { r.insert(Cell(y: c.y + a, x: c.x + b)) } } }
        return r
    }
}
