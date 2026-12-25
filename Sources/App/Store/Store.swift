import Foundation
import Observation

struct Toast: Identifiable, Equatable { let id = UUID(); var text: String; var undo: Bool }

@Observable
final class Store {
    private(set) var trips: [Trip] = []
    private(set) var currentID: UUID?
    var toast: Toast?
    var now = Date()
    @ObservationIgnored var fixedNow: Date?
    @ObservationIgnored private var previous: ([Trip], UUID?)?
    @ObservationIgnored private let memoryOnly: Bool

    private struct Saved: Codable { var trips: [Trip]; var current: UUID? }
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
        } else {
            // Файл не читается: откладываем копию, чтобы новая запись его не стёрла.
            let copy = Self.file.deletingLastPathComponent().appending(path: "trips-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.copyItem(at: Self.file, to: copy)
        }
    }

    var trip: Trip? { trips.first { $0.id == currentID } ?? trips.first }

    func tick() { now = fixedNow ?? Date() }

    // MARK: изменения

    private func save() {
        guard !memoryOnly else { return }
        do {
            try JSONEncoder().encode(Saved(trips: trips, current: currentID)).write(to: Self.file, options: .atomic)
        } catch {
            toast = Toast(text: "Не удалось сохранить. Проверь свободное место на телефоне", undo: false)
        }
        Reminders.schedule(trip, now: now)
    }

    private func change(_ message: String?, _ body: (inout Trip) -> Void) {
        guard let i = trips.firstIndex(where: { $0.id == trip?.id }) else { return }
        previous = (trips, currentID)
        body(&trips[i])
        toast = message.map { Toast(text: $0, undo: true) }
        save()
    }

    func undo() {
        guard let p = previous else { return }
        trips = p.0
        currentID = p.1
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
        previous = (trips, currentID)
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
        var after = 540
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

    func setReminders(_ on: Bool) { change(nil) { $0.reminders = on } }
}
