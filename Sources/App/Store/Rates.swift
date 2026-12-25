import Foundation

/// Курсы раз в день с open.er-api.com. Последние остаются в телефоне и работают без интернета.
enum Rates {
    struct Table: Codable { var time: Date; var rates: [String: Double] }
    private struct Reply: Decodable { var result: String; var rates: [String: Double]?; var time_last_update_unix: Double? }

    static var saved: Table? {
        UserDefaults.standard.data(forKey: "rates").flatMap { try? JSONDecoder().decode(Table.self, from: $0) }
    }

    static func refresh() async {
        if let t = saved, Date().timeIntervalSince(t.time) < 26 * 3600 { return }
        guard let (d, _) = try? await URLSession.shared.data(from: URL(string: "https://open.er-api.com/v6/latest/EUR")!),
              let r = try? JSONDecoder().decode(Reply.self, from: d), r.result == "success", let list = r.rates else { return }
        let t = Table(time: Date(timeIntervalSince1970: r.time_last_update_unix ?? Date().timeIntervalSince1970), rates: list)
        if let x = try? JSONEncoder().encode(t) { UserDefaults.standard.set(x, forKey: "rates") }
    }

    /// Сколько `to` стоит единица `from`.
    static func rate(_ from: String, _ to: String) -> Double? {
        if from == to { return 1 }
        guard let r = saved?.rates, let a = r[from], let b = r[to], a > 0 else { return nil }
        return b / a
    }
}
