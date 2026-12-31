import AVFoundation
import Observation
import Photos
import UIKit
import Vision

/// Медиатека телефона: где и когда снято. Снимки остаются в «Фото», в приложении только список ссылок.
@Observable
final class Library {
    static let shared = Library()
    enum Access { case unknown, denied, limited, full }

    private(set) var access = Access.unknown
    private(set) var snaps: [Snap] = []
    private(set) var towns: [Snaps.TownStat] = []
    private(set) var outings: [Snaps.Outing] = []
    private(set) var homeTown: String?
    private(set) var lore = PhotoLore()
    /// Метки распознавания: что на снимке.
    private(set) var labels: [String: [String]] = [:]
    /// Ход чтения, 0…1. nil: ничего не происходит.
    private(set) var progress: Double?
    private(set) var seeing: Double?
    private(set) var ready = false
    /// Выбранные альбомы. Пусто: вся медиатека.
    var scope: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "photoScope") ?? []) { didSet { UserDefaults.standard.set(Array(scope), forKey: "photoScope") } }

    @ObservationIgnored private(set) var demo = false
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var covers: [String: String] = [:]
    @ObservationIgnored private var stop = false
    @ObservationIgnored private var home: Coord?

    private static var dir: URL {
        let d = URL.applicationSupportDirectory.appending(path: "Photos")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    private static func read<T: Decodable>(_ n: String, _ t: T.Type) -> T? { (try? Data(contentsOf: dir.appending(path: n))).flatMap { try? JSONDecoder().decode(t, from: $0) } }
    private static func write<T: Encodable>(_ v: T, _ n: String) { try? JSONEncoder().encode(v).write(to: dir.appending(path: n), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }

    @MainActor private func look() {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized: access = .full
        case .limited: access = .limited
        case .denied, .restricted: access = .denied
        default: access = .unknown
        }
    }

    /// Поднимает сохранённый список. Дальше тихо обновляет, если доступ уже есть.
    @MainActor func open(home: Coord?) async {
        guard !demo else { return }
        look()
        if self.home != home { self.home = home; if ready { await digest() } }
        guard !ready, !busy else { return }
        busy = true
        let r = await Task.detached(priority: .userInitiated) { (Self.read("snaps.json", [Snap].self) ?? [], Self.read("labels.json", [String: [String]].self) ?? [:], Self.read("covers2.json", [String: String].self) ?? [:]) }.value
        snaps = r.0; labels = r.1; covers = r.2
        busy = false
        if !snaps.isEmpty { await digest() }
        ready = true
        if access == .full || access == .limited, !snaps.isEmpty { await scan(quiet: true) }
    }

    @MainActor func ask() async -> Bool {
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        look()
        return access == .full || access == .limited
    }

    /// Читает даты и геометки. quiet: без полосы, если список уже есть.
    @MainActor func scan(quiet: Bool = false) async {
        guard !demo, !busy else { return }
        busy = true
        if !quiet { progress = 0 }
        let scope = scope
        let raw = await Task.detached(priority: .userInitiated) { Self.assets(scope) }.value
        if quiet, raw.count == snaps.count, raw.last?.id == snaps.last?.id { busy = false; return }
        let list = await Task.detached(priority: .userInitiated) {
            Snaps.place(raw, cities: Cities.shared, country: { Atlas.country(at: $0) }) { p in if !quiet { Task { @MainActor in Library.shared.progress = p } } }
        }.value
        snaps = list
        await digest()
        progress = nil; busy = false; ready = true
        let known = Set(list.map(\.id))
        labels = labels.filter { known.contains($0.key) }
        Task.detached { Self.write(list, "snaps.json") }
    }

    private static func assets(_ scope: Set<String>) -> [Snaps.Raw] {
        var r: [Snaps.Raw] = [], seen = Set<String>()
        func take(_ f: PHFetchResult<PHAsset>) {
            f.enumerateObjects { a, _, _ in
                guard a.mediaType == .image || a.mediaType == .video, let d = a.creationDate, seen.insert(a.localIdentifier).inserted else { return }
                let l = a.location
                r.append(.init(id: a.localIdentifier, time: d, coord: l.map { Coord(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }, alt: l.flatMap { $0.verticalAccuracy >= 0 ? $0.altitude : nil }, video: a.mediaType == .video, fav: a.isFavorite, screen: a.mediaSubtypes.contains(.photoScreenshot)))
            }
        }
        let o = PHFetchOptions()
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        if scope.isEmpty { take(PHAsset.fetchAssets(with: o)) } else {
            PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: Array(scope), options: nil).enumerateObjects { c, _, _ in take(PHAsset.fetchAssets(in: c, options: o)) }
        }
        return r.sorted { $0.time < $1.time }
    }

    struct Album: Identifiable, Hashable { var id: String; var title: String; var count: Int }
    static func albums() async -> [Album] {
        await Task.detached {
            var r: [Album] = []
            PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil).enumerateObjects { c, _, _ in
                let n = PHAsset.fetchAssets(in: c, options: nil).count
                if n > 0 { r.append(.init(id: c.localIdentifier, title: c.localizedTitle ?? "", count: n)) }
            }
            return r.sorted { $0.count > $1.count }
        }.value
    }

    @MainActor private func digest() async {
        let s = snaps, h = home
        let r = await Task.detached(priority: .userInitiated) { () -> ([Snaps.TownStat], [Snaps.Outing], String?, PhotoLore) in
            let t = Snaps.towns(s), base = Snaps.home(s)
            let at = h ?? base.flatMap { Cities.shared.byKey($0)?.coord }
            return (t, Snaps.outings(s, home: at).reversed(), base, PhotoLore.make(s, home: base) { Cities.shared.byKey($0) })
        }.value
        (towns, outings, homeTown, lore) = r
        World.photographed = Set(towns.map(\.code))
    }

    @MainActor func forget() {
        stop = true
        snaps = []; towns = []; World.photographed = []; outings = []; labels = [:]; homeTown = nil; lore = PhotoLore(); covers = [:]
        for n in ["snaps.json", "labels.json", "covers2.json"] { try? FileManager.default.removeItem(at: Self.dir.appending(path: n)) }
    }

    // MARK: что на снимках

    /// Распознаёт предметы на снимках. Идёт на телефоне, можно остановить и продолжить.
    @MainActor func see() async {
        guard seeing == nil, !demo else { return }
        stop = false
        let todo = snaps.filter { !$0.screen && labels[$0.id] == nil }.map(\.id).reversed() as [String]
        guard !todo.isEmpty else { return }
        let all = Double(todo.count)
        seeing = 0
        for (i, part) in stride(from: 0, to: todo.count, by: 24).enumerated() {
            if stop { break }
            let ids = Array(todo[part..<min(todo.count, part + 24)])
            var r: [String: [String]] = [:]
            for id in ids { r[id] = await Self.classify(id) }
            labels.merge(r) { $1 }
            seeing = Double(part + ids.count) / all
            if i % 12 == 11 { let l = labels; Task.detached { Self.write(l, "labels.json") } }
        }
        seeing = nil
        let l = labels
        Task.detached { Self.write(l, "labels.json") }
    }
    @MainActor func pause() { stop = true }

    private static func classify(_ id: String) async -> [String] {
        guard let i = await picture(id, 300, net: false), let cg = i.cgImage else { return [] }
        return await Heavy.see {
            let r = VNClassifyImageRequest()
            try? VNImageRequestHandler(cgImage: cg).perform([r])
            return (r.results ?? []).filter { $0.hasMinimumRecall(0.01, forPrecision: 0.8) || $0.confidence > 0.6 }.prefix(14).map(\.identifier)
        }
    }

    // MARK: картинки

    private static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 600; return c }()

    static func picture(_ id: String, _ size: CGFloat, net: Bool = true) async -> UIImage? {
        let key = "\(id)-\(Int(size))" as NSString
        if let i = cache.object(forKey: key) { return i }
        #if DEBUG
        if id.hasPrefix("demo-") { let a = ["sagrada", "bunkers", "gothic", "beach", "batllo", "park", "market", "guell", "music", "museum"]; return UIImage(named: "art-" + a[(Int(id.dropFirst(5)) ?? 0) % a.count]) }
        #endif
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let o = PHImageRequestOptions()
        o.deliveryMode = .highQualityFormat; o.resizeMode = .fast; o.isNetworkAccessAllowed = net
        let i: UIImage? = await withCheckedContinuation { k in
            PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: size, height: size), contentMode: size > 900 ? .aspectFit : .aspectFill, options: o) { i, _ in k.resume(returning: i) }
        }
        if let i, size <= 900 { cache.setObject(i, forKey: key) }
        return i
    }
    /// То, что уже лежит в телефоне, без ожидания сети.
    static func quick(_ id: String, _ size: CGFloat) async -> UIImage? {
        if id.hasPrefix("demo-") { return nil }
        if let i = cache.object(forKey: "\(id)-\(Int(size))" as NSString) { return i }
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let o = PHImageRequestOptions()
        o.deliveryMode = .fastFormat; o.resizeMode = .fast; o.isNetworkAccessAllowed = false
        return await withCheckedContinuation { k in PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: size, height: size), contentMode: .aspectFill, options: o) { i, _ in k.resume(returning: i) } }
    }
    static func data(_ id: String) async -> Data? {
        #if DEBUG
        if id.hasPrefix("demo-") { return await picture(id, 900)?.jpegData(compressionQuality: 0.8) }
        #endif
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let o = PHImageRequestOptions()
        o.deliveryMode = .highQualityFormat; o.isNetworkAccessAllowed = true
        return await withCheckedContinuation { k in PHImageManager.default().requestImageDataAndOrientation(for: a, options: o) { d, _, _, _ in k.resume(returning: d) } }
    }
    static func film(_ id: String) async -> AVPlayerItem? {
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let o = PHVideoRequestOptions()
        o.isNetworkAccessAllowed = true
        return await withCheckedContinuation { k in PHImageManager.default().requestPlayerItem(forVideo: a, options: o) { i, _ in k.resume(returning: i) } }
    }

    /// Обложка: светлый и резкий кадр из первых двенадцати, а не первый попавшийся.
    @MainActor func cover(_ ids: [String]) async -> String? {
        guard let first = ids.first else { return nil }
        if ids.count == 1 || demo { return first }
        if let c = covers[first] { return c }
        // Смотрим кадры со всей поездки, а не первые подряд: первые часто сняты в машине или в номере.
        let step = max(1, ids.count / 12), list = Array(stride(from: 0, to: ids.count, by: step).map { ids[$0] }.prefix(12))
        var top = (first, -9.0)
        for id in list {
            if Task.isCancelled { return first }
            guard let i = await Self.picture(id, 300, net: false), let v = await Heavy.see({ Self.score(i).map { $0 + Self.charm(i) } }) else { continue }
            if v > top.1 { top = (id, v) }
        }
        let best = top.0
        covers[first] = best
        let c = covers
        Task.detached { Self.write(c, "covers2.json") }
        return best
    }
    /// Виды, улицы и море лучше дверей, машин и чеков.
    static func charm(_ i: UIImage) -> Double {
        guard let cg = i.cgImage else { return 0 }
        let r = VNClassifyImageRequest()
        try? VNImageRequestHandler(cgImage: cg).perform([r])
        let good: Set<String> = ["outdoor", "sky", "blue_sky", "sunset_sunrise", "beach", "ocean", "sea", "water", "mountain", "hill", "forest", "tree", "park", "garden", "cityscape", "building", "structure", "tower", "castle", "bridge", "street", "monument", "fountain", "snow", "lake", "river", "landscape", "land", "harbour", "boat"]
        let bad: Set<String> = ["door", "indoor", "furniture", "interior_room", "bathroom", "bedroom", "vehicle", "automobile", "car", "document", "receipt", "screenshot", "printed_page", "computer", "phone", "wheel", "textile", "clothing", "food", "machine", "tool", "elevator", "container"]
        var v = 0.0
        for x in r.results ?? [] where x.confidence > 0.25 { if good.contains(x.identifier) { v += Double(x.confidence) * 0.6 } else if bad.contains(x.identifier) { v -= Double(x.confidence) * 0.7 } }
        return max(-1.6, min(1.6, v))
    }
    /// Чем ближе яркость к средней и чем больше деталей, тем лучше кадр.
    static func score(_ i: UIImage) -> Double? {
        guard let cg = i.cgImage else { return nil }
        let n = 48
        var px = [UInt8](repeating: 0, count: n * n)
        guard let c = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        c.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        let mean = px.reduce(0.0) { $0 + Double($1) } / Double(n * n) / 255
        var edge = 0.0
        for y in 1..<n { for x in 1..<n { let k = y * n + x; edge += abs(Double(px[k]) - Double(px[k - 1])) + abs(Double(px[k]) - Double(px[k - n])) } }
        edge /= Double(n * n) * 60
        return min(1, edge) + 1 - min(1, abs(mean - 0.56) * 2.4)
    }

    #if DEBUG
    @MainActor func openDemo(today: String) {
        demo = true
        let plan: [(String, Double, Double, Int, Double)] = [("2025-10-10", 47.498, 19.04, 14, 110), ("2025-10-12", 47.507, 19.045, 9, 230), ("2025-10-13", 48.21, 16.37, 16, 170), ("2024-06-02", 34.98, 34.0, 18, 5), ("2024-06-08", 34.68, 33.04, 11, 20), ("2024-06-12", 34.92, 32.87, 8, 1700), ("2026-01-14", 41.403, 2.174, 13, 40), ("2026-01-15", 41.387, 2.17, 17, 20), ("2026-01-16", 41.36, 2.1, 3, 20), ("2023-01-15", 45.36, 25.54, 12, 1100), ("2022-01-14", 44.43, 26.1, 10, 80), ("2026-05-02", 40.417, -3.703, 15, 660), ("2026-05-05", 39.47, -0.376, 12, 15), ("2026-08-20", 45.44, 12.33, 10, 2), ("2015-07-04", 47.498, 19.04, 6, 110)]
        var raw: [Snaps.Raw] = [], k = 0
        let utc = TimeZone(secondsFromGMT: 0)!
        for (d, la, lo, n, h) in plan { for i in 0..<n { raw.append(.init(id: "demo-\(k)", time: DayText.date(d, tz: utc, minute: 330 + i * 67 % 1080), coord: Coord(lat: la + Double(i % 5) * 0.004, lon: lo + Double(i % 7) * 0.004), alt: h, video: i % 9 == 4, fav: i == 2, screen: false)); k += 1 } }
        for m in 1...12 { for d in [3, 9, 17, 24] { raw.append(.init(id: "demo-\(k)", time: DayText.date(String(format: "2025-%02d-%02d", m, d), tz: utc, minute: 700), coord: Coord(lat: 44.432, lon: 26.106), alt: 80, video: false, fav: false, screen: false)); k += 1 } }
        snaps = Snaps.place(raw, cities: Cities.shared, country: { Atlas.country(at: $0) })
        towns = Snaps.towns(snaps); World.photographed = Set(towns.map(\.code)); homeTown = Snaps.home(snaps)
        outings = Snaps.outings(snaps, home: homeTown.flatMap { Cities.shared.byKey($0)?.coord }).reversed()
        lore = PhotoLore.make(snaps, home: homeTown) { Cities.shared.byKey($0) }
        for s in snaps where Int(s.id.dropFirst(5))! % 10 == 3 { labels[s.id] = ["beach", "ocean", "sunset_sunrise"] }
        access = .full; ready = true
    }
    #endif
}
