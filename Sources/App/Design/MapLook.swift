import MapKit
import SwiftUI

extension MapStyle {
    /// Вид карты из настроек. Один на все карты, чтобы маршрут и места выглядели одинаково.
    static func mine(globe: Bool = false, signs: Bool = false) -> MapStyle {
        let poi: PointOfInterestCategories = signs ? .all : .excludingAll
        switch Prefs.shared.map {
        case .calm: return .standard(elevation: globe ? .realistic : .flat, emphasis: .muted, pointsOfInterest: poi)
        case .bright: return .standard(elevation: globe ? .realistic : .flat, emphasis: .automatic, pointsOfInterest: .all)
        case .relief: return .standard(elevation: .realistic, emphasis: .automatic, pointsOfInterest: poi)
        case .space: return .hybrid(elevation: .realistic, pointsOfInterest: poi)
        }
    }
}
extension MapLook {
    /// То же самое для снимков карты: превью в настройках и фильм.
    var plain: MKMapConfiguration {
        switch self {
        case .space: let c = MKHybridMapConfiguration(elevationStyle: .realistic); c.pointOfInterestFilter = .excludingAll; return c
        case .calm: let c = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted); c.pointOfInterestFilter = .excludingAll; return c
        case .bright: let c = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .default); c.pointOfInterestFilter = .includingAll; return c
        case .relief: let c = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .default); c.pointOfInterestFilter = .excludingAll; return c
        }
    }
}

/// Четыре вида карты настоящими снимками места из твоей поездки.
struct MapLooks: View {
    var center: Coord
    @State private var prefs = Prefs.shared
    @State private var shots: [MapLook: UIImage] = [:]
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 8) {
            ForEach(MapLook.allCases) { m in
                let on = prefs.map == m
                Button { withAnimation(DS.move) { prefs.map = m } } label: {
                    VStack(spacing: 7) {
                        ZStack {
                            DS.fill
                            if let i = shots[m] { Image(uiImage: i).resizable().scaledToFill().allowsHitTesting(false).transition(.opacity) } else { Image(systemName: "map.fill").foregroundStyle(DS.mut) }
                        }
                        .frame(height: 84).frame(maxWidth: .infinity).clipShape(.rect(cornerRadius: 16, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? DS.solid : DS.line, lineWidth: on ? 2.5 : 1) }
                        Text(m.title).font(.caption.weight(on ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: prefs.map)
        .task(id: scheme) {
            for m in MapLook.allCases {
                let o = MKMapSnapshotter.Options()
                o.region = MKCoordinateRegion(center: center.cl, latitudinalMeters: 2600, longitudinalMeters: 2600)
                o.size = CGSize(width: 100, height: 100)
                o.preferredConfiguration = m.plain
                let dark = scheme == .dark
                o.traitCollection = UITraitCollection { $0.displayScale = 3; $0.userInterfaceStyle = dark ? .dark : .light }
                if let s = try? await MKMapSnapshotter(options: o).start(), !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { shots[m] = s.image } }
            }
        }
    }
}
