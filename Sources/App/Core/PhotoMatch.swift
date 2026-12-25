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

    /// Убирает разметку из подписи автора.
    static func plain(_ html: String) -> String {
        html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#039;", with: "'").replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
}
