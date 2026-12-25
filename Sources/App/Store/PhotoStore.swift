import LinkPresentation
import Observation
import UIKit

/// Настоящие фото мест: Википедия и Wikimedia Commons с автором и лицензией, иначе превью сайта заведения.
@Observable
final class PhotoStore {
    struct Rec: Codable, Equatable {
        var file: String?
        var credit: String = ""
        var license: String = ""
        var page: String = ""
        var date: Date
    }
    static let shared = PhotoStore()
    private(set) var recs: [String: Rec] = [:]
    @ObservationIgnored private var asked = Set<String>()
    @ObservationIgnored private var queue: Task<Void, Never>?

    static var dir: URL {
        var d = URL.applicationSupportDirectory.appending(path: "PlacePhotos")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        // Фото можно скачать снова, в копию iCloud их не кладём.
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? d.setResourceValues(v)
        return d
    }
    private static var index: URL { dir.appending(path: "index.json") }

    init() { if let d = try? Data(contentsOf: Self.index), let r = try? JSONDecoder().decode([String: Rec].self, from: d) { recs = r } }

    static func key(_ p: Place) -> String { String(format: "%@|%.4f|%.4f", p.name, p.coord.lat, p.coord.lon) }
    func rec(_ p: Place) -> Rec? { recs[Self.key(p)] }

    /// Ставит место в очередь. Каждое ищем один раз, неудачу повторяем через две недели.
    @MainActor
    func want(_ p: Place) {
        let k = Self.key(p)
        if let r = recs[k], r.file != nil || Date().timeIntervalSince(r.date) < 14 * 86400 { return }
        guard asked.insert(k).inserted else { return }
        let before = queue
        queue = Task { @MainActor in
            await before?.value
            do {
                recs[k] = try await Self.find(p) ?? Rec(date: Date())
                if let d = try? JSONEncoder().encode(recs) { try? d.write(to: Self.index, options: .atomic) }
            } catch { asked.remove(k) }  // Нет сети: попробуем при следующем показе.
        }
    }

    @MainActor
    func clear() {
        for r in recs.values { if let f = r.file { try? FileManager.default.removeItem(at: Self.dir.appending(path: f)) } }
        recs = [:]; asked = []
        try? FileManager.default.removeItem(at: Self.index)
    }
    var bytes: Int { ((try? FileManager.default.contentsOfDirectory(at: Self.dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []).reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) } }

    // MARK: поиск

    static func find(_ p: Place) async throws -> Rec? {
        if !PhotoMatch.words(p.name).isEmpty, p.kind != .stay {
            var langs = ["ru", "en"]
            if let c = Atlas.country(at: p.coord), let l = Phrase.language[c], !langs.contains(l) { langs.append(l) }
            for l in langs { if let f = try await article(p, l), let r = try await commons(f) { return r } }
            if let f = try await search(p), let r = try await commons(f) { return r }
        }
        if let s = p.url, let u = URL(string: s), p.kind != .move { return await site(u) }
        return nil
    }

    private static func json(_ host: String, _ q: [String: String]) async throws -> [String: Any] {
        var c = URLComponents(string: "https://\(host)/w/api.php")!
        c.queryItems = q.merging(["format": "json", "formatversion": "2", "action": "query"]) { a, _ in a }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var r = URLRequest(url: c.url!, timeoutInterval: 15)
        r.setValue(agent, forHTTPHeaderField: "User-Agent")
        let (d, a) = try await URLSession.shared.data(for: r)
        // Отказ сервера это не «фото нет»: спросим снова позже.
        if let h = a as? HTTPURLResponse, h.statusCode != 200 { throw URLError(.badServerResponse) }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
    }
    private static let agent = "TravelApp/0.4 (https://github.com/Gluckcheeest/travel-app)"
    private static func pages(_ j: [String: Any]) -> [[String: Any]] { (j["query"] as? [String: Any])?["pages"] as? [[String: Any]] ?? [] }

