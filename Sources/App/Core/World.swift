import Foundation

struct Country: Decodable, Identifiable, Hashable {
    var i: String
    /// Центр: долгота, широта.
    var o: [Double]
    var p: [[Double]]
    var id: String { i }
    var name: String { Atlas.name(i) }
    var coord: Coord { Coord(lat: o[1], lon: o[0]) }
}

enum Atlas {
    private struct File: Decodable { var un: [String]; var c: [Country] }
    private static let file: File = {
        guard let u = Bundle.main.url(forResource: "world", withExtension: "json"), let d = try? Data(contentsOf: u), let f = try? JSONDecoder().decode(File.self, from: d) else { return File(un: [], c: []) }
        return f
    }()
    static var countries: [Country] { file.c }
    /// 193 государства ООН.
    static let un = Set(file.un)
    /// Где тоже ставят штамп или считают дни отдельно: непризнанные всеми и отдельные территории.
    static let more = ["VA", "PS", "TW", "XK", "HK", "MO", "GL", "FO", "AX", "SJ", "GI", "JE", "GG", "IM", "PR", "VI", "VG", "AW", "CW", "SX", "BQ", "BM", "KY", "TC", "AI", "MS", "GP", "MQ", "GF", "BL", "MF", "PM", "RE", "YT", "PF", "NC", "WF", "GU", "MP", "AS", "CK", "NU", "TK", "NF", "FK", "SH", "EH"]
    /// Все страны и территории по алфавиту языка приложения.
    static let all: [String] = (Array(un) + more).sorted { name($0).compare(name($1), locale: Lang.locale) == .orderedAscending }
    /// Чей бывает паспорт.
    static let passports: [String] = all.filter { un.contains($0) || ["VA", "PS", "TW", "XK"].contains($0) }
    static let byCode = Dictionary(uniqueKeysWithValues: file.c.map { ($0.i, $0) })

    static func name(_ code: String) -> String { Lang.locale.localizedString(forRegionCode: code) ?? code }
    static func flag(_ code: String) -> String { String(String.UnicodeScalarView(code.uppercased().unicodeScalars.compactMap { UnicodeScalar(127397 + $0.value) })) }

    /// Страна по точке. Контуры упрощены, поэтому у берега берём ближайшую в пределах 60 км.
    static func country(at c: Coord) -> String? {
        for x in countries where x.p.contains(where: { inside($0, c) }) { return x.i }
        var best: (String, Double)?
        for x in countries {
            for p in x.p {
                for k in stride(from: 0, to: p.count - 1, by: 2) where abs(p[k + 1] - c.lat) < 0.6 {
                    let d = Planner.distance(Coord(lat: p[k + 1], lon: p[k]), c)
                    if d < best?.1 ?? 60 { best = (x.i, d) }
                }
            }
            if x.p.isEmpty { let d = Planner.distance(x.coord, c); if d < best?.1 ?? 60 { best = (x.i, d) } }
        }
        return best?.0
    }
    private static func inside(_ p: [Double], _ c: Coord) -> Bool {
        var r = false
        let n = p.count / 2
        var j = n - 1
        for i in 0..<n {
            let (xi, yi, xj, yj) = (p[i * 2], p[i * 2 + 1], p[j * 2], p[j * 2 + 1])
            if (yi > c.lat) != (yj > c.lat), c.lon < (xj - xi) * (c.lat - yi) / (yj - yi) + xi { r.toggle() }
            j = i
        }
        return r
    }
}

enum Mark: String, Codable, CaseIterable, Identifiable {
    case been, plan, dream
    var id: String { rawValue }
    var title: String { switch self { case .been: L("Был"); case .plan: L("Еду"); case .dream: L("Мечтаю") } }
}

struct Stay: Codable, Identifiable, Hashable { var id = UUID(); var from: String; var to: String }
struct Home: Codable, Hashable { var name: String; var code: String?; var coord: Coord }
/// Поездка, записанная вручную: даты, заметка, фото, регионы.
struct Visit: Codable, Identifiable, Hashable {
    var id = UUID()
    var code: String
    var title = ""
    var from: String
    var to: String
    var note = ""
    var photos: [String] = []
    var regions: Set<String> = []
}
struct PastTrip: Codable, Identifiable, Hashable { var id = UUID(); var code: String; var from: String; var to: String; var photos: Int }

