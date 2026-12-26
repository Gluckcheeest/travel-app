import Foundation

/// Расчёты для инструментов: дальность, азимут, луна, время для звонка.
enum Geo {
    static let k = Double.pi / 180
    /// Начальный азимут по дуге большого круга, градусы от севера.
    static func bearing(_ a: Coord, _ b: Coord) -> Double {
        let d = (b.lon - a.lon) * k
        let y = sin(d) * cos(b.lat * k)
        let x = cos(a.lat * k) * sin(b.lat * k) - sin(a.lat * k) * cos(b.lat * k) * cos(d)
        let r = atan2(y, x) / k
        return r < 0 ? r + 360 : r
    }
    /// Точка на расстоянии km по азимуту.
    static func shift(_ c: Coord, km: Double, bearing b: Double) -> Coord {
        let d = km / 6371, t = b * k, la = c.lat * k
        let s: Double = sin(la) * cos(d) + cos(la) * sin(d) * cos(t)
        let lat = asin(s)
        let lon = c.lon * k + atan2(sin(t) * sin(d) * cos(la), cos(d) - sin(la) * s)
        var o = lon / k
        while o > 180 { o -= 360 }
        while o < -180 { o += 360 }
        return Coord(lat: lat / k, lon: o)
    }
    /// Точки дуги большого круга: так летит самолёт.
    static func arc(_ a: Coord, _ b: Coord, steps: Int = 60) -> [Coord] {
        let km = Planner.distance(a, b), d = km / 6371
        guard d > 0.0001 else { return [a, b] }
        return (0...steps).map { i in
            let f = Double(i) / Double(steps), p = sin((1 - f) * d) / sin(d), q = sin(f * d) / sin(d)
            let x = p * cos(a.lat * k) * cos(a.lon * k) + q * cos(b.lat * k) * cos(b.lon * k)
            let y = p * cos(a.lat * k) * sin(a.lon * k) + q * cos(b.lat * k) * sin(b.lon * k)
            let z = p * sin(a.lat * k) + q * sin(b.lat * k)
            return Coord(lat: atan2(z, (x * x + y * y).squareRoot()) / k, lon: atan2(y, x) / k)
        }
    }
    /// Примерное время полёта, минут: крейсер 830 км/ч и полчаса на взлёт и посадку.
    static func flight(_ km: Double) -> Int { Planner.up5(Int(30 + km / 830 * 60)) }

