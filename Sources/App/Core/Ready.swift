import Foundation

/// Подготовка к месту: когда идти, нужен ли билет, что взять. Заполняет владелец, подсказки только предлагают.
struct Prep: Codable, Hashable {
    enum Moment: String, Codable, CaseIterable, Identifiable {
        case opening, day, sunset, evening
        var id: String { rawValue }
        var title: String { switch self { case .opening: L("К открытию"); case .day: L("Днём"); case .sunset: L("На закате"); case .evening: L("Вечером") } }
        var icon: String { switch self { case .opening: "sunrise.fill"; case .day: "sun.max.fill"; case .sunset: "sunset.fill"; case .evening: "moon.stars.fill" } }
    }
    enum Ticket: String, Codable, CaseIterable, Identifiable {
        case free, gate, ahead
        var id: String { rawValue }
        var title: String { switch self { case .free: L("Не нужен"); case .gate: L("На месте"); case .ahead: L("Заранее") } }
    }
    var moment: Moment?
    var ticket: Ticket?
    /// За сколько дней до визита купить.
    var lead = 14
    var bought = false
    var bring: [String] = []
    var empty: Bool { moment == nil && ticket == nil && bring.isEmpty }

    /// Что обычно берут в такие места. Это догадка по виду и названию, а не сведения о самом месте.
    static func hints(_ p: Place) -> (moment: Moment?, bring: [String]) {
        let n = p.name.lowercased()
        func has(_ w: String...) -> Bool { w.contains { n.contains($0) } }
        if has("храм", "собор", "базилик", "мечеть", "монастыр", "church", "cathedral", "basilica", "mosque", "temple", "monastery", "catedral", "iglesia", "саграда", "sagrada") { return (.opening, [L("Закрытые плечи"), L("Платок")]) }
        if has("пляж", "beach", "playa", "platja", "plage") { return (.day, [L("Купальник"), L("Полотенце"), L("Крем от солнца")]) }
        return switch p.kind {
        case .view: (.sunset, [L("Кофта"), L("Вода")])
        case .nature: (.opening, [L("Вода"), L("Удобная обувь")])
        case .museum: (.opening, [L("Наушники"), L("Документ")])
        case .sight: (.opening, [L("Вода")])
        case .shop: (.day, [L("Сумка"), L("Наличные")])
        case .food: (.evening, [])
        default: (nil, [])
        }
    }
    /// Минуты для подписи: закат считаем, часы открытия берём, если их вписали.
    static func minute(_ m: Moment, _ p: Place, sunset: Int?) -> Int? { switch m { case .opening: p.opens; case .sunset: sunset.map { max(0, $0 - 40) }; default: nil } }
}

extension Trip {
    /// День, когда пора покупать билет, ГГГГ-ММ-ДД. nil: нечего покупать или у места нет дня.
    func buyBy(_ p: Place) -> String? {
        guard !undated, let q = p.prep, q.ticket == .ahead, !q.bought, let d = dayIndex(of: p.id) else { return nil }
        let utc = TimeZone(secondsFromGMT: 0)!
        return DayText.text(DayText.date(start, tz: utc, plus: d - q.lead), tz: utc)
    }

    /// Та же поездка с чистого листа: маршрут и жильё остаются, а траты, дневник, отметки и покупки нет.
    func again(title: String? = nil) -> Trip {
        var t = self, map: [UUID: UUID] = [:]
        t.id = UUID(); t.isSample = false; t.reminders = false; t.me = nil; t.sos = nil; t.sosCode = nil; t.visa = nil
        if let title { t.title = title }
        for i in t.places.indices { let n = UUID(); map[t.places[i].id] = n; t.places[i].id = n; t.places[i].prep?.bought = false }
        for d in t.days.indices { t.days[d].stops = t.days[d].stops.compactMap { s in map[s.placeID].map { var x = s; x.id = UUID(); x.placeID = $0; return x } } }
        let from = undated ? start : Trip.someday, utc = TimeZone(secondsFromGMT: 0)!, shift = DayText.days(from: start, to: from)
        func move(_ s: String) -> String { DayText.text(DayText.date(s, tz: utc, plus: shift), tz: utc) }
        t.hotels = t.hotels.compactMap { h in map[h.placeID].map { var x = h; x.id = UUID(); x.placeID = $0; x.from = move(h.from); x.to = move(h.to); x.note = ""; return x } }
        t.start = from
        t.people = [Person(name: people.first { $0.id == myID }?.name ?? (Lang.en ? "Me" : "Я"))]
        t.expenses = []; t.transfers = []; t.entries = []; t.polls = []; t.pack = Packing(); t.checked = []
        t.memos = []
        for i in t.shots.indices { t.shots[i].done = false }
        return t
    }
}

