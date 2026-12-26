import Foundation

/// Всё, что вехи знают о путешествиях. Считается один раз, дальше только читается.
struct Lore {
    var been: Set<String> = []
    var continents = 0
    var trips = 0
    var days = 0
    var km = 0.0
    var regions = 0
    var towns = 0
    var capitals = 0
    var unesco = 0, wonders = 0, parks = 0, peaks = 0, airports = 0
    var photos = PhotoLore()
    /// Годы поездок в каждую страну.
    var years: [String: Set<Int>] = [:]
}

/// Что видно только по снимкам.
struct PhotoLore: Codable, Hashable {
    var shots = 0
    var zones = 0
    var years = 0
    var nightTowns = 0
    var goldenDays = 0
    var blueDays = 0
    var low: Double?
    var high: Double?
    var north: Double?
    var south: Double?
    var east = false, west = false
    /// Сколько времён года снято в одном и том же городе и где.
    var seasons = 0
    var seasonTown: String?
    /// Самый большой перерыв между снимками одного места вдали от дома, лет.
    var gap = 0
    var gapTown: String?
    /// Доли для характера, от 0 до 1.
    var night = 0.0, morning = 0.0, city = 0.0, high800 = 0.0, summer = 0.0, winter = 0.0

    static func make(_ all: [Snap], home: String?, cities: (String) -> Town?) -> PhotoLore {
        var r = PhotoLore()
        let s = all.filter { !$0.screen }
        r.shots = s.count
        r.years = Set(s.filter { $0.d >= "1995" }.map(\.year)).count
        var night = Set<String>(), zones = Set<Int>(), golden = Set<String>(), blue = Set<String>()
        var seasons: [String: Set<Int>] = [:], span: [String: (String, String)] = [:]
        var suns: [String: Sun?] = [:], known: [String: Town?] = [:]
        var away = 0, n = (night: 0, morning: 0, city: 0, high: 0, summer: 0, winter: 0)
        for x in s where !x.air {
            guard let c = x.coord else { continue }
            r.north = max(r.north ?? -90, c.lat); r.south = min(r.south ?? 90, c.lat)
            if c.lon >= 0 { r.east = true } else { r.west = true }
            if let h = x.h, h > -430, h < 8900 { r.low = min(r.low ?? h, h); r.high = max(r.high ?? h, h) }
            guard let k = x.town else { continue }
            let town: Town?
            if let y = known[k] { town = y } else { town = cities(k); known[k] = town }
            guard let town else { continue }
            zones.insert(town.tz.secondsFromGMT(for: Date(timeIntervalSince1970: 1_768_000_000)) / 1800)
            let month = DayText.parts(x.d).1
            let season = ((month % 12) / 3 + (c.lat < 0 ? 2 : 0)) % 4
            seasons[k, default: []].insert(season)
            if x.m < 300 { night.insert(k) }
            if k == home { continue }
            away += 1
            if x.m >= 1260 || x.m < 300 { n.night += 1 }
            if x.m >= 300 && x.m < 540 { n.morning += 1 }
            if town.pop >= 300 { n.city += 1 }
            if (x.h ?? 0) > 800 { n.high += 1 }
            if season == 2 { n.summer += 1 }
            if season == 0 { n.winter += 1 }
            let old = span[k]
            span[k] = (min(old?.0 ?? x.d, x.d), max(old?.1 ?? x.d, x.d))
            let day = k + x.d
            if golden.contains(day), blue.contains(day) { continue }
            let sun: Sun?
            if let y = suns[day] { sun = y } else { sun = Sun(town.coord, day: DayText.date(x.d, tz: town.tz, minute: 720), tz: town.tz); suns[day] = sun }
            guard let sun else { continue }
            if (x.m >= sun.golden && x.m <= sun.set) || (x.m >= sun.rise && x.m <= sun.goldenEnd) { golden.insert(day) }
            if x.m > sun.set && x.m <= sun.blue { blue.insert(day) }
        }
        r.nightTowns = night.count; r.zones = zones.count; r.goldenDays = golden.count; r.blueDays = blue.count
        if let b = seasons.max(by: { ($0.value.count, $1.key) < ($1.value.count, $0.key) }) { r.seasons = b.value.count; r.seasonTown = b.key }
        for (k, v) in span { let y = DayText.days(from: v.0, to: v.1) / 365; if y > r.gap { r.gap = y; r.gapTown = k } }
        if away > 0 {
            let a = Double(away)
            r.night = Double(n.night) / a; r.morning = Double(n.morning) / a; r.city = Double(n.city) / a
            r.high800 = Double(n.high) / a; r.summer = Double(n.summer) / a; r.winter = Double(n.winter) / a
        }
        return r
    }
}

