import Foundation

/// Что известно о поездке, когда собирают вещи.
struct PackContext {
    var days = 1
    var low: Int?
    var high: Int?
    /// День недели, когда обещают дождь.
    var rain: String?
    var abroad = true
    /// Типы розеток в стране, если свои вилки туда не подходят.
    var plug: String?
    var temple = false
    var beach = false
}

struct Thing: Identifiable, Hashable {
    enum Zone: String, CaseIterable, Identifiable {
        case docs, clothes, tech, care, pet, own, last, home
        var id: String { rawValue }
        var title: String {
            switch self {
            case .docs: L("Важное")
            case .clothes: L("Одежда")
            case .tech: L("Техника")
            case .care: L("Гигиена и здоровье")
            case .pet: L("Питомцу")
            case .own: L("Своё")
            case .last: L("Перед самым выходом")
            case .home: L("Дома")
            }
        }
        var hex: UInt32 {
            switch self {
            case .docs: 0x1669C0
            case .clothes: 0xB4470B
            case .tech: 0x5B35B8
            case .care: 0x0F7A70
            case .pet: 0x187A3B
            case .own: 0xC02860
            case .last: 0xA35C00
            case .home: 0x475061
            }
        }
    }
    var id: String
    var title: String
    var icon: String
    var zone: Zone
    var count: Int?
    /// Почему вещь в списке.
    var why: String?
    /// Только в ручную кладь.
    var cabin = false
    /// Лежит в чемодане, а не дело по дому.
    var packs: Bool { zone != .home }
    var line: String { title + (count.map { " × \($0)" } ?? "") }
}

