import Foundation

/// Пара фраз о месте из Википедии: своя статья рядом с точкой, сначала на языке приложения.
enum About {
    struct Text: Codable, Equatable { var text: String; var page: String }
    private static var cache: [String: Text?] = [:]

    @MainActor static func of(_ p: Place) async -> Text? {
        let key = PhotoStore.key(p)
        if let c = cache[key] { return c }
        let names = Known.names(p)
        guard p.kind != .stay, names.contains(where: { !PhotoMatch.words($0).isEmpty }) else { return nil }
        var langs = Lang.en ? ["en"] : ["ru", "en"]
        let own = LocalWord.language(Atlas.country(at: p.coord), p.coord)
        if !langs.contains(own) { langs.append(own) }
        var failed = false
        for l in langs {
            do { if let t = try await find(p, names, l) { cache[key] = t; return t } } catch { failed = true }
        }
        if !failed { cache[key] = .some(nil) }
        return nil
    }

    private static func find(_ p: Place, _ names: [String], _ lang: String) async throws -> Text? {
        let j = try await PhotoStore.json("\(lang).wikipedia.org", ["generator": "geosearch", "ggscoord": "\(p.coord.lat)|\(p.coord.lon)", "ggsradius": "900", "ggslimit": "40", "prop": "info", "inprop": "url"])
        let town = Cities.shared.major(p.coord)
        let best = PhotoStore.pages(j).compactMap { x -> (Double, Int, String)? in
            guard let t = x["title"] as? String, let id = x["pageid"] as? Int, let u = x["fullurl"] as? String else { return nil }
            // «Музей Пикассо, Барселона» похоже и на статью о самом городе: её не берём.
            if let town, [town.en, town.ru].contains(t), !names.contains(t) { return nil }
            let s = names.map { PhotoMatch.score($0, t) }.max() ?? 0
            return s >= 0.6 ? (s, id, u) : nil
        }.max { $0.0 < $1.0 }
        guard let best else { return nil }
        let e = try await PhotoStore.json("\(lang).wikipedia.org", ["pageids": "\(best.1)", "prop": "extracts", "exintro": "1", "explaintext": "1", "exchars": "700"])
        guard let raw = PhotoStore.pages(e).first?["extract"] as? String else { return nil }
        let t = tidy(raw)
        return t.count > 30 ? Text(text: cut(t), page: best.2) : nil
    }

    /// До последней законченной фразы: сервер режет текст по числу знаков.
    static func cut(_ s: String) -> String {
        guard s.hasSuffix("…") || s.hasSuffix("...") else { return s }
        guard let r = s.range(of: ". ", options: .backwards), s.distance(from: s.startIndex, to: r.lowerBound) > 120 else { return s }
        return String(s[..<r.lowerBound]) + "."
    }

    /// Убирает скобки с произношением и переводами названия.
    static func tidy(_ s: String) -> String {
        var r = "", deep = 0
        for c in s { if c == "(" { deep += 1 } else if c == ")", deep > 0 { deep -= 1 } else if deep == 0 { r.append(c == "\n" ? " " : c) } }
        for (a, b) in [("  ", " "), (" ,", ","), (" .", ".")] { while r.contains(a) { r = r.replacingOccurrences(of: a, with: b) } }
        return r.trimmingCharacters(in: .whitespaces)
    }
}
