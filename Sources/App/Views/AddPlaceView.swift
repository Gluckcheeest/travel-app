import MapKit
import SwiftUI

struct AddPlaceView: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var found: [Place] = []
    @State private var state: Search = .idle
    @FocusState private var typing: Bool
    private enum Search { case idle, loading, done, failed }

    private let ideas: [(String, String, PlaceKind)] = [
        (L("Кофе"), "cup.and.saucer.fill", .cafe), (L("Ресторан"), "fork.knife", .food), (L("Музей"), "building.columns.fill", .museum), (L("Парк"), "tree.fill", .nature),
        (L("Смотровая площадка"), "binoculars.fill", .view), (L("Супермаркет"), "cart.fill", .shop), (L("Аптека"), "cross.fill", .other), (L("Отель"), "bed.double.fill", .stay)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.trip.map { L("Найти: \($0.title)") } ?? L("Найти")).title().padding(.top, 28)
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(DS.mut)
                TextField(L("Название или адрес"), text: $text).focused($typing).submitLabel(.search).autocorrectionDisabled()
                if !text.isEmpty {
                    Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(DS.mut).frame(width: 44, height: 44) }.accessibilityLabel(L("Очистить"))
                }
            }
            .padding(.leading, 16).padding(.trailing, 4).frame(minHeight: 34).background(DS.fill, in: .rect(cornerRadius: 13))
            if let t = store.trip {
                HStack {
                    Text(L("Добавлять в")).foregroundStyle(DS.mut)
                    Picker(L("День"), selection: Binding(get: { min(ui.day, t.days.count - 1) }, set: { ui.day = $0 })) {
                        ForEach(t.days.indices, id: \.self) { i in Text(t.undated ? L("День \(i + 1)") : L("День \(i + 1), \(RuDate.short(t.date(ofDay: i), t.timeZone))")).tag(i) }
                    }
                    .labelsHidden()
                }
                .font(.footnote)
            }
            ScrollView {
                switch state {
                case .idle: suggestions
                case .loading where found.isEmpty: ProgressView().frame(maxWidth: .infinity).padding(40)
                case .failed: message(L("Поиск не ответил"), L("Проверь интернет и попробуй ещё раз."))
                case .done where found.isEmpty: message(L("Ничего не нашлось"), L("Попробуй название на местном языке или адрес."))
                default: results
                }
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
        }
        .padding(.horizontal, 16)
        .onAppear { if ui.searchText.isEmpty { typing = true } else { text = ui.searchText; ui.searchText = "" } }
        .task(id: text) { await search() }
        .overlay(alignment: .bottom) { if let t = store.toast { ToastView(toast: t).padding(.bottom, -70) } }
        .animation(DS.move, value: store.toast)
    }

    private var suggestions: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(ideas, id: \.0) { t, icon, k in
                Button { typing = false; text = t } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: icon).font(.title3)
                        Text(t).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                    }
                    .foregroundStyle(k.tint).padding(13).frame(maxWidth: .infinity, minHeight: 112, maxHeight: .infinity, alignment: .topLeading)
                    .background(k.soft, in: .rect(cornerRadius: 18))
                }
                .buttonStyle(Press())
            }
        }
    }

    private var results: some View {
        LazyVStack(spacing: 4) {
            ForEach(found) { p in
                let saved = store.trip?.places.contains { $0.name == p.name && Planner.distance($0.coord, p.coord) < 0.05 } ?? false
                HStack(spacing: 12) {
                    PlacePicture(place: p, fetch: false).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.name).font(.subheadline.weight(.semibold))
                        Text(p.address).font(.caption).foregroundStyle(DS.mut).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if saved {
                        Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(Color.tint(0x16834F)).frame(width: 44, height: 44).accessibilityLabel(L("Уже в поездке"))
                    } else {
                        Button { store.plan(p, day: nil) } label: { Image(systemName: "bookmark").frame(width: 44, height: 44) }.foregroundStyle(DS.ink).accessibilityLabel(L("Сохранить без дня"))
                        Button { store.plan(p, day: ui.day) } label: {
                            Image(systemName: "plus").font(.subheadline.bold()).foregroundStyle(DS.onSolid).frame(width: 44, height: 44).background(DS.solid, in: .circle)
                        }
                        .accessibilityLabel(L("Добавить в день \(ui.day + 1)"))
                    }
                }
                .buttonStyle(Press()).padding(.vertical, 8)
            }
        }
        .padding(.bottom, 80)
        .sensoryFeedback(.success, trigger: store.trip?.places.count)
    }

    private func message(_ a: String, _ b: String) -> some View {
        VStack(spacing: 6) { Text(a).font(.subheadline.bold()); Text(b).foregroundStyle(DS.mut).multilineTextAlignment(.center) }.frame(maxWidth: .infinity).padding(40)
    }

    private func search() async {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard q.count > 1, let t = store.trip else { state = .idle; found = []; return }
        state = .loading
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        do {
            let r = try await PlaceSearch.places(q, near: t.center)
            guard !Task.isCancelled else { return }
            found = r; state = .done
        } catch {
            guard !Task.isCancelled else { return }
            found = []
            state = (error as? MKError)?.code == .placemarkNotFound ? .done : .failed
        }
    }
}