    /// Главное фото статьи о месте, если название совпало и статья рядом.
    private static func article(_ p: Place, _ lang: String) async throws -> String? {
        let j = try await json("\(lang).wikipedia.org", ["generator": "geosearch", "ggscoord": "\(p.coord.lat)|\(p.coord.lon)", "ggsradius": "900", "ggslimit": "40", "prop": "pageimages", "piprop": "name", "pilimit": "40", "pilicense": "free"])
        return pages(j).compactMap { x -> (Double, String)? in
            guard let t = x["title"] as? String, let i = x["pageimage"] as? String, !PhotoMatch.weak(i) else { return nil }
            let s = PhotoMatch.score(p.name, t)
            return s >= 0.6 ? (s, i) : nil
        }.max { $0.0 < $1.0 }?.1
    }

    private static func search(_ p: Place) async throws -> String? {
        let name = PhotoMatch.words(p.name).sorted().joined(separator: " ")
        let j = try await json("commons.wikimedia.org", ["generator": "search", "gsrsearch": "\(name) filetype:bitmap nearcoord:700m,\(p.coord.lat),\(p.coord.lon)", "gsrnamespace": "6", "gsrlimit": "10", "prop": "info"])
        return pages(j).sorted { ($0["index"] as? Int ?? 99) < ($1["index"] as? Int ?? 99) }.compactMap { $0["title"] as? String }.first { PhotoMatch.score(p.name, $0) >= 0.6 && !PhotoMatch.weak($0) }.map { String($0.drop { $0 != ":" }.dropFirst()) }
    }

    private static func commons(_ file: String) async throws -> Rec? {
        let j = try await json("commons.wikimedia.org", ["titles": "File:" + file, "prop": "imageinfo", "iiprop": "url|mime|extmetadata", "iiurlwidth": "1000", "iiextmetadatafilter": "Artist|LicenseShortName|Credit"])
        guard let info = (pages(j).first?["imageinfo"] as? [[String: Any]])?.first, ["image/jpeg", "image/png", "image/webp"].contains(info["mime"] as? String ?? ""),
              let u = (info["thumburl"] as? String).flatMap(URL.init), let page = info["descriptionurl"] as? String else { return nil }
        func meta(_ k: String) -> String { PhotoMatch.plain(((info["extmetadata"] as? [String: Any])?[k] as? [String: Any])?["value"] as? String ?? "") }
        let license = meta("LicenseShortName")
        // Без лицензии снимок не показываем.
        guard !license.isEmpty else { return nil }
        var r = URLRequest(url: u, timeoutInterval: 20)
        r.setValue(agent, forHTTPHeaderField: "User-Agent")
        let (d, a) = try await URLSession.shared.data(for: r)
        if let h = a as? HTTPURLResponse, h.statusCode != 200 { throw URLError(.badServerResponse) }
        guard let f = save(d) else { return nil }
        let author = meta("Artist")
        return Rec(file: f, credit: author.isEmpty ? L("Автор указан на странице") : String(author.prefix(80)), license: license, page: page, date: Date())
    }

    /// Картинка, которую сайт сам отдаёт для превью ссылок.
    @MainActor
    private static func site(_ u: URL) async -> Rec? {
        let m = LPMetadataProvider()
        m.timeout = 12
        guard let meta = try? await m.startFetchingMetadata(for: u), let p = meta.imageProvider else { return nil }
        let image: UIImage? = await withCheckedContinuation { c in _ = p.loadObject(ofClass: UIImage.self) { o, _ in c.resume(returning: o as? UIImage) } }
        guard let image, image.size.width * image.scale >= 380, (0.5...2.6).contains(image.size.width / max(1, image.size.height)), let d = image.jpegData(compressionQuality: 0.9), let f = save(d) else { return nil }
        return Rec(file: f, credit: u.host()?.replacingOccurrences(of: "www.", with: "") ?? L("сайт места"), license: "", page: u.absoluteString, date: Date())
    }

    private static func save(_ d: Data) -> String? {
        guard let i = Media.shrink(d, to: 1000), let j = i.jpegData(compressionQuality: 0.82) else { return nil }
        let n = UUID().uuidString + ".jpg"
        return (try? j.write(to: dir.appending(path: n), options: .atomic)).map { n }
    }
}
