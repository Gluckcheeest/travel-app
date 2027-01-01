import Foundation

/// Страна по названию поездки: «Отпуск в Таиланде», «Рим на выходные».
enum FlagGuess {
    private static func plain(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "ё", with: "е") }
    private static let lands: [(String, String)] = Atlas.countries.flatMap { c in
        ["ru", "en"].compactMap { Locale(identifier: $0).localizedString(forRegionCode: c.i) }.map { (plain($0), c.i) }
    } + [("сша", "US"), ("америка", "US"), ("usa", "US"), ("оаэ", "AE"), ("эмираты", "AE"), ("дубай", "AE"), ("uae", "AE"), ("англия", "GB"), ("england", "GB"), ("шотландия", "GB"), ("uk", "GB"), ("бали", "ID"), ("bali", "ID"), ("пхукет", "TH"), ("phuket", "TH"), ("корея", "KR"), ("чехия", "CZ"), ("голландия", "NL"), ("holland", "NL")]
    /// Слово без падежного окончания.
    private static func stem(_ s: String) -> String { s.count > 4 && "аяыиеуюой".contains(s.last!) ? String(s.dropLast()) : s }

    static func code(_ text: String, cities: Cities = .shared) -> String? {
        let w = plain(text).split { !$0.isLetter && $0 != "-" }.map(String.init).filter { $0.count > 1 }
        guard !w.isEmpty else { return nil }
        // Сначала сочетания подлиннее: «Новая Зеландия», «Нью-Йорк», «Буэнос Айрес».
        var tries: [String] = []
        for n in stride(from: min(3, w.count), through: 1, by: -1) { for i in 0...(w.count - n) { tries.append(w[i..<(i + n)].joined(separator: " ")) } }
        for t in tries {
            if let x = lands.first(where: { $0.0 == t }) { return x.1 }
            let s = stem(t)
            if t.count > 4, let x = lands.first(where: { stem($0.0) == s || (s.count > 5 && $0.0.count > 4 && t.hasPrefix($0.0) && t.count - $0.0.count < 3) }) { return x.1 }
        }
        // Маленький город берём, только когда он и есть всё название между запятыми: иначе «Виды сверху» находят городок Виды.
        let whole = plain(text).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count > 2 }
        return (cities.exact(whole) ?? cities.exact(tries + tries.filter { $0.count > 3 }.map { String($0.dropLast()) }, least: 300))?.code
    }
}
