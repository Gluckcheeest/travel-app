import Foundation

/// Итоги всех поездок. Расстояние считаем по прямой от дома и обратно.
struct Stats: Equatable {
    struct Best: Equatable { var name: String; var value: Double }
    var countries = 0
    var continents = 0
    var trips = 0
    var days = 0
    var km: Double?
    var furthest: Best?
    var longest: Best?

    private struct Journey { var name: String; var code: String?; var from: String; var to: String; var coord: Coord? }

    static func make(_ trips: [Trip], _ w: World, today: String, center: (String) -> Coord?, continent: (String) -> String?) -> Stats {
        var j: [Journey] = trips.filter { !$0.isSample && $0.start <= today }.map { t in
            Journey(name: t.title, code: t.code, from: t.start, to: min(today, t.dateText(ofDay: t.days.count - 1)), coord: t.center)
        }
        // Одна поездка могла попасть и из фото, и вручную: пересечение по датам в той же стране считаем один раз.
        func add(_ x: Journey) { if !j.contains(where: { $0.code == x.code && $0.from <= x.to && x.from <= $0.to }) { j.append(x) } }
        for v in w.visits { add(Journey(name: v.title.isEmpty ? Atlas.name(v.code) : v.title, code: v.code, from: v.from, to: v.to, coord: center(v.code))) }
        for p in w.past { add(Journey(name: Atlas.name(p.code), code: p.code, from: p.from, to: p.to, coord: center(p.code))) }
        var r = Stats()
        let been = w.all(trips, today: today).filter { $0.value == .been }.keys
        r.countries = been.filter { Atlas.un.contains($0) }.count
        r.continents = Set(been.compactMap(continent)).count
        r.trips = j.count
        let utc = TimeZone(secondsFromGMT: 0)!
        var days = Set<String>()
        for x in j where x.code == nil || x.code != w.home?.code {
            for d in 0...max(0, min(1000, DayText.days(from: x.from, to: x.to))) { days.insert(DayText.text(DayText.date(x.from, tz: utc, plus: d), tz: utc)) }
        }
        r.days = days.count
        r.longest = j.map { Best(name: $0.name, value: Double(DayText.days(from: $0.from, to: $0.to) + 1)) }.max { $0.value < $1.value }
        if let h = w.home {
            let far = j.compactMap { x in x.coord.map { Best(name: x.name, value: Planner.distance(h.coord, $0)) } }
            r.km = far.reduce(0) { $0 + $1.value * 2 }
            r.furthest = far.max { $0.value < $1.value }
        }
        return r
    }
}
