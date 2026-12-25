import MapKit
import Observation
import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case now, plan, places
    var id: String { rawValue }
    var title: String { switch self { case .now: "Сейчас"; case .plan: "План"; case .places: "Места" } }
    var icon: String { switch self { case .now: "safari.fill"; case .plan: "point.topleft.down.to.point.bottomright.curvepath.fill"; case .places: "mappin.and.ellipse" } }
}

enum Page: Identifiable, Equatable {
    case add, trips, newTrip, place(UUID, day: Int?, stop: UUID?)
    var id: String {
        switch self {
        case .add: "add"
        case .trips: "trips"
        case .newTrip: "new"
        case .place(let p, _, let s): "p\(p)\(s?.uuidString ?? "")"
        }
    }
}

enum Detent { case low, mid, full }

@Observable
final class UIState {
    var tab: Tab = .now
    var day = 0
    var detent: Detent = .mid
    var page: Page?
    /// Минута, которую показывает солнце, пока его двигают. nil: настоящее время.
    var preview: Int?
    var focus: UUID?
    var camera: MapCameraPosition = .automatic
    var searchText = ""
    var night = false

    func fit(_ places: [Place]) {
        guard !places.isEmpty else { return }
        var r = MKMapRect.null
        for p in places {
            let m = MKMapPoint(p.coord.cl)
            r = r.union(MKMapRect(x: m.x, y: m.y, width: 0.1, height: 0.1))
        }
        let least = 9000.0
        r = r.insetBy(dx: -max(r.width * 0.22, (least - r.width) / 2), dy: -max(r.height * 0.22, (least - r.height) / 2))
        withAnimation(.easeInOut(duration: 0.7)) { camera = .rect(r) }
    }

    func show(_ c: Coord, meters: Double = 1400) {
        withAnimation(.easeInOut(duration: 0.7)) {
            camera = .region(MKCoordinateRegion(center: c.cl, latitudinalMeters: meters, longitudinalMeters: meters))
        }
    }
}