/// Всё, что не относится к одной поездке.
struct World: Codable, Hashable {
    var marks: [String: Mark] = [:]
    var past: [PastTrip] = []
    var stays: [Stay] = []
    var citizenship: String?
    /// Гражданин ЕС или есть ВНЖ/виза D: правило 90/180 не действует.
    var euStatus = false
    var passportIssued: String?
    var passportExpires: String?
    /// Имя и фото для паспорта путешественника.
    var name = ""
    var photo: String?
    var home: Home?
    var visits: [Visit] = []
    /// Отмеченные регионы стран.
    var regions: Set<String> = []
    /// Отмеченные места наследия, парки, горы, аэропорты.
    var seen: Set<String> = []
    var shelf = Shelf()
    /// Цели на год.
    var goals: [Goal] = []
    /// Города в часах: ключи из базы городов.
    var clocks: [String] = []
    /// Свои фразы и разделы разговорника.
    var phrases = PhraseBook()
    /// Разрешённые дни по странам и надо ли предупреждать заранее.
    var limits: [StayRule] = []
    var warn = false
    /// Границы, которые заметил телефон.
    var crossings: [Crossing] = []
    /// Обложка паспорта: цвет и рисунок.
    var skin = "forest"
    var emblem = "globe"

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        marks = try c.decodeIfPresent([String: Mark].self, forKey: .marks) ?? [:]
        past = try c.decodeIfPresent([PastTrip].self, forKey: .past) ?? []
        stays = try c.decodeIfPresent([Stay].self, forKey: .stays) ?? []
        citizenship = try c.decodeIfPresent(String.self, forKey: .citizenship)
        euStatus = try c.decodeIfPresent(Bool.self, forKey: .euStatus) ?? false
        passportIssued = try c.decodeIfPresent(String.self, forKey: .passportIssued)
        passportExpires = try c.decodeIfPresent(String.self, forKey: .passportExpires)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        photo = try c.decodeIfPresent(String.self, forKey: .photo)
        home = try c.decodeIfPresent(Home.self, forKey: .home)
        visits = try c.decodeIfPresent([Visit].self, forKey: .visits) ?? []
        regions = try c.decodeIfPresent(Set<String>.self, forKey: .regions) ?? []
        seen = try c.decodeIfPresent(Set<String>.self, forKey: .seen) ?? []
        shelf = try c.decodeIfPresent(Shelf.self, forKey: .shelf) ?? Shelf()
        goals = try c.decodeIfPresent([Goal].self, forKey: .goals) ?? []
        clocks = try c.decodeIfPresent([String].self, forKey: .clocks) ?? []
        phrases = try c.decodeIfPresent(PhraseBook.self, forKey: .phrases) ?? PhraseBook()
        limits = try c.decodeIfPresent([StayRule].self, forKey: .limits) ?? []
        warn = try c.decodeIfPresent(Bool.self, forKey: .warn) ?? false
        crossings = try c.decodeIfPresent([Crossing].self, forKey: .crossings) ?? []
        skin = try c.decodeIfPresent(String.self, forKey: .skin) ?? "forest"
        emblem = try c.decodeIfPresent(String.self, forKey: .emblem) ?? "globe"
    }

    /// Добавляет из копии то, чего здесь нет. Своё не трогает.
    mutating func absorb(_ o: World) {
        marks.merge(o.marks) { mine, _ in mine }
        past += o.past.filter { x in !past.contains { $0.id == x.id } }
        stays += o.stays.filter { x in !stays.contains { $0.id == x.id || ($0.from == x.from && $0.to == x.to) } }
        visits += o.visits.filter { x in !visits.contains { $0.id == x.id } }
        regions.formUnion(o.regions); seen.formUnion(o.seen)
        citizenship = citizenship ?? o.citizenship
        passportIssued = passportIssued ?? o.passportIssued
        passportExpires = passportExpires ?? o.passportExpires
        if name.isEmpty { name = o.name }
        photo = photo ?? o.photo
        home = home ?? o.home
        goals += o.goals.filter { x in !goals.contains { $0.id == x.id || ($0.year == x.year && $0.kind == x.kind) } }
        clocks += o.clocks.filter { !clocks.contains($0) }
        phrases.absorb(o.phrases)
        limits += o.limits.filter { x in !limits.contains { $0.id == x.id || $0.code == x.code } }
        crossings += o.crossings.filter { x in !crossings.contains { $0.id == x.id || ($0.code == x.code && $0.from == x.from) } }
        crossings.sort { $0.from < $1.from }
        shelf.lists += o.shelf.lists.filter { x in !shelf.lists.contains { $0.id == x.id } }
        shelf.origins += o.shelf.origins.filter { x in !shelf.origins.contains { $0.id == x.id } }
        for x in o.shelf.spots {
            if let i = shelf.spots.firstIndex(where: { $0.id == x.id || Shelf.same($0.place, x.place) }) { shelf.spots[i].lists.formUnion(x.lists); let more = x.origins.filter { !shelf.spots[i].origins.contains($0) }; if !more.isEmpty { let all = shelf.spots[i].origins + more; shelf.spots[i].origin = all[0]; shelf.spots[i].also = all.count > 1 ? Array(all.dropFirst()) : nil } } else { shelf.spots.append(x) }
        }
    }

    /// Файлы фото, которые нельзя удалять при уборке.
    var files: [String] {
        var r: [String] = []
        if let photo { r.append(photo) }
        for v in visits { r += v.photos }
        for x in shelf.spots { if let f = x.place.photo { r.append(f) } }
        for l in shelf.lists { if let c = l.cover { r.append(c) } }
        return r
    }
    func regions(of code: String) -> Set<String> { visits.filter { $0.code == code }.reduce(regions) { $0.union($1.regions) } }

    /// Отметки руками, прошлые поездки и поездки из приложения вместе.
    /// Страны, где есть снимки. Обновляет библиотека.
    static var photographed: Set<String> = []
    func all(_ trips: [Trip], today: String) -> [String: Mark] {
        var r = marks
        for t in trips where !t.isSample { for l in t.lands { if let c = l.code { if l.from <= today { r[c] = .been } else if r[c] != .been { r[c] = .plan } } } }
        for p in past { r[p.code] = .been }
        for v in visits { r[v.code] = .been }
        // Страны со снимков и своя страна тоже считаются, даже если поездкой это не было.
        for c in Self.photographed { r[c] = .been }
        if let h = home?.code { r[h] = .been }
        return r
    }
    /// Сколько стран посчитано. Одно правило на всё приложение: государства ООН, где ты был.
    static func count(_ all: [String: Mark]) -> Int { all.filter { $0.value == .been && Atlas.un.contains($0.key) }.count }

    /// Откуда страна взялась, если отметка поставлена не рукой.
    enum Origin { case visit, photo, trip, home }
    func origin(_ code: String, _ trips: [Trip]) -> Origin? {
        if visits.contains(where: { $0.code == code }) { return .visit }
        if Self.photographed.contains(code) || past.contains(where: { $0.code == code }) { return .photo }
        if trips.contains(where: { !$0.isSample && $0.code == code }) { return .trip }
        return home?.code == code ? .home : nil
    }
    /// Отметки после нажатия. nil: нажатие ничего не изменит, страну держат фото, визит, поездка или дом.
    func toggled(_ code: String, _ m: Mark, _ trips: [Trip], today: String) -> [String: Mark]? {
        let now = all(trips, today: today)[code]
        var w = self; w.marks[code] = now == m ? nil : m
        return w.all(trips, today: today)[code] == now ? nil : w.marks
    }
}

