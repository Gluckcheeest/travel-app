import Foundation

/// Слово на языке места: «парк» в Барселоне это parc.
enum LocalWord {
    /// Язык вывесок. Там, где в стране их несколько, смотрим ещё и на координаты.
    static func language(_ code: String?, _ c: Coord) -> String {
        guard let code else { return "en" }
        switch code {
        case "ES" where (40.5...42.9).contains(c.lat) && (0.15...3.4).contains(c.lon) && !(c.lat < 40.75 && c.lon < 0.2): return "ca"
        case "BE": return c.lat < 50.78 || Planner.distance(c, Coord(lat: 50.8467, lon: 4.3525)) < 9 ? "fr" : "nl"
        case "CH": return c.lon < 7.15 ? "fr" : c.lat < 46.4 && c.lon > 8.4 ? "it" : "de"
        case "CA": return (45.0...62).contains(c.lat) && (-79.6 ... -64).contains(c.lon) ? "fr" : "en"
        case "MA", "TN", "DZ", "SN", "CI": return "fr"
        case "AE", "QA", "BH", "KW", "OM", "MV": return "en"
        case "TW", "HK", "MO", "CN": return "zh"
        case "XK": return "sq"
        default: break
        }
        let l = Facts.all[code]?.l.first ?? "en"
        return l == "no" ? "nb" : l
    }

    struct Topic: Equatable {
        var id: String
        /// Номер понятия в Викиданных: оттуда берём перевод на любой язык. Пусто: понятие ищем по первому слову.
        var q: String
        var words: [String]
        var kind: PlaceKind
        /// О таких местах пишут в Википедии, значит есть название и фото.
        var famous = false
    }
    static let topics: [Topic] = [
        Topic(id: "park", q: "Q22698", words: ["парк", "парки", "park", "parks"], kind: .nature, famous: true),
        Topic(id: "garden", q: "Q1107656", words: ["сад", "сады", "garden", "gardens"], kind: .nature, famous: true),
        Topic(id: "view", q: "Q6017969", words: ["смотровая площадка", "смотровая", "смотровые площадки", "вид на город", "вид", "обзорная площадка", "панорама", "viewpoint", "view", "views", "lookout", "observation deck"], kind: .view, famous: true),
        Topic(id: "museum", q: "Q33506", words: ["музей", "музеи", "museum", "museums"], kind: .museum, famous: true),
        Topic(id: "beach", q: "Q40080", words: ["пляж", "пляжи", "beach", "beaches"], kind: .nature, famous: true),
        Topic(id: "church", q: "Q16970", words: ["церковь", "храм", "собор", "церкви", "church", "churches"], kind: .sight, famous: true),
        Topic(id: "market", q: "Q330284", words: ["рынок", "рынки", "базар", "market", "markets"], kind: .shop, famous: true),
        Topic(id: "cafe", q: "Q30022", words: ["кофе", "кафе", "кофейня", "coffee", "cafe"], kind: .cafe),
        Topic(id: "food", q: "Q11707", words: ["ресторан", "рестораны", "еда", "restaurant", "restaurants", "food"], kind: .food),
        Topic(id: "bar", q: "Q187456", words: ["бар", "бары", "bar", "bars"], kind: .food),
        Topic(id: "bakery", q: "Q274393", words: ["пекарня", "булочная", "bakery"], kind: .cafe),
        Topic(id: "super", q: "Q180846", words: ["супермаркет", "продукты", "supermarket", "groceries"], kind: .shop),
        Topic(id: "pharmacy", q: "Q13107184", words: ["аптека", "аптеки", "pharmacy"], kind: .other),
        Topic(id: "hotel", q: "Q27686", words: ["отель", "отели", "гостиница", "hotel", "hotels"], kind: .stay),
        Topic(id: "mall", q: "Q11315", words: ["торговый центр", "тц", "mall", "shopping mall"], kind: .shop),
        Topic(id: "playground", q: "Q11875349", words: ["детская площадка", "игровая площадка", "playground"], kind: .nature),
        Topic(id: "vet", q: "", words: ["ветеринар", "ветеринарная клиника", "ветклиника", "ветеринарка", "ветврач", "vet", "veterinary", "veterinarian", "animal hospital"], kind: .other),
        Topic(id: "pets", q: "", words: ["зоомагазин", "корм для собак", "корм для кошек", "pet shop", "pet store"], kind: .shop),
        Topic(id: "hospital", q: "", words: ["больница", "госпиталь", "скорая", "клиника", "поликлиника", "врач", "доктор", "hospital", "clinic", "doctor"], kind: .other),
        Topic(id: "dentist", q: "", words: ["стоматолог", "зубной", "стоматология", "dentist"], kind: .other),
        Topic(id: "atm", q: "", words: ["банкомат", "банкоматы", "atm", "cash machine"], kind: .other),
        Topic(id: "bank", q: "", words: ["банк", "банки", "bank"], kind: .other),
        Topic(id: "exchange", q: "", words: ["обмен валют", "обменник", "currency exchange"], kind: .other),
        Topic(id: "gas", q: "", words: ["заправка", "азс", "бензин", "gas station", "petrol station"], kind: .other),
        Topic(id: "charge", q: "", words: ["зарядка", "зарядка для машины", "ev charger", "charging station"], kind: .other),
        Topic(id: "parking", q: "", words: ["парковка", "стоянка", "parking", "car park"], kind: .other),
        Topic(id: "police", q: "", words: ["полиция", "полицейский участок", "police", "police station"], kind: .other),
        Topic(id: "post", q: "", words: ["почта", "post office"], kind: .other),
        Topic(id: "laundry", q: "", words: ["прачечная", "стирка", "химчистка", "laundry", "laundromat"], kind: .other),
        Topic(id: "gym", q: "", words: ["спортзал", "фитнес", "тренажерный зал", "тренажёрный зал", "gym", "fitness"], kind: .other),
        Topic(id: "pool", q: "", words: ["бассейн", "swimming pool"], kind: .other),
        Topic(id: "hair", q: "", words: ["парикмахерская", "барбершоп", "салон красоты", "hairdresser", "barber", "barbershop"], kind: .other),
        Topic(id: "spa", q: "", words: ["спа", "массаж", "баня", "spa", "massage"], kind: .other),
        Topic(id: "cinema", q: "", words: ["кино", "кинотеатр", "cinema", "movie theater"], kind: .other),
        Topic(id: "theatre", q: "", words: ["театр", "театры", "theatre", "theater"], kind: .sight),
        Topic(id: "zoo", q: "", words: ["зоопарк", "zoo"], kind: .sight),
        Topic(id: "aquarium", q: "", words: ["аквариум", "океанариум", "aquarium"], kind: .sight),
        Topic(id: "station", q: "", words: ["вокзал", "жд вокзал", "train station", "railway station"], kind: .move),
        Topic(id: "metro", q: "", words: ["метро", "станция метро", "metro", "subway"], kind: .move),
        Topic(id: "airport", q: "", words: ["аэропорт", "аэропорты", "airport"], kind: .move),
        Topic(id: "rent", q: "", words: ["аренда машин", "прокат авто", "аренда авто", "car rental", "rent a car"], kind: .other),
        Topic(id: "baggage", q: "", words: ["камера хранения", "хранение багажа", "luggage storage", "left luggage"], kind: .other),
        Topic(id: "clothes", q: "", words: ["одежда", "магазин одежды", "clothes", "clothing store"], kind: .shop),
        Topic(id: "electronics", q: "", words: ["электроника", "магазин электроники", "electronics store"], kind: .shop),
        Topic(id: "coworking", q: "", words: ["коворкинг", "coworking"], kind: .other)]
    static func topic(_ q: String) -> Topic? {
        let t = q.lowercased().replacingOccurrences(of: "ё", with: "е").split(separator: " ").joined(separator: " ")
        func same(_ w: String) -> Bool { w.replacingOccurrences(of: "ё", with: "е") == t }
        if let x = topics.first(where: { $0.words.contains(where: same) }) { return x }
        // Недописанное или в другой форме: «ветеринары», «аптек», «стоматолога».
        guard t.count >= 5, !t.contains(" ") else { return nil }
        return topics.first { $0.words.contains { w in !w.contains(" ") && w.count >= 5 && (w.hasPrefix(t) || t.hasPrefix(w) && t.count - w.count <= 2 && !t.unicodeScalars.allSatisfy(\.isASCII)) } }
    }
    /// На каких словах искать, если первое ничего не дало: местное, испанское для Каталонии, английское, как написал человек.
    static func tries(_ q: String, local: String?, topic: Topic?, lang: String) -> [String] {
        var r = [local].compactMap { $0 }
        if lang == "ca", topic?.id == "vet" { r.append("veterinario") }
        if let e = topic?.words.first(where: { $0.unicodeScalars.allSatisfy(\.isASCII) }) { r.append(e) }
        r.append(q)
        // Смотровые подписаны по-разному: «lookout», «observation deck».
        if topic?.id == "view" { r += ["lookout", "observation deck"] }
        var seen = Set<String>()
        return r.filter { seen.insert($0.lowercased()).inserted }
    }

