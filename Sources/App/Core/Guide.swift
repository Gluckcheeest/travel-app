import Foundation

struct Answer: Equatable {
    enum Action: Equatable { case none, planB, budget, add(String), directions(UUID), pet, sos, pack, entry, day(Int) }
    var text: String
    var button: String?
    var action: Action = .none
}

/// Отвечает по данным поездки, ничего не выдумывает. nil: вопрос не распознан.
enum GuideBrain {
    static func answer(_ q: String, trip t: Trip, now: Date, sky: Sky?) -> Answer? {
        let l = q.lowercased()
        func has(_ w: String...) -> Bool { w.contains(where: l.contains) }
        let live: Int? = if case .during(let d) = t.phase(at: now) { d } else { nil }
        let day = live ?? 0, items = t.items(day), minute = live == nil ? 0 : DayText.minute(now, tz: t.timeZone)
        let m = Moment(items, minute: minute), sun = Sun(t.center, day: t.date(ofDay: day), tz: t.timeZone)
        if has("112", "скорая", "полици", "sos", "врач", "украли", "потерял") { return Answer(text: "Открой SOS: там номер экстренной службы, адрес отеля для таксиста и посольство.", button: "Открыть SOS", action: .sos) }
        if has("дожд", "погод", "зонт", "холодно", "тепло") {
            guard let s = sky else { return Answer(text: "Прогноза на этот день пока нет. Он появляется за 10 дней до даты.") }
            return Answer(text: "\(s.text), \(s.range), осадки \(s.rain)%." + (s.tip(items, after: minute).map { " \($0)." } ?? ""), button: s.rain >= 50 ? "Перестроить день" : nil, action: s.rain >= 50 ? .planB : .none)
        }
        if has("закат", "свет", "рассвет", "снять") {
            guard let sun else { return Answer(text: "В этот день солнце не заходит или не восходит.") }
            let p = t.places.first { $0.kind == .view && ($0.closes ?? 1440) >= sun.set }
            return Answer(text: "Закат в \(Fmt.time(sun.set)), золотой час с \(Fmt.time(sun.golden))." + (p.map { " Из твоих мест подойдёт «\($0.name)»." } ?? " Среди твоих мест нет смотровой."), button: p == nil ? "Найти смотровую" : "Маршрут", action: p.map { .directions($0.id) } ?? .add("Смотровая площадка"))
        }
        if has("потрат", "бюджет", "денег", "деньг", "сколько могу") {
            guard let b = Money.today(t, day: day) else { return Answer(text: "Бюджет не задан. Впиши сумму, и я посчитаю лимит на день.", button: "Задать бюджет", action: .budget) }
            return Answer(text: b.left >= 0 ? "На сегодня осталось \(Money.text(b.left, t.currency)) из \(Money.text(b.limit.rounded(), t.currency))." : "Сегодня перерасход \(Money.text(-b.left, t.currency)). Завтра лимит станет меньше.", button: "Открыть бюджет", action: .budget)
        }
        if has("поесть", "еда", "обед", "ужин", "завтрак", "ресторан", "голод") { return Answer(text: "Поищу рестораны рядом с городом поездки. Место само встанет в свободное окно.", button: "Показать", action: .add("ресторан")) }
        if has("кофе", "кафе") { return Answer(text: "Вот кофейни рядом.", button: "Показать", action: .add("кофе")) }
        if has("собак", "питом", "кошк") { return Answer(text: "Правила для питомца, фраза для кафе и парки рядом лежат на одном экране.", button: "Открыть", action: .pet) }
        if has("виза", "паспорт", "въезд", "90", "шенген") { return Answer(text: "Посчитаю дни 90/180 и проверю срок паспорта на экране «Въезд».", button: "Открыть", action: .entry) }
        if has("взять", "чемодан", "собрать", "вещи") { return Answer(text: "Список вещей уже подобран по дням и погоде.", button: "Открыть чемодан", action: .pack) }
        if has("завтра") {
            let d = live.map { $0 + 1 } ?? 0
            guard t.days.indices.contains(d) else { return Answer(text: "Завтра поездка уже закончится.") }
            let x = t.items(d)
            return Answer(text: x.isEmpty ? "На завтра пока ничего нет." : "Завтра: \(x.map { "\(Fmt.time($0.stop.start)) \($0.place.name)" }.joined(separator: ", ")).", button: "Открыть день", action: .day(d))
        }
        if has("дальше", "сейчас", "когда выходить", "успе", "следующ", "план", "сегодня") {
            guard live != nil else { return Answer(text: items.first.map { "Поездка ещё не идёт. Первое место: «\($0.place.name)» в \(Fmt.time($0.stop.start))." } ?? "План пока пустой.", button: "Открыть план", action: .day(day)) }
            guard let n = m.next else { return Answer(text: "На сегодня всё.") }
            let leave = m.leaveIn ?? 0
            return Answer(text: "Дальше «\(n.place.name)» в \(Fmt.time(n.stop.start)). " + (leave > 0 ? "Выходи через \(Fmt.span(leave))" : "Пора выходить") + (m.leg.map { ", дорога \($0.text), примерно." } ?? "."), button: "Маршрут", action: .directions(n.place.id))
        }
        return nil
    }
}
