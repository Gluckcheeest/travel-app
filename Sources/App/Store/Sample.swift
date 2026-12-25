import Foundation

/// Поездка-пример. Места настоящие, время, отель и часы работы условные.
enum Sample {
    static func trip(start: String) -> Trip {
        var places: [String: Place] = [:]
        func p(_ k: String, _ n: String, _ kind: PlaceKind, _ lat: Double, _ lon: Double, _ o: Int? = nil, _ c: Int? = nil, _ note: String = "") {
            places[k] = Place(name: Lang.word(n), kind: kind, coord: Coord(lat: lat, lon: lon), opens: o, closes: c, note: Lang.word(note), art: ["air": "plane"][k] ?? k)
        }
        p("air", "Аэропорт Барселоны", .move, 41.2974, 2.0833)
        p("hotel", "Отель", .stay, 41.3950, 2.1700)
        p("cafe", "Кофе у отеля", .cafe, 41.3962, 2.1722, 480, 1140)
        p("sagrada", "Саграда-Фамилия", .sight, 41.4036, 2.1744, 540, 1080, "Утром свет идёт сквозь восточные витражи")
        p("picasso", "Музей Пикассо", .museum, 41.3852, 2.1809, 600, 1140)
        p("market", "Рынок Бокерия", .food, 41.3817, 2.1716, 480, 1230)
        p("park", "Парк Сьютаделья", .nature, 41.3881, 2.1860, 600, 1350)
        p("bunkers", "Бункеры Кармель", .view, 41.4193, 2.1617, 540, 1170, "Весь город и море на закате")
        p("tapas", "Ужин в Грасии", .food, 41.4030, 2.1560, 780, 1430)
        p("batllo", "Дом Бальо", .sight, 41.3917, 2.1650, 540, 1200)
        p("guell", "Парк Гуэль", .sight, 41.4145, 2.1527, 570, 1050)
        p("mnac", "Музей искусства Каталонии", .museum, 41.3684, 2.1536, 600, 1080)
        p("beach", "Пляж Барселонета", .nature, 41.3785, 2.1925)
        p("gothic", "Готический квартал", .sight, 41.3830, 2.1765)
        p("music", "Дворец каталонской музыки", .sight, 41.3876, 2.1753, 540, 1080)
        func s(_ k: String, _ t: Int, _ d: Int, _ l: Bool = false) -> Stop { Stop(placeID: places[k]!.id, start: t, duration: d, locked: l) }
        let days = [
            TripDay(stops: [s("air", 780, 40, true), s("hotel", 890, 40), s("batllo", 960, 75), s("gothic", 1070, 80), s("market", 1160, 45)]),
            TripDay(stops: [s("cafe", 540, 35), s("sagrada", 600, 95, true), s("picasso", 730, 75), s("market", 830, 50), s("park", 905, 50), s("bunkers", 1020, 65), s("tapas", 1200, 90, true)]),
            TripDay(stops: [s("cafe", 510, 35), s("guell", 580, 100, true), s("tapas", 780, 60), s("mnac", 880, 120), s("gothic", 1050, 75)]),
            TripDay(stops: [s("cafe", 570, 40), s("beach", 650, 90), s("market", 775, 60), s("batllo", 860, 60), s("tapas", 1170, 90)]),
            TripDay(stops: [s("cafe", 540, 40), s("gothic", 610, 90), s("hotel", 735, 30), s("air", 850, 120, true)]),
        ]
        let order = ["sagrada", "bunkers", "guell", "batllo", "picasso", "market", "park", "tapas", "mnac", "beach", "gothic", "music", "cafe", "hotel", "air"]
        let me = Person(name: Lang.en ? "Me" : "Я"), anya = Person(name: L("Аня")), max = Person(name: L("Макс"))
        let all = [me.id, anya.id, max.id]
        let tz = TimeZone(identifier: "Europe/Madrid")!
        func date(_ i: Int) -> String { DayText.text(DayText.date(start, tz: tz, plus: i), tz: tz) }
        func e(_ n: String, _ a: Double, _ k: Spend, _ day: Int, _ who: Person, _ big: Bool = false) -> Expense {
            Expense(title: Lang.word(n), amount: a, currency: "EUR", kind: k, date: date(day), payer: who.id, split: all, oneOff: big)
        }
        var trip = Trip(title: L("Барселона"), country: L("Испания"), center: Coord(lat: 41.3950, lon: 2.1700), timeZoneID: "Europe/Madrid",
                    start: start, days: days, places: order.map { places[$0]! }, isSample: true)
        trip.budget = 1200
        trip.code = "ES"
        trip.people = [me, anya, max]
        trip.expenses = [e("Отель, 4 ночи", 420, .stay, 0, me, true), e("Билеты в Саграду", 78, .tickets, 0, anya, true), e("Аэробус", 21.75, .transport, 0, max),
                         e("Рынок Бокерия", 34.5, .food, 0, me), e("Кофе у отеля", 11.4, .food, 1, anya), e("Билеты на метро", 24.3, .transport, 1, me)]
        trip.entries = [Entry(date: date(0), minute: 1090, title: L("Первый вечер"), text: L("Гуляли по Готическому кварталу и случайно вышли к маленькой площади с апельсиновыми деревьями."), placeID: places["gothic"]!.id, art: "gothic"),
                        Entry(date: date(1), minute: 640, title: L("Свет в Саграде"), text: L("Утром витражи синие и зелёные, к обеду всё становится красным."), placeID: places["sagrada"]!.id, art: "sagrada")]
        trip.polls = [Poll(question: L("Где ужинаем в субботу?"), options: [
            PollOption(title: L("Ужин в Грасии"), placeID: places["tapas"]!.id, votes: [anya.id, max.id]), PollOption(title: L("Рынок Бокерия"), placeID: places["market"]!.id, votes: [me.id])])]
        return trip
    }
}
