import Foundation

// MARK: голосование

struct PollOption: Codable, Identifiable, Hashable { var id = UUID(); var title: String; var placeID: UUID?; var votes: Set<UUID> = [] }
struct Poll: Codable, Identifiable, Hashable {
    var id = UUID()
    var question: String
    var options: [PollOption]
    /// Один человек, один голос. Повторное касание снимает.
    mutating func vote(_ who: UUID, for option: UUID) {
        for i in options.indices { if options[i].id == option { if options[i].votes.remove(who) == nil { options[i].votes.insert(who) } } else { options[i].votes.remove(who) } }
    }
    var winner: PollOption? {
        let m = options.map(\.votes.count).max() ?? 0
        let top = options.filter { $0.votes.count == m }
        return m > 0 && top.count == 1 ? top[0] : nil
    }
}

struct Shot: Codable, Identifiable, Hashable { var id = UUID(); var title: String; var placeID: UUID?; var done = false }

enum ShotIdeas {
    static func make(_ t: Trip) -> [Shot] {
        var seen = Set<UUID>()
        return t.days.indices.flatMap { t.items($0) }.filter { seen.insert($0.place.id).inserted }.compactMap { e -> Shot? in
            let s: String? = switch e.place.kind {
            case .view: L("Панорама с человеком спиной, потом таймлапс, пока гаснет небо")
            case .sight: L("Снизу вверх с широким углом, потом одна деталь крупно")
            case .food, .cafe: L("Крупно: руки, еда, пар. Камера на столе")
            case .museum: L("Проход по залу со спины, без вспышки")
            case .nature: L("Шаги и трава крупно, потом общий план")
            case .shop: L("Ряды и руки продавца")
            case .stay: L("Открывается дверь номера, вид из окна")
            case .move: L("Табло, крыло в окне")
            case .other: nil
            }
            return s.map { Shot(title: $0, placeID: e.place.id) }
        }
    }
}

// MARK: План Б

struct Swap: Equatable { var out: Item; var into: Place }

enum PlanB {
    /// Чем заменить одно место: ближайшие, которых в этом дне нет и которые в это время открыты.
    static func options(_ e: Item, in items: [Item], pool: [Place], limit: Int = 6, km: Double = 15) -> [Place] {
        let used = Set(items.map(\.place.id))
        var r: [Place] = []
        for p in pool.sorted(by: { Planner.distance($0.coord, e.place.coord) < Planner.distance($1.coord, e.place.coord) }) {
            guard r.count < limit else { break }
            guard !used.contains(p.id), (p.opens ?? 0) <= e.stop.start, (p.closes ?? 1440) >= e.stop.start + 30, Planner.distance(p.coord, e.place.coord) < km,
                  !items.contains(where: { $0.place.name == p.name }), !r.contains(where: { $0.name == p.name }) else { continue }
            r.append(p)
        }
        return r
    }
    static let indoor: Set<PlaceKind> = [.museum, .food, .cafe, .shop]
    /// Чем заменить: ближайшие места, которых в этом дне ещё нет.
    static func swaps(_ items: [Item], remove: (Item) -> Bool, pool: [Place], km: Double = 15) -> [Swap] {
        var used = Set(items.map(\.place.id)), r: [Swap] = []
        for e in items where !e.stop.locked && remove(e) {
            let c = pool.filter { p in !used.contains(p.id) && (p.opens ?? 0) <= e.stop.start && (p.closes ?? 1440) >= e.stop.start + 30 && Planner.distance(p.coord, e.place.coord) < km }
            guard let best = c.min(by: { Planner.distance($0.coord, e.place.coord) < Planner.distance($1.coord, e.place.coord) }) else { continue }
            used.insert(best.id)
            r.append(Swap(out: e, into: best))
        }
        return r
    }
    static func apply(_ s: [Swap], to items: [Item]) -> [Item] {
        let r = items.map { e -> Item in
            guard let x = s.first(where: { $0.out.id == e.id }) else { return e }
            var stop = e.stop
            stop.placeID = x.into.id
            if let c = x.into.closes { stop.duration = max(Planner.shortest, min(stop.duration, c - stop.start)) }
            return Item(stop: stop, place: x.into)
        }
        return Planner.settle(r, from: 0)
    }
}

