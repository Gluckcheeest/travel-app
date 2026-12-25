import Foundation
import Observation

struct Toast: Identifiable, Equatable { let id = UUID(); var text: String; var undo: Bool }

@Observable
final class Store {
    private(set) var trips: [Trip] = []
    private(set) var currentID: UUID?
    private(set) var world = World()
    /// Поездка, которую открыли из файла друга.
    var incoming: Trip?
    private(set) var clips: [Clip] = []
    /// Присланное через «Поделиться».
    var inbox: String?
    var toast: Toast?
    var now = Date()
    @ObservationIgnored var fixedNow: Date?
    @ObservationIgnored private var previous: ([Trip], UUID?, World)?
    @ObservationIgnored private let memoryOnly: Bool

    private struct Saved: Codable { var trips: [Trip]; var current: UUID?; var world: World?; var clips: [Clip]? }
    private static var file: URL {
        let dir = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "trips.json")
    }

    init(memoryOnly: Bool = false) {
        self.memoryOnly = memoryOnly
        guard !memoryOnly, let data = try? Data(contentsOf: Self.file) else { return }
        if let s = try? JSONDecoder().decode(Saved.self, from: data) {
            trips = s.trips
            currentID = s.current
            world = s.world ?? World()
            clips = s.clips ?? []
            Media.clean(keeping: Set(trips.flatMap(\.entries).flatMap(\.photos) + trips.flatMap(\.places).compactMap(\.photo) + clips.filter { $0.source == .own }.map(\.ref) + world.files))
        } else {
            // Файл не читается: откладываем копию, чтобы новая запись его не стёрла.
            let copy = Self.file.deletingLastPathComponent().appending(path: "trips-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.copyItem(at: Self.file, to: copy)
        }
    }

    var trip: Trip? { trips.first { $0.id == currentID } ?? trips.first }

    func tick() {
        now = fixedNow ?? Date()
        if !memoryOnly { Outside.shared.push(trip, now: now) }
    }

    // MARK: изменения

    private func save() {
        guard !memoryOnly else { return }
        do {
            try JSONEncoder().encode(Saved(trips: trips, current: currentID, world: world, clips: clips)).write(to: Self.file, options: .atomic)
        } catch {
            toast = Toast(text: "Не удалось сохранить. Проверь свободное место на телефоне", undo: false)
        }
        Reminders.schedule(trip, now: now)
        Outside.shared.push(trip, now: now)
    }

    func change(_ message: String?, _ body: (inout Trip) -> Void) {
        guard let i = trips.firstIndex(where: { $0.id == trip?.id }) else { return }
        previous = (trips, currentID, world)
        body(&trips[i])
        toast = message.map { Toast(text: $0, undo: true) }
        save()
    }

    func changeWorld(_ message: String?, _ body: (inout World) -> Void) {
        previous = (trips, currentID, world)
        body(&world)
        toast = message.map { Toast(text: $0, undo: true) }
        save()
    }

    /// Обновляет такую же поездку или добавляет её отдельно.
    func accept(_ t: Trip, merge: Bool, me: UUID) {
        previous = (trips, currentID, world)
        if merge, let i = trips.firstIndex(where: { $0.id == t.id }) { trips[i] = Merger.merge(trips[i], with: t); currentID = t.id } else {
            var x = t
            if trips.contains(where: { $0.id == t.id }) { x.id = UUID() }
            x.me = me
            x.isSample = false
            trips.append(x)
            currentID = x.id
        }
        toast = Toast(text: merge ? "План обновлён" : "«\(t.title)» добавлена", undo: true)
        save()
    }

    func undo() {
        guard let p = previous else { return }
        trips = p.0
        currentID = p.1
        world = p.2
        previous = nil
        toast = nil
        save()
    }

    func add(_ t: Trip) { trips.append(t); currentID = t.id; toast = nil; save() }
    func select(_ id: UUID) { currentID = id; toast = nil; save() }

    func addSample() {
        let tz = TimeZone(identifier: "Europe/Madrid")!
        let yesterday = DayText.calendar(tz).date(byAdding: .day, value: -1, to: now) ?? now
        add(Sample.trip(start: DayText.text(yesterday, tz: tz)))
    }

    func deleteTrip(_ id: UUID) {
        previous = (trips, currentID, world)
        let name = trips.first { $0.id == id }?.title ?? ""
        trips.removeAll { $0.id == id }
        if currentID == id { currentID = trips.first?.id }
        toast = Toast(text: "«\(name)» удалена", undo: true)
        save()
    }

    func setStops(_ items: [Item], day: Int, message: String) {
        change(message) { $0.days[day].stops = items.map(\.stop) }
    }

    func toggleLock(_ id: UUID, day: Int) {
        change(nil) { t in
            guard let i = t.days[day].stops.firstIndex(where: { $0.id == id }) else { return }
            t.days[day].stops[i].locked.toggle()
        }
    }

    func removeStop(_ id: UUID, day: Int) {
        change("Убрано из плана. Место осталось в «Местах»") { $0.days[day].stops.removeAll { $0.id == id } }
    }

    func removePlace(_ id: UUID) {
        change("Место удалено") { t in
            t.places.removeAll { $0.id == id }
            t.hotels.removeAll { $0.placeID == id }
            for d in t.days.indices { t.days[d].stops.removeAll { $0.placeID == id } }
        }
    }

    /// Сохраняет место и, если указан день, ставит его в первое свободное окно.
    @discardableResult
    func plan(_ place: Place, day: Int?) -> Bool {
        guard let t = trip else { return false }
        guard let day, t.days.indices.contains(day) else {
            change("«\(place.name)» в «Местах»") { t in if t.place(place.id) == nil { t.places.append(place) } }
            return true
        }
        var after = t.days[day].begins ?? 540
        if case .during(let d) = t.phase(at: now), d == day { after = max(after, DayText.minute(now, tz: t.timeZone) + 10) }
        let start = Planner.slot(t.items(day), for: place, duration: place.kind.usualStay, after: after)
            ?? Planner.slot(t.items(day), for: place, duration: 30, after: after)
        guard let start else {
            change("В этот день нет свободного окна. «\(place.name)» в «Местах»") { t in if t.place(place.id) == nil { t.places.append(place) } }
            return false
        }
        let full = Planner.slot(t.items(day), for: place, duration: place.kind.usualStay, after: after) != nil
        change("«\(place.name)»: день \(day + 1), \(Fmt.time(start))") { t in
            if t.place(place.id) == nil { t.places.append(place) }
            t.days[day].stops.append(Stop(placeID: place.id, start: start, duration: full ? place.kind.usualStay : 30))
            t.days[day].stops.sort { $0.start < $1.start }
        }
        return true
    }

    func update(place: Place, stop: Stop?, from: Int?, to: Int?) {
        change("Сохранено") { t in
            if let i = t.places.firstIndex(where: { $0.id == place.id }) { t.places[i] = place }
            guard let stop, let from, let to, t.days.indices.contains(from), t.days.indices.contains(to) else { return }
            t.days[from].stops.removeAll { $0.id == stop.id }
            t.days[to].stops.append(stop)
            t.days[to].stops.sort { $0.start < $1.start }
        }
    }

    func rename(_ title: String) {
        let s = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, s != trip?.title else { return }
        change(nil) { $0.title = s }
    }

    /// Меняет даты. Места из убранных дней остаются в «Местах».
    func resize(start: String, count: Int) {
        guard let t = trip, t.start != start || t.days.count != count else { return }
        let lost = t.days.dropFirst(count).reduce(0) { $0 + $1.stops.count }
        change(lost > 0 ? "Даты изменены. Без дня осталось: \(lost)" : "Даты изменены") { t in
            t.start = start
            if t.days.count > count { t.days.removeLast(t.days.count - count) }
            while t.days.count < count { t.days.append(TripDay()) }
        }
    }

    /// Начало дня: открытые места до первого закреплённого сдвигаются.
    func begin(day: Int, at minute: Int) {
        guard let t = trip, t.days.indices.contains(day) else { return }
        let moved = Planner.begin(t.items(day), at: minute)
        change(moved == nil && !t.days[day].stops.isEmpty ? "Первое место закреплено, его время не меняю" : nil) { t in
            t.days[day].begins = minute
            if let moved { t.days[day].stops = moved.map(\.stop) }
        }
    }
    func travel(_ stop: UUID, day: Int, by: Leg.Mode?) {
        change(nil) { t in if let i = t.days[day].stops.firstIndex(where: { $0.id == stop }) { t.days[day].stops[i].by = by } }
    }

    // MARK: отели

    func saveHotel(_ h: Hotel, place: Place) {
        change("Сохранено: \(Fmt.plural(h.nights, "ночь", "ночи", "ночей"))") { t in
            if t.place(place.id) == nil { t.places.append(place) }
            if let i = t.hotels.firstIndex(where: { $0.id == h.id }) { t.hotels[i] = h } else { t.hotels.append(h) }
        }
    }
    func deleteHotel(_ id: UUID) { change("Проживание убрано. Место осталось в «Местах»") { $0.hotels.removeAll { $0.id == id } } }

    // MARK: коллекция

    var today: String { DayText.text(now, tz: .current) }
    func keep(_ places: [Place], list: UUID? = nil) {
        let fresh = places.filter { !world.shelf.has($0) }.count
        let to = list.flatMap { l in world.shelf.lists.first { $0.id == l }?.title }
        changeWorld(fresh == 0 && list == nil ? "Уже в коллекции" : "В \(to.map { "«\($0)»" } ?? "коллекции"): \(Fmt.plural(places.count, "место", "места", "мест"))") { $0.shelf.add(places, date: today, list: list) { Atlas.country(at: $0) } }
    }
    @discardableResult
    func newList(_ title: String, folder: String? = nil) -> UUID {
        let l = SpotList(title: title, folder: folder, created: today)
        changeWorld(nil) { $0.shelf.lists.append(l) }
        return l.id
    }

    // MARK: лента

    func addClip(_ c: Clip) { clips.removeAll { $0.source == c.source && $0.ref == c.ref }; clips.insert(c, at: 0); toast = Toast(text: "Видео в ленте", undo: false); save() }
    func changeClip(_ id: UUID, _ body: (inout Clip) -> Void) { if let i = clips.firstIndex(where: { $0.id == id }) { body(&clips[i]); save() } }
    func removeClip(_ id: UUID) { clips.removeAll { $0.id == id }; toast = Toast(text: "Видео убрано из ленты", undo: false); save() }
    /// Сколько ссылок оказались роликами.
    @MainActor
    func addClips(_ links: [URL], trip: Trip) async -> Int {
        var n = 0
        for u in links.prefix(10) {
            guard var c = await ClipLoader.load(u) else { continue }
            c.code = trip.code
            c.date = DayText.text(now, tz: .current)
            if let old = clips.first(where: { $0.source == c.source && $0.ref == c.ref }) { c.places = old.places }
            addClip(c); n += 1
        }
        return n
    }
    func savePlaces(_ list: [Place]) {
        // Свои номера, чтобы место из коллекции могло лежать в нескольких поездках.
        let list = list.map { p in var x = p; x.id = UUID(); x.list = nil; return x }
        change("Добавлено: \(Fmt.plural(list.count, "место", "места", "мест"))") { t in t.places += list.filter { n in !t.places.contains { $0.name == n.name && Planner.distance($0.coord, n.coord) < 0.05 } } }
    }

    // MARK: бюджет

    func saveExpense(_ e: Expense) {
        change(trip?.expenses.contains { $0.id == e.id } == true ? "Трата изменена" : "Записано: \(Money.text(e.amount, e.currency))") { t in
            if let i = t.expenses.firstIndex(where: { $0.id == e.id }) { t.expenses[i] = e } else { t.expenses.append(e) }
        }
    }

    func deleteExpense(_ id: UUID) { change("Трата удалена") { $0.expenses.removeAll { $0.id == id } } }

    /// factor: сколько новой валюты стоит единица прежней. Старые траты пересчитываются.
    func setBudget(_ budget: Double?, currency: String, factor: Double) {
        change("Бюджет сохранён") { t in
            t.budget = budget
            guard currency != t.currency, factor > 0 else { return }
            t.currency = currency
            for i in t.expenses.indices { t.expenses[i].rate = t.expenses[i].currency == currency ? 1 : t.expenses[i].rate * factor }
            for i in t.transfers.indices { t.transfers[i].amount *= factor }
        }
    }

    func setPeople(_ p: [Person]) { change(nil) { $0.people = p } }

    func settle(from: UUID, to: UUID, amount: Double) {
        change("Долг закрыт") { t in t.transfers.append(Transfer(from: from, to: to, amount: amount, date: DayText.text(now, tz: t.timeZone))) }
    }

    // MARK: дневник

    func saveEntry(_ e: Entry) {
        change("Запись сохранена") { t in
            if let i = t.entries.firstIndex(where: { $0.id == e.id }) { t.entries[i] = e } else { t.entries.append(e) }
        }
    }

    func addEntries(_ list: [Entry], message: String) { change(message) { $0.entries.append(contentsOf: list) } }
    func deleteEntry(_ id: UUID) { change("Запись удалена") { $0.entries.removeAll { $0.id == id } } }

    func setReminders(_ on: Bool) { change(nil) { $0.reminders = on } }
}
