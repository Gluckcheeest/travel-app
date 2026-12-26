import Foundation

/// Поиск по снимкам словами. Часть слов понимает как место и дату, остальное ищет по тому, что телефон увидел на снимке.
enum PhotoWords {
    /// Начала слов и метки, которые ставит система распознавания Apple.
    static let map: [(stems: [String], labels: Set<String>)] = [
        (["закат", "рассвет", "sunset", "sunrise"], ["sunset_sunrise"]),
        (["мор", "океан", "sea", "ocean"], ["ocean", "beach", "shore", "underwater", "water_body", "surfing", "sailboat"]),
        (["пляж", "beach", "берег"], ["beach", "shore", "sand"]),
        (["гор", "вершин", "mountain"], ["mountain", "hill", "cliff"]),
        (["снег", "снеж", "зим", "snow", "winter"], ["snow", "snowball", "snowman", "snowmobile", "skiing", "snowboarding", "blizzard", "ice"]),
        (["лес", "forest"], ["forest", "jungle"]), (["дерев", "tree"], ["tree", "forest", "palm_tree", "evergreen", "oak_tree"]), (["пальм", "palm"], ["palm_tree"]),
        (["цвет", "роз", "flower"], ["flower", "blossom", "bouquet", "rose", "tulip", "sunflower", "flower_arrangement"]),
        (["водопад", "waterfall"], ["waterfall"]), (["рек", "river"], ["river", "creek"]), (["озер", "lake"], ["lake"]),
        (["пустын", "desert"], ["desert", "sand_dune"]), (["вулкан", "volcano"], ["volcano"]), (["пещер", "cave"], ["cave"]), (["скал", "cliff"], ["cliff", "rocks", "canyon"]),
        (["ночь", "ночн", "night"], ["night_sky", "moon", "nightclub"]), (["лун", "moon"], ["moon"]), (["неб", "облак", "sky", "cloud"], ["sky", "blue_sky", "cloudy"]), (["радуг", "rainbow"], ["rainbow"]), (["салют", "фейерверк", "firework"], ["fireworks"]),
        (["город", "улиц", "city", "street"], ["cityscape", "skyscraper", "street", "crosswalk", "alley", "streetcar"]), (["мост", "bridge"], ["bridge"]), (["башн", "tower"], ["tower", "lighthouse", "belltower", "clock_tower"]), (["замок", "замк", "двор", "castle", "palace"], ["castle", "ruins"]),
        (["церк", "собор", "храм", "мечет", "church", "temple"], ["stained_glass", "dome", "belltower", "gargoyle"]), (["здани", "архитект", "building"], ["building", "structure", "arch", "dome"]), (["памятник", "стату", "statue"], ["statue", "monument", "obelisk", "figurine"]), (["фонтан", "fountain"], ["fountain"]),
        (["музе", "картин", "museum"], ["museum", "painting", "art"]),
        (["ед", "food", "обед", "ужин", "завтрак"], ["food", "dessert", "seafood", "salad", "meat", "sandwich", "soup", "tapas", "restaurant"]), (["пицц", "pizza"], ["pizza"]), (["суши", "sushi"], ["sushi"]), (["бургер", "burger"], ["hamburger"]), (["торт", "десерт", "cake", "dessert"], ["cake", "dessert", "ice_cream", "cupcake", "baked_goods"]), (["морож", "ice cream"], ["ice_cream"]), (["фрукт", "fruit"], ["fruit", "berry", "citrus_fruit"]), (["рыб", "fish"], ["fish", "seafood"]),
        (["коф", "coffee"], ["coffee", "coffee_bean"]), (["вин", "wine"], ["wine", "red_wine", "white_wine", "wine_bottle", "vineyard"]), (["пив", "beer"], ["beer"]), (["напит", "коктейл", "drink"], ["drink", "cocktail", "juice", "liquid"]),
        (["собак", "пес", "щен", "dog"], ["dog", "canine"]), (["кош", "кот", "cat"], ["cat", "adult_cat", "feline", "kitten"]), (["птиц", "чайк", "bird"], ["bird", "gull", "pigeon", "parrot"]), (["животн", "звер", "animal"], ["animal", "mammal"]), (["лошад", "horse"], ["horse", "equestrian"]),
        (["люд", "челов", "people"], ["people", "crowd", "adult"]), (["ребен", "дет", "child", "kid"], ["child", "baby"]), (["концерт", "concert"], ["concert", "performance", "orchestra", "nightclub"]), (["вечерин", "праздник", "party"], ["celebration", "birthday_cake", "wedding", "disco_ball"]),
        (["машин", "авто", "car"], ["car", "automobile", "vehicle"]), (["поезд", "метро", "трамва", "train"], ["train", "train_real", "railroad", "streetcar", "tramway", "monorail", "train_station"]), (["самол", "аэропорт", "plane", "airport"], ["airplane", "aircraft", "airport"]), (["кораб", "лодк", "яхт", "boat", "ship"], ["boat", "sailboat", "speedboat", "yacht", "watercraft", "cruise_ship", "harbour"]), (["велосипед", "bike"], ["bicycle", "cycling"]), (["мотоцикл", "motorcycle"], ["motorcycle"]),
        (["бассейн", "pool"], ["pool", "swimming"]), (["отел", "номер", "hotel"], ["bedroom", "bed"]), (["билет", "документ", "ticket"], ["document", "ticket", "receipt"]), (["карт", "map"], ["map"]), (["магазин", "рынок", "market", "shop"], ["storefront", "interior_shop", "shopping_cart", "cart"]), (["парк", "park"], ["park", "garden", "playground"]), (["футбол", "стадион", "стадио", "stadium"], ["stadium", "soccer", "football"])
    ]
    private static let small: Set<String> = ["на", "в", "во", "и", "с", "со", "у", "из", "по", "для", "мой", "моя", "мои", "фото", "где", "the", "in", "at", "on", "of", "and", "with", "a", "my", "photo", "photos", "год", "году", "года"]
    static let months: [[String]] = [["январ", "january"], ["феврал", "february"], ["март", "march"], ["апрел", "april"], ["май", "мая", "мае", "may"], ["июн", "june"], ["июл", "july"], ["август", "august"], ["сентяб", "september"], ["октяб", "october"], ["нояб", "november"], ["декаб", "december"]]

