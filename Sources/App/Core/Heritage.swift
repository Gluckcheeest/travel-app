import Foundation

/// Места наследия, чудеса, парки, горы и аэропорты. Данные Wikidata, собраны скриптом Tools/atlas.py.
struct Landmark: Decodable, Identifiable, Hashable {
    var q: String
    var n: String
    var e: String
    var c: String
    var a: Double
    var o: Double
    /// Номер в списке ЮНЕСКО или код аэропорта.
    var w: String?
    /// Высота, м.
    var h: Int?
    var g: String?
    var id: String { q }
    var title: String { Lang.en ? e : n }
    var coord: Coord { Coord(lat: a, lon: o) }
    func place(_ k: Heritage.Kind) -> Place { Place(name: title, kind: k.place, coord: coord, address: Atlas.name(c)) }
}

enum Heritage {
    enum Kind: String, CaseIterable, Identifiable, Decodable {
        case unesco, wonder, park, peak, air
        var id: String { rawValue }
        var title: String { switch self { case .unesco: L("ЮНЕСКО"); case .wonder: L("Чудеса"); case .park: L("Парки"); case .peak: L("Горы"); case .air: L("Аэропорты") } }
        var icon: String { switch self { case .unesco: "building.columns.fill"; case .wonder: "star.fill"; case .park: "tree.fill"; case .peak: "mountain.2.fill"; case .air: "airplane" } }
        var hex: UInt32 { switch self { case .unesco: 0xA35C00; case .wonder: 0xB02A66; case .park: 0x187A3B; case .peak: 0x4338B8; case .air: 0x1669C0 } }
        var place: PlaceKind { switch self { case .unesco, .wonder: .sight; case .park: .nature; case .peak: .view; case .air: .move } }
    }
    private static let file: [String: [Landmark]] = {
        guard let u = Bundle.main.url(forResource: "heritage", withExtension: "json"), let d = try? Data(contentsOf: u) else { return [:] }
        return (try? JSONDecoder().decode([String: [Landmark]].self, from: d)) ?? [:]
    }()
    static func all(_ k: Kind) -> [Landmark] { file[k.rawValue] ?? [] }
    static func count(_ k: Kind, _ seen: Set<String>) -> Int { all(k).filter { seen.contains($0.q) }.count }
    /// Известное рядом: ЮНЕСКО и чудеса, ближайшие первыми.
    static func near(_ c: Coord, km: Double) -> [(Kind, Landmark, Double)] {
        [Kind.wonder, .unesco, .park].flatMap { k in all(k).map { (k, $0, Planner.distance($0.coord, c)) } }.filter { $0.2 < km }.sorted { $0.2 < $1.2 }
    }
}

/// Регионы стран: Natural Earth.
struct Region: Decodable, Identifiable, Hashable {
    var i: String
    var n: String
    var e: String
    var p: [[Double]]
    var id: String { i }
    var title: String { Lang.en ? e : n }
}

enum Regions {
    private struct File: Decodable { var k: [String: String]; var r: [String: [Region]] }
    private static let file: File = {
        guard let u = Bundle.main.url(forResource: "regions", withExtension: "json"), let d = try? Data(contentsOf: u), let f = try? JSONDecoder().decode(File.self, from: d) else { return File(k: [:], r: [:]) }
        return f
    }()
    static func of(_ code: String) -> [Region] { file.r[code] ?? [] }
    static func continent(_ code: String) -> String? { file.k[code] }
}

/// Готовый маршрут по городу.
struct CityGuide: Decodable, Identifiable, Hashable {
    struct Halt: Decodable, Hashable { var n: String; var e: String; var k: PlaceKind; var m: Int; var a: Double; var o: Double }
    var city: String
    var en: String
    var country: String
    var code: String
    var tz: String
    var cur: String
    var a: Double
    var o: Double
    var days: [[Halt]]
    var id: String { en }
    var coord: Coord { Coord(lat: a, lon: o) }
    var title: String { Lang.en ? en : city }
    var land: String { Lang.en ? Atlas.name(code) : country }

    static let all: [CityGuide] = {
        guard let u = Bundle.main.url(forResource: "guides", withExtension: "json"), let d = try? Data(contentsOf: u) else { return [] }
        return (try? JSONDecoder().decode([CityGuide].self, from: d)) ?? []
    }()
    func place(_ s: Halt) -> Place { Place(name: Lang.en ? s.e : s.n, kind: s.k, coord: Coord(lat: s.a, lon: s.o), address: title) }

    /// Поездка с местами по дням: первый выход в 9:30, дальше с учётом дороги.
    func trip(start: String) -> Trip {
        var t = Trip(title: title, country: land, center: coord, timeZoneID: tz, start: start, days: [])
        for d in days {
            var day = TripDay(), at = 570, last: Place?
            for s in d {
                let p = place(s)
                if let last { at = Planner.up5(at + Planner.leg(last, p).minutes) }
                t.places.append(p)
                day.stops.append(Stop(placeID: p.id, start: at, duration: s.m))
                at += s.m; last = p
            }
            t.days.append(day)
        }
        t.currency = cur
        t.code = code
        return t
    }
}
