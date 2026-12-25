import Foundation

/// Поездка-пример. Места настоящие, время, отель и часы работы условные.
enum Sample {
    static func trip(start: String) -> Trip {
        var places: [String: Place] = [:]
        func p(_ k: String, _ n: String, _ kind: PlaceKind, _ lat: Double, _ lon: Double, _ o: Int? = nil, _ c: Int? = nil, _ note: String = "") {
            places[k] = Place(name: n, kind: kind, coord: Coord(lat: lat, lon: lon), opens: o, closes: c, note: note, art: ["air": "plane"][k] ?? k)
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
            TripDay(stops: [s("cafe", 540, 35), s("sagrada", 600, 95, true), s("picasso", 730, 75), s("market", 830, 50), s("park", 905, 65), s("bunkers", 1020, 65), s("tapas", 1200, 90, true)]),
            TripDay(stops: [s("cafe", 510, 35), s("guell", 580, 100, true), s("tapas", 780, 60), s("mnac", 880, 120), s("gothic", 1050, 75)]),
            TripDay(stops: [s("cafe", 570, 40), s("beach", 650, 90), s("market", 775, 60), s("batllo", 860, 60), s("tapas", 1170, 90)]),
            TripDay(stops: [s("cafe", 540, 40), s("gothic", 610, 90), s("hotel", 735, 30), s("air", 850, 120, true)]),
        ]
        let order = ["sagrada", "bunkers", "guell", "batllo", "picasso", "market", "park", "tapas", "mnac", "beach", "gothic", "music", "cafe", "hotel", "air"]
        return Trip(title: "Барселона", country: "Испания", center: Coord(lat: 41.3950, lon: 2.1700), timeZoneID: "Europe/Madrid",
                    start: start, days: days, places: order.map { places[$0]! }, isSample: true)
    }
}
