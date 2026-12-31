import Foundation

struct Coord: Codable, Hashable { var lat: Double; var lon: Double }

enum PlaceKind: String, Codable, CaseIterable, Identifiable {
    case sight, food, cafe, nature, museum, view, shop, stay, move, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .sight: L("Интересное")
        case .food: L("Еда")
        case .cafe: L("Кафе")
        case .nature: L("Природа")
        case .museum: L("Музей")
        case .view: L("Вид")
        case .shop: L("Магазин")
        case .stay: L("Отель")
        case .move: L("Дорога")
        case .other: L("Место")
        }
    }
    /// Сколько обычно проводят в таком месте, минут.
    var usualStay: Int {
        switch self {
        case .museum: 120
        case .sight, .nature: 90
        case .food: 75
        case .view: 60
        case .move: 120
        case .cafe, .shop, .other: 45
        case .stay: 30
        }
    }
}

struct Place: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var kind: PlaceKind
    var coord: Coord
    var address: String = ""
    /// Часы работы вписывает владелец поездки, минуты от полуночи.
    var opens: Int?
    var closes: Int?
    var note: String = ""
    var phone: String?
    var url: String?
    /// Особый рисунок для мест из примера.
    var art: String?
    /// Свой список: «Кофейни», «С собакой».
    var list: String?
    /// Своё фото: имя файла в папке Media.
    var photo: String?
    /// Когда идти, билет и что взять.
    var prep: Prep?
}

struct Stop: Codable, Identifiable, Hashable {
    var id = UUID()
    var placeID: UUID
    var start: Int
    var duration: Int
    var locked = false
    /// Как добираться сюда. nil: приложение решает по расстоянию.
    var by: Leg.Mode?
    var end: Int { start + duration }
}

struct TripDay: Codable, Hashable {
    var stops: [Stop] = []
    /// Когда начинается день, минуты от полуночи. nil: 9:00.
    var begins: Int?
}

/// Где ночуем. Даты заезда и выезда текстом, как у поездки.
struct Hotel: Codable, Identifiable, Hashable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case hotel, rental, friends
        var id: String { rawValue }
        var title: String { switch self { case .hotel: L("Отель"); case .rental: L("Квартира"); case .friends: L("У друзей") } }
        var icon: String { switch self { case .hotel: "bed.double.fill"; case .rental: "house.fill"; case .friends: "person.2.fill" } }
    }
    var id = UUID()
    var placeID: UUID
    var kind: Kind = .hotel
    var from: String
    var to: String
    var checkIn = 900
    var checkOut = 660
    var note = ""
    var nights: Int { max(0, DayText.days(from: from, to: to)) }
}

struct Trip: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var country: String = ""
    var center: Coord
    var timeZoneID: String
    /// Первый день, ГГГГ-ММ-ДД. Хранится текстом, чтобы день не съезжал при смене пояса.
    var start: String
    var days: [TripDay]
    var places: [Place] = []
    var reminders = false
    var isSample = false
    var currency = "EUR"
    /// Бюджет на всех, в валюте поездки.
    var budget: Double?
    var people: [Person] = [Person(name: Lang.en ? "Me" : "Я")]
    var expenses: [Expense] = []
    var transfers: [Transfer] = []
    var entries: [Entry] = []
    /// Код страны ISO, например ES.
    var code: String?
    var polls: [Poll] = []
    var pack = Packing()
    var shots: [Shot] = []
    /// Кто из участников владелец телефона. nil: первый.
    var me: UUID?
    /// Номер экстренной службы, который владелец проверил сам.
    var sos: String?
    /// Для какой страны этот номер. nil: для основной.
    var sosCode: String?
    var visa: VisaCheck?
    var hotels: [Hotel] = []
    /// Своя обложка: файл в Media.
    var cover: String?
    /// Ролики, статьи и списки, из которых собрана поездка.
    var links: [Origin] = []
    /// Пожелания к раскладке и своя заметка.
    var wishes: Set<Wish> = []
    var note = ""
    /// Пункты готовности, закрытые руками.
    var checked: Set<String> = []
    /// Города по порядку. Пусто: поездка в один город.
    var cities: [TripCity] = []
    var memos: [Memo] = []

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
    func place(_ id: UUID) -> Place? { places.first { $0.id == id } }
    func items(_ day: Int) -> [Item] {
        guard days.indices.contains(day) else { return [] }
        return days[day].stops.compactMap { s in place(s.placeID).map { Item(stop: s, place: $0) } }
    }
    func dayIndex(of placeID: UUID) -> Int? {
        days.firstIndex { $0.stops.contains { $0.placeID == placeID } }
    }
    func date(ofDay i: Int) -> Date { DayText.date(start, tz: timeZone, plus: i) }
    func phase(at now: Date) -> TripPhase {
        let d = DayText.days(from: start, to: DayText.text(now, tz: timeZone))
        if d < 0 { return .before(-d) }
        return d < days.count ? .during(d) : .after
    }
}

