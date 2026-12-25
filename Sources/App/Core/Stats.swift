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

    static func make(_ trips: [Trip], _ w: World, today: String, center: (String) -> Coord?, continent: (String) -> String?) -> Stats {
        let j = Journey.all(trips, w, today: today, center: center)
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