/// Готовность поездки: что сделано, что осталось и с чего начать.
struct ReadyItem: Identifiable, Equatable {
    enum Kind: String, CaseIterable { case dates, days, stay, tickets, entry, docs, pack, money }
    var kind: Kind
    var part: Double
    var sub: String
    /// Отмечено руками: «не нужно» или «проверил».
    var skipped = false
    var id: String { kind.rawValue }
    var done: Bool { skipped || part >= 1 }
}

enum Ready {
    /// home: страна дома. Въезд нужен, только если едем в другую.
    static func items(_ t: Trip, home: String?, today: String) -> [ReadyItem] {
        var r: [ReadyItem] = []
        func add(_ k: ReadyItem.Kind, _ p: Double, _ s: String) { r.append(ReadyItem(kind: k, part: min(1, max(0, p)), sub: s, skipped: t.checked.contains(k.rawValue))) }
        add(.dates, t.undated ? 0 : 1, t.undated ? L("Пока только число дней") : RuDate.range(t))

        let full = t.days.filter { !$0.stops.isEmpty }.count, free = t.wishes.contains(.free) && t.days.count > 2 ? 1 : 0
        let loose = t.places.filter { p in p.kind != .stay && p.kind != .move && t.dayIndex(of: p.id) == nil }.count
        let bare = max(0, t.days.count - free - full), all = Double(max(1, t.days.count - free))
        add(.days, bare == 0 && loose > 0 ? 0.9 : Double(full) / all, bare > 0 ? L("Пустых дней: \(bare)") : loose > 0 ? L("Ждут своего дня: \(loose)") : L("Все дни с планом"))

        if t.days.count > 1 {
            let night = (0..<(t.days.count - 1)).filter { d in let s = t.dateText(ofDay: d); return !t.hotels.contains { $0.from <= s && s < $0.to } }.count
            add(.stay, 1 - Double(night) / Double(t.days.count - 1), night == 0 ? L("Все ночи закрыты") : L("Без ночлега: \(Fmt.plural(night, L("ночь"), L("ночи"), L("ночей")))"))
        }
        let need = t.places.filter { $0.prep?.ticket == .ahead }, left = need.filter { $0.prep?.bought != true }
        if !need.isEmpty {
            let first = left.compactMap { p in t.buyBy(p).map { (p, $0) } }.min { $0.1 < $1.1 }
            add(.tickets, 1 - Double(left.count) / Double(need.count), left.isEmpty ? L("Всё куплено") : first.map { $0.1 <= today ? L("Пора: \($0.0.name)") : L("\($0.0.name), до \(day($0.1))") } ?? L("Купить: \(left.count)"))
        }
        if let c = t.code, let home, c != home { add(.entry, t.visa == nil ? 0 : 1, t.visa == nil ? L("Проверь визу и правила страны") : L("Проверено")) }
        add(.docs, 0, t.checked.contains("docs") ? L("Проверено") : L("Паспорт, страховка и билеты под рукой"))
        let things = t.pack.things(PackContext(days: t.days.count)).filter(\.packs), in0 = things.filter { t.pack.has($0) }.count
        add(.pack, Double(in0) / Double(max(1, things.count)), L("Собрано \(in0) из \(things.count)"))
        add(.money, t.budget == nil ? 0 : 1, t.budget == nil ? L("Сколько готов потратить") : Money.text(t.budget!, t.currency))
        return r
    }
    static func total(_ i: [ReadyItem]) -> Double { i.isEmpty ? 1 : i.reduce(0) { $0 + ($1.done ? 1 : $1.part) } / Double(i.count) }
    /// Первым то, что держит остальное. Горящий билет важнее всего, чемодан раньше чем за четыре дня не торопим.
    static func next(_ i: [ReadyItem], trip t: Trip, today: String) -> ReadyItem? {
        let open = i.filter { !$0.done }
        if let x = open.first(where: { $0.kind == .tickets }), t.places.contains(where: { t.buyBy($0).map { $0 <= today } ?? false }) { return x }
        let soon = !t.undated && DayText.days(from: today, to: t.start) <= 4
        return open.first { $0.kind != .pack || soon } ?? open.first
    }
    static func day(_ s: String) -> String { let u = TimeZone(secondsFromGMT: 0)!; return RuDate.long(DayText.date(s, tz: u), u) }
}

/// Почему план такой: считаем по самому плану, поэтому после правок объяснение не врёт.
enum Why {
    struct Line: Identifiable, Equatable { var icon: String; var text: String; var bad = false; var id: String { icon + text } }

