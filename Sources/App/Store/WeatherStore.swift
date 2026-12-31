import CoreLocation
import Foundation
import Observation
import WeatherKit

@Observable
final class WeatherStore {
    struct Saved: Codable { var time: Date; var days: [String: Sky]; var met: Bool? }
    private(set) var trips: [String: Saved] = [:]
    private(set) var failed = false
    private(set) var loading = false
    private(set) var mark: URL?
    private(set) var legal = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!
    @ObservationIgnored private var tried: [String: Date] = [:]
    @ObservationIgnored private let demo: Bool
    private static var file: URL { URL.cachesDirectory.appending(path: "weather.json") }

    init(demo: Bool = false) {
        self.demo = demo
        guard !demo, let d = try? Data(contentsOf: Self.file), let s = try? JSONDecoder().decode([String: Saved].self, from: d) else { return }
        // Прогноз старше суток не показываем: лучше ничего, чем неверное.
        trips = s.filter { Date().timeIntervalSince($0.value.time) < 86400 }
    }

    /// Погода берётся в городе этого дня. Смена города или пояса даёт новый прогноз.
    private struct Spot: Hashable { var lat: Double; var lon: Double; var tz: String
        var key: String { String(format: "%.2f,%.2f,", lat, lon) + tz }
        var zone: TimeZone { TimeZone(identifier: tz) ?? .current }
    }
    private func spot(_ t: Trip, _ d: Int) -> Spot { let c = t.center(d); return Spot(lat: c.lat, lon: c.lon, tz: t.zone(d).identifier) }

    /// Прогноз пришёл от запасного источника: подпись под карточкой другая.
    func met(_ t: Trip, day: Int) -> Bool { trips[spot(t, day).key]?.met == true }

    func sky(_ t: Trip, day: Int) -> Sky? {
        guard t.days.indices.contains(day) else { return nil }
        return trips[spot(t, day).key]?.days[t.dateText(ofDay: day)]
    }

    @MainActor
    func load(_ t: Trip, now: Date, force: Bool = false) async {
        guard !demo, !loading else { return }
        let today = DayText.text(now, tz: t.timeZone)
        var spots: [Spot] = []
        for d in t.days.indices where SkyRange.of(t.dateText(ofDay: d), today: today) == .ready { let s = spot(t, d); if !spots.contains(s) { spots.append(s) } }
        guard !spots.isEmpty else { return }
        loading = true
        defer { loading = false }
        var bad = false, asked = false
        for s in spots.prefix(12) {
            if !force {
                if let x = trips[s.key], now.timeIntervalSince(x.time) < 3 * 3600 { continue }
                if let x = tried[s.key], now.timeIntervalSince(x) < 120 { continue }
            }
            tried[s.key] = now; asked = true
            if await !fetch(s, now: now) { bad = true }
        }
        if asked { failed = bad }
    }
    @MainActor private func fetch(_ s: Spot, now: Date) async -> Bool {
        do {
            let list = try await WeatherService.shared.weather(for: CLLocation(latitude: s.lat, longitude: s.lon), including: .daily)
            var days: [String: Sky] = [:]
            for d in list {
                let x = Sky(date: DayText.text(d.date, tz: s.zone), icon: d.symbolName, text: d.condition.description,
                            low: Self.celsius(d.lowTemperature), high: Self.celsius(d.highTemperature), rain: Int((d.precipitationChance * 100).rounded()))
                days[x.date] = x
            }
            trips[s.key] = Saved(time: now, days: days)
            if mark == nil, let a = try? await WeatherService.shared.attribution { mark = Prefs.shared.dark ? a.combinedMarkDarkURL : a.combinedMarkLightURL; legal = a.legalPageURL }
        } catch {
            // WeatherKit бывает не готов месяцами: сбой ключа, регион, лимит. Поездка без прогноза остаться не должна.
            let days = (try? await Self.fallback(s)) ?? []
            guard !days.isEmpty else { return false }
            trips[s.key] = Saved(time: now, days: Dictionary(days.map { ($0.date, $0) }) { a, _ in a }, met: true)
        }
        if let d = try? JSONEncoder().encode(trips) { try? d.write(to: Self.file, options: .atomic) }
        return true
    }

    private static func fallback(_ s: Spot) async throws -> [Sky] {
        let u = URL(string: String(format: "https://api.met.no/weatherapi/locationforecast/2.0/complete?lat=%.2f&lon=%.2f", locale: Locale(identifier: "en_US_POSIX"), s.lat, s.lon))!
        var r = URLRequest(url: u, timeoutInterval: 20)
        r.setValue("Daleko/1.0 (https://github.com/Gluckcheeest/travel-app)", forHTTPHeaderField: "User-Agent")
        let (d, a) = try await URLSession.shared.data(for: r)
        guard (a as? HTTPURLResponse)?.statusCode == 200 || (a as? HTTPURLResponse)?.statusCode == 203 else { throw URLError(.badServerResponse) }
        return MetFeed.days(d, tz: s.zone)
    }

    private static func celsius(_ m: Measurement<UnitTemperature>) -> Int { Int(m.converted(to: .celsius).value.rounded()) }

    #if DEBUG
    func openDemo(_ t: Trip) {
        let s = [("sun.max", L("Ясно"), 7, 15, 0), ("cloud.rain", L("Дождь"), 8, 13, 70), ("cloud.sun", L("Переменная облачность"), 6, 14, 10), ("sun.max", L("Ясно"), 5, 16, 0)]
        for (i, x) in s.enumerated() where i < t.days.count {
            let k = spot(t, i).key; var days = trips[k]?.days ?? [:]
            days[t.dateText(ofDay: i)] = Sky(date: t.dateText(ofDay: i), icon: x.0, text: x.1, low: x.2, high: x.3, rain: x.4)
            trips[k] = Saved(time: Date(), days: days)
        }
    }
    #endif
}
