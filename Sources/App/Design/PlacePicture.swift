import MapKit
import SwiftUI

extension Coord { var cl: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) } }

extension PlaceKind {
    var art: String {
        switch self {
        case .sight: "gothic"
        case .food: "tapas"
        case .cafe: "cafe"
        case .nature: "park"
        case .museum: "museum"
        case .view: "bunkers"
        case .shop: "market"
        case .stay: "hotel"
        case .move: "plane"
        case .other: "pin"
        }
    }
}

/// Своё фото, настоящее фото места или вид улицы у входа. Рисунок остаётся только без сети.
struct PlacePicture: View {
    var place: Place
    var size = 420
    /// В поиске качаем маленькие копии: результатов много, а нужны из них единицы.
    var fetch = true
    @State private var image: UIImage?

    var body: some View {
        let rec = PhotoStore.shared.rec(place)
        // Каждый слой в своей рамке, иначе рисунок другой формы сдвигает фото.
        Color.clear
            .overlay { Image("art-" + (place.art ?? place.kind.art)).resizable().scaledToFill() }
            .overlay { if let image { Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped().transition(.opacity) } }
            .clipped()
            .accessibilityHidden(true)
            .onAppear { if place.photo == nil { PhotoStore.shared.want(place, light: !fetch) } }
            .task(id: "\(PhotoStore.key(place))|\(place.photo ?? "")|\(rec?.file ?? "")") {
                let url: URL? = place.photo.map { Media.dir.appending(path: $0) } ?? rec?.file.map { PhotoStore.dir.appending(path: $0) }
                let i: UIImage? = if let url { await Media.image(at: url, size: size) } else { await Street.shared.image(place, big: size > 500) }
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.25)) { image = i }
            }
    }
}