    struct Query: Equatable {
        /// Каждая группа обязательна, внутри группы хватает одной метки.
        var labels: [Set<String>] = []
        var codes: Set<String> = []
        var towns: Set<String> = []
        var years: Set<String> = []
        var months: Set<Int> = []
        var video = false
        var unknown: [String] = []
        var empty: Bool { labels.isEmpty && codes.isEmpty && towns.isEmpty && years.isEmpty && months.isEmpty && !video }
    }
    /// Общее начало слов: «Испании» и «Испания», «Барселоне» и «Барселона».
    static func same(_ a: String, _ b: String) -> Bool {
        let a = a.lowercased().replacingOccurrences(of: "ё", with: "е"), b = b.lowercased().replacingOccurrences(of: "ё", with: "е")
        if a == b { return true }
        let n = a.commonPrefix(with: b).count
        return min(a.count, b.count) >= 4 && n >= max(3, max(a.count, b.count) - 3) && a.count - n <= 3 && b.count - n <= 2
    }
    static func parse(_ text: String, countries: [String: String], towns: [String: String]) -> Query {
        var q = Query()
        let words = text.lowercased().replacingOccurrences(of: "ё", with: "е").split { !$0.isLetter && !$0.isNumber && $0 != "-" }.map(String.init)
        for w in words where !small.contains(w) {
            if let n = Int(w), n > 1990, n < 2100 { q.years.insert(w); continue }
            if ["видео", "ролик", "video"].contains(w) { q.video = true; continue }
            let c = countries.filter { x in x.value.split(separator: " ").contains { same(w, String($0)) } }.keys
            if !c.isEmpty { q.codes.formUnion(c); continue }
            let t = towns.filter { x in x.value.split(separator: " ").contains { same(w, String($0)) } }.keys
            if !t.isEmpty { q.towns.formUnion(t); continue }
            if let m = months.firstIndex(where: { $0.contains { w.hasPrefix($0) } }) { q.months.insert(m + 1); continue }
            if ["лето", "летом", "summer"].contains(w) { q.months.formUnion([6, 7, 8]); continue }
            if ["весна", "весной", "spring"].contains(w) { q.months.formUnion([3, 4, 5]); continue }
            if ["осень", "осенью", "autumn"].contains(w) { q.months.formUnion([9, 10, 11]); continue }
            // Самое длинное подходящее начало: «морож» важнее, чем «мор».
            let hit = map.flatMap { x in x.stems.filter { w.hasPrefix($0) && ($0.count > 2 || w.count <= 4) }.map { ($0.count, x.labels) } }.max { $0.0 < $1.0 }
            if let hit { q.labels.append(hit.1) } else { q.unknown.append(w) }
        }
        return q
    }
    static func match(_ q: Query, _ s: Snap, labels: [String]?) -> Bool {
        if q.empty { return false }
        if q.video && !s.video { return false }
        if !q.codes.isEmpty && !q.codes.contains(s.code ?? "") { return false }
        if !q.towns.isEmpty && !q.towns.contains(s.town ?? "") { return false }
        if !q.years.isEmpty && !q.years.contains(s.year) { return false }
        if !q.months.isEmpty && !q.months.contains(DayText.parts(s.d).1) { return false }
        guard !q.labels.isEmpty else { return true }
        guard let labels else { return false }
        return q.labels.allSatisfy { g in labels.contains { g.contains($0) } }
    }
}

