import Foundation

/// Запросы к открытой карте мира. Отвечает не всегда быстро, поэтому ответ помним, а ждём недолго.
@MainActor
final class OpenPlaces {
    static let shared = OpenPlaces()
    private var kept: [String: [Place]] = [:]
    private var mine = Set<UUID>()
    /// Есть ли в списке места отсюда: тогда внизу подпись авторов карты.
    func used(_ l: [Place]) -> Bool { l.contains { mine.contains($0.id) } }

    static func around(_ t: LocalWord.Topic, near c: Coord, km: Double) async -> [Place] { await shared.load(t, c, km) }
    private func load(_ t: LocalWord.Topic, _ c: Coord, _ km: Double) async -> [Place] {
        let k = String(format: "%@|%.2f|%.2f|%.0f", t.id, c.lat, c.lon, km)
        if let l = kept[k] { return l }
        guard let q = OpenMap.query(t.id, near: c, km: km) else { return [] }
        // Два сервера одной карты: первый бывает занят.
        for host in ["overpass-api.de", "overpass.kumi.systems"] where !Task.isCancelled {
            guard let u = URL(string: "https://\(host)/api/interpreter") else { continue }
            var r = URLRequest(url: u, timeoutInterval: 9); r.httpMethod = "POST"
            r.setValue(PhotoStore.agent, forHTTPHeaderField: "User-Agent"); r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            r.httpBody = ("data=" + (q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")).data(using: .utf8)
            guard let (d, a) = try? await URLSession.shared.data(for: r), (a as? HTTPURLResponse)?.statusCode == 200 else { continue }
            let l = Array(OpenMap.parse(d, kind: t.kind, title: LocalWord.upper(t.words.first { Lang.en == $0.unicodeScalars.allSatisfy(\.isASCII) } ?? t.words[0]), lang: Lang.en ? "en" : "ru", near: c).prefix(40))
            kept[k] = l; mine.formUnion(l.map(\.id))
            return l
        }
        return []
    }
    /// По имени, с опечатками и в любой стране.
    static func named(_ q: String, near c: Coord) async throws -> [Place] {
        var u = URLComponents(string: "https://photon.komoot.io/api/")!
        u.queryItems = [URLQueryItem(name: "q", value: q), URLQueryItem(name: "lat", value: String(format: "%.3f", c.lat)), URLQueryItem(name: "lon", value: String(format: "%.3f", c.lon)), URLQueryItem(name: "limit", value: "12")]
        var r = URLRequest(url: u.url!, timeoutInterval: 9); r.setValue(PhotoStore.agent, forHTTPHeaderField: "User-Agent")
        let (d, a) = try await URLSession.shared.data(for: r)
        guard (a as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let l = OpenMap.names(d)
        shared.mine.formUnion(l.map(\.id))
        return l
    }
}
