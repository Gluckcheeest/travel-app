import Foundation

/// Город поездки и сколько в нём дней. Города идут по порядку и вместе занимают все дни.
struct TripCity: Codable, Identifiable, Hashable {
    enum Ride: String, Codable, CaseIterable, Identifiable {
        case plane, train, bus, car, ferry
        var id: String { rawValue }
        var title: String { switch self { case .plane: L("Самолёт"); case .train: L("Поезд"); case .bus: L("Автобус"); case .car: L("Машина"); case .ferry: L("Паром") } }
        var icon: String { switch self { case .plane: "airplane"; case .train: "tram.fill"; case .bus: "bus.fill"; case .car: "car.fill"; case .ferry: "ferry.fill" } }
    }
    var id = UUID()
    var name: String
    var code: String?
    var coord: Coord
    var tz = ""
    var days = 1
    /// Как добираемся сюда из прошлого города. nil: по расстоянию.
    var ride: Ride?

    func way(from a: TripCity) -> Ride { ride ?? (Planner.distance(a.coord, coord) > 600 ? .plane : .train) }
}

/// Отрезок поездки в одной стране.
struct Land: Hashable { var code: String?; var from: String; var to: String; var coord: Coord }

extension Trip {
    /// Один город живёт без списка, как раньше. Список появляется вместе со вторым.
    var many: Bool { cities.count > 1 }

    /// Дни, которые занимает город.
    func span(_ i: Int) -> Range<Int> {
        guard cities.indices.contains(i) else { return days.indices }
        let a = cities[..<i].reduce(0) { $0 + $1.days }
        return a..<(a + cities[i].days)
    }
    func cityIndex(_ day: Int) -> Int? {
        var at = 0
        for (i, c) in cities.enumerated() { at += c.days; if day < at { return i } }
        return cities.isEmpty ? nil : cities.count - 1
    }
    func city(_ day: Int) -> TripCity? { cityIndex(day).map { cities[$0] } }
    func center(_ day: Int) -> Coord { city(day)?.coord ?? center }
    func town(_ day: Int) -> String { city(day)?.name ?? title }
    func code(_ day: Int) -> String? { city(day)?.code ?? code }
    func zone(_ day: Int) -> TimeZone { city(day).flatMap { TimeZone(identifier: $0.tz) } ?? timeZone }
    /// Переезд в начале дня: откуда и куда.
    func move(_ day: Int) -> (from: TripCity, to: TripCity)? {
        guard let i = cityIndex(day), i > 0, span(i).lowerBound == day else { return nil }
        return (cities[i - 1], cities[i])
    }
    /// День, который сейчас идёт, а до поездки первый.
    func live(_ now: Date) -> Int { if case .during(let d) = phase(at: now) { d } else { 0 } }
    /// Который час в городе, где ты сейчас по плану.
    func minute(_ now: Date) -> Int { DayText.minute(now, tz: zone(live(now))) }
    /// Рядом ли точка хотя бы с одним городом.
    func reach(_ c: Coord) -> Double { cities.map { Planner.distance($0.coord, c) }.min() ?? Planner.distance(center, c) }

    /// Страны по порядку. В день переезда ты в обеих: так считают и на границе.
    var lands: [Land] {
        let end = dateText(ofDay: max(0, days.count - 1))
        guard many else { return [Land(code: code, from: start, to: end, coord: center)] }
        var r: [Land] = []
        for (i, c) in cities.enumerated() {
            let s = span(i), k = c.code ?? code, b = i == cities.count - 1 ? end : dateText(ofDay: s.upperBound)
            if let l = r.last, l.code == k { r[r.count - 1].to = b } else { r.append(Land(code: k, from: dateText(ofDay: s.lowerBound), to: b, coord: c.coord)) }
        }
        return r
    }

    /// Та же поездка глазами одного дня: страна, пояс и точка города, где ты в этот день.
    func here(_ day: Int) -> Trip {
        var x = self
        x.center = center(day); x.code = code(day); x.timeZoneID = zone(day).identifier; x.title = many ? town(day) : title
        // Проверенный номер экстренной службы годится только для своей страны.
        if x.code != (sosCode ?? code) { x.sos = nil }
        return x
    }

    // MARK: правка

