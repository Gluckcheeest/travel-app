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

/// Фон места без снимка: цвет вида и значок.
private struct Plain: View {
    var place: Place
    var big: Bool
    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height), wide = g.size.height > 130
            ZStack {
                // Крупная заглушка цвета места: белое название на ней читается, а чёрного пятна в светлой теме нет.
                if wide { Color(hex: place.kind.hex).overlay { LinearGradient(colors: [.white.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom) } } else { DS.knob }
                Voyage.Road().stroke(wide ? .white.opacity(0.14) : DS.ink.opacity(0.09), style: StrokeStyle(lineWidth: max(1.5, s / 34), lineCap: .round, dash: [s / 14, s / 11]))
                Image(systemName: place.kind.icon).font(.system(size: wide ? min(52, s * 0.3) : s * 0.36, weight: .semibold)).foregroundStyle(wide ? .white.opacity(0.85) : place.kind.tint)
            }
            .frame(width: g.size.width, height: g.size.height)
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
        // Уже лежит на телефоне: большая картинка встаёт в первом же кадре, без заглушки.
        let image = image ?? (size > 500 ? ready(rec) : nil)
        // Каждый слой в своей рамке, иначе рисунок другой формы сдвигает фото.
        Color.clear
            // Пока фото нет, цвет вида места со значком. Рисунок под снимком не лежит: он просвечивал бы.
            .overlay {
                if let image { Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false) }.clipped().transition(.opacity) } else { Plain(place: place, big: size > 500).allowsHitTesting(false) }
            }
            // Обрезка меняет только вид. Без этих границ невидимые края фото забирали бы нажатия у кнопок рядом.
            .clipped().contentShape(.rect)
            .accessibilityHidden(true)
            .preference(key: HasPicture.self, value: image != nil)
            .onAppear { if place.photo == nil { PhotoStore.shared.want(place, light: !fetch) } }
            .task(id: "\(PhotoStore.key(place))|\(place.photo ?? "")|\(rec?.file ?? "")") {
                let url: URL? = place.photo.map { Media.dir.appending(path: $0) } ?? rec?.file.map { PhotoStore.dir.appending(path: $0) }
                let i: UIImage? = if let url { await Media.image(at: url, size: size) } else { await Street.shared.image(place, big: size > 500) }
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.25)) { self.image = i }
            }
    }
    private func ready(_ rec: PhotoStore.Rec?) -> UIImage? {
        if let u = place.photo.map({ Media.dir.appending(path: $0) }) ?? rec?.file.map({ PhotoStore.dir.appending(path: $0) }) { return Media.ready(at: u, size: size) }
        return Street.shared.ready(place)
    }
}
