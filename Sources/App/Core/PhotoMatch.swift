import Foundation

/// Подходит ли статья или снимок к месту: сравнение по значимым словам названия.
enum PhotoMatch {
    /// Слова, которые есть у тысяч мест и ничего не говорят о конкретном.
    private static let common = ["отел", "hotel", "hostel", "кафе", "кофе", "cafe", "coffee", "ресторан", "restaurant", "музе", "museu", "muse", "парк", "park", "parc", "рыно", "market", "mercat", "mercado", "ужин", "обед", "завтрак", "аэропорт", "airport", "aeroport", "дом", "casa", "house", "пляж", "beach", "playa", "platja", "бар", "place", "plaza", "площад", "улиц", "street", "calle", "carrer", "the", "del", "les", "las", "los", "для", "при"]

    static func words(_ s: String) -> Set<String> {
        let plain = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US")).lowercased()
        return Set(plain.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { w in
            w.count >= 3 && !common.contains { c in c.count <= 3 ? w == c : w.hasPrefix(c) }
        })
    }

    static func score(_ place: String, _ title: String) -> Double {
        let a = words(place), b = words(title)
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        return Double(a.intersection(b).count) / Double(min(a.count, b.count))
    }

    /// Таблички, схемы, гербы и архивные снимки: место по ним не узнать.
    static func weak(_ file: String) -> Bool {
        let f = file.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US")).lowercased()
        if f.range(of: #"(?<!\d)1[6-9]\d\d(?!\d)"#, options: .regularExpression) != nil, f.range(of: #"(?<!\d)199\d(?!\d)"#, options: .regularExpression) == nil { return true }
        let bad: Set<String> = ["placa", "plaque", "logo", "map", "mapa", "karte", "plan", "plano", "escut", "escudo", "coat", "flag", "aeria", "aerea", "схема", "карта", "герб", "логотип"]
        return !bad.isDisjoint(with: f.split { !$0.isLetter }.map(String.init))
    }

    /// Убирает разметку из подписи автора.
    static func plain(_ html: String) -> String {
        html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#039;", with: "'").replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
}

/// Места поездки-примера, которые в Википедии зовутся иначе: точный снимок и имена статьи.
enum Known {
    static let files = ["batllo": "Casa_Batllo_Overview_Barcelona_Spain_cut.jpg", "bunkers": "Evening_light_over_Barcelona.jpg", "beach": "Barceloneta_2007.jpg", "picasso": "Palau Berenguer d'Aguilar.jpg",
                        "music": "Palau música catalana exterior.jpg", "mnac": "Palau_Nacional.jpg"]
    private static let names = ["batllo": ["Каса-Батльо", "Casa Batlló"], "bunkers": ["Turó de la Rovira"]]
    static func names(_ p: Place) -> [String] { [p.name] + (p.art.flatMap { names[$0] } ?? []) }
    /// «Отель», «Кофе у отеля»: имя ничего не говорит о месте, случайный кадр улицы только запутает.
    static func vague(_ p: Place) -> Bool { p.art != nil && files[p.art!] == nil && PhotoMatch.words(p.name).isEmpty }
}