/// Личная веха. Ни очков, ни сравнения с другими: только сколько уже есть и сколько осталось.
struct Milestone: Identifiable, Hashable {
    enum Group: String, CaseIterable, Identifiable {
        case count, lands, unions, nature, light, memory
        var id: String { rawValue }
        var title: String { switch self { case .count: L("Путь"); case .lands: L("Части света"); case .unions: L("Союзы"); case .nature: L("Моря и горы"); case .light: L("Свет и время"); case .memory: L("Память и вкус") } }
    }
    var id: String
    var group: Group
    var title: String
    var sub: String
    var icon: String
    var hex: UInt32
    var now: Double
    var goal: Double
    /// Пройденные ступени: 5, 10, 25 стран.
    var passed: [Int] = []
    /// Страны набора, если это набор.
    var codes: [String] = []
    /// Откуда состав и когда сверен.
    var source: String?
    var url: String?
    var part: Double { goal > 0 ? min(1, now / goal) : 0 }
    var done: Bool { now >= goal }
    func missing(_ been: Set<String>) -> [String] { codes.filter { !been.contains($0) } }
}

enum Milestones {
    static let checked = "2026-12-26"
    private struct Pack { var id: String; var group: Milestone.Group; var title: String; var sub: String; var icon: String; var hex: UInt32; var codes: String; var source: String?; var url: String? }

