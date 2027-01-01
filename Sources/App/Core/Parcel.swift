import Foundation

/// Список мест или короткий маршрут, который помещается в QR-код или ссылку. Только названия и точки: заметок, фото, трат и документов в нём нет.
struct Parcel: Equatable {
    struct Spot: Equatable { var name: String; var kind: PlaceKind; var coord: Coord }
    var title: String
    /// Места по дням. У списка один «день».
    var days: [[Spot]]
    /// Это маршрут, а не просто список.
    var route: Bool
    static let most = 200
    var count: Int { days.reduce(0) { $0 + $1.count } }
    /// Столько знаков камера ещё уверенно читает с экрана телефона.
    static let scannable = 1300

    init(title: String, days: [[Spot]], route: Bool) { self.title = title; self.days = days; self.route = route }
    init(title: String, places: [Place]) { self.init(title: title, days: [places.prefix(Self.most).map(Self.spot)], route: false) }
    init(trip t: Trip) {
        self.init(title: t.title, days: t.days.indices.map { d in t.items(d).map(\.place).filter { $0.kind != .stay }.map(Self.spot) }, route: true)
        let loose = t.places.filter { p in p.kind != .stay && p.kind != .move && t.dayIndex(of: p.id) == nil }
        if !loose.isEmpty { days.append(loose.map(Self.spot)); extra = true }
    }
    /// Последняя группа маршрута это места без дня.
    var extra = false
    private static func spot(_ p: Place) -> Spot { Spot(name: String(p.name.prefix(80)), kind: p.kind, coord: p.coord) }

