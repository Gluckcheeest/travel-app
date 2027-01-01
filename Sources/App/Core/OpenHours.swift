import Foundation

/// Часы работы на шкале суток. Шкала идёт с 5 утра до 5 утра: так бар до двух ночи остаётся одним отрезком.
struct OpenHours: Equatable {
    var opens: Int, closes: Int
    static let day = 300...1740, usual = OpenHours(opens: 600, closes: 1080), always = OpenHours(opens: 0, closes: 1440)
    static let step = 15, least = 30
    var whole: Bool { closes - opens >= 1440 }

    /// Место минуты на шкале, от 0 до 1.
    static func part(_ m: Int) -> Double { min(1, max(0, Double(m - day.lowerBound) / Double(day.upperBound - day.lowerBound))) }
    static func minute(_ part: Double) -> Int {
        let m = Double(day.lowerBound) + min(1, max(0, part)) * Double(day.upperBound - day.lowerBound)
        return Int((m / Double(step)).rounded()) * step
    }
    /// Палец ближе к началу, а не к концу.
    func nearStart(_ part: Double) -> Bool { abs(part - Self.part(opens)) <= abs(part - Self.part(closes)) }
    mutating func move(start: Bool, to m: Int) {
        if whole { self = OpenHours(opens: Self.day.lowerBound, closes: Self.day.upperBound) }
        if start { opens = min(max(Self.day.lowerBound, m), closes - Self.least) } else { closes = max(min(Self.day.upperBound, m), opens + Self.least) }
    }

    enum Clash: Equatable { case early, late }
    /// Визит не попадает в часы: пришёл до открытия или не успеваешь до закрытия.
    func clash(_ v: ClosedRange<Int>) -> Clash? { whole ? nil : v.lowerBound < opens ? .early : v.upperBound > closes ? .late : nil }
}
