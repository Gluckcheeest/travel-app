import SwiftUI

extension Store {
    /// Новая поездка из разложенных мест. Город, пояс и валюту узнаём по середине маршрута, если их ещё не выбрали.
    @MainActor
    func make(title: String, days: [[Place]], left: [Place] = [], start: String? = nil, city: City? = nil, wishes: Set<Wish> = [], note: String = "", hotels: [(Place, Int, Int)] = [], origin: Origin? = nil) async {
        // Свои номера: то же место может лежать в коллекции и в других поездках.
        func fresh(_ l: [Place]) -> [Place] { l.map { var p = $0; p.id = UUID(); p.list = nil; return p } }
        let days = days.map(fresh), extra = fresh(left), all = days.flatMap { $0 } + extra
        let c = city?.coord ?? TripBuilder.center(all)
        var about = city
        if about == nil || about?.tz.isEmpty == true { if let a = await PlaceSearch.about(c) { if var x = about { x.tz = a.tz; about = x } else { about = a } } }
        let name = title.trimmingCharacters(in: .whitespaces)
        var t = Trip(title: name.isEmpty ? about?.name ?? L("Новая поездка") : name, country: about?.country ?? "", center: c, timeZoneID: (about?.tz).flatMap { $0.isEmpty ? nil : $0 } ?? TimeZone.current.identifier,
                     start: start ?? Trip.someday, days: days.map { TripBuilder.day($0, wishes: wishes) })
        t.places = all
        t.currency = about?.currency ?? "EUR"
        t.code = about?.code ?? Atlas.country(at: c)
        t.wishes = wishes; t.note = note
        if let origin { t.links = [origin] }
        for (p, a, b) in hotels where t.days.indices.contains(a) && b > a {
            let x = fresh([p])[0]
            t.places.append(x)
            t.hotels.append(Hotel(placeID: x.id, from: t.dateText(ofDay: a), to: t.dateText(ofDay: min(b, t.days.count - 1))))
        }
        t.hotels.removeAll { $0.nights == 0 }
        withAnimation(DS.move) { add(t) }
        if let origin { let l = all; changeWorld(nil) { $0.shelf.add(l, date: today, origin: origin) { Atlas.country(at: $0) } } }
    }

    /// Места без дня по дням: в выбранный или в те, что ближе. Возвращает, сколько встало.
    @discardableResult
    func assign(_ ids: [UUID], day: Int? = nil) -> Int {
        guard var t = trip else { return 0 }
        var n = 0
        for id in ids {
            guard let p = t.place(id), t.dayIndex(of: id) == nil, let d = day ?? TripBuilder.best(p, in: t), t.days.indices.contains(d),
                  let at = Planner.slot(t.items(d), for: p, duration: p.kind.usualStay, after: t.days[d].begins ?? 540) ?? Planner.slot(t.items(d), for: p, duration: 30, after: t.days[d].begins ?? 540) else { continue }
            let full = Planner.slot(t.items(d), for: p, duration: p.kind.usualStay, after: t.days[d].begins ?? 540) == at
            t.days[d].stops.append(Stop(placeID: id, start: at, duration: full ? p.kind.usualStay : 30))
            t.days[d].stops.sort { $0.start < $1.start }
            n += 1
        }
        let rest = ids.count - n
        let m = n == 0 ? L("Свободного времени в этот день нет") : (day.map { L("День \($0 + 1): \(Fmt.plural(n, L("место"), L("места"), L("мест")))") } ?? L("Разложено: \(Fmt.plural(n, L("место"), L("места"), L("мест")))")) + (rest > 0 ? L(". Не влезло: \(rest)") : "")
        change(m) { $0.days = t.days }
        return n
    }

    /// Тот же день без зигзагов: открытые места идут от ближнего к ближнему, закреплённые остаются на своих местах.
    func straighten(_ d: Int) {
        guard let t = trip, t.days.indices.contains(d) else { return }
        let items = t.items(d)
        guard items.count > 2, !items.contains(where: \.stop.locked) else { change(L("В этом дне есть закреплённое время, порядок не меняю")) { _ in }; return }
        let p = items.map(\.place)
        func path(_ s: Int) -> [Int] { var r = [s], rest = p.indices.filter { $0 != s }; while let i = rest.indices.min(by: { Planner.distance(p[r.last!].coord, p[rest[$0]].coord) < Planner.distance(p[r.last!].coord, p[rest[$1]].coord) }) { r.append(rest.remove(at: i)) }; return r }
        func km(_ l: [Int]) -> Double { zip(l, l.dropFirst()).reduce(0) { $0 + Planner.leg(p[$1.0], p[$1.1]).km } }
        let best = p.indices.map(path).min { km($0) < km($1) } ?? Array(p.indices), saved = Planner.totalKm(items) - km(best)
        var r = best.map { items[$0] }
        r[0].stop.start = items[0].stop.start
        for i in r.indices.dropFirst() { r[i].stop.by = nil; r[i].stop.start = 0 }
        setStops(Planner.settle(r, from: 0), day: d, message: L("Короче на \(Fmt.km(max(0, saved)))"))
    }

    /// Новая поездка по образцу старой. Даты спросим сразу.
    func again(_ t: Trip) { add(t.again(title: trips.contains { $0.title == t.title } ? t.title + L(", снова") : nil)); toast = Toast(text: L("Маршрут скопирован, траты и дневник остались в прежней поездке"), undo: false) }

    func addDay() { guard let t = trip, t.days.count < 60 else { return }; change(L("День \(t.days.count + 1) добавлен")) { $0.days.append(TripDay()) } }
}

extension UIState {
    /// После создания поездки: сразу весь маршрут на карте.
    func landed() { page = nil; segment = .plan; tab = .plan; day = 0; whole = true; detent = .mid }
}
