import MapKit
import UIKit

/// Настоящий вид места, когда фото нет: улица из Look Around, а где её нет, снимок сверху. Живёт только в памяти.
@MainActor
final class Street {
    static let shared = Street()
    private let cache = NSCache<NSString, UIImage>()
    private var none = Set<String>()
    private var running = 0

    /// Большие виды помним и между запусками. Папка временная: система чистит её сама.
    private static let dir: URL = { let d = URL.cachesDirectory.appending(path: "street"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return d }()
    private static func key(_ p: Place, _ big: Bool) -> String { String(format: "%.4f,%.4f", p.coord.lat, p.coord.lon) + (big ? "b" : "") }
    /// Вид, который уже есть на телефоне.
    func ready(_ p: Place) -> UIImage? {
        let k = Self.key(p, true)
        if let i = cache.object(forKey: k as NSString) { return i }
        guard !none.contains(k), let i = UIImage(contentsOfFile: Self.dir.appending(path: k + ".jpg").path)?.preparingForDisplay() else { return nil }
        cache.setObject(i, forKey: k as NSString)
        return i
    }

    func image(_ p: Place, big: Bool) async -> UIImage? {
        let k = Self.key(p, big)
        if let i = cache.object(forKey: k as NSString) { return i }
        if big, let i = ready(p) { return i }
        guard !none.contains(k), !Known.vague(p) else { return nil }
        // Сначала шанс настоящему фото, потом не больше трёх снимков сразу.
        try? await Task.sleep(for: .milliseconds(500))
        while running >= 3 { try? await Task.sleep(for: .milliseconds(150)); if Task.isCancelled { return nil } }
        guard !Task.isCancelled else { return nil }
        running += 1
        defer { running -= 1 }
        let size = big ? CGSize(width: 640, height: 400) : CGSize(width: 180, height: 180)
        var i: UIImage?
        if p.kind != .nature, p.kind != .view, let s = try? await MKLookAroundSceneRequest(coordinate: p.coord.cl).scene {
            let o = MKLookAroundSnapshotter.Options()
            o.size = size
            i = try? await MKLookAroundSnapshotter(scene: s, options: o).snapshot.image
        }
        if i == nil {
            let o = MKMapSnapshotter.Options()
            o.size = size
            o.preferredConfiguration = MKImageryMapConfiguration()
            let m = p.kind == .nature || p.kind == .view ? 420.0 : 200.0
            o.region = MKCoordinateRegion(center: p.coord.cl, latitudinalMeters: m, longitudinalMeters: m)
            i = try? await MKMapSnapshotter(options: o).start().image
            // Облака и тёмные пятна вместо крыши: лучше значок, чем такой снимок.
            if let x = i, let v = await Heavy.decode({ Library.score(x) }), v < 0.55 { i = nil }
        }
        if let i { cache.setObject(i, forKey: k as NSString); if big { let u = Self.dir.appending(path: k + ".jpg"); Task.detached(priority: .utility) { try? i.jpegData(compressionQuality: 0.85)?.write(to: u) } } } else { none.insert(k) }
        return i
    }
}