/// Дата из текста в любом обычном виде.
enum TextDate {
    private static let names: [(String, Int)] = [("янв", 1), ("фев", 2), ("мар", 3), ("апр", 4), ("мая", 5), ("май", 5), ("июн", 6), ("июл", 7), ("авг", 8), ("сен", 9), ("окт", 10), ("ноя", 11), ("дек", 12), ("jan", 1), ("feb", 2), ("mar", 3), ("apr", 4), ("may", 5), ("jun", 6), ("jul", 7), ("aug", 8), ("sep", 9), ("oct", 10), ("nov", 11), ("dec", 12), ("ian", 1), ("mai", 5), ("iun", 6), ("iul", 7), ("noi", 11), ("ene", 1), ("abr", 4), ("ago", 8), ("dic", 12)]
    static func all(_ s: String, year: Int? = nil) -> [String] {
        let t = s.lowercased()
        var r: [String] = []
        func add(_ y: Int, _ m: Int, _ d: Int) {
            let y = y < 100 ? 2000 + y : y
            guard (1...12).contains(m), (1...31).contains(d), (1970...2100).contains(y) else { return }
            let x = String(format: "%04d-%02d-%02d", y, m, d)
            if !r.contains(x) { r.append(x) }
        }
        for g in find(#"\b(20\d\d)[-./](\d{1,2})[-./](\d{1,2})\b"#, t) { add(Int(g[1])!, Int(g[2])!, Int(g[3])!) }
        for g in find(#"\b(\d{1,2})\s?[-./ ]\s?(\d{1,2})\s?[-./ ]\s?(20\d\d|\d\d)\b"#, t) { add(Int(g[3])!, Int(g[2])!, Int(g[1])!) }
        for g in find(#"\b(\d{1,2})[\s.-]*([a-zа-я]{3,9})\.?,?[\s.-]*(20\d\d|\d\d(?!\d|:))?"#, t) {
            guard let m = names.first(where: { g[2].hasPrefix($0.0) })?.1, let y = Int(g[3]) ?? year else { continue }
            add(y, m, Int(g[1])!)
        }
        for g in find(#"\b([a-z]{3,9})\.?\s(\d{1,2}),?\s(20\d\d)\b"#, t) { if let m = names.first(where: { g[1].hasPrefix($0.0) })?.1 { add(Int(g[3])!, m, Int(g[2])!) } }
        return r
    }
    static func find(_ p: String, _ s: String) -> [[String]] {
        guard let x = try? NSRegularExpression(pattern: p) else { return [] }
        let n = s as NSString
        return x.matches(in: s, range: NSRange(location: 0, length: n.length)).map { m in (0..<m.numberOfRanges).map { let r = m.range(at: $0); return r.location == NSNotFound ? "" : n.substring(with: r) } }
    }
}

/// Штамп в паспорте: страна и дата по распознанному тексту. Решает всегда человек, это только подсказка.
enum StampReader {
    struct Found: Equatable { var code: String?; var date: String?; var place: String? }
    /// Как страна подписана на своих штампах.
    private static let own: [(String, String)] = [("ROMANIA", "RO"), ("ESPANA", "ES"), ("ESPAÑA", "ES"), ("MAGYARORSZAG", "HU"), ("MAGYARORSZÁG", "HU"), ("OSTERREICH", "AT"), ("ÖSTERREICH", "AT"), ("DEUTSCHLAND", "DE"), ("BUNDESREPUBLIK", "DE"), ("ITALIA", "IT"), ("FRANCE", "FR"), ("PORTUGAL", "PT"), ("POLSKA", "PL"), ("LATVIJA", "LV"), ("LIETUVA", "LT"), ("EESTI", "EE"), ("HRVATSKA", "HR"), ("SLOVENIJA", "SI"), ("SLOVENSKO", "SK"), ("ČESK", "CZ"), ("CESKA", "CZ"), ("TURKIYE", "TR"), ("TÜRKİYE", "TR"), ("TÜRKIYE", "TR"), ("SRBIJA", "RS"), ("СРБИЈА", "RS"), ("БЪЛГАРИЯ", "BG"), ("BULGARIA", "BG"), ("УКРАЇНА", "UA"), ("UKRAINE", "UA"), ("MOLDOVA", "MD"), ("HELLAS", "GR"), ("ΕΛΛΑΣ", "GR"), ("ΕΛΛΑΔΑ", "GR"), ("CYPRUS", "CY"), ("KYPROS", "CY"), ("SUISSE", "CH"), ("SCHWEIZ", "CH"), ("NEDERLAND", "NL"), ("BELGIQUE", "BE"), ("BELGIE", "BE"), ("NORGE", "NO"), ("SVERIGE", "SE"), ("SUOMI", "FI"), ("DANMARK", "DK"), ("ISLAND", "IS"), ("SHQIPERI", "AL"), ("CRNA GORA", "ME"), ("UNITED ARAB EMIRATES", "AE"), ("U.A.E", "AE"), ("DUBAI", "AE"), ("THAILAND", "TH"), ("INDONESIA", "ID"), ("VIET NAM", "VN"), ("JAPAN", "JP"), ("日本国", "JP"), ("REPUBLIC OF KOREA", "KR"), ("SINGAPORE", "SG"), ("MALAYSIA", "MY"), ("U.S. CUSTOMS", "US"), ("UNITED STATES", "US"), ("UNITED KINGDOM", "GB"), ("UK BORDER", "GB"), ("GEORGIA", "GE"), ("ARMENIA", "AM"), ("ISRAEL", "IL"), ("EGYPT", "EG"), ("MAROC", "MA"), ("TUNISIE", "TN"), ("MEXICO", "MX"), ("BRASIL", "BR"), ("ARGENTINA", "AR"), ("MONTENEGRO", "ME"), ("SRI LANKA", "LK"), ("MALDIVES", "MV"), ("INDIA", "IN"), ("CHINA", "CN")]
    static func read(_ rows: [String], airports: [(code: String, name: String, country: String)] = []) -> Found {
        let all = rows.joined(separator: " ").uppercased()
        var f = Found(date: TextDate.all(all).first)
        f.code = own.filter { all.contains($0.0) }.max { $0.0.count < $1.0.count }?.1
        let words = Set(all.split { !$0.isLetter }.map(String.init))
        if let a = airports.first(where: { x in x.name.split(separator: " ").contains { $0.count > 4 && words.contains($0.uppercased()) } }) { f.place = a.name; if f.code == nil { f.code = a.country } }
        // В шенгенском штампе код страны стоит отдельно в углу: «RO», «ES».
        if f.code == nil { f.code = words.first { $0.count <= 3 && (Schengen.zone.contains($0) || $0 == "CY") } }
        return f
    }
}

/// Бронь или билет, найденные на скриншоте.
struct TicketText: Equatable {
    var kind: DocKind
    var title: String
    var number: String
    var date: String?
    /// Достаточно ли признаков, чтобы предлагать.
    static func read(_ rows: [String], airports: Set<String>, today: String) -> TicketText? {
        let all = rows.joined(separator: "\n"), low = all.lowercased(), up = all.uppercased()
        func has(_ w: [String]) -> Int { w.filter { low.contains($0) }.count }
        let flight = TextDate.find(#"\b([A-Z][A-Z0-9]|[0-9][A-Z])\s?(\d{2,4})\b"#, up).first { g in !["AM", "PM", "NO", "KM"].contains(g[1]) }
        var pair: (String, String)?
        for g in TextDate.find(#"\b([A-Z]{3})\b[^A-Z0-9]{1,12}\b([A-Z]{3})\b"#, up) where airports.contains(g[1]) && airports.contains(g[2]) && g[1] != g[2] { pair = (g[1], g[2]); break }
        let air = has(["рейс", "flight", "boarding", "посадоч", "gate", "выход", "zbor", "vuelo", "terminal", "терминал", "airlines"])
        let rail = has(["поезд", "train", "вагон", "coach", "платформа", "platform", "tren", "tåg", "renfe", "cfr"])
        let stay = has(["check-in", "заезд", "check-out", "выезд", "hotel", "отель", "booking", "airbnb", "ночей", "nights", "гостин", "hostel"])
        let show = has(["билет", "ticket", "admission", "сеанс", "ряд", "seat", "entrada", "bilet", "qr"])
        let y = Int(today.prefix(4))
        let dates = TextDate.all(all, year: y).filter { DayText.days(from: today, to: $0) > -400 }
        let code = TextDate.find(#"(?:pnr|booking|reservation|confirmation|бронь|брони|бронирования|код|reference|ref)[^A-Z0-9\n]{0,24}\n?\s?([A-Z0-9]{5,12})\b"#, all.replacingOccurrences(of: "№", with: " ")).map { $0[1] }.first { $0.contains(where: \.isNumber) || $0.count == 6 }
            ?? TextDate.find(#"\b(?:PNR|REF|CODE|NUMBER|БРОНИ|БРОНЬ|КОД)[:\s#№]{1,4}([A-Z0-9]{5,12})\b"#, up).map { $0[1] }.first ?? ""
        let first = rows.first { r in r.count > 4 && r.count < 44 && r.filter(\.isLetter).count > 4 } ?? ""
        if let pair, air > 0 || flight != nil { return TicketText(kind: .flight, title: "\(pair.0) – \(pair.1)" + (flight.map { ", \($0[1])\($0[2])" } ?? ""), number: code, date: dates.first) }
        if air > 1, let flight { return TicketText(kind: .flight, title: L("Рейс \(flight[1])\(flight[2])"), number: code, date: dates.first) }
        if stay > 1, !dates.isEmpty { return TicketText(kind: .stay, title: rows.first { $0.lowercased().contains("hotel") || $0.lowercased().contains("отель") } ?? first, number: code, date: dates.first) }
        if rail > 1, !dates.isEmpty { return TicketText(kind: .train, title: first, number: code, date: dates.first) }
        if show > 1, !dates.isEmpty { return TicketText(kind: .ticket, title: first, number: code, date: dates.first) }
        return nil
    }
}

/// Машинная строка паспорта: две строки по 44 знака (паспорт) или три по 30 (карта).
struct MRZ: Equatable {
    var number: String
    /// ГГММДД.
    var birth: String
    var expires: String
    var nation: String
    var name: String
    var issuer: String

    static func check(_ s: String) -> Int {
        let w = [7, 3, 1]
        return s.enumerated().reduce(0) { r, x in
            let a = x.element.asciiValue ?? 60
            let v = a >= 48 && a <= 57 ? Int(a) - 48 : a >= 65 && a <= 90 ? Int(a) - 55 : 0
            return r + v * w[x.offset % 3]
        } % 10
    }
    /// Строка, из которой получается ключ чипа.
    var key: String { number + "\(Self.check(number))" + birth + "\(Self.check(birth))" + expires + "\(Self.check(expires))" }
    static func key(number: String, birth: String, expires: String) -> String {
        MRZ(number: String((number.uppercased().filter { $0.isLetter || $0.isNumber } + "<<<<<<<<<").prefix(max(9, number.count))), birth: birth, expires: expires, nation: "", name: "", issuer: "").key
    }
    /// ГГММДД в ГГГГ-ММ-ДД. Срок паспорта всегда в этом веке.
    var expiresText: String? {
        guard expires.count == 6, let y = Int(expires.prefix(2)), let m = Int(expires.dropFirst(2).prefix(2)), let d = Int(expires.suffix(2)), (1...12).contains(m), (1...31).contains(d) else { return nil }
        return String(format: "20%02d-%02d-%02d", y, m, d)
    }
    /// Трёхбуквенный код гражданства в двухбуквенный.
    static let codes: [String: String] = ["ROU": "RO", "MDA": "MD", "UKR": "UA", "LVA": "LV", "LTU": "LT", "EST": "EE", "POL": "PL", "D": "DE", "ESP": "ES", "ITA": "IT", "FRA": "FR", "HUN": "HU", "AUT": "AT", "BGR": "BG", "CYP": "CY", "GRC": "GR", "PRT": "PT", "NLD": "NL", "BEL": "BE", "CZE": "CZ", "SVK": "SK", "SVN": "SI", "HRV": "HR", "SRB": "RS", "TUR": "TR", "ISR": "IL", "USA": "US", "GBR": "GB", "CAN": "CA", "KAZ": "KZ", "GEO": "GE", "ARM": "AM", "AZE": "AZ", "RUS": "RU", "BLR": "BY", "CHE": "CH", "IRL": "IE", "SWE": "SE", "FIN": "FI", "DNK": "DK", "NOR": "NO", "ISL": "IS", "LUX": "LU", "MLT": "MT"]
    var country: String? { Self.codes[nation.replacingOccurrences(of: "<", with: "")] }

    private static func fixDigits(_ s: String) -> String { String(s.map { ["O": "0", "Q": "0", "D": "0", "I": "1", "L": "1", "Z": "2", "S": "5", "B": "8", "G": "6"][$0] ?? $0 }) }
    static func parse(_ rows: [String]) -> MRZ? {
        let l = rows.map { String($0.uppercased().replacingOccurrences(of: "«", with: "<<").replacingOccurrences(of: "‹", with: "<").filter { $0 == "<" || ($0.isASCII && ($0.isLetter || $0.isNumber)) }) }
        func names(_ s: String) -> String { s.components(separatedBy: "<<").map { $0.split(separator: "<").map { $0.capitalized }.joined(separator: " ") }.filter { !$0.isEmpty }.reversed().joined(separator: " ") }
        for i in l.indices where l[i].count >= 40 && l[i].count <= 46 {
            let b = Array(l[i])
            let no = String(b[0..<9]), birth = fixDigits(String(b[13..<19])), exp = fixDigits(String(b[21..<27]))
            guard String(check(no)) == fixDigits(String(b[9])), String(check(birth)) == fixDigits(String(b[19])), String(check(exp)) == fixDigits(String(b[27])) else { continue }
            let top = i > 0 && l[i - 1].hasPrefix("P") ? l[i - 1] : l.first { $0.hasPrefix("P") && $0.contains("<<") } ?? ""
            return MRZ(number: no, birth: birth, expires: exp, nation: String(b[10..<13]), name: names(String(top.dropFirst(5))), issuer: String(top.dropFirst(2).prefix(3)))
        }
        for i in l.indices.dropLast() where l[i].count >= 28 && l[i].count <= 31 && l[i + 1].count >= 28 {
            let a = Array(l[i]), b = Array(l[i + 1])
            let no = String(a[5..<14]), birth = fixDigits(String(b[0..<6])), exp = fixDigits(String(b[8..<14]))
            guard String(check(no)) == fixDigits(String(a[14])), String(check(birth)) == fixDigits(String(b[6])), String(check(exp)) == fixDigits(String(b[14])) else { continue }
            return MRZ(number: no, birth: birth, expires: exp, nation: String(b[15..<18]), name: i + 2 < l.count ? names(l[i + 2]) : "", issuer: String(a[2..<5]))
        }
        return nil
    }
}

/// Обычаи с чаевыми. Это привычка, а не правило: в счёте всегда важнее строка «service».
enum Tips {
    struct Habit: Equatable { var low: Int; var high: Int; var note: String }
    static func habit(_ code: String?) -> Habit {
        guard let code else { return Habit(low: 5, high: 10, note: L("Посмотри в счёте строку про обслуживание: возможно, оно уже включено.")) }
        if ["US", "CA"].contains(code) { return Habit(low: 15, high: 20, note: L("Чаевых ждут почти всегда: это большая часть заработка официанта.")) }
        if ["JP", "KR", "CN", "SG"].contains(code) { return Habit(low: 0, high: 0, note: L("Чаевые обычно не оставляют, могут даже догнать и вернуть.")) }
        if ["AU", "NZ", "DK", "NO", "SE", "FI", "IS"].contains(code) { return Habit(low: 0, high: 5, note: L("Обслуживание уже в цене. Можно округлить, если понравилось.")) }
        if ["IT", "FR", "ES", "PT", "BE", "NL", "LU", "GR", "CY", "MT", "CH"].contains(code) { return Habit(low: 0, high: 10, note: L("Часто достаточно мелочи или округлить. За хороший вечер оставляют 5–10%.")) }
        if ["RO", "MD", "HU", "BG", "RS", "UA", "PL", "CZ", "SK", "DE", "AT", "HR", "SI", "TR", "LV", "LT", "EE", "GE", "AM", "GB", "IE", "ME", "AL", "BA", "MK"].contains(code) { return Habit(low: 5, high: 10, note: L("Около 10% в ресторане с официантом. Проверь, нет ли сервиса в счёте.")) }
        if ["MX", "EG", "MA", "ZA", "BR", "CO", "PE", "AR", "CL", "IN", "TN", "JO"].contains(code) { return Habit(low: 10, high: 15, note: L("Обычно 10–15%, мелочь дают и за небольшую помощь.")) }
        return Habit(low: 5, high: 10, note: L("Посмотри в счёте строку про обслуживание: возможно, оно уже включено."))
    }
    /// На человека, с округлением вверх до сотых.
    static func each(_ bill: Double, tip: Int, people: Int) -> Double { (bill * (1 + Double(tip) / 100) / Double(max(1, people)) * 100).rounded(.up) / 100 }
}

/// Сравнение двух карт по QR: только коды стран, без сервера и аккаунтов.
struct MapCard: Equatable {
    var name: String
    var been: Set<String>
    var dream: Set<String>
    var link: String {
        var c = URLComponents(); c.scheme = "daleko"; c.host = "map"
        c.queryItems = [URLQueryItem(name: "n", value: String(name.prefix(24))), URLQueryItem(name: "b", value: been.sorted().joined()), URLQueryItem(name: "d", value: dream.sorted().joined())]
        return c.string ?? ""
    }
    init(name: String, been: Set<String>, dream: Set<String>) { self.name = name; self.been = been; self.dream = dream }
    init?(_ s: String) {
        guard let c = URLComponents(string: s), c.scheme == "daleko", c.host == "map" else { return nil }
        func set(_ k: String) -> Set<String> {
            let v = Array(c.queryItems?.first { $0.name == k }?.value ?? "")
            return Set(stride(from: 0, to: v.count - 1, by: 2).map { String(v[$0...$0 + 1]) }.filter { Atlas.byCode[$0] != nil })
        }
        name = String((c.queryItems?.first { $0.name == "n" }?.value ?? "").prefix(24)); been = set("b"); dream = set("d")
    }
}
