import Foundation

/// Раскладывает набор мест по дням: соседние вместе, время с учётом дороги.
enum TripBuilder {
    static let perDay = 6
    static func usual(_ n: Int) -> Int { max(1, min(60, (n + 4) / 5)) }
    static func least(_ n: Int) -> Int { max(1, min(60, (n + perDay - 1) / perDay)) }

    static func split(_ places: [Place], days k: Int) -> [[Place]] {
        var rest = places.filter { $0.kind != .stay && $0.kind != .move }
        guard !rest.isEmpty, k > 0 else { return Array(repeating: [], count: max(0, k)) }
        // Идём от самого западного места каждый раз к ближайшему.
        var path = [rest.remove(at: rest.indices.min { rest[$0].coord.lon < rest[$1].coord.lon }!)]
        while !rest.isEmpty {
            let a = path[path.count - 1].coord
            path.append(rest.remove(at: rest.indices.min { Planner.distance(a, rest[$0].coord) < Planner.distance(a, rest[$1].coord) }!))
        }
        let base = path.count / k, extra = path.count % k
        var r: [[Place]] = [], at = 0
        for d in 0..<k { let n = base + (d < extra ? 1 : 0); r.append(Array(path[at..<at + n])); at += n }
        return r
    }

    static func day(_ places: [Place]) -> TripDay {
        var day = TripDay(), at = 570, last: Place?
        // Много мест: на каждое чуть меньше времени, чтобы день закончился вечером.
        let need = places.reduce(0) { $0 + $1.kind.usualStay }, k = need > 480 ? 480 / Double(need) : 1
        for p in places {
            if let last { at = Planner.up5(at + Planner.leg(last, p).minutes) }
            if let o = p.opens { at = max(at, o) }
            let m = max(20, Int(Double(p.kind.usualStay) * k) / 5 * 5)
            day.stops.append(Stop(placeID: p.id, start: at, duration: m))
            at += m; last = p
        }
        return day
    }

    static func center(_ p: [Place]) -> Coord {
        guard !p.isEmpty else { return Coord(lat: 0, lon: 0) }
        // Медиана: одно далёкое место не утащит карту в океан.
        return Coord(lat: p.map(\.coord.lat).sorted()[p.count / 2], lon: p.map(\.coord.lon).sorted()[p.count / 2])
    }
}

extension Trip {
    /// Поездка, у которой известно только число дней. Внутри даты считаются от условного дня.
    static let someday = "2099-01-01"
    var undated: Bool { start == Trip.someday }
}

/// Хроника: всё, где был, одним списком.
struct Journey: Identifiable, Hashable {
    enum Kind: Hashable { case trip(UUID), visit(UUID), photos(UUID) }
    var kind: Kind
    var name: String
    var code: String?
    var from: String
    var to: String
    var coord: Coord?
    /// Номер страны внутри одной поездки.
    var part = 0
    struct Key: Hashable { var kind: Kind; var part: Int }
    var id: Key { Key(kind: kind, part: part) }

    static func all(_ trips: [Trip], _ w: World, today: String, center: (String) -> Coord?) -> [Journey] {
        var j: [Journey] = trips.filter { !$0.isSample && $0.start <= today }.flatMap { t in
            // У поездки через несколько стран каждая считается отдельно: дни, визы и штампы у них свои.
            t.lands.enumerated().filter { $0.element.from <= today }.map { i, l in Journey(kind: .trip(t.id), name: t.title, code: l.code, from: l.from, to: min(today, l.to), coord: l.coord, part: i) }
        }
        // Одна поездка могла попасть и из фото, и вручную: пересечение по датам в той же стране считаем один раз.
        func add(_ x: Journey) { if !j.contains(where: { $0.code == x.code && $0.from <= x.to && x.from <= $0.to }) { j.append(x) } }
        for v in w.visits { add(Journey(kind: .visit(v.id), name: v.title.isEmpty ? Atlas.name(v.code) : v.title, code: v.code, from: v.from, to: v.to, coord: center(v.code))) }
        for p in w.past { add(Journey(kind: .photos(p.id), name: Atlas.name(p.code), code: p.code, from: p.from, to: p.to, coord: center(p.code))) }
        return j
    }
}
