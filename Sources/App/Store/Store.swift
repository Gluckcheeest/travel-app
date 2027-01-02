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
    /// Файл копии, который открыли из «Файлов».
    var incomingBackup: URL?
    /// Присланное через «Поделиться».
    var inbox: String?
    var toast: Toast?
    var now = Date()
    @ObservationIgnored var fixedNow: Date?
    @ObservationIgnored private var previous: ([Trip], UUID?, World)?
    @ObservationIgnored private let memoryOnly: Bool
    @ObservationIgnored private var sharing: Task<Void, Never>?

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
            Media.clean(keeping: Set(mediaNames).union(Drafts.files))
        } else {
            // Файл не читается: откладываем копию, чтобы новая запись его не стёрла.
            let copy = Self.file.deletingLastPathComponent().appending(path: "trips-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.copyItem(at: Self.file, to: copy)
        }
    }

    var trip: Trip? { trips.first { $0.id == currentID } ?? trips.first }

    func tick() {
        now = fixedNow ?? Date()
        if !memoryOnly { Outside.shared.push(trip, now: now); share(false) }
    }

    // MARK: изменения

    private func save() {
        guard !memoryOnly else { return }
        do {
            try JSONEncoder().encode(Saved(trips: trips, current: currentID, world: world, clips: clips)).write(to: Self.file, options: .atomic)
        } catch {
            toast = Toast(text: L("Не удалось сохранить. Проверь свободное место на телефоне"), undo: false)
        }
        Reminders.schedule(trip, all: trips, limits: warnings, now: now)
        Outside.shared.push(trip, now: now)
        share(true)
    }
    /// Правки подряд (ввод текста, ползунок) виджеты получают один раз.
    private func share(_ saved: Bool) {
        sharing?.cancel()
        sharing = Task { @MainActor [weak self] in
            if saved { try? await Task.sleep(for: .seconds(1)) }
            if !Task.isCancelled, let self { Outside.shared.share(self, saved: saved) }
        }
    }

    func change(_ message: String?, _ body: (inout Trip) -> Void) {
        guard let i = trips.firstIndex(where: { $0.id == trip?.id }) else { return }
        previous = (trips, currentID, world)
        body(&trips[i])
        trips[i].level()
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
        toast = Toast(text: merge ? L("План обновлён") : L("«\(t.title)» добавлена"), undo: true)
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
        toast = Toast(text: L("«\(name)» удалена"), undo: true)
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
        change(L("Убрано из плана. Место осталось в «Местах»")) { $0.days[day].stops.removeAll { $0.id == id } }
    }

    func removePlace(_ id: UUID) {
        change(L("Место удалено")) { t in
            t.places.removeAll { $0.id == id }
            t.hotels.removeAll { $0.placeID == id }
            // Заметка с файлами дороже места: остаётся у поездки.
            for i in t.memos.indices where t.memos[i].placeID == id { t.memos[i].placeID = nil }
            for d in t.days.indices { t.days[d].stops.removeAll { $0.placeID == id } }
        }
    }

    /// Сохраняет место и, если указан день, ставит его в первое свободное окно.
    @discardableResult
    func plan(_ place: Place, day: Int?) -> Bool {
        guard let t = trip else { return false }
        guard let day, t.days.indices.contains(day) else {
            change(L("«\(place.name)» в «Местах»")) { t in if t.place(place.id) == nil { t.places.append(place) } }
            return true
        }
        var after = t.days[day].begins ?? 540
        if case .during(let d) = t.phase(at: now), d == day { after = max(after, t.minute(now) + 10) }
        let start = Planner.slot(t.items(day), for: place, duration: place.kind.usualStay, after: after)
            ?? Planner.slot(t.items(day), for: place, duration: 30, after: after)
        guard let start else {
            change(L("В этот день нет свободного окна. «\(place.name)» в «Местах»")) { t in if t.place(place.id) == nil { t.places.append(place) } }
            return false
        }
        let full = Planner.slot(t.items(day), for: place, duration: place.kind.usualStay, after: after) != nil
        change(L("«\(place.name)»: день \(day + 1), \(Fmt.time(start))")) { t in
            if t.place(place.id) == nil { t.places.append(place) }
            t.days[day].stops.append(Stop(placeID: place.id, start: start, duration: full ? place.kind.usualStay : 30))
            t.days[day].stops.sort { $0.start < $1.start }
        }
        return true
    }

    func update(place: Place, stop: Stop?, from: Int?, to: Int?) {
        change(L("Сохранено")) { t in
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
        change(lost > 0 ? L("Даты изменены. Без дня осталось: \(lost)") : L("Даты изменены")) { t in
            // Жильё едет вместе с датами, но не дальше последнего дня.
            let d = DayText.days(from: t.start, to: start), utc = TimeZone(secondsFromGMT: 0)!
            let end = DayText.text(DayText.date(start, tz: utc, plus: count - 1), tz: utc)
            for i in t.hotels.indices {
                t.hotels[i].from = min(end, DayText.text(DayText.date(t.hotels[i].from, tz: utc, plus: d), tz: utc))
                t.hotels[i].to = min(end, DayText.text(DayText.date(t.hotels[i].to, tz: utc, plus: d), tz: utc))
            }
            t.hotels.removeAll { $0.nights == 0 }
            t.start = start
            if t.days.count > count { t.days.removeLast(t.days.count - count) }
            while t.days.count < count { t.days.append(TripDay()) }
            for i in t.memos.indices { if let d = t.memos[i].day, d >= count { t.memos[i].day = nil } }
        }
    }

    /// Начало дня: открытые места до первого закреплённого сдвигаются.
    func begin(day: Int, at minute: Int) {
        guard let t = trip, t.days.indices.contains(day) else { return }
        let moved = Planner.begin(t.items(day), at: minute)
        change(moved == nil && !t.days[day].stops.isEmpty ? L("Первое место закреплено, его время не меняю") : nil) { t in
            t.days[day].begins = minute
            if let moved { t.days[day].stops = moved.map(\.stop) }
        }
    }
    func travel(_ stop: UUID, day: Int, by: Leg.Mode?) {
        change(nil) { t in if let i = t.days[day].stops.firstIndex(where: { $0.id == stop }) { t.days[day].stops[i].by = by } }
    }

    /// Раскладывает готовые дни по поездке, начиная с дня from. Что не влезло, остаётся в «Местах».
    func spread(_ list: [[Place]], from: Int) {
        guard trip != nil else { return }
        let n = list.reduce(0) { $0 + $1.count }
        change(L("Добавлено: \(Fmt.plural(n, L("место"), L("места"), L("мест")))")) { t in
            for (k, day) in list.enumerated() {
                let d = from + k
                for p in day {
                    t.places.append(p)
                    guard t.days.indices.contains(d), let at = Planner.slot(t.items(d), for: p, duration: p.kind.usualStay, after: t.days[d].begins ?? 540) else { continue }
                    t.days[d].stops.append(Stop(placeID: p.id, start: at, duration: p.kind.usualStay))
                    t.days[d].stops.sort { $0.start < $1.start }
                }
            }
        }
    }

    // MARK: резервная копия

    struct Pack { var head: Backup.Head; var main: Data; var files: [(String, URL)] }
    /// Все свои фото и видео, на которые есть ссылки. Остальное при запуске удаляется.
    private var mediaNames: [String] {
        var r: [String] = world.files
        for t in trips {
            r += t.files
        }
        for c in clips where c.source == .own { r.append(c.ref) }
        return r
    }
    private var mediaFiles: [String] {
        Array(Set(mediaNames)).filter { (n: String) -> Bool in FileManager.default.fileExists(atPath: Media.dir.appending(path: n).path) }
    }
    var backupSize: Int64 {
        var n: Int64 = 200_000
        for f in mediaFiles { let v = try? Media.dir.appending(path: f).resourceValues(forKeys: [.fileSizeKey]); n += Int64(v?.fileSize ?? 0) }
        return n
    }
    func pack() throws -> Pack {
        let m = mediaFiles
        return Pack(head: Backup.Head(date: Date(), trips: trips.count, places: trips.reduce(0) { $0 + $1.places.count } + world.shelf.spots.count, files: m.count, docs: 0),
                    main: try JSONEncoder().encode(Saved(trips: trips, current: currentID, world: world, clips: clips)), files: m.map { ("media/" + $0, Media.dir.appending(path: $0)) })
    }
    /// dir: распакованная и уже проверенная копия.
    func restore(from dir: URL, replace: Bool) -> Bool {
        guard let d = try? Data(contentsOf: dir.appending(path: "main")), let s = try? JSONDecoder().decode(Saved.self, from: d) else { return false }
        let fm = FileManager.default, media = dir.appending(path: "media")
        for f in (try? fm.contentsOfDirectory(atPath: media.path)) ?? [] {
            let to = Media.dir.appending(path: f)
            if !fm.fileExists(atPath: to.path) { do { try fm.moveItem(at: media.appending(path: f), to: to) } catch { return false } }
        }
        previous = nil
        if replace {
            // Прежние данные ещё лежат рядом, пока их не сменит следующая замена.
            if !memoryOnly { let old = Self.file.deletingLastPathComponent().appending(path: "trips-before-restore.json"); try? fm.removeItem(at: old); try? fm.copyItem(at: Self.file, to: old) }
            trips = s.trips; currentID = s.current; world = s.world ?? World(); clips = s.clips ?? []
        } else {
            trips += s.trips.filter { x in !trips.contains { $0.id == x.id } }
            clips += (s.clips ?? []).filter { x in !clips.contains { $0.source == x.source && $0.ref == x.ref } }
            if let w = s.world { world.absorb(w) }
            if currentID == nil { currentID = s.current }
        }
        toast = nil
        save()
        return true
    }

    // MARK: отели

    func saveHotel(_ h: Hotel, place: Place) {
        change(L("Сохранено: \(Fmt.plural(h.nights, L("ночь"), L("ночи"), L("ночей")))")) { t in
            if t.place(place.id) == nil { t.places.append(place) }
            if let i = t.hotels.firstIndex(where: { $0.id == h.id }) { t.hotels[i] = h } else { t.hotels.append(h) }
        }
    }
    func deleteHotel(_ id: UUID) { change(L("Проживание убрано. Место осталось в «Местах»")) { $0.hotels.removeAll { $0.id == id } } }

    // MARK: коллекция

    var today: String { DayText.text(now, tz: .current) }
    func keep(_ places: [Place], list: UUID? = nil, origin: Origin? = nil) {
        let fresh = places.filter { !world.shelf.has($0) }.count
        let to = list.flatMap { l in world.shelf.lists.first { $0.id == l }?.title }
        changeWorld(fresh == 0 && list == nil ? L("Уже в коллекции") : L("В \(to.map { "«\($0)»" } ?? L("коллекции")): \(Fmt.plural(places.count, L("место"), L("места"), L("мест")))")) { $0.shelf.add(places, date: today, list: list, origin: origin) { Atlas.country(at: $0) } }
    }
    /// Закладка: нет в коллекции, значит положить, есть, значит убрать.
    func bookmark(_ p: Place) {
        guard world.shelf.has(p) else { keep([p]); return }
        changeWorld(L("«\(p.name)» убрано из коллекции")) { $0.shelf.spots.removeAll { Shelf.same($0.place, p) } }
    }
    @discardableResult
    func newList(_ title: String, folder: String? = nil) -> UUID {
        let l = SpotList(title: title, folder: folder, created: today)
        changeWorld(nil) { $0.shelf.lists.append(l) }
        return l.id
    }

    // MARK: лента

    func addClip(_ c: Clip) { clips.removeAll { $0.source == c.source && $0.ref == c.ref }; clips.insert(c, at: 0); toast = Toast(text: L("Видео в ленте"), undo: false); save() }
    func changeClip(_ id: UUID, _ body: (inout Clip) -> Void) { if let i = clips.firstIndex(where: { $0.id == id }) { body(&clips[i]); save() } }
    func removeClip(_ id: UUID) { clips.removeAll { $0.id == id }; toast = Toast(text: L("Видео убрано из ленты"), undo: false); save() }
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
    func savePlaces(_ list: [Place], origin: Origin? = nil) {
        // Свои номера, чтобы место из коллекции могло лежать в нескольких поездках.
        let list = list.map { p in var x = p; x.id = UUID(); x.list = nil; return x }
        change(L("Добавлено: \(Fmt.plural(list.count, L("место"), L("места"), L("мест")))")) { t in
            t.places += list.filter { n in !t.places.contains { $0.name == n.name && Planner.distance($0.coord, n.coord) < 0.05 } }
            if let origin { t.links.insert(origin, at: 0) }
        }
    }

    // MARK: бюджет

    func saveExpense(_ e: Expense) {
        change(trip?.expenses.contains { $0.id == e.id } == true ? L("Трата изменена") : L("Записано: \(Money.text(e.amount, e.currency))")) { t in
            if let i = t.expenses.firstIndex(where: { $0.id == e.id }) { t.expenses[i] = e } else { t.expenses.append(e) }
        }
    }

    func deleteExpense(_ id: UUID) { change(L("Трата удалена")) { $0.expenses.removeAll { $0.id == id } } }

    /// factor: сколько новой валюты стоит единица прежней. Старые траты пересчитываются.
    func setBudget(_ budget: Double?, currency: String, factor: Double) {
        change(L("Бюджет сохранён")) { t in
            t.budget = budget
            guard currency != t.currency, factor > 0 else { return }
            t.currency = currency
            for i in t.expenses.indices { t.expenses[i].rate = t.expenses[i].currency == currency ? 1 : t.expenses[i].rate * factor }
            for i in t.transfers.indices { t.transfers[i].amount *= factor }
        }
    }

    func setPeople(_ p: [Person]) { change(nil) { $0.people = p } }

    func settle(from: UUID, to: UUID, amount: Double) {
        change(L("Долг закрыт")) { t in t.transfers.append(Transfer(from: from, to: to, amount: amount, date: DayText.text(now, tz: t.timeZone))) }
    }

    // MARK: дневник

    func saveEntry(_ e: Entry) {
        change(L("Запись сохранена")) { t in
            if let i = t.entries.firstIndex(where: { $0.id == e.id }) { t.entries[i] = e } else { t.entries.append(e) }
        }
    }

    func addEntries(_ list: [Entry], message: String) { change(message) { $0.entries.append(contentsOf: list) } }
    func deleteEntry(_ id: UUID) { change(L("Запись удалена")) { $0.entries.removeAll { $0.id == id } } }

    func saveMemo(_ m: Memo) {
        change(L("Заметка сохранена")) { t in if let i = t.memos.firstIndex(where: { $0.id == m.id }) { t.memos[i] = m } else { t.memos.append(m) } }
    }
    func deleteMemo(_ id: UUID) { change(L("Заметка удалена")) { $0.memos.removeAll { $0.id == id } } }

    func setReminders(_ on: Bool) { change(nil) { $0.reminders = on } }
}
