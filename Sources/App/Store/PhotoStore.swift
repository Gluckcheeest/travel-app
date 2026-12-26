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
        /// Маленькая копия для списка поиска. Когда место попадает в поездку, качаем большую.
        var small: Bool?
        /// Версия поиска, которая ничего не нашла: новая ищет заново.
        var tried: Int?
    }
    private static let version = 4
    static let shared = PhotoStore()
    private(set) var recs: [String: Rec] = [:]
    @ObservationIgnored private var asked = Set<String>()
    @ObservationIgnored private var line: [(Place, Bool)] = []
    @ObservationIgnored private var running = 0
    /// Файл Wikimedia, который уже назвал поиск мест.
    @ObservationIgnored private var hints: [String: String] = [:]
    @ObservationIgnored private var misses = 0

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

    /// Номер места в Викиданных, когда он известен: фото берём прямо оттуда.
    @ObservationIgnored private var ids: [String: String] = [:]
    func know(_ p: Place, _ q: String) { ids[Self.key(p)] = q }
    func hint(_ p: Place, _ file: String) { hints[Self.key(p)] = file }

    /// Ставит место в очередь. Ищем по четыре сразу, последние показанные первыми.
    @MainActor
    func want(_ p: Place, light: Bool = false) {
        let k = Self.key(p)
        if let r = recs[k] {
            if r.file != nil, light || r.small != true { return }
            if r.file == nil, r.tried == Self.version, Date().timeIntervalSince(r.date) < 14 * 86400 { return }
        }
        guard asked.insert(k + (light ? "|s" : "")).inserted else { return }
        line.append((p, light))
        next()
    }

    @MainActor
    private func next() {
        while running < 4, let (p, light) = line.popLast() {
            running += 1
            let k = Self.key(p), hint = hints[k], id = ids[k]
            Task { @MainActor in
                do {
                    let r = try await Self.find(p, hint: hint, id: id, light: light)
                    if let r { if let old = recs[k]?.file, old != r.file { try? FileManager.default.removeItem(at: Self.dir.appending(path: old)) }; recs[k] = r }
                    // В поиске сайт заведения не спрашивали, поэтому неудачу не запоминаем.
                    else if !light, recs[k]?.file == nil { recs[k] = Rec(date: Date(), tried: Self.version) }
                    misses = 0
                    save()
                } catch {
                    // Нет сети или сервер просит подождать: пауза и ещё раз, но не бесконечно.
                    asked.remove(k + (light ? "|s" : ""))
                    misses += 1
                    if misses < 12 { try? await Task.sleep(for: .seconds(min(20, 2 * misses))); want(p, light: light) }
                }
                running -= 1
                next()
            }
        }
    }
    private func save() { if let d = try? JSONEncoder().encode(recs) { try? d.write(to: Self.index, options: .atomic) } }

    @MainActor
    func clear() {
        for r in recs.values { if let f = r.file { try? FileManager.default.removeItem(at: Self.dir.appending(path: f)) } }
        recs = [:]; asked = []; misses = 0
        try? FileManager.default.removeItem(at: Self.index)
    }
    var bytes: Int { ((try? FileManager.default.contentsOfDirectory(at: Self.dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []).reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) } }

    // MARK: поиск

    static func find(_ p: Place, hint: String? = nil, id: String? = nil, light: Bool = false) async throws -> Rec? {
        if let k = p.art, let f = Known.files[k], let r = try await commons(f, light) { return r }
        if let hint, let r = try await commons(hint, light) { return r }
        if let id, let f = try await WikiPlaces.photo(id), let r = try await commons(f, light) { return r }
        if !PhotoMatch.words(p.name).isEmpty, p.kind != .stay {
            // Википедия знает место под несколькими именами: «Рынок Бокерия» это Бокерия и Mercat de Sant Josep.
            if let h = try await WikiPlaces.named(p.name, near: p.coord, km: 1.5), let f = h.photo, !PhotoMatch.weak(f), let r = try await commons(f, light) { return r }
            var langs = ["ru", "en"]
            let own = LocalWord.language(Atlas.country(at: p.coord), p.coord)
            if !langs.contains(own) { langs.insert(own, at: 0) }
            for l in langs { if let f = try await article(p, l), let r = try await commons(f, light) { return r } }
            if let f = try await search(p), let r = try await commons(f, light) { return r }
        }
        if !light, let s = p.url, let u = URL(string: s), p.kind != .move { return await site(u) }
        return nil
    }

    static func json(_ host: String, _ q: [String: String]) async throws -> [String: Any] {
        var c = URLComponents(string: "https://\(host)/w/api.php")!
        c.queryItems = q.merging(["format": "json", "formatversion": "2", "action": "query"]) { a, _ in a }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var r = URLRequest(url: c.url!, timeoutInterval: 15)
        r.setValue(agent, forHTTPHeaderField: "User-Agent")
        let (d, a) = try await URLSession.shared.data(for: r)
        // Отказ сервера это не «фото нет»: спросим снова позже.
        if let h = a as? HTTPURLResponse, h.statusCode != 200 { throw URLError(.badServerResponse) }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
    }
    private static let agent = "TravelApp/0.8 (https://github.com/Gluckcheeest/travel-app)"
    static func pages(_ j: [String: Any]) -> [[String: Any]] { (j["query"] as? [String: Any])?["pages"] as? [[String: Any]] ?? [] }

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

    private static func commons(_ file: String, _ light: Bool) async throws -> Rec? {
        let j = try await json("commons.wikimedia.org", ["titles": "File:" + file, "prop": "imageinfo", "iiprop": "url|mime|extmetadata", "iiurlwidth": light ? "330" : "960", "iiextmetadatafilter": "Artist|LicenseShortName|Credit"])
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
        return Rec(file: f, credit: author.isEmpty ? L("Автор указан на странице") : String(author.prefix(80)), license: license, page: page, date: Date(), small: light ? true : nil)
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
