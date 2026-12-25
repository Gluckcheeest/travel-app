import Foundation

/// Прогноз на один день поездки.
struct Sky: Codable, Equatable {
    /// ГГГГ-ММ-ДД в поясе поездки.
    var date: String
    var icon: String
    var text: String
    var low: Int
    var high: Int
    /// Вероятность осадков, проценты.
    var rain: Int

    var range: String { low == high ? Sky.deg(high) : "\(Sky.deg(low))…\(Sky.deg(high))" }
    static func deg(_ c: Int) -> String { let v = Units.fahrenheit ? Int((Double(c) * 1.8 + 32).rounded()) : c; return (v < 0 ? "−\(-v)" : "\(v)") + "°" }

    /// Подсказка, если дождь вероятен, а впереди места под открытым небом.
    func tip(_ items: [Item], after minute: Int = 0) -> String? {
        guard rain >= 50 else { return nil }
        let open = items.filter { ($0.place.kind == .nature || $0.place.kind == .view) && $0.stop.end > minute }.map(\.place.name)
        return open.isEmpty ? nil : L("Возможен дождь, а в плане под открытым небом: \(open.joined(separator: ", "))")
    }
}

enum SkyRange: Equatable {
    case past, ready, tooEarly(Int)
    static let horizon = 10
    /// Apple даёт прогноз на 10 дней, считая сегодня.
    static func of(_ date: String, today: String) -> SkyRange {
        let d = DayText.days(from: today, to: date)
        return d < 0 ? .past : d < horizon ? .ready : .tooEarly(d - horizon + 1)
    }
}
