import Foundation

/// Город из базы GeoNames. Ключ не зависит от языка, поэтому «Bucharest» и «Бухарест» никогда не станут двумя городами.
struct Town: Hashable, Identifiable {
    var en: String
    var ru: String
    var code: String
    var coord: Coord
    /// Население, тысяч.
    var pop: Int
    var zone: String
    var id: String { "\(code)/\(en)/\(Int((coord.lat * 10).rounded()))/\(Int((coord.lon * 10).rounded()))" }
    var name: String { Lang.en || ru.isEmpty ? en : ru }
    var tz: TimeZone { TimeZone(identifier: zone) ?? .current }
}

/// 100 тысяч городов на телефоне: точка превращается в город без интернета.
final class Cities {
    static let shared = Cities(Bundle.main.url(forResource: "cities", withExtension: "tsv").flatMap { try? Data(contentsOf: $0) } ?? Data())

    private struct Row { var at: Int; var ru: Int; var code: Int; var end: Int; var lat: Float; var lon: Float; var pop: Int32; var zone: Int32 }
    private let bytes: [UInt8]
    private var rows: [Row] = []
    private var zones: [String] = []
    private var grid: [Int: [Int32]] = [:]
    private var keys: [String: Town] = [:]
    private let lock = NSLock()

    init(_ d: Data) {
        bytes = [UInt8](d)
        guard !bytes.isEmpty else { return }
        rows.reserveCapacity(110_000)
        bytes.withUnsafeBufferPointer { b in
            let n = b.count
            var i = 0
            while i < n, b[i] != 10 { i += 1 }
            zones = String(decoding: b[0..<i], as: UTF8.self).split(separator: "\t").map(String.init)
            i += 1
            while i < n {
                let at = i
                while b[i] != 9 { i += 1 }
                let ru = i + 1; i += 1
                while b[i] != 9 { i += 1 }
                let code = i + 1; i = code + 3
                var nums: (Double, Double, Double, Double) = (0, 0, 0, 0)
                for k in 0..<4 {
                    var neg = false, v = 0.0, part = 0.0
                    while i < n, b[i] != 9, b[i] != 10 {
                        let c = b[i]
                        if c == 45 { neg = true } else if c == 46 { part = 1 } else { v = v * 10 + Double(c - 48); part *= 10 }
                        i += 1
                    }
                    if part > 1 { v /= part }
                    if neg { v = -v }
                    switch k { case 0: nums.0 = v; case 1: nums.1 = v; case 2: nums.2 = v; default: nums.3 = v }
                    if k < 3 { i += 1 }
                }
                let id = Int32(rows.count)
                rows.append(Row(at: at, ru: ru, code: code, end: i, lat: Float(nums.0), lon: Float(nums.1), pop: Int32(nums.2), zone: Int32(nums.3)))
                grid[Self.cell(nums.0, nums.1), default: []].append(id)
                i += 1
            }
        }
    }
    var count: Int { rows.count }
    private static func cell(_ lat: Double, _ lon: Double) -> Int { Int(floor(lat)) * 1000 + Int(floor(lon)) }

    private func town(_ i: Int) -> Town {
        let r = rows[i]
        return Town(en: String(decoding: bytes[r.at..<r.ru - 1], as: UTF8.self), ru: String(decoding: bytes[r.ru..<r.code - 1], as: UTF8.self), code: String(decoding: bytes[r.code..<r.code + 2], as: UTF8.self), coord: Coord(lat: Double(r.lat), lon: Double(r.lon)), pop: Int(r.pop), zone: zones.indices.contains(Int(r.zone)) ? zones[Int(r.zone)] : "UTC")
    }

    /// На сколько километров от центра город ещё считается собой.
    static func reach(_ pop: Int) -> Double { pop >= 5000 ? 28 : pop >= 1000 ? 17 : pop >= 300 ? 11 : pop >= 100 ? 8 : pop >= 30 ? 6 : 4 }

    private func close(_ c: Coord) -> [Int32] {
        var r: [Int32] = []
        let wide = abs(c.lat) > 60 ? 2 : 1
        for a in -1...1 { for o in -wide...wide {
            var lon = c.lon + Double(o)
            if lon >= 180 { lon -= 360 } else if lon < -180 { lon += 360 }
            r += grid[Self.cell(c.lat + Double(a), lon)] ?? []
        } }
        return r
    }

    /// Город по точке. Районы внутри города, пригород со своим названием отдельно. near: точка за городом, это ближайший.
    func at(_ c: Coord) -> (town: Town, near: Bool)? {
        var best: (Int, Double)?, any: (Int, Double)?
        for i in close(c) {
            let r = rows[Int(i)]
            if abs(Double(r.lat) - c.lat) > 0.5 { continue }
            let d = Planner.distance(Coord(lat: Double(r.lat), lon: Double(r.lon)), c), k = d / Self.reach(Int(r.pop))
            if k <= 1, k < best?.1 ?? 2 { best = (Int(i), k) }
            // За городом большой сосед важнее близкой деревни.
            let far = d - min(12, Double(r.pop).squareRoot())
            if d < 45, far < any?.1 ?? 100 { any = (Int(i), far) }
        }
        if let best { return (town(best.0), false) }
        return any.map { (town($0.0), true) }
    }