struct City: Identifiable, Hashable { let id = UUID(); var name: String; var country: String; var region: String; var coord: Coord; var tz: String; var currency = "EUR"; var code: String? }

@MainActor
enum PlaceSearch {
    /// Поиск главнее фоновой загрузки дорог. При лимите Apple один раз ждём и повторяем.
    static func run(_ s: MKLocalSearch) async throws -> [MKMapItem] {
        Roads.quiet = Date().addingTimeInterval(8)
        do { return try await s.start().mapItems } catch let e as MKError where e.code == .loadingThrottled || e.code == .serverFailure {
            try await Task.sleep(for: .seconds(4))
            Roads.quiet = Date().addingTimeInterval(8)
            return try await s.start().mapItems
        }
    }

    /// Слова с плиток ищем по типу места: обычный поиск на «Кофе» отвечает посёлком Кофе в США.
    private static func category(_ q: String) -> [MKPointOfInterestCategory]? {
        switch q.lowercased() {
        case "кофе", "кафе", "coffee", "cafe": [.cafe, .bakery]
        case "ресторан", "рестораны", "еда", "restaurant", "food": [.restaurant]
        case "музей", "музеи", "museum": [.museum]
        case "парк", "парки", "park": [.park, .nationalPark]
        case "супермаркет", "продукты", "supermarket": [.foodMarket]
        case "аптека", "аптеки", "pharmacy": [.pharmacy]
        case "отель", "отели", "hotel": [.hotel]
        default: nil
        }
    }

    static func places(_ q: String, near c: Coord) async throws -> [Place] {
        let items: [MKMapItem]
        if let cats = category(q) {
            let r = MKLocalPointsOfInterestRequest(center: c.cl, radius: 5000)
            r.pointOfInterestFilter = MKPointOfInterestFilter(including: cats)
            items = try await run(MKLocalSearch(request: r))
        } else {
            let r = MKLocalSearch.Request()
            r.naturalLanguageQuery = q.lowercased() == "смотровая площадка" ? "viewpoint" : q
            r.region = MKCoordinateRegion(center: c.cl, latitudinalMeters: 30000, longitudinalMeters: 30000)
            r.resultTypes = [.pointOfInterest, .address]
            items = try await run(MKLocalSearch(request: r))
        }
        return convert(items, q)
        // Дальше 150 км от города поездки: почти всегда случайное совпадение имени.
        .filter { Planner.distance($0.coord, c) < 150 }
    }

