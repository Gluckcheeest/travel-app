import Foundation

/// Линия маршрута: где ты на ней, сколько осталось и куда поворачивать.
struct Track {
    let points: [Coord]
    /// Метры от начала до каждой точки.
    let marks: [Double]
    var length: Double { marks.last ?? 0 }

    init(_ p: [Coord]) {
        points = p
        var m: [Double] = [], s = 0.0
        for i in p.indices { if i > 0 { s += Planner.distance(p[i - 1], p[i]) * 1000 }; m.append(s) }
        marks = m
    }

    static func bearing(_ a: Coord, _ b: Coord) -> Double {
        let r = Double.pi / 180, d = (b.lon - a.lon) * r
        let y = sin(d) * cos(b.lat * r), x = cos(a.lat * r) * sin(b.lat * r) - sin(a.lat * r) * cos(b.lat * r) * cos(d)
        return (atan2(y, x) / r + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Точка на линии и направление в ней.
    func at(_ meters: Double) -> (coord: Coord, bearing: Double) {
        guard points.count > 1 else { return (points.first ?? Coord(lat: 0, lon: 0), 0) }
        let m = min(length, max(0, meters))
        let i = min(points.count - 1, max(1, marks.firstIndex { $0 >= m } ?? points.count - 1))
        let a = points[i - 1], b = points[i], l = marks[i] - marks[i - 1], k = l > 0 ? (m - marks[i - 1]) / l : 0
        return (Coord(lat: a.lat + (b.lat - a.lat) * k, lon: a.lon + (b.lon - a.lon) * k), Self.bearing(a, b))
    }

    /// Ближайшая точка линии. Сначала смотрим рядом с прошлым местом, чтобы не перескочить на соседнюю петлю.
    func snap(_ c: Coord, last: Double? = nil) -> (at: Double, off: Double) {
        func best(_ ok: (Int) -> Bool) -> (at: Double, off: Double)? {
            var r: (at: Double, off: Double)?
            let ky = 111_320.0, kx = 111_320.0 * cos(c.lat * .pi / 180)
            for i in points.indices.dropFirst() where ok(i) {
                let ax = (points[i - 1].lon - c.lon) * kx, ay = (points[i - 1].lat - c.lat) * ky
                let dx = (points[i].lon - points[i - 1].lon) * kx, dy = (points[i].lat - points[i - 1].lat) * ky
                let q = dx * dx + dy * dy, k = q > 0 ? min(1, max(0, -(ax * dx + ay * dy) / q)) : 0
                let off = hypot(ax + dx * k, ay + dy * k)
                if off < r?.off ?? .infinity { r = (marks[i - 1] + (marks[i] - marks[i - 1]) * k, off) }
            }
            return r
        }
        if let last, let near = best({ marks[$0] >= last - 60 && marks[$0 - 1] <= last + 400 }), near.off < 40 { return near }
        return best { _ in true } ?? (0, .infinity)
    }

    /// Линия до точки и после неё.
    func split(_ meters: Double) -> (done: [Coord], left: [Coord]) {
        guard points.count > 1 else { return ([], points) }
        let c = at(meters).coord, i = marks.firstIndex { $0 > meters } ?? points.count
        return (Array(points[..<i]) + [c], [c] + points[i...])
    }

    /// Поворот в точке линии: сравниваем направление до и после.
    func turn(_ meters: Double) -> Turn {
        let a = at(max(0, meters - 12)).coord, m = at(meters).coord, b = at(min(length, meters + 12)).coord
        guard meters > 1, meters < length - 1 else { return .ahead }
        return Turn(angle: Self.bearing(m, b) - Self.bearing(a, m))
    }
}

enum Turn: Equatable {
    case ahead, slightLeft, left, sharpLeft, slightRight, right, sharpRight, back, arrive
    init(angle: Double) {
        let a = (angle + 540).truncatingRemainder(dividingBy: 360) - 180
        self = switch a {
        case ..<(-155): .back
        case ..<(-115): .sharpLeft
        case ..<(-50): .left
        case ..<(-22): .slightLeft
        case ...22: .ahead
        case ...50: .slightRight
        case ...115: .right
        case ...155: .sharpRight
        default: .back
        }
    }
    var icon: String {
        switch self {
        case .ahead: "arrow.up"
        case .slightLeft: "arrow.up.left"
        case .left, .sharpLeft: "arrow.turn.up.left"
        case .slightRight: "arrow.up.right"
        case .right, .sharpRight: "arrow.turn.up.right"
        case .back: "arrow.uturn.down"
        case .arrive: "flag.checkered"
        }
    }
}