    /// Город целиком: районы и пригороды внутри его границ считаются им же. Для списков и фильтров.
    func major(_ c: Coord) -> Town? {
        var best: Int?
        for i in close(c) {
            let r = rows[Int(i)]
            guard abs(Double(r.lat) - c.lat) < 0.3, Planner.distance(Coord(lat: Double(r.lat), lon: Double(r.lon)), c) <= Self.reach(Int(r.pop)) else { continue }
            if best == nil || r.pop > rows[best!].pop { best = Int(i) }
        }
        return best.map(town) ?? at(c)?.town
    }

    /// Поиск по началу названия на обоих языках, большие первыми: файл уже отсортирован по населению.
    func find(_ q: String, limit: Int = 8) -> [Town] {
        let q = q.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "ё", with: "е")
        guard q.count > 1 else { return [] }
        var r: [Town] = []
        for i in rows.indices {
            let x = rows[i]
            // Первая буква отсекает почти всё без создания строк.
            let t = town(i)
            if t.ru.lowercased().replacingOccurrences(of: "ё", with: "е").hasPrefix(q) || t.en.lowercased().hasPrefix(q) || (t.en.utf8.contains { $0 > 127 } && t.en.folding(options: .diacriticInsensitive, locale: nil).lowercased().hasPrefix(q)) { r.append(t); if r.count >= limit { break } }
            if x.pop < 1 && r.count > 2 { break }
        }
        return r
    }

    /// Город с точно таким именем среди заметных: первый по порядку вариантов, потом по населению.
    func exact(_ names: [String], least: Int32 = 0) -> Town? {
        let want = Dictionary(names.enumerated().map { ($1, $0) }) { a, _ in a }
        var best: (Int, Town)?
        for i in 0..<min(rows.count, 32_000) {
            if rows[i].pop < least { break }
            let t = town(i)
            for n in [t.ru, t.en] { if let k = want[n.lowercased().replacingOccurrences(of: "ё", with: "е")], k < best?.0 ?? .max { best = (k, t) } }
            if best?.0 == 0 { break }
        }
        return best?.1
    }

    /// Самые большие города страны. Файл отсортирован по населению.
    func of(_ code: String, _ n: Int) -> [Town] {
        var r: [Town] = []
        for i in 0..<min(rows.count, 32_000) { let t = town(i); if t.code == code { r.append(t); if r.count >= n { break } } }
        return r
    }

    /// Самые большие города.
    func top(_ n: Int) -> [Town] { (0..<min(n, rows.count)).map(town) }

    func byKey(_ k: String) -> Town? {
        lock.lock(); defer { lock.unlock() }
        if let t = keys[k] { return t }
        let p = k.split(separator: "/", omittingEmptySubsequences: false)
        guard p.count >= 4, let la = Double(p[p.count - 2]), let lo = Double(p[p.count - 1]) else { return nil }
        for i in close(Coord(lat: la / 10, lon: lo / 10)) { let t = town(Int(i)); if t.id == k { keys[k] = t; return t } }
        return nil
    }
}

/// Справка о стране: GeoNames и Wikidata.
struct Facts: Decodable, Hashable {
    struct Capital: Decodable, Hashable { var r: String; var e: String; var y: Double; var x: Double; var z: String }
    /// Площадь, км².
    var a: Int
    var p: Int
    var t: String
    var c: String
    var f: String
    /// Коды языков.
    var l: [String]
    var n: [String]
    /// Сторона движения: l или r.
    var d: String?
    var v: [Int]?
    /// Типы розеток буквами: CF.
    var g: String?
    var k: Capital?

    static let all: [String: Facts] = {
        guard let u = Bundle.main.url(forResource: "facts", withExtension: "json"), let d = try? Data(contentsOf: u) else { return [:] }
        return (try? JSONDecoder().decode([String: Facts].self, from: d)) ?? [:]
    }()
    var capital: String? { k.map { Lang.en ? $0.e : $0.r } }
    var capitalCoord: Coord? { k.map { Coord(lat: $0.y, lon: $0.x) } }
    var tz: TimeZone? { k.flatMap { TimeZone(identifier: $0.z) } }
    var languages: String { l.prefix(3).compactMap { Lang.locale.localizedString(forLanguageCode: $0) }.joined(separator: ", ") }
    var currency: String { (Lang.locale.localizedString(forCurrencyCode: c) ?? c) + ", " + c }
    /// Подойдёт ли вилка отсюда: есть общий тип. Вилка C входит в E, F, J, K, L и N.
    static func fits(_ mine: String, _ there: String) -> Bool {
        let host: [Character: String] = ["C": "CEFJKLN", "E": "EF", "F": "EF", "A": "AB"]
        return mine.contains { p in (host[p] ?? String(p)).contains { there.contains($0) } }
    }
}