    static func convert(_ items: [MKMapItem], _ q: String = L("Место")) -> [Place] {
        items.map { m in
            let l = m.placemark.coordinate
            let a = [m.placemark.thoroughfare, m.placemark.subThoroughfare, m.placemark.locality].compactMap { $0 }.joined(separator: ", ")
            return Place(name: m.name ?? q, kind: kind(m.pointOfInterestCategory), coord: Coord(lat: l.latitude, lon: l.longitude),
                         address: a.isEmpty ? m.placemark.title ?? "" : a, phone: m.phoneNumber, url: m.url?.absoluteString)
        }
    }

    /// Поиск без ограничения расстояния: посольство бывает в другом городе.
    static func far(_ q: String, near c: Coord) async throws -> [Place] {
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = q
        r.region = MKCoordinateRegion(center: c.cl, latitudinalMeters: 900_000, longitudinalMeters: 900_000)
        r.resultTypes = .pointOfInterest
        return try await run(MKLocalSearch(request: r)).map { m in
            Place(name: m.name ?? q, kind: .other, coord: Coord(lat: m.placemark.coordinate.latitude, lon: m.placemark.coordinate.longitude), address: m.placemark.title ?? "", phone: m.phoneNumber, url: m.url?.absoluteString)
        }
    }

    static func anywhere(_ q: String) async throws -> [Place] {
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = q
        r.region = MKCoordinateRegion(.world)
        r.resultTypes = .pointOfInterest
        return try await run(MKLocalSearch(request: r)).map { m in
            Place(name: m.name ?? q, kind: kind(m.pointOfInterestCategory), coord: Coord(lat: m.placemark.coordinate.latitude, lon: m.placemark.coordinate.longitude), address: m.placemark.title ?? "", phone: m.phoneNumber, url: m.url?.absoluteString)
        }
    }

    static func cities(_ q: String) async throws -> [City] {
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = q
        r.resultTypes = .address
        r.region = MKCoordinateRegion(.world)
        var seen = Set<String>()
        return try await run(MKLocalSearch(request: r)).compactMap { m in
            let p = m.placemark
            guard let name = p.locality ?? p.administrativeArea ?? m.name, seen.insert(name + (p.country ?? "") + (p.administrativeArea ?? "")).inserted else { return nil }
            return City(name: name, country: p.country ?? "", region: p.administrativeArea ?? "", coord: Coord(lat: p.coordinate.latitude, lon: p.coordinate.longitude),
                        tz: (m.timeZone ?? p.timeZone)?.identifier ?? "",
                        currency: p.isoCountryCode.flatMap { Locale(identifier: "und_\($0)").currency?.identifier } ?? "EUR", code: p.isoCountryCode)
        }
    }

    /// Город, страна, валюта и пояс по точке.
    static func about(_ c: Coord) async -> City? {
        guard let p = (try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: c.lat, longitude: c.lon), preferredLocale: Lang.locale))?.first else { return nil }
        return City(name: p.locality ?? p.administrativeArea ?? p.country ?? "", country: p.country ?? "", region: p.administrativeArea ?? "", coord: c, tz: p.timeZone?.identifier ?? TimeZone.current.identifier,
                    currency: p.isoCountryCode.flatMap { Locale(identifier: "und_\($0)").currency?.identifier } ?? "EUR", code: p.isoCountryCode)
    }

    static func kind(_ c: MKPointOfInterestCategory?) -> PlaceKind {
        switch c {
        case .restaurant?, .brewery?, .winery?, .nightlife?: .food
        case .cafe?, .bakery?: .cafe
        case .park?, .nationalPark?, .beach?, .campground?, .marina?: .nature
        case .museum?, .library?: .museum
        case .hotel?: .stay
        case .airport?, .publicTransport?, .carRental?: .move
        case .store?, .pharmacy?, .foodMarket?: .shop
        case .theater?, .movieTheater?, .aquarium?, .zoo?, .amusementPark?, .stadium?: .sight
        case nil: .other
        default: .other
        }
    }
}
