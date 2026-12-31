import MapKit
import UIKit

/// Настоящий вид места, когда фото нет: улица из Look Around, а где её нет, снимок сверху. Живёт только в памяти.
@MainActor
final class Street {
    static let shared = Street()
    private let cache = NSCache<NSString, UIImage>()
    private var none = Set<String>()
    private var running = 0

    func image(_ p: Place, big: Bool) async -> UIImage? {
        let k = String(format: "%.4f,%.4f", p.coord.lat, p.coord.lon) + (big ? "b" : "")
        if let i = cache.object(forKey: k as NSString) { return i }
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
        if let i { cache.setObject(i, forKey: k as NSString) } else { none.insert(k) }
        return i
    }
}
