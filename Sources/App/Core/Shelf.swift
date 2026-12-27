import Foundation

/// Место в общей коллекции, вне поездок.
struct Spot: Codable, Identifiable, Hashable {
    var place: Place
    var code: String?
    /// ГГГГ-ММ-ДД
    var added: String
    var lists: Set<UUID> = []
    /// Ролик, статья или список, откуда место пришло. nil: добавлено руками.
    var origin: UUID?
    /// Где ещё встретилось это же место.
    var also: [UUID]?
    var origins: [UUID] { [origin].compactMap { $0 } + (also ?? []) }
    var id: UUID { place.id }
}

struct SpotList: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var folder: String?
    var created: String
    var cover: String?
}

struct Shelf: Codable, Hashable {
    enum Sort: String, CaseIterable, Identifiable {
        case recent, name, size, created, manual
        var id: String { rawValue }
        var title: String { switch self { case .recent: L("Недавние"); case .name: L("По алфавиту"); case .size: L("Больше мест"); case .created: L("Новые списки"); case .manual: L("Свой порядок") } }
    }
    var spots: [Spot] = []
    var lists: [SpotList] = []
    var origins: [Origin] = []

    func origin(_ s: Spot) -> Origin? { s.origin.flatMap { o in origins.first { $0.id == o } } }
    func origins(_ s: Spot) -> [Origin] { s.origins.compactMap { o in origins.first { $0.id == o } } }
    func sources(_ s: Spot) -> Set<String> { let k = Set(origins(s).map(\.kind.rawValue)); return k.isEmpty ? [SpotFilter.hand] : k }
    func spots(from id: UUID) -> [Spot] { spots.filter { $0.origins.contains(id) } }

    /// «Casa Batllo» из ролика и «Casa Batlló» из статьи это одно место.
    static func same(_ a: Place, _ b: Place) -> Bool {
        let d = abs(a.coord.lat - b.coord.lat) > 0.002 ? 1 : Planner.distance(a.coord, b.coord)
        if a.name == b.name { return d < 0.05 }
        return d < 0.12 && Set(LocalWord.fold(a.name)) == Set(LocalWord.fold(b.name)) && !LocalWord.fold(a.name).isEmpty
    }
    func has(_ p: Place) -> Bool { spots.contains { Shelf.same($0.place, p) } }
    func spots(in list: UUID) -> [Spot] { spots.filter { $0.lists.contains(list) } }
    var unsorted: [Spot] { spots.filter(\.lists.isEmpty) }
    var folders: [String] { Array(Set(lists.compactMap(\.folder))).sorted() }

    /// Добавляет новые места, уже сохранённым дописывает список. Возвращает, сколько новых.
    @discardableResult
    mutating func add(_ places: [Place], date: String, list: UUID? = nil, origin: Origin? = nil, code: (Coord) -> String?) -> Int {
        var n = 0
        if let origin, !origins.contains(where: { $0.id == origin.id }) { origins.insert(origin, at: 0) }
        for p in places {
            if let i = spots.firstIndex(where: { Shelf.same($0.place, p) }) {
                if let list { spots[i].lists.insert(list) }
                if let o = origin?.id, !spots[i].origins.contains(o) { if spots[i].origin == nil { spots[i].origin = o } else { spots[i].also = (spots[i].also ?? []) + [o] } }
                continue
            }
            var x = p
            x.id = UUID()
            x.list = nil
            spots.append(Spot(place: x, code: code(p.coord), added: date, lists: list.map { [$0] } ?? [], origin: origin?.id))
            n += 1
        }
        return n
    }

    func sorted(_ s: Sort) -> [SpotList] {
        func last(_ l: SpotList) -> String { spots(in: l.id).map(\.added).max() ?? l.created }
        switch s {
        case .recent: return lists.sorted { (last($0), $0.title) > (last($1), $1.title) }
        case .name: return lists.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .size: return lists.sorted { spots(in: $0.id).count > spots(in: $1.id).count }
        case .manual: return lists
        case .created: return lists.sorted { $0.created > $1.created }
        }
    }

    mutating func duplicate(_ id: UUID, date: String) -> UUID? {
        guard var l = lists.first(where: { $0.id == id }) else { return nil }
        l.id = UUID(); l.title += L(", копия"); l.created = date
        lists.append(l)
        for i in spots.indices where spots[i].lists.contains(id) { spots[i].lists.insert(l.id) }
        return l.id
    }

    /// Источник убираем, места остаются.
    mutating func remove(origin id: UUID) {
        origins.removeAll { $0.id == id }
        for i in spots.indices where spots[i].origins.contains(id) { let r = spots[i].origins.filter { $0 != id }; spots[i].origin = r.first; spots[i].also = r.count > 1 ? Array(r.dropFirst()) : nil }
    }
    /// Неразобранное одним нажатием: на каждый город свой список. Возвращает, сколько списков.
    mutating func sortByTown(date: String, town: (Coord) -> Town?) -> Int {
        var made = Set<UUID>()
        for i in spots.indices where spots[i].lists.isEmpty {
            guard let t = town(spots[i].place.coord) else { continue }
            let l: SpotList
            if let x = lists.first(where: { $0.title == t.name }) { l = x } else { l = SpotList(title: t.name, created: date); lists.append(l) }
            spots[i].lists.insert(l.id); made.insert(l.id)
        }
        return made.count
    }

    /// Места остаются в коллекции.
    mutating func remove(list id: UUID) {
        lists.removeAll { $0.id == id }
        for i in spots.indices { spots[i].lists.remove(id) }
    }
}

extension Shelf {
    /// В старом файле источников нет.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        spots = try c.decodeIfPresent([Spot].self, forKey: .spots) ?? []
        lists = try c.decodeIfPresent([SpotList].self, forKey: .lists) ?? []
        origins = try c.decodeIfPresent([Origin].self, forKey: .origins) ?? []
    }
}