    static func day(_ t: Trip, _ d: Int, sunset: Int? = nil) -> [Line] {
        let items = t.items(d)
        guard !items.isEmpty else { return [Line(icon: "beach.umbrella.fill", text: t.wishes.contains(.free) ? L("Оставлен свободным, как ты просил") : L("Пока пусто"))] }
        var r: [Line] = []
        let p = items.map(\.place).filter { $0.kind != .move }
        if p.count > 1 {
            let far = p.flatMap { a in p.map { Planner.distance(a.coord, $0.coord) } }.max() ?? 0
            r.append(far < 40 ? Line(icon: "scope", text: L("Всё рядом: между крайними точками \(Fmt.km(far))")) : Line(icon: "arrow.left.and.right", text: L("Дальний день: между крайними точками \(Fmt.km(far))"), bad: far > 150))
            if let b = better(items) { r.append(Line(icon: "arrow.triangle.swap", text: L("Порядок можно сократить на \(Fmt.km(b.saved))"), bad: true)) }
        }
        let start = items[0].stop.start
        if t.wishes.contains(.late), (600...690).contains(start) { r.append(Line(icon: "moon.zzz.fill", text: L("Начинаем в \(Fmt.time(start)): ты просил поздний старт"))) }
        if t.wishes.contains(.early), start <= 510 { r.append(Line(icon: "sunrise.fill", text: L("Начинаем в \(Fmt.time(start)): ты просил ранний старт"))) }
        if let sunset { for e in items where e.place.kind == .view || e.place.prep?.moment == .sunset { if e.stop.start - 20 <= sunset, sunset <= e.stop.end + 20 { r.append(Line(icon: "sunset.fill", text: L("\(e.place.name): попадаешь на закат"))) } else if e.place.prep?.moment == .sunset { r.append(Line(icon: "sunset", text: L("\(e.place.name): закат в \(Fmt.time(sunset)), а ты там в \(Fmt.time(e.stop.start))"), bad: true)) } } }
        for i in items.indices { if let c = Planner.conflict(items, i) { r.append(Line(icon: "exclamationmark.triangle.fill", text: "\(items[i].place.name): \(c.text)", bad: true)) } }
        return r
    }
    /// Можно ли переставить: аэропорт, отель, еда, закат и закреплённое время держатся своих мест, двигаем только прогулочное.
    static func free(_ e: Item) -> Bool { [.sight, .museum, .nature, .shop, .other].contains(e.place.kind) && !e.stop.locked && e.place.prep?.moment == nil && e.place.opens == nil }
    /// Порядок короче нынешнего и сколько он сберегает. nil: переставлять незачем.
    static func better(_ items: [Item]) -> (order: [Int], saved: Double)? {
        let slots = items.indices.filter { free(items[$0]) }
        guard slots.count > 1, items.count > 2 else { return nil }
        let n = items.count, c = items.map(\.place.coord)
        var m = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        for a in 0..<n { for b in 0..<n where a < b { m[a][b] = Planner.distance(c[a], c[b]) * 1.3; m[b][a] = m[a][b] } }
        func km(_ o: [Int]) -> Double { var s = 0.0; for i in 1..<n { s += m[o[i - 1]][o[i]] }; return s }
        let now = Array(0..<n)
        var best = now, low = km(now)
        // Меняем местами пары, пока становится короче: день небольшой, этого хватает.
        var moved = true, turns = 0
        while moved, turns < 40 {
            moved = false; turns += 1
            for a in slots.indices { for b in slots.indices where b > a {
                var swap = best; swap.swapAt(slots[a], slots[b])
                var turn = best; let part = slots[a...b].map { best[$0] }.reversed(); for (i, v) in zip(slots[a...b], part) { turn[i] = v }
                for o in [swap, turn] { let k = km(o); if k < low - 0.05 { best = o; low = k; moved = true } }
            } }
        }
        let saved = km(now) - low
        return saved > 1.5 && saved > km(now) * 0.15 ? (best, saved) : nil
    }

    /// Почему место осталось без дня.
    static func left(_ p: Place, _ t: Trip) -> Line {
        let away = t.days.indices.flatMap { t.items($0) }.map { Planner.distance($0.place.coord, p.coord) }.min()
        if let away, away > 60 { return Line(icon: "arrow.left.and.right", text: L("Далеко от остальных: \(Fmt.km(away))")) }
        if t.wishes.contains(.calm), t.days.allSatisfy({ $0.stops.count >= 3 || $0.stops.isEmpty }) { return Line(icon: "leaf.fill", text: L("В днях уже по три места, а ты просил спокойный темп")) }
        let big: Set<PlaceKind> = [.sight, .museum]
        if t.wishes.contains(.one), big.contains(p.kind), t.days.indices.allSatisfy({ d in t.days[d].stops.isEmpty || t.items(d).contains { big.contains($0.place.kind) } }) { return Line(icon: "star.fill", text: L("В каждом дне уже есть одно большое место")) }
        if let d = TripBuilder.best(p, in: t) { return Line(icon: "calendar.badge.plus", text: L("Есть свободное время в день \(d + 1)")) }
        return Line(icon: "clock.badge.xmark", text: L("Не хватило свободного времени"))
    }
}