enum PastFinder {
    struct Shot { var date: String; var coord: Coord }
    /// Собирает поездки из точек съёмки: подряд в одной стране, перерыв не больше 4 дней, без домашней страны.
    static func find(_ shots: [Shot], home: String?, country: (Coord) -> String?) -> [PastTrip] {
        var cache: [String: String?] = [:]
        var r: [PastTrip] = []
        for s in shots.sorted(by: { $0.date < $1.date }) {
            let k = String(format: "%.1f,%.1f", s.coord.lat, s.coord.lon)
            let c: String?
            if let x = cache[k] { c = x } else { c = country(s.coord); cache[k] = c }
            guard let c, c != home else { continue }
            if let i = r.lastIndex(where: { $0.code == c }), DayText.days(from: r[i].to, to: s.date) <= 4 { r[i].to = s.date; r[i].photos += 1 } else { r.append(PastTrip(code: c, from: s.date, to: s.date, photos: 1)) }
        }
        return r
    }
    /// Страна, где снимали в наибольшее число дней, скорее всего домашняя.
    static func home(_ shots: [Shot], country: (Coord) -> String?) -> String? {
        var days: [String: Set<String>] = [:], cache: [String: String?] = [:]
        for s in shots {
            let k = String(format: "%.1f,%.1f", s.coord.lat, s.coord.lon)
            let c: String?
            if let x = cache[k] { c = x } else { c = country(s.coord); cache[k] = c }
            if let c { days[c, default: []].insert(s.date) }
        }
        return days.max { $0.value.count < $1.value.count }?.key
    }
}
