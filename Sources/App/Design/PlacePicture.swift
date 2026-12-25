import MapKit
import SwiftUI

/// Снимок улицы из Apple Look Around, если он есть для этого места. Иначе цветная плитка категории.
@MainActor
final class StreetPictures {
    static let shared = StreetPictures()
    private var cache: [Coord: UIImage] = [:]
    private var missing: Set<Coord> = []

    func cached(_ c: Coord) -> UIImage? { cache[c] }

    func load(_ c: Coord) async -> UIImage? {
        if let i = cache[c] { return i }
        if missing.contains(c) { return nil }
        do {
            guard let scene = try await MKLookAroundSceneRequest(coordinate: c.cl).scene else { missing.insert(c); return nil }
            let o = MKLookAroundSnapshotter.Options()
            o.size = CGSize(width: 360, height: 300)
            o.pointOfInterestFilter = .excludingAll
            let image = try await MKLookAroundSnapshotter(scene: scene, options: o).snapshot.image
            cache[c] = image
            return image
        } catch { return nil }
    }
}

extension Coord { var cl: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) } }

struct PlacePicture: View {
    var place: Place
    var icon: CGFloat = 24
    @State private var image: UIImage?

    /// Для дороги и отеля снимок улицы не помогает, оставляем значок.
    private var wantsPhoto: Bool { place.kind != .move && place.kind != .stay }

    var body: some View {
        ZStack {
            LinearGradient(colors: [place.kind.soft, place.kind.soft.mix(place.kind.tint, 0.22)], startPoint: .top, endPoint: .bottom)
            Image(systemName: place.kind.icon).font(.system(size: icon, weight: .semibold)).foregroundStyle(place.kind.tint)
            if let image {
                Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped().transition(.opacity)
            }
        }
        .accessibilityHidden(true)
        .task(id: place.coord) {
            guard wantsPhoto else { return }
            image = StreetPictures.shared.cached(place.coord)
            guard image == nil, let i = await StreetPictures.shared.load(place.coord) else { return }
            withAnimation(.easeOut(duration: 0.3)) { image = i }
        }
    }
}

extension Color {
    func mix(_ other: Color, _ k: Double) -> Color {
        var a: (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0), b = a
        UIColor(self).getRed(&a.0, green: &a.1, blue: &a.2, alpha: &a.3)
        UIColor(other).getRed(&b.0, green: &b.1, blue: &b.2, alpha: &b.3)
        return Color(.sRGB, red: a.0 + (b.0 - a.0) * k, green: a.1 + (b.1 - a.1) * k, blue: a.2 + (b.2 - a.2) * k)
    }
}
