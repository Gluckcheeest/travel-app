import SwiftUI

/// Поездка для фильма и открыток: из плана или из снимков, в одном виде.
struct Tale: Equatable {
    enum Shot: Hashable {
        case media(String), snap(String), art(String)
        /// fast: то, что уже в телефоне. Черновик не ждёт iCloud.
        func image(_ size: Int, fast: Bool = false) async -> UIImage? {
            if fast, case .snap(let id) = self, let i = await Library.quick(id, CGFloat(size)) { return i }
            return switch self {
            case .media(let n): await Media.image(n, size: size)
            case .snap(let id): await Library.picture(id, CGFloat(size))
            case .art(let n): UIImage(named: "art-" + n)
            }
        }
    }
    struct Stop: Equatable { var name: String; var coord: Coord; var shot: Shot? }
    struct Frame: Equatable { var shot: Shot; var title: String }
    struct Day: Equatable {
        var date: String?
        var stops: [Stop]
        /// Дорога к каждой остановке, начиная со второй.
        var roads: [[Coord]] = []
        var frames: [Frame] = []
        /// Новый город в этот день: откуда и куда.
        var hop: Hop?
    }
    struct Hop: Equatable { var from: Coord; var to: Coord; var name: String }
    var key: String
    var title: String
    var from: String?
    var to: String?
    var code: String?
    var center: Coord
    var days: [Day]
    var frames: [Frame] { days.flatMap(\.frames) }
    var dates: String { from.map { a in to.map { a == $0 ? DocDate.text(a) : "\(DocDate.text(a)) – \(DocDate.text($0))" } ?? DocDate.text(a) } ?? "" }
}

extension Store {
    struct TaleName: Identifiable, Equatable {
        var id: String; var title: String; var line: String; var codes: [String]; var from: String
        var flags: String { codes.isEmpty ? "🌍" : codes.prefix(3).map(Atlas.flag).joined() }
    }