extension Trip {
    /// Новых полей в старом файле может не быть: берём значения по умолчанию, а не теряем поездку.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(title: try c.decode(String.self, forKey: .title), center: try c.decode(Coord.self, forKey: .center),
                  timeZoneID: try c.decode(String.self, forKey: .timeZoneID), start: try c.decode(String.self, forKey: .start),
                  days: try c.decode([TripDay].self, forKey: .days))
        id = try c.decode(UUID.self, forKey: .id)
        country = try c.decodeIfPresent(String.self, forKey: .country) ?? ""
        places = try c.decodeIfPresent([Place].self, forKey: .places) ?? []
        reminders = try c.decodeIfPresent(Bool.self, forKey: .reminders) ?? false
        isSample = try c.decodeIfPresent(Bool.self, forKey: .isSample) ?? false
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "EUR"
        budget = try c.decodeIfPresent(Double.self, forKey: .budget)
        people = try c.decodeIfPresent([Person].self, forKey: .people) ?? [Person(name: Lang.en ? "Me" : "Я")]
        expenses = try c.decodeIfPresent([Expense].self, forKey: .expenses) ?? []
        transfers = try c.decodeIfPresent([Transfer].self, forKey: .transfers) ?? []
        entries = try c.decodeIfPresent([Entry].self, forKey: .entries) ?? []
        code = try c.decodeIfPresent(String.self, forKey: .code)
        polls = try c.decodeIfPresent([Poll].self, forKey: .polls) ?? []
        pack = try c.decodeIfPresent(Packing.self, forKey: .pack) ?? Packing()
        shots = try c.decodeIfPresent([Shot].self, forKey: .shots) ?? []
        me = try c.decodeIfPresent(UUID.self, forKey: .me)
        sos = try c.decodeIfPresent(String.self, forKey: .sos)
        sosCode = try c.decodeIfPresent(String.self, forKey: .sosCode)
        visa = try c.decodeIfPresent(VisaCheck.self, forKey: .visa)
        hotels = try c.decodeIfPresent([Hotel].self, forKey: .hotels) ?? []
        cover = try c.decodeIfPresent(String.self, forKey: .cover)
        links = try c.decodeIfPresent([Origin].self, forKey: .links) ?? []
        wishes = try c.decodeIfPresent(Set<Wish>.self, forKey: .wishes) ?? []
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        checked = try c.decodeIfPresent(Set<String>.self, forKey: .checked) ?? []
        cities = try c.decodeIfPresent([TripCity].self, forKey: .cities) ?? []
        memos = try c.decodeIfPresent([Memo].self, forKey: .memos) ?? []
        // Прежняя заметка поездки становится обычной: её можно открыть и дополнить.
        if !note.isEmpty { memos.insert(Memo(text: note), at: 0); note = "" }
        level()
    }

    /// Номер дня поездки для даты ГГГГ-ММ-ДД, если она внутри поездки.
    func dayIndex(ofDate s: String) -> Int? {
        let d = DayText.days(from: start, to: s)
        return days.indices.contains(d) ? d : nil
    }
    /// Где ночуем в этот день. В день переезда главнее новый адрес.
    func hotel(_ day: Int) -> Hotel? {
        let d = dateText(ofDay: day)
        return hotels.filter { $0.from <= d && d <= $0.to }.max { $0.from < $1.from }
    }
    var myID: UUID { me ?? people.first?.id ?? id }
    func dateText(ofDay i: Int) -> String { DayText.text(date(ofDay: i), tz: timeZone) }
}

