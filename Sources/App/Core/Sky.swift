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
    /// Осадки за день в миллиметрах, когда вероятности в прогнозе нет.
    var mm: Double? = nil

    var wet: Bool { rain >= 50 || (mm ?? 0) >= 1 }
    /// «70%» или «3 мм». nil: сухо.
    var drops: String? {
        if let mm { return mm >= 0.5 ? L("\(Int(mm.rounded(.up))) мм") : nil }
        return rain >= 10 ? "\(rain)%" : nil
    }
    var range: String { low == high ? Sky.deg(high) : "\(Sky.deg(low))…\(Sky.deg(high))" }
    static func deg(_ c: Int) -> String { let v = Units.fahrenheit ? Int((Double(c) * 1.8 + 32).rounded()) : c; return (v < 0 ? "−\(-v)" : "\(v)") + "°" }

    /// Подсказка, если дождь вероятен, а впереди места под открытым небом.
    func tip(_ items: [Item], after minute: Int = 0) -> String? {
        guard wet else { return nil }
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

/// Прогноз Норвежского метеоинститута: запасной источник, когда WeatherKit молчит.
enum MetFeed {
    private struct Root: Decodable { var properties: Props }
    private struct Props: Decodable { var timeseries: [Step] }
    private struct Step: Decodable { var time: String; var data: Body }
    private struct Body: Decodable { var instant: Instant; var next_1_hours: Ahead?; var next_6_hours: Ahead? }
    private struct Instant: Decodable { var details: [String: Double] }
    private struct Ahead: Decodable { var summary: Sum?; var details: [String: Double]? }
    private struct Sum: Decodable { var symbol_code: String }

    static func days(_ d: Data, tz: TimeZone) -> [Sky] {
        guard let r = try? JSONDecoder().decode(Root.self, from: d) else { return [] }
        let f = ISO8601DateFormatter()
        let list = r.properties.timeseries.compactMap { s in f.date(from: s.time).map { ($0, s.data) } }
        var low: [String: Double] = [:], high: [String: Double] = [:], mm: [String: Double] = [:], hours: [String: Double] = [:]
        var icon: [String: (Int, String)] = [:]
        for (i, x) in list.enumerated() {
            let next = i + 1 < list.count ? list[i + 1].0.timeIntervalSince(x.0) / 3600 : 6
            let short = next < 1.5, ahead = short ? x.1.next_1_hours ?? x.1.next_6_hours : x.1.next_6_hours
            // Шесть часов относим к дню, на который приходится их середина.
            let mid = x.0.addingTimeInterval(min(next, 6) * 1800), k = DayText.text(mid, tz: tz)
            var t = [Double](); if let v = x.1.instant.details["air_temperature"], DayText.text(x.0, tz: tz) == k { t.append(v) }
            if !short, let a = ahead?.details { t += [a["air_temperature_min"], a["air_temperature_max"]].compactMap { $0 } }
            guard let a = t.min(), let b = t.max() else { continue }
            low[k] = min(low[k] ?? a, a); high[k] = max(high[k] ?? b, b); hours[k, default: 0] += min(next, 6)
            if ahead != nil, short == (x.1.next_1_hours != nil) { mm[k, default: 0] += ahead?.details?["precipitation_amount"] ?? 0 }
            if let c = (x.1.next_6_hours ?? ahead)?.summary?.symbol_code {
                let far = abs(DayText.minute(x.0, tz: tz) - 660)
                if far < icon[k]?.0 ?? 9999 { icon[k] = (far, c) }
            }
        }
        let first = low.keys.min()
        return low.keys.sorted().compactMap { k in
            // Последний день приходит обрывком: по двум ночным часам день не судят.
            guard let a = low[k], let b = high[k], let c = icon[k]?.1, k == first || (hours[k] ?? 0) >= 12 else { return nil }
            let l = look(c)
            return Sky(date: k, icon: l.0, text: l.1, low: Int(a.rounded()), high: Int(b.rounded()), rain: 0, mm: mm[k] ?? 0)
        }
    }

    static func look(_ code: String) -> (String, String) {
        let c = code.split(separator: "_").first.map(String.init) ?? code
        if c.contains("thunder") { return ("cloud.bolt.rain", L("Гроза")) }
        if c.contains("sleet") { return ("cloud.sleet", L("Мокрый снег")) }
        if c.contains("snow") { return ("cloud.snow", L("Снег")) }
        if c.hasPrefix("heavyrain") { return ("cloud.heavyrain", L("Сильный дождь")) }
        if c.hasPrefix("lightrain") { return ("cloud.drizzle", L("Небольшой дождь")) }
        if c.hasPrefix("rainshowers") { return ("cloud.sun.rain", L("Ливни")) }
        if c.contains("rain") { return ("cloud.rain", L("Дождь")) }
        switch c {
        case "clearsky": return ("sun.max", L("Ясно"))
        case "fair": return ("sun.max", L("Почти ясно"))
        case "partlycloudy": return ("cloud.sun", L("Переменная облачность"))
        case "fog": return ("cloud.fog", L("Туман"))
        default: return ("cloud", L("Облачно"))
        }
    }
}
