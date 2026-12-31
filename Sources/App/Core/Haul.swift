import Foundation

/// Откуда пришли места: ролик, статья, список Google, фото, заметка или файл.
struct Origin: Codable, Identifiable, Hashable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case youtube, tiktok, instagram, article, google, photo, note, file, friend
        var id: String { rawValue }
        var title: String {
            switch self {
            case .youtube: "YouTube"
            case .tiktok: "TikTok"
            case .instagram: "Instagram"
            case .article: L("Статьи")
            case .google: L("Списки Google")
            case .photo: L("Скриншоты")
            case .note: L("Заметки")
            case .file: L("Файлы")
            case .friend: L("От друзей")
            }
        }
        var icon: String {
            switch self {
            case .youtube, .tiktok, .instagram: "play.rectangle.fill"
            case .article: "doc.richtext.fill"
            case .google: "list.star"
            case .photo: "photo.on.rectangle"
            case .note: "note.text"
            case .file: "map.fill"
            case .friend: "person.2.fill"
            }
        }
        init(_ s: Clip.Source) { self = switch s { case .youtube: .youtube; case .tiktok: .tiktok; case .instagram: .instagram; case .own: .photo } }
    }
    var id = UUID()
    var kind: Kind
    var title = ""
    var link: String?
    var thumb: String?
    var date = ""
    var name: String { title.isEmpty ? kind.title : title }
}

/// Места одного города: так их показывают импорт, коллекция и новая поездка.
struct Cluster: Identifiable, Hashable {
    var id: String
    var name: String
    var code: String?
    var places: [Place]

    /// Большие города первыми, внутри порядок источника.
    static func make(_ places: [Place], cities: Cities = .shared, country: (Coord) -> String? = { Atlas.country(at: $0) }) -> [Cluster] {
        var r: [Cluster] = []
        for p in places {
            let t = cities.major(p.coord), code = t?.code ?? country(p.coord), key = t?.id ?? code ?? "?"
            if let i = r.firstIndex(where: { $0.id == key }) { r[i].places.append(p) } else { r.append(Cluster(id: key, name: t?.name ?? code.map(Atlas.name) ?? L("Другие места"), code: code, places: [p])) }
        }
        return r.enumerated().sorted { ($1.element.places.count, $0.offset) < ($0.element.places.count, $1.offset) }.map(\.element)
    }
    /// «12 мест, 3 города, 2 страны». Единственное число городов и стран не пишем.
    static func line(_ c: [Cluster]) -> String {
        let n = c.reduce(0) { $0 + $1.places.count }, lands = Set(c.compactMap(\.code)).count
        var r = [Fmt.plural(n, L("место"), L("места"), L("мест"))]
        if c.count > 1 { r.append(Fmt.plural(c.count, L("город"), L("города"), L("городов"))) }
        if lands > 1 { r.append(Fmt.plural(lands, L("страна"), L("страны"), L("стран"))) }
        return r.joined(separator: ", ")
    }
}

/// Адрес картинки, которой страница представляет себя в превью ссылок.
enum PagePicture {
    static func find(_ html: String) -> String? {
        var r: String?, at = html.startIndex
        while let a = html.range(of: "<meta", options: .caseInsensitive, range: at..<html.endIndex) {
            guard let e = html[a.upperBound...].firstIndex(of: ">") else { break }
            at = e
            let tag = String(html[a.upperBound..<e]), low = tag.lowercased()
            guard low.contains("og:image") || low.contains("twitter:image"), !low.contains(":width"), !low.contains(":height"), !low.contains(":alt"), !low.contains(":type"), let c = low.range(of: "content=") else { continue }
            let rest = tag[tag.index(tag.startIndex, offsetBy: low.distance(from: low.startIndex, to: c.upperBound))...]
            guard let q = rest.first, q == "\"" || q == "'", let z = rest.dropFirst().firstIndex(of: q) else { continue }
            let v = rest[rest.index(after: rest.startIndex)..<z].replacingOccurrences(of: "&amp;", with: "&").trimmingCharacters(in: .whitespaces)
            if v.isEmpty || v.hasPrefix("data:") || v.lowercased().contains("logo") || v.lowercased().hasSuffix(".svg") { continue }
            if low.contains("og:image") { return v }
            r = r ?? v
        }
        return r
    }
}