    private static var packs: [Pack] { [
        Pack(id: "baltia", group: .lands, title: L("Балтия"), sub: L("Три столицы за одни выходные"), icon: "sailboat.fill", hex: 0x1669C0, codes: "EE LV LT"),
        Pack(id: "north", group: .lands, title: L("Северная Европа"), sub: L("От Копенгагена до Рейкьявика"), icon: "snowflake", hex: 0x155FB3, codes: "DK FI IS NO SE"),
        Pack(id: "iberia", group: .lands, title: L("Пиренейский полуостров"), sub: L("Испания, Португалия и Андорра"), icon: "sun.max.fill", hex: 0xB4470B, codes: "ES PT AD"),
        Pack(id: "isles", group: .lands, title: L("Британские острова"), sub: L("Два государства через Ирландское море"), icon: "cloud.rain.fill", hex: 0x0F6170, codes: "GB IE"),
        Pack(id: "balkans", group: .lands, title: L("Балканский полуостров"), sub: L("Страны, чья земля хотя бы частью лежит на полуострове"), icon: "mountain.2.fill", hex: 0x187A3B, codes: "AL BA BG GR HR ME MK RO RS SI TR"),
        Pack(id: "tiny", group: .lands, title: L("Карликовые государства"), sub: L("Шесть самых маленьких в Европе"), icon: "crown.fill", hex: 0xA35C00, codes: "AD LI MC MT SM VA"),
        Pack(id: "caucasus", group: .lands, title: L("Южный Кавказ"), sub: L("Между Чёрным и Каспийским морем"), icon: "mountain.2.fill", hex: 0x4338B8, codes: "AM AZ GE"),
        Pack(id: "silk", group: .lands, title: L("Средняя Азия"), sub: L("Города Шёлкового пути"), icon: "building.columns.fill", hex: 0xA35C00, codes: "KZ KG TJ TM UZ"),
        Pack(id: "maghreb", group: .lands, title: L("Магриб"), sub: L("Северная Африка у моря"), icon: "sun.dust.fill", hex: 0xB4470B, codes: "DZ LY MA MR TN"),
        Pack(id: "centro", group: .lands, title: L("Центральная Америка"), sub: L("От Мексики до Колумбии"), icon: "bird.fill", hex: 0x16834F, codes: "BZ CR GT HN NI PA SV"),
        Pack(id: "carib", group: .lands, title: L("Карибы"), sub: L("Островные государства"), icon: "beach.umbrella.fill", hex: 0x0F6170, codes: "AG BB BS CU DM DO GD HT JM KN LC TT VC"),
        Pack(id: "tasman", group: .lands, title: L("Через Тасманово море"), sub: L("Австралия и Новая Зеландия"), icon: "water.waves", hex: 0x1669C0, codes: "AU NZ"),
        Pack(id: "eu", group: .unions, title: L("Европейский союз"), sub: L("27 стран"), icon: "star.circle.fill", hex: 0x155FB3, codes: Schengen.eu.sorted().joined(separator: " "), source: L("Европейский союз"), url: "https://european-union.europa.eu/principles-countries-history/eu-countries_en"),
        Pack(id: "schengen", group: .unions, title: L("Шенген"), sub: L("29 стран без границ между собой"), icon: "arrow.left.arrow.right.circle.fill", hex: 0x4338B8, codes: Schengen.zone.sorted().joined(separator: " "), source: L("Еврокомиссия"), url: "https://home-affairs.ec.europa.eu/policies/schengen/schengen-area_en"),
        Pack(id: "euro", group: .unions, title: L("Еврозона"), sub: L("21 страна, последняя вошла Болгария"), icon: "eurosign.circle.fill", hex: 0x0F6170, codes: "AT BE BG CY DE EE ES FI FR GR HR IE IT LT LU LV MT NL PT SI SK", source: L("Европейский центральный банк"), url: "https://www.ecb.europa.eu/press/pr/date/2026/html/ecb.pr260101~c830245e42.en.html"),
        Pack(id: "benelux", group: .unions, title: L("Бенилюкс"), sub: L("Три соседа"), icon: "3.circle.fill", hex: 0xB4470B, codes: "BE NL LU", source: L("Союз Бенилюкс"), url: "https://www.benelux.int"),
        Pack(id: "visegrad", group: .unions, title: L("Вишеградская четвёрка"), sub: L("Венгрия, Польша, Словакия, Чехия"), icon: "4.circle.fill", hex: 0x9A2340, codes: "CZ HU PL SK", source: L("Вишеградская группа"), url: "https://www.visegradgroup.eu"),
        Pack(id: "asean", group: .unions, title: L("АСЕАН"), sub: L("11 стран Юго-Восточной Азии"), icon: "leaf.circle.fill", hex: 0x16834F, codes: "BN ID KH LA MM MY PH SG TH TL VN", source: "ASEAN", url: "https://asean.org/member-states/"),
        Pack(id: "gulf", group: .unions, title: L("Страны Залива"), sub: L("Совет сотрудничества арабских государств"), icon: "drop.circle.fill", hex: 0xA35C00, codes: "AE BH KW OM QA SA", source: L("Совет сотрудничества"), url: "https://www.gcc-sg.org"),
        Pack(id: "med", group: .nature, title: L("Вокруг Средиземного моря"), sub: L("Государства с выходом к морю"), icon: "water.waves", hex: 0x1669C0, codes: "AL BA CY DZ EG ES FR GR HR IL IT LB LY MA MC ME MT SI SY TN TR"),
        Pack(id: "adria", group: .nature, title: L("Адриатика"), sub: L("Берег от Венеции до Влёры"), icon: "sailboat.fill", hex: 0x0F6170, codes: "AL BA HR IT ME SI"),
        Pack(id: "black", group: .nature, title: L("Чёрное море"), sub: L("Шесть стран на берегу"), icon: "water.waves", hex: 0x50555E, codes: "BG GE RO RU TR UA"),
        Pack(id: "baltic", group: .nature, title: L("Балтийское море"), sub: L("Девять стран на берегу"), icon: "wind", hex: 0x155FB3, codes: "DE DK EE FI LT LV PL RU SE"),
        Pack(id: "danube", group: .nature, title: L("По Дунаю"), sub: L("Десять стран от истока до дельты"), icon: "ferry.fill", hex: 0x4338B8, codes: "AT BG DE HR HU MD RO RS SK UA"),
        Pack(id: "alps", group: .nature, title: L("Альпы"), sub: L("Страны Альпийской конвенции"), icon: "mountain.2.fill", hex: 0x187A3B, codes: "AT CH DE FR IT LI MC SI", source: L("Альпийская конвенция"), url: "https://www.alpconv.org"),
        Pack(id: "andes", group: .nature, title: L("Анды"), sub: L("Самая длинная горная цепь на суше"), icon: "mountain.2.fill", hex: 0x9A2340, codes: "AR BO CL CO EC PE VE"),
        Pack(id: "himalaya", group: .nature, title: L("Гималаи"), sub: L("Пять стран у крыши мира"), icon: "mountain.2.fill", hex: 0x6A45C8, codes: "BT CN IN NP PK"),
        Pack(id: "sahara", group: .nature, title: L("Сахара"), sub: L("Десять стран одной пустыни"), icon: "sun.max.fill", hex: 0xB4470B, codes: "DZ EG LY MA ML MR NE SD TD TN"),
        Pack(id: "equator", group: .nature, title: L("На экваторе"), sub: L("Страны, чью сушу он пересекает"), icon: "circle.lefthalf.filled", hex: 0x16834F, codes: "BR CD CG CO EC GA ID KE SO ST UG"),
        Pack(id: "arctic", group: .nature, title: L("Арктика"), sub: L("Восемь стран за Полярным кругом"), icon: "snowflake", hex: 0x1669C0, codes: "CA DK FI IS NO RU SE US"),
        Pack(id: "diet", group: .memory, title: L("Средиземноморская кухня"), sub: L("Семь стран из списка ЮНЕСКО"), icon: "carrot.fill", hex: 0xB4470B, codes: "CY ES GR HR IT MA PT", source: L("ЮНЕСКО, нематериальное наследие"), url: "https://ich.unesco.org/en/RL/mediterranean-diet-00884"),
        Pack(id: "tango", group: .memory, title: L("Родина танго"), sub: L("Оба берега Ла-Платы"), icon: "music.note", hex: 0x9A2340, codes: "AR UY", source: L("ЮНЕСКО, нематериальное наследие"), url: "https://ich.unesco.org/en/RL/tango-00258")
    ] }

