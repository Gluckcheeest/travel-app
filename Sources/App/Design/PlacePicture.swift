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

/// Рисунок места. Настоящие снимки улиц открываются на странице места.
struct PlacePicture: View {
    var place: Place
    var body: some View {
        Color.clear
            .overlay { Image("art-" + (place.art ?? place.kind.art)).resizable().scaledToFill() }
            .clipped()
            .accessibilityHidden(true)
    }
}