enum TripPhase: Equatable { case before(Int), during(Int), after }

struct Item: Identifiable, Hashable {
    var stop: Stop
    var place: Place
    var id: UUID { stop.id }
}

enum DayText {
    static func calendar(_ tz: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = tz; return c
    }
    static func parts(_ s: String) -> (Int, Int, Int) {
        let p = s.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? (p[0], p[1], p[2]) : (2026, 1, 1)
    }
    static func text(_ d: Date, tz: TimeZone) -> String {
        let c = calendar(tz).dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }
    static func date(_ s: String, tz: TimeZone, plus: Int = 0, minute: Int = 0) -> Date {
        let (y, m, d) = parts(s)
        return calendar(tz).date(from: DateComponents(year: y, month: m, day: d + plus, hour: minute / 60, minute: minute % 60)) ?? .distantPast
    }
    static func days(from a: String, to b: String) -> Int {
        let utc = TimeZone(secondsFromGMT: 0)!
        return Int((date(b, tz: utc).timeIntervalSince(date(a, tz: utc)) / 86400).rounded())
    }
    static func minute(_ d: Date, tz: TimeZone) -> Int {
        let c = calendar(tz).dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

/// Единицы из настроек.
enum Units {
    static var miles: Bool { UserDefaults.standard.bool(forKey: "miles") }
    static var fahrenheit: Bool { UserDefaults.standard.bool(forKey: "fahrenheit") }
}

enum Fmt {
    static func time(_ m: Int) -> String {
        let x = ((m % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", x / 60, x % 60)
    }
    static func span(_ m: Int) -> String {
        if m < 60 { return L("\(m)\u{00A0}мин") }
        return m % 60 == 0 ? L("\(m / 60)\u{00A0}ч") : L("\(m / 60)\u{00A0}ч \(m % 60)\u{00A0}мин")
    }
    static func km(_ v: Double) -> String {
        if Units.miles {
            let m = v * 0.621371
            return m < 0.2 ? L("\(Int((v * 3280.84 / 50).rounded()) * 50) фт") : (m < 100 ? String(format: "%.1f", m).replacingOccurrences(of: ".", with: Lang.decimal) + L(" мили") : whole(m) + L(" миль"))
        }
        return v < 1 ? L("\(Int((v * 100).rounded()) * 10) м") : (v < 100 ? String(format: "%.1f", v).replacingOccurrences(of: ".", with: Lang.decimal) : whole(v)) + L(" км")
    }
    /// 12 400
    static func whole(_ v: Double) -> String {
        let s = String(Int(v.rounded()))
        guard s.count > 4 else { return s }
        return String(s.dropLast(3)) + "\u{00A0}" + s.suffix(3)
    }
    /// Одно слово без числа.
    static func word(_ n: Int, _ one: String, _ few: String, _ many: String) -> String { String(plural(n, one, few, many).drop { $0 != " " }.dropFirst()) }
    static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        if Lang.en { return "\(n) \(n == 1 ? one : many)" }
        let x = abs(n) % 100, y = x % 10
        let w = (11...14).contains(x) ? many : y == 1 ? one : (2...4).contains(y) ? few : many
        return "\(n) \(w)"
    }
}
