import MapKit
import Network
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
    private static let version = 5
    static let shared = PhotoStore()
    private(set) var recs: [String: Rec] = [:]
    @ObservationIgnored private var asked = Set<String>()
    @ObservationIgnored private var line: [(Place, Bool)] = []
    @ObservationIgnored private var running = 0
    /// Файл Wikimedia, который уже назвал поиск мест.
    @ObservationIgnored private var hints: [String: String] = [:]
    @ObservationIgnored private var misses = 0
    /// Не скачалось из-за сети. Вернётся связь, спросим ещё раз сами.
    @ObservationIgnored private var late: [String: (Place, Bool)] = [:]
    @ObservationIgnored private let net = NWPathMonitor()

    static let dir: URL = {
        var d = URL.applicationSupportDirectory.appending(path: "PlacePhotos")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        // Фото можно скачать снова, в копию iCloud их не кладём.
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? d.setResourceValues(v)
        return d
    }()
    private static var index: URL { dir.appending(path: "index.json") }

    init() {
        net.pathUpdateHandler = { p in if p.status == .satisfied { Task { @MainActor in PhotoStore.shared.retry() } } }
        net.start(queue: .global(qos: .utility))
        if let d = try? Data(contentsOf: Self.index), let r = try? JSONDecoder().decode([String: Rec].self, from: d) { recs = r }
    }
    @MainActor func retry() { misses = 0; let l = late.values; late = [:]; for (p, s) in l { want(p, light: s) } }

    static func key(_ p: Place) -> String { String(format: "%@|%.4f|%.4f", p.name, p.coord.lat, p.coord.lon) }
    /// Фото уже есть: своё или скачанное.
    func shown(_ p: Place) -> Bool { p.photo != nil || rec(p)?.file != nil }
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
            // Картинки сайтов прошлых версий проверяем ещё раз: среди них были логотипы.
            let old = r.file != nil && r.license.isEmpty && (r.tried ?? 0) < Self.version
            if r.file != nil, light || r.small != true, !old || light { return }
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
                    else if !light, recs[k]?.file == nil || recs[k]?.license.isEmpty == true { if let old = recs[k]?.file { try? FileManager.default.removeItem(at: Self.dir.appending(path: old)) }; recs[k] = Rec(date: Date(), tried: Self.version) }
                    misses = 0
                    save()
                } catch {
                    // Нет сети или сервер просит подождать: пауза и ещё раз, но не бесконечно.
                    asked.remove(k + (light ? "|s" : ""))
                    misses += 1
                    if misses < 12 { try? await Task.sleep(for: .seconds(min(20, 2 * misses))); want(p, light: light) } else { late[k + (light ? "|s" : "")] = (p, light) }
                }
                running -= 1
                next()
            }
        }
    }
    /// Пишем раз в две секунды и не на главном потоке: список из сотни мест иначе дёргался бы на каждом фото.
    @ObservationIgnored private var saving = false
    @MainActor private func save() {
        guard !saving else { return }
        saving = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2)); saving = false
            let r = recs
            Task.detached(priority: .utility) { if let d = try? JSONEncoder().encode(r) { try? d.write(to: Self.index, options: .atomic) } }
        }
    }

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
        guard !light, p.kind != .move else { return nil }
        if let s = p.url, let u = URL(string: s) { return await site(u) }
        // У мест из списка Google сайта нет. Он бывает в Apple Картах, а на сайте есть фото заведения.
        if [.food, .cafe, .shop, .stay, .other].contains(p.kind), let u = await home(p) { return await site(u) }
        return nil
    }

    @MainActor private static func home(_ p: Place) async -> URL? {
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = p.name
        r.region = MKCoordinateRegion(center: p.coord.cl, latitudinalMeters: 1500, longitudinalMeters: 1500)
        r.resultTypes = .pointOfInterest
        guard let l = try? await MKLocalSearch(request: r).start().mapItems else { return nil }
        return l.first { m in let c = m.placemark.coordinate; return Planner.distance(Coord(lat: c.latitude, lon: c.longitude), p.coord) < 0.4 && GoogleReader.alike(m.name ?? "", p.name) }?.url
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

    /// Картинка, которую сайт сам отдаёт для превью ссылок. Берём её из текста страницы: скрытый браузер на каждое место вешал длинные списки.
    private static func site(_ u: URL) async -> Rec? {
        guard let page = u.scheme == "http" ? URL(string: "https" + u.absoluteString.dropFirst(4)) : u else { return nil }
        var q = URLRequest(url: page, timeoutInterval: 10)
        q.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        guard let (h, a) = try? await URLSession.shared.data(for: q), (a as? HTTPURLResponse)?.statusCode == 200, let s = PagePicture.find(String(decoding: h.prefix(400_000), as: UTF8.self)),
              let i = URL(string: s, relativeTo: a.url ?? page)?.absoluteURL, i.scheme == "https", let (d, b) = try? await URLSession.shared.data(for: URLRequest(url: i, timeoutInterval: 12)), (b as? HTTPURLResponse)?.statusCode == 200, d.count < 15_000_000 else { return nil }
        return await Heavy.decode {
            guard let x = Media.shrink(d, to: 1000), let cg = x.cgImage, cg.width >= 380, (0.5...2.6).contains(Double(cg.width) / Double(max(1, cg.height))), !flat(cg), let f = save(d) else { return nil }
            return Rec(file: f, credit: u.host()?.replacingOccurrences(of: "www.", with: "") ?? L("сайт места"), license: "", page: u.absoluteString, date: Date(), tried: version)
        }
    }

    /// Логотип или заставка: углы одного цвета или треть картинки залита одним тоном.
    static func flat(_ cg: CGImage) -> Bool {
        let n = 40
        var px = [UInt8](repeating: 255, count: n * n * 4)
        guard let c = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: n, height: n)); c.interpolationQuality = .medium
        c.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        func at(_ x: Int, _ y: Int) -> [Int] { let i = (y * n + x) * 4; return [Int(px[i]), Int(px[i + 1]), Int(px[i + 2])] }
        let k = [at(1, 1), at(n - 2, 1), at(1, n - 2), at(n - 2, n - 2)]
        if k.dropFirst().allSatisfy({ q in zip(q, k[0]).allSatisfy { abs($0 - $1) < 8 } }) { return true }
        var most: [Int: Int] = [:]
        for y in 0..<n { for x in 0..<n { let q = at(x, y); most[(q[0] >> 3) << 10 | (q[1] >> 3) << 5 | q[2] >> 3, default: 0] += 1 } }
        return Double(most.values.max() ?? 0) > Double(n * n) * 0.4
    }

    private static func save(_ d: Data) -> String? {
        guard let i = Media.shrink(d, to: 1000), let j = i.jpegData(compressionQuality: 0.82) else { return nil }
        let n = UUID().uuidString + ".jpg"
        return (try? j.write(to: dir.appending(path: n), options: .atomic)).map { n }
    }
}