    static func all(_ l: Lore, town: (String) -> String?) -> [Milestone] {
        var r: [Milestone] = []
        /// Одна карточка на тему: следующая ступень и уже пройденные.
        func steps(_ id: String, _ g: Milestone.Group, _ title: String, _ sub: String, _ icon: String, _ hex: UInt32, _ v: Double, _ s: [Int]) {
            let next = s.first { Double($0) > v } ?? s.last ?? 1
            r.append(Milestone(id: id, group: g, title: title, sub: sub, icon: icon, hex: hex, now: v, goal: Double(next), passed: s.filter { Double($0) <= v }))
        }
        let p = l.photos, un = l.been.filter { Atlas.un.contains($0) }.count
        steps("countries", .count, L("Страны"), L("Государства ООН, где ты был"), "flag.fill", 0xA35C00, Double(un), [1, 5, 10, 25, 50, 75, 100, 150, 193])
        steps("continents", .count, L("Континенты"), L("Всего семь, с Антарктидой"), "globe.europe.africa.fill", 0x16834F, Double(l.continents), [1, 3, 5, 6, 7])
        steps("towns", .count, L("Города"), L("Не считая тех, что проездом"), "building.2.fill", 0x1669C0, Double(l.towns), [5, 10, 25, 50, 100, 250, 500])
        steps("capitals", .count, L("Столицы"), L("По геометкам снимков"), "building.columns.fill", 0x6A45C8, Double(l.capitals), [1, 5, 10, 25, 50, 100])
        steps("regions", .count, L("Регионы"), L("Области и провинции"), "map.fill", 0x0F6170, Double(l.regions), [5, 10, 25, 50, 100, 250])
        steps("trips", .count, L("Поездки"), L("Записанные и найденные по фото"), "suitcase.rolling.fill", 0xB4470B, Double(l.trips), [1, 5, 10, 25, 50, 100])
        steps("days", .count, L("Дни в пути"), L("Сколько дней ты был не дома"), "calendar", 0x4338B8, Double(l.days), [7, 30, 100, 365, 1000])
        steps("km", .count, L("Километры"), L("40 075 км: один оборот вокруг Земли"), "airplane", 0x155FB3, l.km.rounded(), [1000, 5000, 10000, 40075, 100000, 384400])
        steps("airports", .count, L("Аэропорты"), L("Отмеченные в «Наследии»"), "airplane.arrival", 0x50555E, Double(l.airports), [5, 15, 30, 60])
        steps("unesco", .memory, L("Наследие ЮНЕСКО"), L("Отмеченные объекты"), "building.columns.fill", 0xA35C00, Double(l.unesco), [1, 5, 10, 25, 50, 100])
        steps("wonders", .memory, L("Чудеса света"), L("Древние и новые"), "star.fill", 0xB02A66, Double(l.wonders), [1, 3, 5, 7])
        steps("parks", .nature, L("Национальные парки"), L("Отмеченные в «Наследии»"), "tree.fill", 0x187A3B, Double(l.parks), [1, 5, 10, 25])
        for x in packs {
            let c = x.codes.split(separator: " ").map(String.init)
            r.append(Milestone(id: x.id, group: x.group, title: x.title, sub: x.sub, icon: x.icon, hex: x.hex, now: Double(c.filter { l.been.contains($0) }.count), goal: Double(c.count), codes: c, source: x.source, url: x.url))
        }
        // Полушария и берега считаем и по странам, и по снимкам.
        let spots = l.been.compactMap { Atlas.byCode[$0]?.coord }
        let half = [spots.contains { $0.lat > 0 } || (p.north ?? -1) > 0, spots.contains { $0.lat < 0 } || (p.south ?? 1) < 0, spots.contains { $0.lon > 0 } || p.east, spots.contains { $0.lon < 0 } || p.west]
        steps("halves", .nature, L("Четыре полушария"), L("Север, юг, восток и запад"), "circle.grid.2x2.fill", 0x155FB3, Double(half.filter { $0 }.count), [4])
        let west: Set<String> = ["CA", "US", "MX", "BR", "AR", "UY", "VE", "CO", "CU", "DO", "BS", "PA", "CR"], east: Set<String> = ["PT", "ES", "FR", "IE", "GB", "IS", "NO", "MA", "SN", "GH", "NA", "ZA"]
        steps("atlantic", .nature, L("Оба берега Атлантики"), L("Европа или Африка и Америка"), "water.waves.and.arrow.up", 0x0F6170, (l.been.isDisjoint(with: west) ? 0 : 1) + (l.been.isDisjoint(with: east) ? 0 : 1), [2])
        steps("polar", .nature, L("За Полярным кругом"), p.north.map { L("Самый северный снимок: \(degree(max(abs($0), abs(p.south ?? 0))))") } ?? L("66°34′ и дальше"), "snowflake", 0x4338B8, min(66.6, max(abs(p.north ?? 0), abs(p.south ?? 0))).rounded(.down), [66])
        let top = max(0, p.high ?? 0), sea = (p.low ?? 999) < 50
        steps("summit", .nature, L("От моря до вершины"), sea ? L("Берег уже есть, самый высокий снимок: \(Int(top)) м") : L("Нужен снимок у моря и снимок в горах"), "arrow.up.forward", 0x187A3B, sea ? top.rounded() : 0, [1000, 2000, 3000, 4000, 5000])
        steps("zones", .light, L("Часовые пояса"), L("По снимкам"), "clock.fill", 0x1669C0, Double(p.zones), [2, 4, 8, 12, 24])
        steps("golden", .light, L("Золотой час"), L("Дни, когда ты снимал при низком солнце"), "sun.horizon.fill", 0xA35C00, Double(p.goldenDays), [1, 10, 25, 50, 100])
        steps("blue", .light, L("Синий час"), L("Дни со снимками сразу после заката"), "moon.haze.fill", 0x155FB3, Double(p.blueDays), [1, 10, 25, 50, 100])
        steps("night", .light, L("Ночь в городе"), L("Города, где ты снимал после полуночи"), "moon.stars.fill", 0x6A45C8, Double(p.nightTowns), [1, 5, 10, 25])
        steps("seasons", .light, L("Четыре сезона"), p.seasonTown.flatMap(town).map { L("Одно место круглый год. Ближе всего: \($0)") } ?? L("Одно место круглый год"), "leaf.fill", 0x16834F, Double(p.seasons), [4])
        steps("then", .memory, L("Тогда и сейчас"), p.gapTown.flatMap(town).map { L("Вернуться туда же через годы. Пока дольше всего: \($0)") } ?? L("Вернуться туда же через годы"), "clock.arrow.circlepath", 0x9A2340, Double(p.gap), [5, 10, 20])
        steps("history", .memory, L("Годы в снимках"), L("За сколько лет есть фото"), "photo.stack.fill", 0x9A2C8F, Double(p.years), [1, 5, 10, 20, 30])
        let back = l.years.values.map { y -> Int in let s = y.sorted(); return zip(s, s.dropFirst()).map { $1 - $0 }.max() ?? 0 }.max() ?? 0
        steps("return", .memory, L("Снова здесь"), L("Вернуться в страну после перерыва в годах"), "arrow.uturn.backward", 0x0F6170, Double(back), [2, 5, 10])
        return r
    }
    /// Почти готовые: начаты, не закрыты, ближе всего к цели.
    static func near(_ m: [Milestone]) -> [Milestone] { Array(m.filter { !$0.done && $0.now > 0 && $0.part >= 0.4 && $0.id != "polar" && $0.id != "summit" }.sorted { $0.part > $1.part }.prefix(6)) }
    static func degree(_ v: Double) -> String { String(format: "%.1f°", v).replacingOccurrences(of: ".", with: Lang.decimal) }
}