    /// Что можно показать: поездки из плана и поездки, найденные в снимках.
    func taleNames() -> [TaleName] {
        let plan = trips.map { TaleName(id: "trip/\($0.id)", title: $0.title, line: $0.undated ? L("Без дат") : RuDate.range($0), codes: $0.lands.compactMap(\.code).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }, from: $0.undated ? "0" : $0.start) }
        let taken = trips.filter { !$0.undated && !$0.isSample }
        let shot = Library.shared.outings.filter { o in !taken.contains { $0.start <= o.to && o.from <= $0.dateText(ofDay: $0.days.count - 1) && o.codes.contains($0.code ?? "") } }
            .map { o in TaleName(id: "photos/\(o.id)", title: o.title { Cities.shared.byKey($0)?.name }, line: o.from == o.to ? DocDate.text(o.from) : "\(DocDate.text(o.from)) – \(DocDate.text(o.to))", codes: o.lands { Cities.shared.byKey($0)?.code }, from: o.from) }
        // Сначала то, что уже было, свежее выше. Будущее в конце.
        let was = (plan + shot).filter { $0.from <= today && $0.from != "0" }.sorted { $0.from > $1.from }
        return was + (plan + shot).filter { x in !was.contains { $0.id == x.id } }.sorted { $0.from < $1.from }
    }

    @MainActor func tale(_ key: String) -> Tale? {
        if key.hasPrefix("trip/"), let t = trips.first(where: { "trip/\($0.id)" == key }) { return tale(t) }
        if key.hasPrefix("photos/"), let o = Library.shared.outings.first(where: { "photos/\($0.id)" == key }) { return tale(o) }
        return nil
    }

    @MainActor private func tale(_ t: Trip) -> Tale {
        let snaps = t.undated || t.isSample ? [] : Library.shared.snaps.filter { x in t.lands.contains { $0.code == x.code } && !x.screen && !x.video && !x.air }
        let byDay = Dictionary(grouping: snaps, by: \.d)
        let days = t.days.indices.map { d -> Tale.Day in
            let items = t.items(d), date = t.undated ? nil : t.dateText(ofDay: d)
            let notes = t.entries.filter { $0.date == t.dateText(ofDay: d) }.sorted { ($0.minute ?? 0) < ($1.minute ?? 0) }
            func shots(_ e: Entry) -> [Tale.Shot] { e.photos.isEmpty ? (e.art.map { [.art($0)] } ?? []) : e.photos.map { .media($0) } }
            var frames = notes.flatMap { e in shots(e).map { Tale.Frame(shot: $0, title: e.title.isEmpty ? e.placeID.flatMap { t.place($0)?.name } ?? "" : e.title) } }
            frames += Self.pick(byDay[date ?? ""] ?? [], 6).map { Tale.Frame(shot: .snap($0.id), title: "") }
            let stops = items.map { i in Tale.Stop(name: i.place.name, coord: i.place.coord, shot: notes.first { $0.placeID == i.place.id }.flatMap { shots($0).first } ?? i.place.photo.map { .media($0) } ?? i.place.art.map { .art($0) }) }
            let roads = items.indices.dropFirst().map { i -> [Coord] in
                let a = items[i - 1].place.coord, b = items[i].place.coord, m = Planner.leg(items[i - 1].place, items[i].place, by: items[i].stop.by).mode
                return Roads.shared.line(a, b, m)?.map { Coord(lat: $0.latitude, lon: $0.longitude) } ?? [a, b]
            }
            return Tale.Day(date: date, stops: stops, roads: Array(roads), frames: frames, hop: t.move(d).map { .init(from: $0.from.coord, to: $0.to.coord, name: $0.to.name) })
        }
        return Tale(key: "trip/\(t.id)", title: t.title, from: t.undated ? nil : t.start, to: t.undated ? nil : t.dateText(ofDay: t.days.count - 1), code: t.code, center: t.center, days: days)
    }

    @MainActor private func tale(_ o: Snaps.Outing) -> Tale {
        let ids = Set(o.ids), list = Library.shared.snaps.filter { ids.contains($0.id) }.sorted { $0.t < $1.t }
        let days = Dictionary(grouping: list, by: \.d).sorted { $0.key < $1.key }.map { d, s -> Tale.Day in
            // Остановка: снимки подряд в пределах километра. Самые снятые шесть, по порядку дня.
            var groups: [[Snap]] = []
            for x in s { guard let c = x.coord else { continue }; if let l = groups.last?.last?.coord, Planner.distance(l, c) < 1 { groups[groups.count - 1].append(x) } else { groups.append([x]) } }
            let top = groups.enumerated().sorted { ($0.element.count, $1.offset) > ($1.element.count, $0.offset) }.prefix(6).sorted { $0.offset < $1.offset }.map(\.element)
            let stops = top.map { g in Tale.Stop(name: g[0].town.flatMap { Cities.shared.byKey($0)?.name } ?? "", coord: g[g.count / 2].coord!, shot: Self.pick(g, 1).first.map { .snap($0.id) }) }
            return Tale.Day(date: d, stops: stops, roads: zip(stops, stops.dropFirst()).map { [$0.coord, $1.coord] }, frames: Self.pick(s, 6).map { Tale.Frame(shot: .snap($0.id), title: $0.town.flatMap { Cities.shared.byKey($0)?.name } ?? "") })
        }
        let c = list.compactMap(\.coord), mid = c.isEmpty ? o.codes.first.flatMap { Atlas.byCode[$0]?.coord } ?? Coord(lat: 0, lon: 0) : c[c.count / 2]
        return Tale(key: "photos/\(o.id)", title: o.title { Cities.shared.byKey($0)?.name }, from: o.from, to: o.to, code: o.main { Cities.shared.byKey($0)?.code }, center: mid, days: days)
    }

    /// Любимые снимки и равномерно остальные, без серий подряд.
    private static func pick(_ s: [Snap], _ n: Int) -> [Snap] {
        let l = s.filter { !$0.video && !$0.screen }, fav = l.filter(\.fav).prefix(n), rest = l.filter { !$0.fav }, k = n - fav.count
        let step = max(1, rest.count / max(1, k))
        return (Array(fav) + (k > 0 ? stride(from: 0, to: rest.count, by: step).prefix(k).map { rest[$0] } : [])).sorted { $0.t < $1.t }
    }
}