    /// Сумма дней городов всегда равна дням поездки, а середина карты стоит в первом городе.
    mutating func level() {
        guard !cities.isEmpty else { return }
        for i in cities.indices { cities[i].days = max(1, cities[i].days) }
        var gap = days.count - cities.reduce(0) { $0 + $1.days }
        if gap > 0 { cities[cities.count - 1].days += gap }
        while gap < 0 {
            let l = cities.count - 1
            if cities[l].days > 1 { cities[l].days -= 1 } else if l > 0 { cities.removeLast() } else { break }
            gap += 1
        }
        let a = cities[0]
        center = a.coord; code = a.code ?? code
        if TimeZone(identifier: a.tz) != nil { timeZoneID = a.tz }
        if many { country = lands.compactMap { $0.code.map(Atlas.name) }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ") }
    }

    /// Название по городам, пока его не поменяли руками.
    static func auto(_ c: [TripCity]) -> String { c.count > 3 ? "\(c[0].name) – \(c[c.count - 1].name)" : c.map(\.name).joined(separator: ", ") }

    private mutating func edit(_ body: (inout Trip) -> [(TripCity, [Int?])]) {
        if cities.isEmpty { cities = [TripCity(name: title, code: code, coord: center, tz: timeZoneID, days: days.count)] }
        level()
        let named = title == Self.auto(cities) || cities.count == 1 && title == cities[0].name
        let old = self, blocks = body(&self), order = blocks.flatMap(\.1)
        guard !order.isEmpty, order.count <= 60 else { self = old; return }
        // Дорога прежняя, только если перед городом стоит тот же город.
        cities = blocks.enumerated().map { i, b in
            var c = b.0; c.days = b.1.count
            let was = old.cities.firstIndex { $0.id == c.id }.flatMap { $0 > 0 ? old.cities[$0 - 1].id : nil }
            if i == 0 || (was != nil && was != blocks[i - 1].0.id) { c.ride = nil }
            return c
        }
        days = order.map { $0.map { old.days[$0] } ?? TripDay() }
        var to: [Int: Int] = [:]
        for (n, o) in order.enumerated() { if let o { to[o] = n } }
        for i in memos.indices { if let d = memos[i].day { memos[i].day = to[d] } }
        // Жильё едет со своим городом. Ночи «до конца города» и после перестановки идут до его конца.
        let last = days.count - 1
        hotels = old.hotels.compactMap { h in
            let a = DayText.days(from: old.start, to: h.from), b = DayText.days(from: old.start, to: h.to)
            guard let i = old.cityIndex(a), old.days.indices.contains(a), let x = to[a], let j = cityIndex(x) else { return nil }
            let whole = b >= min(old.span(i).upperBound, old.days.count - 1)
            let y = min(last, whole ? max(x + 1, span(j).upperBound) : x + b - a)
            guard y > x else { return nil }
            var r = h; r.from = dateText(ofDay: x); r.to = dateText(ofDay: y); return r
        }
        if named { title = Self.auto(cities) }
        level()
    }
    private var blocks: [(TripCity, [Int?])] { cities.indices.map { i in (cities[i], span(i).map { $0 }) } }

    mutating func addCity(_ c: TripCity, at n: Int? = nil) {
        edit { t in var b = t.blocks; b.insert((c, Array(repeating: nil, count: max(1, c.days))), at: min(n ?? b.count, b.count)); return b }
    }
    mutating func moveCity(_ from: IndexSet, _ to: Int) {
        edit { t in
            var b = t.blocks; let m = from.sorted().map { b[$0] }, at = to - from.filter { $0 < to }.count
            for i in from.sorted(by: >) { b.remove(at: i) }
            b.insert(contentsOf: m, at: min(at, b.count)); return b
        }
    }
    /// Убранные дни отдают места обратно в «Места». Сначала уходят пустые дни с конца.
    mutating func setDays(_ i: Int, _ n: Int) {
        edit { t in
            var b = t.blocks
            guard b.indices.contains(i), n > 0 else { return b }
            while b[i].1.count < n { b[i].1.append(nil) }
            while b[i].1.count > n { let k = b[i].1.lastIndex { d in d.map { t.days[$0].stops.isEmpty } ?? true } ?? b[i].1.count - 1; b[i].1.remove(at: k) }
            return b
        }
    }
    mutating func removeCity(_ i: Int) {
        edit { t in var b = t.blocks; if b.count > 1, b.indices.contains(i) { b.remove(at: i) }; return b }
    }

    /// Города, которые видно по местам плана: дни дальше 60 км друг от друга.
    func guess(_ town: (Coord) -> TripCity?) -> [TripCity]? {
        guard !many, days.count > 1 else { return nil }
        var r: [TripCity] = [], mid: [Coord] = []
        for d in days.indices {
            let p = items(d).map(\.place).filter { $0.kind != .move }
            guard !p.isEmpty else { if r.isEmpty { continue }; r[r.count - 1].days += 1; continue }
            let c = TripBuilder.center(p)
            if let l = mid.last, Planner.distance(l, c) < 60 { r[r.count - 1].days += 1; continue }
            guard var x = town(c) else { return nil }
            if let l = r.last, l.name == x.name { r[r.count - 1].days += 1; continue }
            x.days = 1; r.append(x); mid.append(c)
        }
        guard r.count > 1 else { return nil }
        // Пустые дни до первого места остаются за первым городом.
        r[0].days += days.count - r.reduce(0) { $0 + $1.days }
        return r
    }
}