/// Характер путешественника: одна фраза и числа, из которых она вышла.
struct Temper: Equatable {
    struct Trait: Equatable, Identifiable { var title: String; var why: String; var icon: String; var part: Double; var id: String { title } }
    var title: String
    var line: String
    var icon: String
    var hex: UInt32
    var traits: [Trait]

    /// nil, пока стран меньше трёх: по двум поездкам характер не виден.
    static func make(_ l: Lore) -> Temper? {
        guard l.been.count >= 3 else { return nil }
        let p = l.photos
        func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
        let long = l.trips > 0 ? Double(l.days) / Double(l.trips) : 0
        let again = l.years.values.filter { $0.count > 1 }.count
        var t: [(Trait, String, String, UInt32)] = []
        if p.shots > 0 {
            t.append((Trait(title: L("Город"), why: L("\(pct(p.city)) снимков в больших городах"), icon: "building.2.fill", part: p.city), L("Городской исследователь"), L("Тебе нужны улицы, рынки и огни большого города."), 0x1669C0))
            t.append((Trait(title: L("Горы"), why: L("\(pct(p.high800)) снимков выше 800 м"), icon: "mountain.2.fill", part: min(1, p.high800 * 2.5)), L("Человек гор"), L("Чем выше дорога, тем чаще ты достаёшь камеру."), 0x187A3B))
            t.append((Trait(title: L("Вечер и ночь"), why: L("\(pct(p.night)) снимков после девяти вечера"), icon: "moon.stars.fill", part: min(1, p.night * 2.5)), L("Ночной странник"), L("Твои города просыпаются после заката."), 0x4338B8))
            t.append((Trait(title: L("Раннее утро"), why: L("\(pct(p.morning)) снимков до девяти утра"), icon: "sunrise.fill", part: min(1, p.morning * 3)), L("Ранняя птица"), L("Ты видишь города раньше, чем в них просыпаются."), 0xA35C00))
            t.append((Trait(title: L("Лето"), why: L("\(pct(p.summer)) снимков летом"), icon: "sun.max.fill", part: max(0, p.summer * 1.6 - 0.4)), L("Охотник за летом"), L("Ты едешь туда, где тепло."), 0xB4470B))
            t.append((Trait(title: L("Зима"), why: L("\(pct(p.winter)) снимков зимой"), icon: "snowflake", part: max(0, p.winter * 1.8 - 0.4)), L("Зимний путешественник"), L("Снег тебя не останавливает."), 0x155FB3))
        }
        t.append((Trait(title: L("Долгая дорога"), why: L("В среднем \(Fmt.plural(Int(long.rounded()), L("день"), L("дня"), L("дней"))) на поездку"), icon: "road.lanes", part: min(1, long / 16)), L("Мастер долгих дорог"), L("Тебе мало выходных: хочется пожить на новом месте."), 0x0F6170))
        t.append((Trait(title: L("Возвращения"), why: L("Стран, куда ты вернулся: \(again)"), icon: "arrow.uturn.backward", part: min(1, Double(again) / Double(l.been.count) * 1.6)), L("Тот, кто возвращается"), L("Любимые места ты не меняешь на новые."), 0x9A2340))
        t.append((Trait(title: L("Новое"), why: L("Стран: \(l.been.count), поездок: \(l.trips)"), icon: "sparkles", part: l.trips > 0 ? min(1, Double(l.been.count) / Double(l.trips) * 0.9) : 0), L("Первооткрыватель"), L("Почти каждая поездка у тебя в новую страну."), 0xB02A66))
        let s = t.sorted { $0.0.part > $1.0.part }
        return Temper(title: s[0].1, line: s[0].2, icon: s[0].0.icon, hex: s[0].3, traits: s.map(\.0))
    }
}

