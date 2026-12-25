import Foundation

struct Leg: Equatable {
    enum Mode { case walk, transit, ride }
    var minutes: Int
    var km: Double
    var mode: Mode
    var text: String {
        switch mode {
        case .walk: "\(Fmt.span(minutes)) пешком"
        case .transit: "\(Fmt.span(minutes)) на транспорте"
        case .ride: "\(Fmt.span(minutes)) в дороге"
        }
    }
}

enum Conflict: Equatable {
    case opensLater(Int), closesEarlier(Int), noTime(Int)
    var text: String {
        switch self {
        case .opensLater(let m): "Откроется в \(Fmt.time(m))"
        case .closesEarlier(let m): "Закроется в \(Fmt.time(m))"
        case .noTime(let m): "Не успеть: дорога \(Fmt.span(m))"
        }
    }
}

enum Planner {
    static let shortest = 15

    static func distance(_ a: Coord, _ b: Coord) -> Double {
        let r = Double.pi / 180
        let h = pow(sin((b.lat - a.lat) * r / 2), 2) + cos(a.lat * r) * cos(b.lat * r) * pow(sin((b.lon - a.lon) * r / 2), 2)
        return 12742 * asin(min(1, sqrt(h)))
    }

    /// Оценка дороги без интернета: прямая × 1,3 и средняя скорость. Точное время даёт кнопка «Маршрут».
    static func leg(_ a: Place, _ b: Place) -> Leg {
        let km = distance(a.coord, b.coord) * 1.3
        if km < 0.03 { return Leg(minutes: 0, km: km, mode: .walk) }
        if km < 1.7 { return Leg(minutes: max(2, Int((km * 13).rounded())), km: km, mode: .walk) }
        if km <= 25 { return Leg(minutes: Int((9 + km * 3.2).rounded()), km: km, mode: .transit) }
        return Leg(minutes: Int((25 + km * 0.9).rounded()), km: km, mode: .ride)
    }

    static func conflict(_ items: [Item], _ i: Int) -> Conflict? {
        let e = items[i]
        if let o = e.place.opens, e.stop.start < o { return .opensLater(o) }
        if let c = e.place.closes, e.stop.end > c { return .closesEarlier(c) }
        if i > 0 {
            let l = leg(items[i - 1].place, e.place)
            if items[i - 1].stop.end + l.minutes > e.stop.start + 4 { return .noTime(l.minutes) }
        }
        return nil
    }

    static func hasConflicts(_ items: [Item]) -> Bool { items.indices.contains { conflict(items, $0) != nil } }

    static func up5(_ m: Int) -> Int { (m + 4) / 5 * 5 }

    /// Двигает открытые места от `from`, закреплённые стоят. Перед закреплённым сокращает визит, если иначе не успеть.
    static func settle(_ items: [Item], from: Int) -> [Item] {
        var r = items
        guard from < r.count else { return r }
        for i in max(0, from)..<r.count {
            if !r[i].stop.locked {
                var t = r[i].stop.start
                if i > 0 { t = max(t, up5(r[i - 1].stop.end + leg(r[i - 1].place, r[i].place).minutes)) }
                if let o = r[i].place.opens { t = max(t, o) }
                r[i].stop.start = t
            } else if i > from, !r[i - 1].stop.locked {
                let room = r[i].stop.start - leg(r[i - 1].place, r[i].place).minutes - r[i - 1].stop.start
                if room < r[i - 1].stop.duration { r[i - 1].stop.duration = max(shortest, room / 5 * 5) }
            }
        }
        return r
    }

    enum LateResult: Equatable { case moved([Item]), lockedNext(String), nothing }

    /// «Опаздываю»: ближайшее открытое место сдвигается, остальные только если иначе не успеть.
    static func late(_ items: [Item], now: Int, by: Int) -> LateResult {
        guard let i = items.firstIndex(where: { $0.stop.start > now }) else { return .nothing }
        if items[i].stop.locked { return .lockedNext(items[i].place.name) }
        var r = items
        r[i].stop.start += by
        return .moved(settle(r, from: i))
    }

    /// Первое окно, куда место помещается вместе с дорогой с обеих сторон.
    static func slot(_ items: [Item], for p: Place, duration: Int, after: Int = 540, until: Int = 1380) -> Int? {
        let latest = min(until, p.closes ?? until)
        for i in 0...items.count {
            var t = max(after, p.opens ?? 0)
            if i > 0 { t = max(t, items[i - 1].stop.end + leg(items[i - 1].place, p).minutes) }
            t = up5(t)
            var limit = latest
            if i < items.count { limit = min(limit, items[i].stop.start - leg(p, items[i].place).minutes) }
            if t + duration <= limit { return t }
        }
        return nil
    }

    static func totalKm(_ items: [Item]) -> Double {
        guard items.count > 1 else { return 0 }
        return (1..<items.count).reduce(0) { $0 + leg(items[$1 - 1].place, items[$1].place).km }
    }
}

/// Что происходит в эту минуту дня.
struct Moment {
    var current: Item?
    var next: Item?
    var leg: Leg?
    /// Минут до выхода. Отрицательное значит «уже пора».
    var leaveIn: Int?

    init(_ items: [Item], minute: Int) {
        let i = items.firstIndex { $0.stop.start > minute }
        next = i.map { items[$0] }
        let prev = i.map { $0 > 0 ? items[$0 - 1] : nil } ?? items.last
        if let prev, minute < prev.stop.end { current = prev }
        if let next, let prev {
            let l = Planner.leg(prev.place, next.place)
            leg = l
            leaveIn = next.stop.start - l.minutes - minute
        } else if let next {
            leaveIn = next.stop.start - minute
        }
    }
}
