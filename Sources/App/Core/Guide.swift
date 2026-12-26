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
        if has("112", "emergency", "doctor", "police", "stolen", "скорая", "полици", "sos", "врач", "украли", "потерял") { return Answer(text: L("Открой SOS: там номер экстренной службы, адрес отеля для таксиста и посольство."), button: L("Открыть SOS"), action: .sos) }
        if has("дожд", "rain", "weather", "umbrella", "cold", "warm", "погод", "зонт", "холодно", "тепло") {
            if t.undated { return Answer(text: L("Сначала выбери даты, тогда появится и прогноз.")) }
            guard let s = sky else { return Answer(text: L("Прогноза на этот день пока нет. Он появляется за 10 дней до даты.")) }
            return Answer(text: L("\(s.text), \(s.range), осадки: \(s.drops ?? L("нет")).") + (s.tip(items, after: minute).map { " \($0)." } ?? ""), button: s.wet ? L("Перестроить день") : nil, action: s.rain >= 50 ? .planB : .none)
        }
        if has("закат", "sunset", "sunrise", "golden", "свет", "рассвет", "снять") {
            if t.undated { return Answer(text: L("Сначала выбери даты: закат зависит от дня.")) }
            guard let sun else { return Answer(text: L("В этот день солнце не заходит или не восходит.")) }
            let p = t.places.first { $0.kind == .view && ($0.closes ?? 1440) >= sun.set }
            return Answer(text: L("Закат в \(Fmt.time(sun.set)), золотой час с \(Fmt.time(sun.golden)).") + (p.map { L(" Из твоих мест подойдёт «\($0.name)».") } ?? L(" Среди твоих мест нет смотровой.")), button: p == nil ? L("Найти смотровую") : L("Маршрут"), action: p.map { .directions($0.id) } ?? .add(L("Смотровая площадка")))
        }
        if has("потрат", "spend", "spent", "budget", "money", "бюджет", "денег", "деньг", "сколько могу") {
            guard let b = Money.today(t, day: day) else { return Answer(text: L("Бюджет не задан. Впиши сумму, и я посчитаю лимит на день."), button: L("Задать бюджет"), action: .budget) }
            return Answer(text: b.left >= 0 ? L("На сегодня осталось \(Money.text(b.left, t.currency)) из \(Money.text(b.limit.rounded(), t.currency)).") : L("Сегодня перерасход \(Money.text(-b.left, t.currency)). Завтра лимит станет меньше."), button: L("Открыть бюджет"), action: .budget)
        }
        if has("поесть", "eat", "food", "lunch", "dinner", "breakfast", "restaurant", "hungry", "еда", "обед", "ужин", "завтрак", "ресторан", "голод") { return Answer(text: L("Поищу рестораны рядом с городом поездки. Место само встанет в свободное окно."), button: L("Показать"), action: .add("ресторан")) }
        if has("кофе", "coffee", "cafe", "кафе") { return Answer(text: L("Вот кофейни рядом."), button: L("Показать"), action: .add("кофе")) }
        if has("собак", "dog", "pet", "питом", "кошк") { return Answer(text: L("Правила для питомца, фраза для кафе и парки рядом лежат на одном экране."), button: L("Открыть"), action: .pet) }
        if has("виза", "visa", "passport", "entry", "schengen", "паспорт", "въезд", "90", "шенген") { return Answer(text: L("Посчитаю дни 90/180 и проверю срок паспорта на экране «Въезд»."), button: L("Открыть"), action: .entry) }
        if has("взять", "pack", "bring", "luggage", "чемодан", "собрать", "вещи") { return Answer(text: L("Список вещей уже подобран по дням и погоде."), button: L("Открыть чемодан"), action: .pack) }
        if has("завтра", "tomorrow") {
            let d = live.map { $0 + 1 } ?? 0
            guard t.days.indices.contains(d) else { return Answer(text: L("Завтра поездка уже закончится.")) }
            let x = t.items(d)
            return Answer(text: x.isEmpty ? L("На завтра пока ничего нет.") : L("Завтра: \(x.map { "\(Fmt.time($0.stop.start)) \($0.place.name)" }.joined(separator: ", "))."), button: L("Открыть день"), action: .day(d))
        }
        if has("дальше", "next", "now", "leave", "plan", "today", "сейчас", "когда выходить", "успе", "следующ", "план", "сегодня") {
            guard live != nil else { return Answer(text: items.first.map { L("Поездка ещё не идёт. Первое место: «\($0.place.name)» в \(Fmt.time($0.stop.start)).") } ?? L("План пока пустой."), button: L("Открыть план"), action: .day(day)) }
            guard let n = m.next else { return Answer(text: L("На сегодня всё.")) }
            let leave = m.leaveIn ?? 0
            return Answer(text: L("Дальше «\(n.place.name)» в \(Fmt.time(n.stop.start)). ") + (leave > 0 ? L("Выходи через \(Fmt.span(leave))") : L("Пора выходить")) + (m.leg.map { L(", дорога \($0.text), примерно.") } ?? "."), button: L("Маршрут"), action: .directions(n.place.id))
        }
        return nil
    }
}