/// Цель на год. Прогресс считается сам по поездкам и снимкам.
struct Goal: Codable, Hashable, Identifiable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case countries, fresh, trips, days, towns
        var id: String { rawValue }
        var title: String { switch self { case .countries: L("Страны за год"); case .fresh: L("Новые страны"); case .trips: L("Поездки"); case .days: L("Дни в пути"); case .towns: L("Новые города") } }
        var icon: String { switch self { case .countries: "flag.fill"; case .fresh: "sparkles"; case .trips: "suitcase.rolling.fill"; case .days: "calendar"; case .towns: "building.2.fill" } }
        var hex: UInt32 { switch self { case .countries: 0xA35C00; case .fresh: 0xB02A66; case .trips: 0xB4470B; case .days: 0x4338B8; case .towns: 0x1669C0 } }
        var usual: Int { switch self { case .countries: 5; case .fresh: 2; case .trips: 4; case .days: 30; case .towns: 10 } }
    }
    var id = UUID()
    var year: Int
    var kind: Kind
    var target: Int

    static func progress(_ k: Kind, year: Int, _ j: [Journey], home: String?, snaps: [Snap]) -> Int {
        let y = String(year), mine = j.filter { $0.code != home || home == nil }
        let now = mine.filter { $0.from.hasPrefix(y) || $0.to.hasPrefix(y) }
        switch k {
        case .countries: return Set(now.compactMap(\.code)).count
        case .fresh:
            let old = Set(mine.filter { $0.from < y }.compactMap(\.code))
            return Set(now.compactMap(\.code)).subtracting(old).count
        case .trips: return j.filter { $0.from.hasPrefix(y) }.count
        case .days:
            let utc = TimeZone(secondsFromGMT: 0)!
            var d = Set<String>()
            for x in now { for i in 0...max(0, min(400, DayText.days(from: x.from, to: x.to))) { let t = DayText.text(DayText.date(x.from, tz: utc, plus: i), tz: utc); if t.hasPrefix(y) { d.insert(t) } } }
            return d.count
        case .towns:
            let t = Snaps.towns(snaps).filter { !$0.passing }
            return t.filter { ($0.days.min() ?? "").hasPrefix(y) }.count
        }
    }
}

/// Какая страна была в какой день.
enum DayMap {
    static func make(_ j: [Journey], snaps: [Snap]) -> [String: String] {
        var r: [String: String] = [:]
        let utc = TimeZone(secondsFromGMT: 0)!
        for x in j { guard let c = x.code else { continue }; for i in 0...max(0, min(400, DayText.days(from: x.from, to: x.to))) { r[DayText.text(DayText.date(x.from, tz: utc, plus: i), tz: utc)] = c } }
        // Снимок точнее дат поездки: он знает, где ты был на самом деле.
        var n: [String: [String: Int]] = [:]
        for s in snaps where !s.air && !s.screen { if let c = s.code { n[s.d, default: [:]][c, default: 0] += 1 } }
        for (d, c) in n { r[d] = c.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key }
        return r
    }
}