struct Packing: Codable, Hashable {
    enum Plan: String, Codable, CaseIterable, Identifiable {
        case walk, swim, dinner, snow, sport, work, vlog, kid, pet
        var id: String { rawValue }
        var title: String {
            switch self {
            case .walk: L("Много ходить")
            case .swim: L("Море")
            case .dinner: L("Ужин")
            case .snow: L("Снег")
            case .sport: L("Спорт")
            case .work: L("Работа")
            case .vlog: L("Влог")
            case .kid: L("Ребёнок")
            case .pet: L("Питомец")
            }
        }
        var icon: String {
            switch self {
            case .walk: "figure.walk"
            case .swim: "beach.umbrella.fill"
            case .dinner: "wineglass.fill"
            case .snow: "snowflake"
            case .sport: "figure.run"
            case .work: "laptopcomputer"
            case .vlog: "video.fill"
            case .kid: "figure.and.child.holdinghands"
            case .pet: "pawprint.fill"
            }
        }
    }
    var plans: Set<Plan> = [.walk]
    /// Ключи собранных вещей.
    var done: Set<String> = []
    var extra: [String] = []
    /// Своё количество вместо посчитанного.
    var counts: [String: Int] = [:]
    /// Что решил не брать.
    var hidden: Set<String> = []
    /// Проверено перед дорогой домой.
    var back: Set<String> = []
    /// Напомнить вечером накануне.
    var remind = false

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        plans = Set((try c.decodeIfPresent([String].self, forKey: .plans) ?? []).compactMap(Plan.init))
        done = try c.decodeIfPresent(Set<String>.self, forKey: .done) ?? []
        extra = try c.decodeIfPresent([String].self, forKey: .extra) ?? []
        counts = try c.decodeIfPresent([String: Int].self, forKey: .counts) ?? [:]
        hidden = try c.decodeIfPresent(Set<String>.self, forKey: .hidden) ?? []
        back = try c.decodeIfPresent(Set<String>.self, forKey: .back) ?? []
        remind = try c.decodeIfPresent(Bool.self, forKey: .remind) ?? false
    }

    /// До 0.8 отметка хранилась по названию вещи.
    func has(_ t: Thing) -> Bool { done.contains(t.id) || done.contains(t.title) }
    mutating func toggle(_ t: Thing) {
        if has(t) { done.remove(t.id); done.remove(t.title) } else { done.insert(t.id) }
    }
    mutating func remove(_ t: Thing) {
        done.remove(t.id); done.remove(t.title)
        if t.zone == .own { extra.removeAll { Self.own($0) == t.id } } else { hidden.insert(t.id) }
    }
    static func own(_ s: String) -> String { "own:" + s.lowercased() }

    /// Список вещей по дням, погоде и планам. Без прогноза одежда на обе погоды.
    func things(_ c: PackContext) -> [Thing] {
        var r: [Thing] = []
        func add(_ id: String, _ title: String, _ icon: String, _ z: Thing.Zone, _ n: Int? = nil, _ why: String? = nil, cabin: Bool = false) {
            guard !hidden.contains(id) else { return }
            r.append(Thing(id: id, title: title, icon: icon, zone: z, count: n.map { counts[id] ?? $0 }, why: why, cabin: cabin))
        }
        let low = c.low ?? 10, high = c.high ?? 20, n = min(max(1, c.days), 8), wash = c.days > 8 ? L("дальше стирка") : nil
        let night = c.low.map { L("ночью \(Sky.deg($0))") }, day = c.high.map { L("днём \(Sky.deg($0))") }

        add("passport", c.abroad ? L("Паспорт") : L("Документ"), "person.text.rectangle.fill", .docs, cabin: true)
        add("card", L("Банковская карта"), "creditcard.fill", .docs, cabin: true)
        add("policy", L("Страховка"), "cross.case.fill", .docs, cabin: true)

        add("tee", L("Футболки"), "tee", .clothes, n, wash)
        add("briefs", L("Бельё"), "briefs", .clothes, n + 1)
        add("socks", L("Носки"), "socks", .clothes, n + 1)
        add("pants", L("Брюки"), "pants", .clothes, c.days > 4 ? 2 : 1)
        if low < 14 { add("hoodie", L("Тёплая кофта"), "hoodie", .clothes, nil, night) }
        if low < 10 { add("coat", L("Куртка"), "coat", .clothes, nil, night) }
        if low < 3 || plans.contains(.snow) { add("beanie", L("Шапка и перчатки"), "beanie", .clothes, nil, night); add("thermal", L("Термобельё"), "thermal", .clothes) }
        if high >= 24 { add("shorts", L("Шорты"), "shorts", .clothes, 2, day); add("cap", L("Головной убор"), "cap", .clothes, nil, day) }
        if let w = c.rain { add("rain", L("Дождевик или зонт"), "umbrella.fill", .clothes, nil, L("дождь: \(w)")) }
        if plans.contains(.walk) { add("shoe", L("Удобная обувь"), "shoe", .clothes) }
        if plans.contains(.dinner) { add("dress", L("Одежда для ужина"), "dress", .clothes) }
        if c.temple { add("scarf", L("Закрыть плечи и колени"), "scarf", .clothes, nil, L("храм в плане")) }
        if plans.contains(.swim) || c.beach {
            add("swim", L("Купальник или плавки"), "swim", .clothes, nil, c.beach ? L("пляж в плане") : nil); add("flip", L("Шлёпанцы"), "flip", .clothes); add("towel", L("Полотенце"), "towel", .clothes)
        }
        if plans.contains(.snow) { add("snowwear", L("Непромокаемый костюм"), "coat", .clothes); add("goggles", L("Лыжная маска"), "eyeglasses", .clothes) }
        if plans.contains(.sport) { add("sportwear", L("Спортивная форма"), "tee", .clothes); add("sneakers", L("Кроссовки"), "shoe", .clothes) }

        add("bank", L("Пауэрбанк"), "battery.100percent.bolt", .tech, nil, nil, cabin: true)
        add("buds", L("Наушники"), "headphones", .tech, nil, nil, cabin: true)
        if let p = c.plug { add("plug", L("Переходник для розетки"), "powerplug.fill", .tech, nil, p.isEmpty ? nil : L("тип \(p.map(String.init).joined(separator: ", "))")) }
        if plans.contains(.vlog) {
            add("camera", L("Камера"), "camera.fill", .tech, nil, nil, cabin: true); add("sd", L("Карты памяти"), "sdcard.fill", .tech, 2, nil, cabin: true)
            add("mic", L("Микрофон"), "mic.fill", .tech); add("tripod", L("Мини-штатив"), "tripod", .tech); add("battery", L("Запасной аккумулятор"), "battery.100", .tech, nil, nil, cabin: true)
        }
        if plans.contains(.work) { add("laptop", L("Ноутбук и зарядка"), "laptopcomputer", .tech, nil, nil, cabin: true) }

        add("meds", L("Свои лекарства"), "pills.fill", .care, nil, nil, cabin: true)
        add("plaster", L("Пластыри"), "bandage.fill", .care)
        add("deo", L("Дезодорант"), "bottle", .care)
        if high >= 24 || plans.contains(.swim) || plans.contains(.snow) || c.beach { add("spf", L("Крем от солнца"), "tube", .care, nil, day) }
        if plans.contains(.kid) { add("wipes", L("Влажные салфетки"), "bag.fill", .care); add("kidmeds", L("Детская аптечка"), "cross.case.fill", .care, nil, nil, cabin: true); add("toy", L("Любимая игрушка"), "teddybear.fill", .care, nil, nil, cabin: true); add("snack", L("Перекус в дорогу"), "carrot.fill", .care, nil, nil, cabin: true) }

        if plans.contains(.pet) {
            add("petpass", L("Паспорт питомца"), "book.closed.fill", .pet, nil, nil, cabin: true)
            add("petfood", L("Корм"), "bag.fill", .pet, nil, Fmt.plural(c.days, L("день"), L("дня"), L("дней")))
            add("petbowl", L("Миска"), "bowl", .pet); add("leash", L("Поводок"), "pawprint.fill", .pet); add("muzzle", L("Намордник"), "pawprint.circle.fill", .pet); add("petbags", L("Пакеты"), "trash.fill", .pet)
        }
        for x in extra { r.append(Thing(id: Self.own(x), title: x, icon: Self.icon(x), zone: .own)) }

        add("charger", L("Зарядка телефона"), "cable.connector", .last)
        add("brush", L("Зубная щётка"), "brush", .last)
        add("keys", L("Ключи от дома"), "key.fill", .last, nil, nil, cabin: true)

        add("stove", L("Выключить плиту"), "flame.fill", .home); add("windows", L("Закрыть окна"), "window.vertical.closed", .home)
        add("water", L("Перекрыть воду"), "drop.fill", .home); add("trash", L("Вынести мусор"), "trash.fill", .home)
        return r
    }

    /// Подсказки под полем «Своё».
    static var ideas: [String] { [L("Очки"), L("Линзы"), L("Бритва"), L("Косметика"), L("Беруши"), L("Книга"), L("Бутылка для воды"), L("Рюкзак"), L("Подушка для шеи"), L("Замок")] }

    /// Значок своей вещи по слову в названии.
    static func icon(_ s: String) -> String {
        let t = s.lowercased()
        let table: [(String, [String])] = [("eyeglasses", ["очк", "glasses"]), ("eye.fill", ["линз", "lens"]), ("scissors", ["бритв", "razor", "ножниц"]), ("tube", ["космет", "крем", "cream", "makeup"]), ("ear.fill", ["беруш", "earplug"]),
            ("book.fill", ["книг", "book"]), ("bottle", ["бутыл", "вода", "bottle", "шампун"]), ("backpack.fill", ["рюкзак", "backpack", "сумк", "bag"]), ("moon.zzz.fill", ["подуш", "маск", "pillow", "mask"]), ("lock.fill", ["замок", "lock"]),
            ("gift.fill", ["подар", "gift"]), ("ipad.landscape", ["планшет", "ipad", "tablet"]), ("gamecontroller.fill", ["игр", "game"]), ("applewatch", ["часы", "watch"]), ("tee", ["футбол", "рубаш", "shirt"]), ("shoe", ["обув", "кроссов", "shoe"]), ("banknote.fill", ["налич", "деньг", "cash"])]
        return table.first { $0.1.contains { t.contains($0) } }?.0 ?? "tag.fill"
    }

    /// Список текстом, чтобы отправить.
    static func text(_ t: [Thing], done: (Thing) -> Bool) -> String {
        Thing.Zone.allCases.compactMap { z -> String? in
            let x = t.filter { $0.zone == z }
            return x.isEmpty ? nil : z.title + "\n" + x.map { (done($0) ? "✓ " : "– ") + $0.line }.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }
}