/// Статья или блог: заголовок, картинка и названия мест из подзаголовков.
enum Article {
    struct Read: Equatable { var title = ""; var image: String?; var names: [String] = []; var maps: [Importer.Found] = [] }

    static func read(_ html: String) -> Read {
        var r = Read()
        let page = html.replacingOccurrences(of: #"(?is)<(script|style|noscript|nav|footer|aside|form)\b.*?</\1>"#, with: " ", options: .regularExpression)
        for m in TextDate.find(#"(?is)<meta\b([^>]*)>"#, html) {
            func value(_ k: String) -> String? { TextDate.find("(?is)\\b\(k)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')", m[1]).first.map { $0.dropFirst().first { !$0.isEmpty } ?? "" } }
            let key = (value("property") ?? value("name") ?? "").lowercased()
            if key == "og:title", r.title.isEmpty { r.title = plain(value("content") ?? "") }
            if key == "og:image" || key == "twitter:image", r.image == nil, let i = value("content"), i.hasPrefix("http") { r.image = i.replacingOccurrences(of: "&amp;", with: "&") }
        }
        if r.title.isEmpty { r.title = plain(TextDate.find(#"(?is)<title[^>]*>(.*?)</title>"#, html).first?[1] ?? "") }

        let heads = TextDate.find(#"(?is)<h([2-4])\b[^>]*>(.*?)</h\1>"#, page).map { (Int($0[1]) ?? 2, plain($0[2])) }
        let bold = TextDate.find(#"(?is)<(?:li|p)\b[^>]*>\s*(?:<[^>]+>\s*)*<(?:strong|b)\b[^>]*>(.*?)</(?:strong|b)>"#, page).map { plain($0[1]) }
        // Пронумерованные подзаголовки это почти всегда сам список. Нет их: берём тот уровень, где названий больше.
        let numbered = heads.map(\.1).filter { $0.range(of: #"^\d{1,3}\s*[.):–-]\s*\S"#, options: .regularExpression) != nil }.compactMap(name)
        if numbered.count > 2 { r.names = numbered } else {
            let levels = [2, 3, 4].map { l in heads.filter { $0.0 == l }.compactMap { name($0.1) } }
            r.names = levels.max { $0.count < $1.count } ?? []
            if r.names.count < 3 { let b = bold.compactMap(name); if b.count > r.names.count { r.names = b } }
        }
        // Ссылки на карту из текста: в них уже есть точка.
        let near = TextDate.find(#"(?is)<a\b[^>]*href\s*=\s*["'](https?://[^"']*(?:google\.[a-z.]+/maps|maps\.google|maps\.apple)[^"']*)["'][^>]*>(.*?)</a>"#, page).compactMap { m -> Importer.Found? in
            guard case .place(let n, let c)? = URL(string: m[1].replacingOccurrences(of: "&amp;", with: "&")).flatMap(Importer.link) else { return nil }
            let own = n.isEmpty ? plain(m[2]) : (n.removingPercentEncoding ?? n)
            return own.filter(\.isLetter).count > 2 ? .place(own, c) : nil
        }
        var one = Set<String>()
        r.maps = Array(near.filter { one.insert("\($0)").inserted }.prefix(60))
        var seen = Set<String>()
        r.names = Array(r.names.filter { seen.insert($0.lowercased()).inserted }.prefix(60))
        return r
    }

    /// Похоже на название места, а не на раздел статьи.
    static func name(_ s: String) -> String? {
        var t = s.replacingOccurrences(of: #"^\s*(?:№|#)?\d{1,3}\s*[.):–-]\s*"#, with: "", options: .regularExpression)
        t = Importer.clean(t)
        guard junk(t) == false else { return nil }
        // «Visit the Belém Tower», «Прогуляться по Алфаме»: действие убираем, место оставляем.
        t = t.replacingOccurrences(of: #"(?i)^(?:visit|explore|see|discover|go to|head to|head up to|stop by|stop at|stroll (?:through|around|along|down)|wander (?:through|around|along)|walk (?:through|across|along|around|down)|climb(?: up)?(?: to)?|admire|enjoy|experience|check out|relax (?:at|in|on)|shop at|eat at|dine at|marvel at|tour|get lost in|step inside|(?:take|ride) (?:a|the) [\p{L} ]{3,20} to|посетить|посетите|прогуляться по|прогуляйтесь по|погулять по|подняться на|поднимитесь на|увидеть|сходить в|сходите в|заглянуть в|загляните в|побывать в|побывайте в)\s+(?:the\s+)?"#, with: "", options: .regularExpression)
        if let x = t.range(of: " at ", options: .backwards), t.distance(from: x.upperBound, to: t.endIndex) > 3 { t = String(t[x.upperBound...]).replacingOccurrences(of: #"^(?:the|a)\s+"#, with: "", options: [.regularExpression, .caseInsensitive]) }
        for cut in [" – ", " — ", " - ", ": "] { if let x = t.range(of: cut), t.distance(from: t.startIndex, to: x.lowerBound) > 2 { t = String(t[..<x.lowerBound]) } }
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " .,:;!«»\"“”"))
        guard t.filter(\.isLetter).count > 2, t.count < 60, !t.hasSuffix("?"), t.split(separator: " ").count < 8, t.first?.isLowercase != true else { return nil }
        return junk(t) ? nil : t
    }
    private static func junk(_ t: String) -> Bool {
        let low = t.lowercased()
        return ["comment", "related", "share", "faq", "conclusion", "newsletter", "subscribe", "about", "read more", "read next", "contents", "how to", "where to", "when to", "best time", "map of", "tips", "summary", "more ", "you may", "follow", "sign up", "leave a", "getting", "final", "why ", "what ", "things to", "places to", "day ",
                    "коммент", "похожие", "поделит", "содержан", "оглавл", "вывод", "заключ", "подпис", "читайте", "как ", "где ", "когда ", "что ", "почему", "советы", "итог", "карта ", "ещё ", "еще ", "лучшее время", "полезн", "отзыв", "день ", "рекоменд", "цены", "за 1", "за 2", "за 3", "мои ", "моя ", "мой ", "с пересадкой", "c пересадкой", "book ", "go on a", "do a "].contains { low.hasPrefix($0) }
    }

    static func plain(_ s: String) -> String {
        var t = s.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        for (a, b) in [("&nbsp;", " "), ("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&#039;", "'"), ("&apos;", "'"), ("&laquo;", "«"), ("&raquo;", "»"), ("&ndash;", "–"), ("&mdash;", "—"), ("&rsquo;", "’"), ("&lsquo;", "‘"), ("&lt;", "<"), ("&gt;", ">")] { t = t.replacingOccurrences(of: a, with: b) }
        for m in TextDate.find(#"&#(x?[0-9a-fA-F]+);"#, t) {
            let n = m[1].hasPrefix("x") ? UInt32(m[1].dropFirst(), radix: 16) : UInt32(m[1])
            if let n, let u = Unicode.Scalar(n) { t = t.replacingOccurrences(of: m[0], with: String(Character(u))) }
        }
        return t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    /// Город, о котором текст: «10 мест в Барселоне», «Tokyo food guide».
    static func town(_ s: String, cities: Cities = .shared) -> Town? {
        let w = s.split { !$0.isLetter && $0 != "-" && $0 != "'" }.map(String.init)
        var best: Town?
        func take(_ q: String, bend: Bool) {
            guard q.count > 2, q.first?.isUppercase == true else { return }
            let low = q.lowercased().replacingOccurrences(of: "ё", with: "е")
            var tries = [low]
            // Русские падежи: «Барселоне», «Стамбула», «Риме».
            if bend, low.unicodeScalars.contains(where: { $0.value > 0x400 && $0.value < 0x500 }), low.count > 3 { tries += [String(low.dropLast())]; if low.count > 5 { tries.append(String(low.dropLast(2))) } }
            for (i, t) in tries.enumerated() {
                for x in cities.find(t, limit: 3) where x.pop >= (i == 0 ? 60 : 300) {
                    let ru = x.ru.lowercased().replacingOccurrences(of: "ё", with: "е"), en = x.en.lowercased()
                    let fits = i == 0 ? ru == low || LocalWord.fold(en) == LocalWord.fold(low) : ru.hasPrefix(t) && ru.count <= t.count + 1
                    if fits, x.pop > best?.pop ?? 0 { best = x }
                }
                if best != nil, i == 0 { return }
            }
        }
        for i in w.indices.prefix(24) {
            if i + 1 < w.count { take(w[i] + " " + w[i + 1], bend: false) }
            take(w[i], bend: true)
        }
        return best
    }
}

/// Файл карты: KML из Google My Maps, GPX, GeoJSON или таблица из Google Takeout.
enum GeoFile {
    static func parse(_ d: Data) -> [Importer.Found] {
        let s = String(decoding: d, as: UTF8.self)
        let r: [Importer.Found] = if s.contains("<kml") || s.contains("<Placemark") { kml(s) } else if s.contains("<gpx") { gpx(s) } else if s.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{") { json(d) } else { table(s) }
        var seen = Set<String>()
        return Array(r.filter { seen.insert("\($0)").inserted }.prefix(500))
    }
    private static func coord(_ lat: Double?, _ lon: Double?) -> Coord? { guard let lat, let lon, abs(lat) <= 90, abs(lon) <= 180, lat != 0 || lon != 0 else { return nil }; return Coord(lat: lat, lon: lon) }
    private static func text(_ s: String) -> String { Article.plain(s.replacingOccurrences(of: "<![CDATA[", with: "").replacingOccurrences(of: "]]>", with: "")) }

    private static func kml(_ s: String) -> [Importer.Found] {
        s.components(separatedBy: "<Placemark").dropFirst().compactMap { part in
            let p = part.components(separatedBy: "</Placemark>")[0]
            guard let c = TextDate.find(#"(?s)<Point\b.*?<coordinates>\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)"#, p).first, let at = coord(Double(c[2]), Double(c[1])) else { return nil }
            let n = text(TextDate.find(#"(?s)<name>(.*?)</name>"#, p).first?[1] ?? "")
            return .place(n.isEmpty ? L("Место") : n, at)
        }
    }
    private static func gpx(_ s: String) -> [Importer.Found] {
        s.components(separatedBy: "<wpt").dropFirst().compactMap { part in
            let p = part.components(separatedBy: "</wpt>")[0]
            guard let a = TextDate.find(#"\blat\s*=\s*["'](-?[\d.]+)"#, p).first, let o = TextDate.find(#"\blon\s*=\s*["'](-?[\d.]+)"#, p).first, let at = coord(Double(a[1]), Double(o[1])) else { return nil }
            let n = text(TextDate.find(#"(?s)<name>(.*?)</name>"#, p).first?[1] ?? "")
            return .place(n.isEmpty ? L("Место") : n, at)
        }
    }
    private static func json(_ d: Data) -> [Importer.Found] {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let f = j["features"] as? [[String: Any]] else { return [] }
        return f.compactMap { x in
            let p = x["properties"] as? [String: Any] ?? [:], l = (p["location"] ?? p["Location"]) as? [String: Any]
            let n = [p["name"], p["Name"], p["title"], p["Title"], l?["name"], l?["Business Name"]].compactMap { $0 as? String }.first { !$0.isEmpty } ?? ""
            let g = x["geometry"] as? [String: Any], c = (g?["coordinates"] as? [Any])?.compactMap { ($0 as? NSNumber)?.doubleValue }
            if (g?["type"] as? String) == "Point", let c, c.count > 1, let at = coord(c[1], c[0]) { return .place(n.isEmpty ? L("Место") : n, at) }
            return n.isEmpty ? nil : .name(n)
        }
    }
    /// Google Takeout: Title,Note,URL. Подходит и любая таблица с колонками названия и координат.
    private static func table(_ s: String) -> [Importer.Found] {
        let rows = lines(s)
        guard let head = rows.first?.map({ $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF} ")) }), rows.count > 1 else { return [] }
        func col(_ n: String...) -> Int? { head.firstIndex { n.contains($0) } }
        guard let t = col("title", "name", "название", "место") else { return [] }
        let a = col("lat", "latitude", "широта"), o = col("lon", "lng", "longitude", "долгота"), u = col("url", "link", "ссылка")
        return rows.dropFirst().compactMap { r in
            func at(_ i: Int?) -> String { i.flatMap { r.indices.contains($0) ? r[$0].trimmingCharacters(in: .whitespaces) : nil } ?? "" }
            let n = at(t)
            if let c = coord(Double(at(a)), Double(at(o))) { return .place(n.isEmpty ? L("Место") : n, c) }
            if case .place(let m, let c)? = URL(string: at(u)).flatMap(Importer.link) { return .place(n.isEmpty ? m : n, c) }
            return n.isEmpty ? nil : .name(n)
        }
    }
    static func lines(_ s: String) -> [[String]] {
        var r: [[String]] = [], row: [String] = [], cell = "", quoted = false
        let first = s.prefix { !$0.isNewline }, sep: Character = first.contains(",") ? "," : first.contains(";") ? ";" : "\t"
        for c in s {
            if c == "\"" { quoted.toggle(); continue }
            if quoted { cell.append(c); continue }
            if c == sep { row.append(cell); cell = "" } else if c.isNewline { row.append(cell); if row.contains(where: { !$0.isEmpty }) { r.append(row) }; row = []; cell = "" } else { cell.append(c) }
        }
        row.append(cell); if row.contains(where: { !$0.isEmpty }) { r.append(row) }
        return r
    }
}

/// Что отобрано в коллекции: откуда, где и что это.
struct SpotFilter: Equatable {
    var sources = Set<String>()
    var codes = Set<String>()
    var towns = Set<String>()
    var kinds = Set<PlaceKind>()
    static let hand = "hand"
    var count: Int { (sources.isEmpty ? 0 : 1) + (codes.isEmpty && towns.isEmpty ? 0 : 1) + (kinds.isEmpty ? 0 : 1) }

    func fits(_ s: Spot, source: Set<String>, town: String?) -> Bool {
        (sources.isEmpty || !sources.isDisjoint(with: source)) && (kinds.isEmpty || kinds.contains(s.place.kind))
            && (codes.isEmpty && towns.isEmpty || s.code.map(codes.contains) == true || town.map(towns.contains) == true)
    }
}

enum SpotSort: String, CaseIterable, Identifiable {
    case recent, met, name, town
    var id: String { rawValue }
    var title: String { switch self { case .recent: L("Недавние"); case .met: L("Чаще встречаются"); case .name: L("По алфавиту"); case .town: L("По городам") } }
}

/// Город места без повторного поиска: у коллекции их тысячи.
final class TownBook {
    static let shared = TownBook()
    private var memory: [Coord: Town?] = [:]
    private let lock = NSLock()
    func town(_ c: Coord) -> Town? {
        lock.lock(); defer { lock.unlock() }
        if let t = memory[c] { return t }
        let t = Cities.shared.major(c)
        memory[c] = .some(t)
        return t
    }
}

/// Как хочется провести поездку. Меняет раскладку по дням, а не просто висит меткой.
enum Wish: String, Codable, CaseIterable, Identifiable {
    case calm, one, less, late, early, free
    var id: String { rawValue }
    var title: String {
        switch self {
        case .calm: L("Спокойный темп")
        case .one: L("Одно большое место в день")
        case .less: L("Меньше ходить")
        case .late: L("Поздний старт")
        case .early: L("Ранний старт")
        case .free: L("Один день свободный")
        }
    }
    var sub: String {
        switch self {
        case .calm: L("Не больше трёх мест в день")
        case .one: L("Музей или главная точка, вокруг кафе и прогулки")
        case .less: L("Дальше километра едем")
        case .late: L("Первый выход в 11:00")
        case .early: L("Первый выход в 8:00")
        case .free: L("Середина поездки без плана")
        }
    }
    var icon: String { switch self { case .calm: "leaf.fill"; case .one: "star.fill"; case .less: "tram.fill"; case .late: "moon.zzz.fill"; case .early: "sunrise.fill"; case .free: "beach.umbrella.fill" } }
    /// Поздний и ранний старт вместе не бывают.
    var rival: Wish? { switch self { case .late: .early; case .early: .late; default: nil } }
}

extension TripBuilder {
    /// Раскладка с учётом пожеланий. left: чему не хватило места, останется без дня.
    static func arrange(_ places: [Place], days k: Int, wishes w: Set<Wish> = []) -> (days: [[Place]], left: [Place]) {
        guard k > 0 else { return ([], places) }
        let rest = w.contains(.free) && k > 2 ? k / 2 : nil, live = k - (rest == nil ? 0 : 1), cap = w.contains(.calm) ? 3 : perDay
        var days = split(places, days: live), left: [Place] = []
        func big(_ p: Place) -> Bool { [.sight, .museum].contains(p.kind) }
        if w.contains(.one) {
            for d in days.indices {
                var had = false
                days[d].removeAll { p in guard big(p) else { return false }; if had { left.append(p); return true }; had = true; return false }
            }
            // Дни без главного места берут ближайшее из лишних.
            for d in days.indices where !days[d].contains(where: big) {
                let c = days[d].isEmpty ? nil : center(days[d])
                guard let i = left.indices.min(by: { a, b in guard let c else { return a < b }; return Planner.distance(left[a].coord, c) < Planner.distance(left[b].coord, c) }) else { continue }
                days[d].insert(left.remove(at: i), at: 0)
            }
        }
        for d in days.indices where days[d].count > cap { left += days[d].suffix(days[d].count - cap); days[d].removeLast(days[d].count - cap) }
        if let rest { days.insert([], at: rest) }
        return (days, left)
    }

    static func day(_ places: [Place], wishes w: Set<Wish>) -> TripDay {
        let at = w.contains(.late) ? 660 : w.contains(.early) ? 480 : 570
        var d = day(places)
        if at != 570 {
            d.begins = at
            if let x = places.first?.opens, x > at { } else if let f = d.stops.first { let by = at - f.start; for i in d.stops.indices { d.stops[i].start += by } }
            let items = d.stops.compactMap { s in places.first { $0.id == s.placeID }.map { Item(stop: s, place: $0) } }
            d.stops = Planner.settle(items, from: 0).map(\.stop)
        }
        if w.contains(.less) {
            for i in d.stops.indices.dropFirst() {
                guard let a = places.first(where: { $0.id == d.stops[i - 1].placeID }), let b = places.first(where: { $0.id == d.stops[i].placeID }) else { continue }
                if Planner.distance(a.coord, b.coord) * 1.3 > 1, Planner.leg(a, b).mode == .walk { d.stops[i].by = .transit }
            }
        }
        return d
    }

    /// День поездки, которому место ближе всего. Полные дни пропускаем, пустой берём, только если рядом ничего нет.
    static func best(_ p: Place, in t: Trip) -> Int? {
        t.days.indices.compactMap { d -> (Int, Double)? in
            let items = t.items(d)
            guard items.count < perDay + 1, Planner.slot(items, for: p, duration: p.kind.usualStay, after: t.days[d].begins ?? 540) != nil else { return nil }
            let near = items.map { Planner.distance($0.place.coord, p.coord) }.min() ?? (t.many ? Planner.distance(t.center(d), p.coord) : 4)
            // Место из Мадрида не встаёт в день Валенсии.
            if t.many, Planner.distance(t.center(d), p.coord) > max(100, t.reach(p.coord) + 1) { return nil }
            return (d, near + Double(items.count) * 0.4)
        }.min { $0.1 < $1.1 }?.0
    }
}

/// Чем заполнить поездку, если своих мест мало.
enum Interest: String, CaseIterable, Identifiable {
    case popular, museum, nature, food, history, coffee, shop, view, beach, art
    var id: String { rawValue }
    var title: String {
        switch self {
        case .popular: L("Главное"); case .museum: L("Музеи"); case .nature: L("Природа"); case .food: L("Еда"); case .history: L("История")
        case .coffee: L("Кофейни"); case .shop: L("Рынки"); case .view: L("Виды"); case .beach: L("Пляжи"); case .art: L("Искусство")
        }
    }
    var icon: String {
        switch self {
        case .popular: "star.fill"; case .museum: "building.columns.fill"; case .nature: "leaf.fill"; case .food: "fork.knife"; case .history: "scroll.fill"
        case .coffee: "cup.and.saucer.fill"; case .shop: "bag.fill"; case .view: "binoculars.fill"; case .beach: "beach.umbrella.fill"; case .art: "paintpalette.fill"
        }
    }
    /// Слово для поиска. nil: берём готовый маршрут и известное рядом.
    var word: String? {
        switch self { case .popular: nil; case .museum: "музей"; case .nature: "парк"; case .food: "ресторан"; case .history: "храм"; case .coffee: "кофе"; case .shop: "рынок"; case .view: "смотровая площадка"; case .beach: "пляж"; case .art: "art gallery" }
    }
    var kinds: Set<PlaceKind> {
        switch self { case .popular: [.sight, .view]; case .museum, .art: [.museum]; case .nature, .beach: [.nature]; case .food: [.food]; case .history: [.sight, .museum]; case .coffee: [.cafe]; case .shop: [.shop]; case .view: [.view] }
    }
}

/// Насколько найденное похоже на то, что искали. Меньше половины не берём.
enum Fit {
    private static let street: Set<String> = ["avinguda", "avenida", "avenue", "ave", "carrer", "calle", "street", "st", "rue", "via", "viale", "strasse", "straße", "strada", "bulevardul", "passeig", "road", "estacio", "estacion", "station", "gare", "metro", "parking", "bus", "улица", "ул", "проспект", "станция", "метро", "парковка", "остановка"]
    private static let small: Set<String> = ["de", "la", "le", "el", "les", "los", "of", "the", "and", "del", "di", "da", "du", "и", "в", "на"]

    static func rank(_ q: String, _ name: String, kind: PlaceKind = .other) -> Double {
        let a = Set(LocalWord.fold(q)).subtracting(small), b = Set(LocalWord.fold(name)).subtracting(small)
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        let same = Double(a.intersection(b).count) / Double(a.count)
        guard same > 0 else { return 0 }
        return same - 0.06 * Double(min(4, b.subtracting(a).count)) - (b.subtracting(a).isDisjoint(with: street) ? 0 : 0.3) + (kind == .other ? 0 : 0.1)
    }
    /// Искали по-русски, а на карте название местное: по буквам не сравнить.
    static func foreign(_ q: String, _ name: String) -> Bool {
        func cyr(_ s: String) -> Bool { s.unicodeScalars.contains { (0x400...0x4FF).contains($0.value) } }
        return cyr(q) != cyr(name)
    }
}
