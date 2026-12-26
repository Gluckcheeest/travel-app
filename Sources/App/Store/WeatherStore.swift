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

    /// Смена города или пояса поездки должна дать новый прогноз.
    private func key(_ t: Trip) -> String { String(format: "%.2f,%.2f,", t.center.lat, t.center.lon) + t.timeZoneID }

    /// Прогноз пришёл от запасного источника: подпись под карточкой другая.
    func met(_ t: Trip) -> Bool { trips[key(t)]?.met == true }

    func sky(_ t: Trip, day: Int) -> Sky? {
        guard t.days.indices.contains(day) else { return nil }
        return trips[key(t)]?.days[t.dateText(ofDay: day)]
    }

    @MainActor
    func load(_ t: Trip, now: Date, force: Bool = false) async {
        guard !demo, !loading else { return }
        let today = DayText.text(now, tz: t.timeZone), k = key(t)
        guard t.days.indices.contains(where: { SkyRange.of(t.dateText(ofDay: $0), today: today) == .ready }) else { return }
        if !force {
            if let s = trips[k], now.timeIntervalSince(s.time) < 3 * 3600 { return }
            if let x = tried[k], now.timeIntervalSince(x) < 120 { return }
        }
        tried[k] = now
        loading = true
        defer { loading = false }
        do {
            let list = try await WeatherService.shared.weather(for: CLLocation(latitude: t.center.lat, longitude: t.center.lon), including: .daily)
            var days: [String: Sky] = [:]
            for d in list {
                let s = Sky(date: DayText.text(d.date, tz: t.timeZone), icon: d.symbolName, text: d.condition.description,
                            low: Self.celsius(d.lowTemperature), high: Self.celsius(d.highTemperature), rain: Int((d.precipitationChance * 100).rounded()))
                days[s.date] = s
            }
            trips[k] = Saved(time: now, days: days)
            failed = false
            if let d = try? JSONEncoder().encode(trips) { try? d.write(to: Self.file, options: .atomic) }
            if mark == nil, let a = try? await WeatherService.shared.attribution { mark = Prefs.shared.dark ? a.combinedMarkDarkURL : a.combinedMarkLightURL; legal = a.legalPageURL }
        } catch {
            // WeatherKit бывает не готов месяцами: сбой ключа, регион, лимит. Поездка без прогноза остаться не должна.
            let days = (try? await Self.fallback(t)) ?? []
            guard !days.isEmpty else { failed = true; return }
            trips[k] = Saved(time: now, days: Dictionary(days.map { ($0.date, $0) }) { a, _ in a }, met: true)
            failed = false
            if let d = try? JSONEncoder().encode(trips) { try? d.write(to: Self.file, options: .atomic) }
        }
    }

    private static func fallback(_ t: Trip) async throws -> [Sky] {
        let u = URL(string: String(format: "https://api.met.no/weatherapi/locationforecast/2.0/complete?lat=%.2f&lon=%.2f", locale: Locale(identifier: "en_US_POSIX"), t.center.lat, t.center.lon))!
        var r = URLRequest(url: u, timeoutInterval: 20)
        r.setValue("Daleko/1.0 (https://github.com/Gluckcheeest/travel-app)", forHTTPHeaderField: "User-Agent")
        let (d, a) = try await URLSession.shared.data(for: r)
        guard (a as? HTTPURLResponse)?.statusCode == 200 || (a as? HTTPURLResponse)?.statusCode == 203 else { throw URLError(.badServerResponse) }
        return MetFeed.days(d, tz: t.timeZone)
    }

    private static func celsius(_ m: Measurement<UnitTemperature>) -> Int { Int(m.converted(to: .celsius).value.rounded()) }

    #if DEBUG
    func openDemo(_ t: Trip) {
        let s = [("sun.max", L("Ясно"), 7, 15, 0), ("cloud.rain", L("Дождь"), 8, 13, 70), ("cloud.sun", L("Переменная облачность"), 6, 14, 10), ("sun.max", L("Ясно"), 5, 16, 0)]
        var days: [String: Sky] = [:]
        for (i, x) in s.enumerated() where i < t.days.count { days[t.dateText(ofDay: i)] = Sky(date: t.dateText(ofDay: i), icon: x.0, text: x.1, low: x.2, high: x.3, rain: x.4) }
        trips[key(t)] = Saved(time: Date(), days: days)
    }
    #endif
}