    /// Строка на место: вид, координаты до метра, название. Табуляция и перевод строки внутри названий не живут.
    var text: String {
        func clean(_ s: String) -> String { s.replacingOccurrences(of: #"[\t\n\r]+"#, with: " ", options: .regularExpression) }
        func num(_ v: Double) -> String { String(Int((v * 100_000).rounded())) }
        var r = "D1\t\(route ? "r" : "l")\(extra ? "x" : "")\t" + clean(String(title.prefix(60)))
        for d in days { r += "\n-"; for s in d { r += "\n\(PlaceKind.allCases.firstIndex(of: s.kind) ?? 9)\t\(num(s.coord.lat))\t\(num(s.coord.lon))\t" + clean(s.name) } }
        return r
    }
    /// Чужие данные: лишнее отбрасываем, странное не открываем.
    init?(text: String) {
        let rows = text.components(separatedBy: "\n"), head = rows[0].components(separatedBy: "\t")
        guard head.count >= 3, head[0] == "D1", rows.count <= Self.most + 80 else { return nil }
        var days: [[Spot]] = [], n = 0
        for r in rows.dropFirst() {
            if r == "-" { days.append([]); continue }
            let c = r.components(separatedBy: "\t")
            guard c.count == 4, !days.isEmpty, n < Self.most, let k = Int(c[0]), PlaceKind.allCases.indices.contains(k), let a = Double(c[1]), let o = Double(c[2]), abs(a) <= 9_000_000, abs(o) <= 18_000_000 else { continue }
            let name = String(c[3].trimmingCharacters(in: .whitespaces).prefix(80))
            guard !name.isEmpty else { continue }
            days[days.count - 1].append(Spot(name: name, kind: PlaceKind.allCases[k], coord: Coord(lat: a / 100_000, lon: o / 100_000))); n += 1
        }
        guard n > 0, days.count <= 61 else { return nil }
        self.init(title: String(head[2].prefix(60)), days: days, route: head[1].hasPrefix("r"))
        extra = head[1].hasSuffix("x")
    }

    /// Адрес для QR и сообщений. Упаковку подставляет приложение: сжатие есть только на iPhone.
    func link(_ pack: (Data) -> Data?) -> String? {
        pack(Data(text.utf8)).map { "daleko://list?d=" + $0.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    }
    init?(link: String, _ unpack: (Data) -> Data?) {
        guard link.count < 20_000, let c = URLComponents(string: link), c.scheme == "daleko", c.host == "list", c.queryItems?.contains(where: { $0.name == "p" }) != true, var s = c.queryItems?.first(where: { $0.name == "d" })?.value else { return nil }
        s = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        guard let d = Data(base64Encoded: s).flatMap(unpack), d.count < 100_000, let p = Parcel(text: String(decoding: d, as: UTF8.self)) else { return nil }
        self = p
    }
    var places: [[Place]] { days.map { $0.map { Place(name: $0.name, kind: $0.kind, coord: $0.coord) } } }
}

/// Длинный маршрут в нескольких кодах: они сменяются на экране, камера собирает их в любом порядке.
struct ParcelParts: Equatable {
    private(set) var id = ""
    private(set) var total = 0
    private var got: [Int: String] = [:]
    var count: Int { got.count }

    private static let head = "daleko://list?"
    private static func sum(_ s: String) -> String { String(s.utf8.reduce(UInt32(5381)) { ($0 << 5) &+ $0 &+ UInt32($1) }, radix: 36) }

    static func split(_ link: String, size: Int = 560) -> [String] {
        guard link.hasPrefix(head + "d=") else { return [link] }
        let body = Array(link.dropFirst((head + "d=").count))
        guard body.count > size else { return [link] }
        let n = (body.count + size - 1) / size, step = (body.count + n - 1) / n, id = sum(String(body))
        return (0..<n).map { i in "\(head)p=\(i + 1).\(n).\(id)&d=" + String(body[min(i * step, body.count)..<min((i + 1) * step, body.count)]) }
    }
    static func read(_ s: String) -> (n: Int, total: Int, id: String, body: String)? {
        guard s.count < 4000, s.hasPrefix(head), let q = URLComponents(string: s)?.queryItems, let p = q.first(where: { $0.name == "p" })?.value?.split(separator: "."), p.count == 3,
              let n = Int(p[0]), let t = Int(p[1]), (2...40).contains(t), (1...t).contains(n), let d = q.first(where: { $0.name == "d" })?.value, !d.isEmpty else { return nil }
        return (n, t, String(p[2]), d)
    }
    /// Код от другого маршрута начинает сбор заново.
    @discardableResult mutating func add(_ s: String) -> Bool {
        guard let x = Self.read(s) else { return false }
        if x.id != id || x.total != total { id = x.id; total = x.total; got = [:] }
        guard got[x.n] == nil else { return false }
        got[x.n] = x.body; return true
    }
    /// Полная ссылка, когда собраны все части и они от одной посылки.
    var link: String? {
        guard total > 0, got.count == total else { return nil }
        let b = (1...total).compactMap { got[$0] }.joined()
        return Self.sum(b) == id ? Self.head + "d=" + b : nil
    }
}

/// Булавки, которые на этом масштабе налезли бы друг на друга, собираются в одну со счётчиком.
enum Hive {
    struct Group: Identifiable, Equatable { var id: Int; var items: [Int]; var coord: Coord }

    /// gap: сколько километров занимает булавка. Новые места (в конце) становятся лицом группы.
    static func groups(_ c: [Coord], gap: Double) -> [Group] {
        guard gap > 0 else { return c.indices.map { Group(id: $0, items: [$0], coord: c[$0]) } }
        // Ячейка сетки размером с булавку, соседние ячейки проверяем тоже: сосед через границу не потеряется.
        let step = gap / 111.32
        var cells: [Int64: [Int]] = [:], r: [Group] = []
        func key(_ x: Int, _ y: Int) -> Int64 { Int64(x) << 32 ^ Int64(y & 0xFFFFFFFF) }
        for i in c.indices.reversed() {
            let k = max(0.2, cos(c[i].lat * .pi / 180)), y = Int(floor(c[i].lat / step)), wide = Int((1 / k).rounded(.up)), x = Int(floor(c[i].lon / step))
            var hit: (Int, Double)?
            for a in -1...1 { for b in -wide...wide { for g in cells[key(x + b, y + a)] ?? [] { let d = Planner.distance(r[g].coord, c[i]); if d < gap, d < hit?.1 ?? .infinity { hit = (g, d) } } } }
            if let hit { r[hit.0].items.append(i) } else { cells[key(x, y), default: []].append(r.count); r.append(Group(id: i, items: [i], coord: c[i])) }
        }
        return r
    }
}