    /// Одно найденное понятие Викиданных.
    struct Hit: Equatable { var id: String; var label: String; var local: String?; var coord: Coord?; var photo: String? }

    /// Место рядом с городом важнее, чем слово вообще; одноимённые далеко не считаются.
    static func pick(_ q: String, _ hits: [Hit], near c: Coord) -> Hit? {
        if let h = hits.first(where: { $0.local != nil && ($0.coord.map { Planner.distance($0, c) < 80 } ?? false) }) { return h }
        let t = q.lowercased()
        return hits.first { $0.coord == nil && $0.local != nil && $0.label.lowercased() == t && $0.label.first?.isLowercase == true }
    }

    static func fold(_ s: String) -> [String] {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US")).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
    /// Статья о таком месте, а не об остановке рядом с ним. Слово ищем в начале названия.
    static func fits(_ title: String, _ word: String) -> Bool {
        let t = fold(title), w = fold(word)
        guard let f = t.first, let k = w.first else { return false }
        let stops = ["estacio", "estacion", "station", "gare", "statia", "stazione", "bahnhof", "stacja", "stanice", "metro", "istasyonu", "estacao", "станция", "станція", "carretera", "barri", "barrio"]
        guard !stops.contains(f) else { return false }
        let stem = k.count > 5 ? String(k.dropLast(2)) : k.count > 3 ? String(k.dropLast(k.hasSuffix("a") || k.hasSuffix("o") || k.hasSuffix("e") ? 1 : 0)) : k
        return t.prefix(3).contains { $0.hasPrefix(stem) && !$0.hasPrefix("parki") }
    }
    /// «Platja de Llevant (Barcelona)» без скобок.
    static func bare(_ t: String) -> String { t.replacingOccurrences(of: #"\s*\([^)]*\)$"#, with: "", options: .regularExpression) }
    static func upper(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
}
