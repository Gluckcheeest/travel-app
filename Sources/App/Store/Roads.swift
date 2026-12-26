import MapKit
import Observation

/// Настоящие дороги между местами: линия, минуты, километры. Загружаются по одной и остаются в телефоне.
@Observable
final class Roads {
    struct Road: Codable, Equatable {
        var minutes: Int
        var km: Double
        /// Широта, долгота подряд. У транспорта пусто: Apple отдаёт только время.
        var line: [Double] = []
    }
    static let shared = Roads()
    private(set) var book: [String: Road] = [:]
    /// До этого времени дороги уступают поиску.
    static var quiet = Date.distantPast
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var failed = Set<String>()
    private static var file: URL { URL.cachesDirectory.appending(path: "roads.json") }

    init() { if let d = try? Data(contentsOf: Self.file), let b = try? JSONDecoder().decode([String: Road].self, from: d) { book = b } }

    /// Планировщик начинает считать по загруженным дорогам.
    func connect() { Planner.real = { [weak self] a, b, m in self?.book[Self.key(a, b, m)].map { ($0.minutes, $0.km) } } }

    static func key(_ a: Coord, _ b: Coord, _ m: Leg.Mode) -> String { String(format: "%.4f,%.4f>%.4f,%.4f|", a.lat, a.lon, b.lat, b.lon) + m.rawValue }

    /// Линия по дорогам. Для транспорта показываем автомобильную: точной Apple не даёт.
    func line(_ a: Coord, _ b: Coord, _ m: Leg.Mode) -> [CLLocationCoordinate2D]? {
        guard let l = book[Self.key(a, b, m == .walk ? .walk : .ride)]?.line, l.count >= 4 else { return nil }
        return stride(from: 0, to: l.count - 1, by: 2).map { CLLocationCoordinate2D(latitude: l[$0], longitude: l[$0 + 1]) }
    }

    @MainActor
    func load(_ t: Trip, first day: Int) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        var need: [(Coord, Coord, Leg.Mode, String)] = []
        for d in [day] + t.days.indices.filter({ $0 != day }) where t.days.indices.contains(d) {
            let items = t.items(d)
            for i in items.indices.dropFirst() {
                let a = items[i - 1].place.coord, b = items[i].place.coord, km = Planner.distance(a, b) * 1.3
                guard km >= 0.03 else { continue }
                let m = items[i].stop.by ?? Planner.natural(km)
                for x in m == .transit ? (items[i].stop.by == nil && km < 4 ? [.ride, .transit, .walk] : [.ride, .transit]) : [m] {
                    let k = Self.key(a, b, x)
                    if book[k] == nil, !failed.contains(k), !need.contains(where: { $0.3 == k }) { need.append((a, b, x, k)) }
                }
            }
        }
        guard !need.isEmpty else { return }
        // Публикуем пачками: каждая правка перерисовывает карту.
        var fresh: [String: Road] = [:]
        for (n, x) in need.enumerated() {
            if Task.isCancelled { break }
            do {
                fresh[x.3] = try await Self.ask(x.0, x.1, x.2, t.timeZone)
                if n % 12 == 11 { book.merge(fresh) { $1 }; fresh = [:]; save() }
            } catch {
                let c = (error as? MKError)?.code
                // Лимит запросов или нет сети: продолжим при следующей проверке.
                if c == .loadingThrottled || c == .serverFailure || error is URLError { break }
                failed.insert(x.3)
            }
            // Лимит Apple, около 50 запросов в минуту, общий с поиском мест: дороги грузим вполсилы.
            if n >= 8 { try? await Task.sleep(for: .milliseconds(2500)) }
            while Self.quiet > Date(), !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) }
        }
        if !fresh.isEmpty { book.merge(fresh) { $1 } }
        save()
    }

    private func save() { if let d = try? JSONEncoder().encode(book) { try? d.write(to: Self.file, options: .atomic) } }
    func clear() { book = [:]; failed = []; try? FileManager.default.removeItem(at: Self.file) }
    static var bytes: Int { (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }

    private static func ask(_ a: Coord, _ b: Coord, _ m: Leg.Mode, _ tz: TimeZone) async throws -> Road {
        let r = MKDirections.Request()
        r.source = MKMapItem(placemark: MKPlacemark(coordinate: a.cl))
        r.destination = MKMapItem(placemark: MKPlacemark(coordinate: b.cl))
        r.transportType = m == .walk ? .walking : m == .ride ? .automobile : .transit
        if m == .transit {
            // Днём, иначе ночью вместо автобуса получится «ничего не ходит».
            r.departureDate = DayText.date(DayText.text(Date(), tz: tz), tz: tz, plus: 1, minute: 720)
            let e = try await MKDirections(request: r).calculateETA()
            return Road(minutes: max(1, Int((e.expectedTravelTime / 60).rounded())), km: e.distance > 0 ? e.distance / 1000 : Planner.distance(a, b) * 1.3)
        }
        guard let x = try await MKDirections(request: r).calculate().routes.first else { throw MKError(.directionsNotFound) }
        let n = x.polyline.pointCount, step = max(1, n / 140), p = x.polyline.points()
        var l: [Double] = []
        for i in 0..<n where i % step == 0 || i == n - 1 {
            let c = p[i].coordinate
            l += [(c.latitude * 1e5).rounded() / 1e5, (c.longitude * 1e5).rounded() / 1e5]
        }
        return Road(minutes: max(1, Int((x.expectedTravelTime / 60).rounded())), km: x.distance / 1000, line: l)
    }
}
