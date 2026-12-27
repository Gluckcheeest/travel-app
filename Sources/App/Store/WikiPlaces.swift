import Foundation

/// Перевод слова на язык места и известные места с фото. Викиданные и Википедия, без ключей и оплаты.
enum WikiPlaces {
    /// Готовые переводы, чтобы не спрашивать одно и то же.
    private static var words: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "words") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "words") }
    }

    static func word(_ t: LocalWord.Topic, _ lang: String) async -> String? {
        let k = t.id + "|" + lang
        if let w = words[k] { return w }
        let h = t.q.isEmpty ? (try? await hits(t.words[0], lang)).flatMap { l in l.first { $0.coord == nil && $0.local != nil && $0.label.lowercased() == t.words[0] } } : try? await entities([t.q], [lang, "en"]).first
        guard let w = h?.local else { return nil }
        words[k] = w
        return w
    }

    /// Что значит запрос: место рядом с городом или слово, которое можно перевести.
    static func resolve(_ q: String, _ lang: String, near c: Coord) async throws -> LocalWord.Hit? {
        LocalWord.pick(q, try await hits(q, lang), near: c)
    }
    /// Место с таким именем не дальше km.
    static func named(_ q: String, near c: Coord, km: Double) async throws -> LocalWord.Hit? {
        try await hits(q, "en").first { h in h.photo != nil && (h.coord.map { Planner.distance($0, c) < km } ?? false) }
    }

    static func photo(_ id: String) async throws -> String? { try await entities([id], ["en"]).first?.photo }

    private static func hits(_ q: String, _ lang: String) async throws -> [LocalWord.Hit] {
        let own = q.contains { ("а"..."я").contains($0.lowercased()) || $0 == "ё" } ? "ru" : "en"
        let j = try await PhotoStore.json("www.wikidata.org", ["action": "wbsearchentities", "search": q, "language": own, "uselang": own, "limit": "8", "type": "item"])
        let ids = (j["search"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
        return ids.isEmpty ? [] : try await entities(ids, [lang, "en", own], own: own)
    }

    private static func entities(_ ids: [String], _ langs: [String], own: String = "ru") async throws -> [LocalWord.Hit] {
        let j = try await PhotoStore.json("www.wikidata.org", ["action": "wbgetentities", "ids": ids.joined(separator: "|"), "props": "labels|claims", "languages": langs.joined(separator: "|")])
        guard let all = j["entities"] as? [String: [String: Any]] else { return [] }
        return ids.compactMap { id in
            guard let e = all[id] else { return nil }
            let labels = e["labels"] as? [String: [String: Any]] ?? [:], claims = e["claims"] as? [String: [[String: Any]]] ?? [:]
            func value(_ p: String) -> Any? { ((claims[p]?.first?["mainsnak"] as? [String: Any])?["datavalue"] as? [String: Any])?["value"] }
            func label(_ l: String) -> String? { labels[l]?["value"] as? String }
            let at = value("P625") as? [String: Any]
            var c: Coord?
            if let la = at?["latitude"] as? Double, let lo = at?["longitude"] as? Double { c = Coord(lat: la, lon: lo) }
            // Место без местного названия зовём по-английски, а слово без перевода не подставляем.
            return LocalWord.Hit(id: id, label: label(own) ?? "", local: label(langs[0]) ?? (c != nil ? label("en") : nil), coord: c, photo: value("P18") as? String)
        }
    }

    /// Известные места вокруг: статья, фото и координаты одним запросом.
    static func famous(_ word: String, _ lang: String, _ t: LocalWord.Topic, near c: Coord) async throws -> [(Place, String)] {
        let j = try await PhotoStore.json("\(lang).wikipedia.org", ["generator": "search", "gsrsearch": "intitle:\(word) nearcoord:15km,\(c.lat),\(c.lon)", "gsrlimit": "25", "prop": "pageimages|coordinates|description",
                                                                    "piprop": "name", "pilimit": "25", "colimit": "25", "pilicense": "free"])
        return PhotoStore.pages(j).sorted { ($0["index"] as? Int ?? 99) < ($1["index"] as? Int ?? 99) }.compactMap { x in
            guard let title = x["title"] as? String, LocalWord.fits(title, word), let photo = x["pageimage"] as? String, !PhotoMatch.weak(photo),
                  let at = (x["coordinates"] as? [[String: Any]])?.first, let la = at["lat"] as? Double, let lo = at["lon"] as? Double else { return nil }
            return (Place(name: LocalWord.bare(title), kind: t.kind, coord: Coord(lat: la, lon: lo), address: ""), photo)
        }
    }
}