// MARK: импорт

enum Importer {
    enum Found: Equatable { case place(String, Coord), name(String), short(URL) }

    static func parse(_ text: String) -> [Found] {
        var r: [Found] = []
        for raw in text.components(separatedBy: .newlines) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            var links: [URL] = []
            while let m = line.range(of: #"https?://[^\s<>"]+"#, options: .regularExpression) {
                if let u = URL(string: String(line[m])) { links.append(u) }
                line.removeSubrange(m)
            }
            line = clean(line)
            for u in links {
                if !isList(u), let p = link(u) { if case .place(let n, let c) = p { r.append(.place(n.isEmpty ? (line.isEmpty ? L("Место") : line) : n, c)) } else { r.append(p) } } else if u.host()?.contains("goo.gl") == true || u.host()?.contains("maps.apple") == true || isList(u) { r.append(.short(u)) }
            }
            if links.isEmpty, line.filter(\.isLetter).count >= 3, line.count <= 90 { r.append(.name(line)) }
        }
        var seen = Set<String>()
        return r.filter { seen.insert("\($0)").inserted }
    }

    /// Убирает номера, точки списков и галочки в начале строки.
    static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: #"^[\s\-–—•*·▪️✅📍☐☑️]+|^\d{1,2}[.)]\s+"#, with: "", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " \t-–—:;,"))
    }

    /// Ссылка на сохранённый список Google, а не на одно место.
    static func isList(_ u: URL) -> Bool {
        let s = u.absoluteString
        return u.host()?.contains("google.") == true && (s.contains("/placelists/") || s.range(of: #"!11m\d+!2s"#, options: .regularExpression) != nil)
    }

    /// Google Карты и Apple Карты.
    static func link(_ u: URL) -> Found? {
        let s = u.absoluteString, q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ n: String) -> String? { q.first { $0.name == n }?.value }
        func pair(_ x: String?) -> Coord? {
            let p = (x ?? "").split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            return p.count == 2 && abs(p[0]) <= 90 && abs(p[1]) <= 180 ? Coord(lat: p[0], lon: p[1]) : nil
        }
        func find(_ re: String) -> Coord? {
            guard let r = try? NSRegularExpression(pattern: re), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let a = Range(m.range(at: 1), in: s), let b = Range(m.range(at: 2), in: s), let x = Double(s[a]), let y = Double(s[b]) else { return nil }
            return Coord(lat: x, lon: y)
        }
        guard let host = u.host()?.lowercased(), host.contains("google.") || host.contains("apple.com") else { return nil }
        var name = ""
        if let i = u.pathComponents.firstIndex(of: "place"), i + 1 < u.pathComponents.count { name = u.pathComponents[i + 1].replacingOccurrences(of: "+", with: " ") }
        if let x = value("q") ?? value("query") ?? value("name"), pair(x) == nil { name = x.replacingOccurrences(of: "+", with: " ") }
        let c = find(#"!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)"#) ?? pair(value("ll")) ?? pair(value("coordinate")) ?? pair(value("q")) ?? pair(value("query")) ?? find(#"@(-?\d+\.\d+),(-?\d+\.\d+)"#)
        if let c { return .place(name, c) }
        return name.isEmpty ? nil : .name(name)
    }
}

// MARK: объединение поездок

enum Merger {
    /// Для отправки: без фото, документов и личных отметок. «Я» получает имя.
    static func outgoing(_ t: Trip, name: String) -> Trip {
        var x = t
        if let i = x.people.firstIndex(where: { $0.id == t.myID }) { x.people[i].name = name }
        x.me = nil
        x.entries = []
        for i in x.places.indices { x.places[i].photo = nil }
        x.pack = Packing()
        x.visa = nil
        x.reminders = false
        x.cover = nil
        x.note = ""
        x.memos = []
        x.checked = []
        return x
    }

    /// Добавляет всё новое и берёт изменения из файла. Свои дневник, чемодан и напоминания не трогает.
    static func merge(_ mine: Trip, with file: Trip) -> Trip {
        var r = mine
        func join<T: Identifiable>(_ a: [T], _ b: [T]) -> [T] { a.map { x in b.first { $0.id == x.id } ?? x } + b.filter { x in !a.contains { $0.id == x.id } } }
        r.places = join(mine.places, file.places)
        for i in r.places.indices where r.places[i].photo == nil { r.places[i].photo = mine.place(r.places[i].id)?.photo }
        r.expenses = file.currency == mine.currency ? join(mine.expenses, file.expenses) : mine.expenses
        r.transfers = file.currency == mine.currency ? join(mine.transfers, file.transfers) : mine.transfers
        r.shots = join(mine.shots, file.shots)
        r.hotels = join(mine.hotels, file.hotels)
        r.links = join(mine.links, file.links)
        r.people = mine.people + file.people.filter { x in !mine.people.contains { $0.id == x.id } }
        if file.start == mine.start {
            while r.days.count < file.days.count { r.days.append(TripDay()) }
            let incoming = Set(file.days.flatMap(\.stops).map(\.id))
            for d in r.days.indices {
                let own = r.days[d].stops.filter { !incoming.contains($0.id) }
                r.days[d].stops = (own + (file.days.indices.contains(d) ? file.days[d].stops : [])).sorted { $0.start < $1.start }
            }
        }
        if file.start == mine.start, !file.cities.isEmpty { r.cities = file.cities; r.level() }
        for p in file.polls {
            guard let i = r.polls.firstIndex(where: { $0.id == p.id }) else { r.polls.append(p); continue }
            for o in p.options {
                if let k = r.polls[i].options.firstIndex(where: { $0.id == o.id }) {
                    // Свой голос главнее того, что в файле, а чужие берём из файла.
                    let me = mine.myID
                    r.polls[i].options[k].votes = r.polls[i].options[k].votes.filter { $0 == me }.union(o.votes.filter { $0 != me })
                } else { r.polls[i].options.append(o) }
            }
        }
        return r
    }
}

// MARK: тексты для блога

enum Story {
    static func description(_ t: Trip) -> String {
        var s = "\(t.title), \(Fmt.plural(t.days.count, L("день"), L("дня"), L("дней")))\n"
        for d in t.days.indices where !t.days[d].stops.isEmpty {
            let names = t.items(d).filter { $0.place.kind != .move && $0.place.kind != .stay }.map(\.place.name)
            if !names.isEmpty { s += L("\nДень \(d + 1): \(names.joined(separator: ", "))") }
        }
        let notes = t.entries.sorted { ($0.date, $0.minute ?? 0) < ($1.date, $1.minute ?? 0) }.compactMap { $0.text.isEmpty ? nil : $0.text }
        if let n = notes.first { s += "\n\n\(n)" }
        return s
    }
    static func places(_ t: Trip) -> String {
        t.places.filter { $0.kind != .move && $0.kind != .stay }.map { p in
            let q = p.name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            return "\(p.name)\nhttps://maps.apple.com/?ll=\(p.coord.lat),\(p.coord.lon)&q=\(q)"
        }.joined(separator: "\n\n")
    }
    /// Черновик ролика: время и что в кадре.
    static func script(_ t: Trip) -> [(String, String)] {
        var r = [("0:00", L("Глобус, перелёт к точке: \(t.title)"))], at = 6
        for d in t.days.indices {
            let e = t.items(d).filter { $0.place.kind != .move && $0.place.kind != .stay }
            guard !e.isEmpty else { continue }
            let note = t.entries.first { $0.date == t.dateText(ofDay: d) }
            r.append((String(format: "%d:%02d", at / 60, at % 60), L("День \(d + 1): \(e.prefix(4).map(\.place.name).joined(separator: ", "))") + (note.map { $0.title.isEmpty ? "" : L(". Голос за кадром: «\($0.title)»") } ?? "")))
            at += 12
        }
        r.append((String(format: "%d:%02d", at / 60, at % 60), L("Маршрут целиком и список мест в описании")))
        return r
    }
}
