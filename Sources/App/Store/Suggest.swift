import Foundation

/// Добирает места по интересам: сначала готовый маршрут и известное рядом, потом поиск на языке страны.
@MainActor
enum Suggest {
    static func fill(_ c: Coord, tastes: [Interest], need: Int, have: [Place], found: (Place) -> Void) async -> [Place] {
        guard need > 0 else { return [] }
        let tastes = tastes.isEmpty ? [.popular] : tastes, quota = max(3, need / tastes.count + 1)
        let known = (CityGuide.all.first { Planner.distance($0.coord, c) < 30 }.map { g in g.days.flatMap { $0 }.map(g.place) } ?? [])
            + Heritage.near(c, km: 45).prefix(12).map { $0.1.place($0.0) }
        var pools: [[Place]] = [], used = have, r: [Place] = []
        func fresh(_ p: Place) -> Bool { !used.contains { Shelf.same($0, p) || Planner.distance($0.coord, p.coord) < 0.05 } && Planner.distance(p.coord, c) < 45 && p.kind != .stay && p.kind != .move }
        for t in tastes {
            var l = known.filter { t.kinds.contains($0.kind) && fresh($0) }
            let words = t.word.map { [$0] } ?? ["смотровая площадка", "храм", "музей"]
            for w in words where l.count < quota { l += ((try? await PlaceSearch.smart(w, near: c) { _ in }) ?? []).prefix(quota).filter(fresh) }
            pools.append(l)
            if let p = l.first(where: fresh) { found(p) }
        }
        // По одному из каждого интереса по кругу, чтобы ни один не забрал всё место.
        var i = 0
        while r.count < need, pools.contains(where: { !$0.isEmpty }) {
            let k = i % pools.count; i += 1
            guard !pools[k].isEmpty else { continue }
            let p = pools[k].removeFirst()
            if fresh(p) { r.append(p); used.append(p); found(p) }
        }
        return r
    }
}