    struct Moon: Equatable {
        /// 0 новолуние, 0.5 полнолуние.
        var phase: Double
        var light: Double
        var title: String {
            switch phase {
            case ..<0.03, 0.97...: L("Новолуние")
            case ..<0.22: L("Растущий серп")
            case ..<0.28: L("Первая четверть")
            case ..<0.47: L("Растущая луна")
            case ..<0.53: L("Полнолуние")
            case ..<0.72: L("Убывающая луна")
            case ..<0.78: L("Последняя четверть")
            default: L("Убывающий серп")
            }
        }
    }
    private struct Sky { var ra: Double; var dec: Double; var far: Double }
    private static func days(_ t: Date) -> Double { t.timeIntervalSince1970 / 86400 - 0.5 + 2440588 - 2451545 }
    private static let tilt = k * 23.4397
    private static func spot(_ l: Double, _ b: Double, _ far: Double) -> Sky {
        let ra = atan2(sin(l) * cos(tilt) - tan(b) * sin(tilt), cos(l))
        let dec = asin(sin(b) * cos(tilt) + cos(b) * sin(tilt) * sin(l))
        return Sky(ra: ra, dec: dec, far: far)
    }
    private static func sunSky(_ d: Double) -> Sky {
        let m = k * (357.5291 + 0.98560028 * d)
        let c = k * (1.9148 * sin(m) + 0.02 * sin(2 * m) + 0.0003 * sin(3 * m))
        return spot(m + c + k * 102.9372 + .pi, 0, 149_598_000)
    }
    private static func moonSky(_ d: Double) -> Sky {
        let l = k * (218.316 + 13.176396 * d), m = k * (134.963 + 13.064993 * d), f = k * (93.272 + 13.22935 * d)
        return spot(l + k * 6.289 * sin(m), k * 5.128 * sin(f), 385_001 - 20_905 * cos(m))
    }
    static func moon(_ t: Date) -> Moon {
        let d = days(t), s = sunSky(d), m = moonSky(d)
        let cosPhi = sin(s.dec) * sin(m.dec) + cos(s.dec) * cos(m.dec) * cos(s.ra - m.ra)
        let phi = acos(max(-1, min(1, cosPhi)))
        let inc = atan2(s.far * sin(phi), m.far - s.far * cos(phi))
        let a = atan2(cos(s.dec) * sin(s.ra - m.ra), sin(s.dec) * cos(m.dec) - cos(s.dec) * sin(m.dec) * cos(s.ra - m.ra))
        return Moon(phase: 0.5 + 0.5 * inc * (a < 0 ? -1 : 1) / .pi, light: (1 + cos(inc)) / 2)
    }
    /// Азимут от севера и высота над горизонтом, градусы.
    struct Spot: Equatable { var azimuth: Double; var height: Double }
    private static func look(_ s: Sky, _ d: Double, _ c: Coord) -> Spot {
        let side = k * (280.16 + 360.9856235 * d) + c.lon * k - s.ra, la = c.lat * k
        let h = asin(sin(la) * sin(s.dec) + cos(la) * cos(s.dec) * cos(side))
        let a = atan2(sin(side), cos(side) * sin(la) - tan(s.dec) * cos(la))
        var deg = a / k + 180
        while deg >= 360 { deg -= 360 }
        while deg < 0 { deg += 360 }
        return Spot(azimuth: deg, height: h / k)
    }
    static func sun(_ t: Date, _ c: Coord) -> Spot { let d = days(t); return look(sunSky(d), d, c) }
    static func moonSpot(_ t: Date, _ c: Coord) -> Spot { let d = days(t); return look(moonSky(d), d, c) }

    /// Восход и закат луны по местным суткам, минуты. Ищем смену знака высоты каждые 10 минут.
    static func moonTimes(_ day: Date, tz: TimeZone, _ c: Coord) -> (rise: Int?, set: Int?) {
        let start = DayText.calendar(tz).startOfDay(for: day)
        var r: Int?, s: Int?, last = moonSpot(start, c).height + 0.583
        for i in stride(from: 10, through: 1440, by: 10) {
            let h = moonSpot(start.addingTimeInterval(Double(i) * 60), c).height + 0.583
            if last < 0, h >= 0, r == nil { r = i - Int(10 * h / (h - last)) }
            if last >= 0, h < 0, s == nil { s = i - Int(10 * h / (h - last)) }
            last = h
        }
        return (r, s)
    }

    /// Промежутки, когда во всех поясах между from и to часами. Минуты по времени первого пояса.
    static func call(_ zones: [TimeZone], day: Date, from: Int = 9 * 60, to: Int = 22 * 60) -> [ClosedRange<Int>] {
        guard let base = zones.first else { return [] }
        let start = DayText.calendar(base).startOfDay(for: day)
        var r: [ClosedRange<Int>] = [], open: Int?
        for m in stride(from: 0, through: 1440, by: 15) {
            let t = start.addingTimeInterval(Double(m) * 60)
            let ok = m < 1440 && zones.allSatisfy { let x = DayText.minute(t, tz: $0); return x >= from && x < to }
            if ok, open == nil { open = m }
            if !ok, let o = open { r.append(o...m); open = nil }
        }
        return r
    }
    /// «+1 ч», «−4 ч 30 мин», «то же время».
    static func gap(_ a: TimeZone, _ b: TimeZone, at t: Date) -> String {
        let m = (b.secondsFromGMT(for: t) - a.secondsFromGMT(for: t)) / 60
        return m == 0 ? L("то же время") : (m > 0 ? "+" : "−") + Fmt.span(abs(m))
    }
}
