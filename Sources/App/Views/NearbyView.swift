import MapKit
import SwiftUI

struct MorePages: View {
    var page: Page
    var body: some View {
        switch page {
        case .hotel(let id): HotelPage(id: id)
        case .spot(let id): SpotPage(id: id)
        case .list(let id): ListPage(id: id)
        case .sorter: SorterPage()
        case .find: FindPage()
        case .guides: GuidesPage()
        case .guide(let id): GuideCityPage(id: id)
        case .passport: PassportPage()
        case .stats: StatsPage()
        case .heritage(let c): HeritagePage(country: c)
        case .visit(let id, let c): VisitPage(id: id, code: c)
        case .regions(let c): RegionsPage(code: c)
        case .settings: SettingsPage()
        case .home: HomePage()
        case .backup: BackupPage()
        case .build: BuildPage()
        case .arrange: ArrangePage()
        case .timeline: TimelinePage()
        case .atlas: AtlasPage()
        case .photos: PhotosPage()
        case .photoCountry(let c, let t): PhotoCountryPage(code: c, town: t)
        case .outing(let id): OutingPage(id: id)
        case .memories: MemoriesPage()
        case .albums: AlbumsPage()
        case .strange: StrangePage()
        case .screens: ScreensPage()
        default: WorldPages(page: page)
        }
    }
}

/// Что вокруг: свои места, известное и заведения Apple Карт.
struct NearbyView: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var group = 0
    @State private var found: [Place] = []
    @State private var state = 0
    @State private var city = false
    private let me = Whereabouts.shared

    static var groups: [(String, String, [MKPointOfInterestCategory])] { [
        (L("Интересное"), "camera.fill", [.museum, .theater, .aquarium, .zoo, .amusementPark, .stadium, .nationalPark, .beach]),
        (L("Поесть"), "fork.knife", [.restaurant]), (L("Кофе"), "cup.and.saucer.fill", [.cafe, .bakery]), (L("Вечером"), "wineglass.fill", [.nightlife, .brewery, .winery, .theater, .movieTheater]),
        (L("Парки"), "tree.fill", [.park, .nationalPark, .beach]), (L("Магазины"), "bag.fill", [.store, .foodMarket]), (L("Аптека"), "cross.fill", [.pharmacy]), (L("Банкомат"), "banknote.fill", [.atm, .bank]), (L("Транспорт"), "tram.fill", [.publicTransport])] }

    private var center: Coord? { city ? trip.center(ui.whole ? trip.live(store.now) : ui.day) : me.coord }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Chip(title: L("Возле меня"), icon: "location.fill", on: !city) { city = false; me.ask() }
                Chip(title: trip.title, icon: "building.2.fill", on: city) { city = true }
            }
            if let c = center { content(c) } else if me.denied {
                Text(L("Нет доступа к геопозиции. Разреши его в Настройках iPhone или смотри места возле центра города поездки.")).foregroundStyle(DS.mut)
                Button(L("Открыть Настройки")) { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.buttonStyle(Pill(wide: true))
            } else { ProgressView(L("Определяю, где ты")).frame(maxWidth: .infinity).padding(30) }
        }
        .onAppear { me.ask() }
        .task(id: "\(group)|\(center.map { String(format: "%.3f,%.3f", $0.lat, $0.lon) } ?? "")") { await load() }
    }

    @ViewBuilder private func content(_ c: Coord) -> some View {
        let own = (trip.places + store.world.shelf.spots.map(\.place)).filter { $0.kind != .move && Planner.distance($0.coord, c) < 3 }.sorted { Planner.distance($0.coord, c) < Planner.distance($1.coord, c) }
        let known = Heritage.near(c, km: 40).prefix(6)
        if !own.isEmpty {
            Head(L("Твои места"))
            VStack(spacing: 10) { ForEach(Array(own.prefix(4))) { p in row(p, c, own: true) } }.padding(12).card(24)
        }
        if !known.isEmpty {
            Head(L("Известное вокруг"))
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(known), id: \.1.id) { k, l, d in
                        let p = l.place(k)
                        Button { ui.look = p } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                PlacePicture(place: p).frame(width: 150, height: 108).clipShape(.rect(cornerRadius: 13)).overlay(alignment: .topLeading) { Tag(text: k.title, icon: k.icon, bg: DS.page.opacity(0.92), fg: Color.tint(k.hex)).padding(7) }
                                Text(l.title).font(.caption.bold()).foregroundStyle(DS.ink).lineLimit(2).multilineTextAlignment(.leading)
                                Text(Fmt.km(d)).font(.caption).foregroundStyle(DS.mut)
                            }
                            .frame(width: 150, alignment: .topLeading).contentShape(.rect)
                        }
                        .buttonStyle(Press())
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
        ScrollView(.horizontal) {
            HStack(spacing: 8) { ForEach(Self.groups.indices, id: \.self) { i in Chip(title: Self.groups[i].0, icon: Self.groups[i].1, on: group == i) { group = i } } }.padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        if state == 1 { ProgressView().frame(maxWidth: .infinity).padding(16) }
        if state == 2, found.isEmpty { Text(L("В радиусе 3 км ничего такого нет.")).foregroundStyle(DS.mut) }
        if state == 3 { Text(L("Поиск не ответил. Проверь интернет.")).foregroundStyle(DS.mut) }
        if !found.isEmpty { VStack(spacing: 10) { ForEach(found) { p in row(p, c, own: false) } }.padding(12).card(24) }
    }

    private func row(_ p: Place, _ c: Coord, own: Bool) -> some View {
        let km = Planner.distance(p.coord, c), saved = own || store.world.shelf.has(p)
        return HStack(spacing: 12) {
            Button { if own, trip.places.contains(where: { $0.id == p.id }) { ui.page = .place(p.id, day: nil, stop: nil) } else { ui.look = p } } label: {
                HStack(spacing: 12) {
                    PlacePicture(place: p, fetch: own).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).multilineTextAlignment(.leading)
                        Text(L("\(Fmt.km(km)), \(Fmt.span(max(1, Int((km * 1.3 * 13).rounded())))) пешком")).font(.caption).foregroundStyle(DS.mut)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(Press())
            if !own {
                Button { store.keep([p]) } label: { Image(systemName: saved ? "bookmark.fill" : "bookmark").contentTransition(.symbolEffect(.replace)).foregroundStyle(saved ? DS.ink : DS.ink).frame(width: 40, height: 44) }.disabled(saved).accessibilityLabel(L("В коллекцию"))
            }
            GoPair(place: p, walk: km < 2)
        }
    }

    private func load() async {
        guard let c = center else { return }
        state = 1; found = []
        let r = MKLocalPointsOfInterestRequest(center: c.cl, radius: 3000)
        r.pointOfInterestFilter = MKPointOfInterestFilter(including: Self.groups[group].2)
        do {
            let list = PlaceSearch.convert(try await PlaceSearch.run(MKLocalSearch(request: r))).sorted { Planner.distance($0.coord, c) < Planner.distance($1.coord, c) }
            guard !Task.isCancelled else { return }
            found = Array(list.prefix(20)); state = 2; ui.near = found
        } catch {
            guard !Task.isCancelled else { return }
            state = (error as? MKError)?.code == .placemarkNotFound ? 2 : 3
        }
    }
}

// MARK: готовые маршруты

struct GuidesPage: View {
    @Environment(UIState.self) private var ui
    @State private var text = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                Text(L("Готовые маршруты")).title()
                TextField(L("Город"), text: $text).autocorrectionDisabled().field("magnifyingglass")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 10) {
                    ForEach(CityGuide.all.filter { text.isEmpty || $0.city.localizedCaseInsensitiveContains(text) || $0.en.localizedCaseInsensitiveContains(text) || $0.country.localizedCaseInsensitiveContains(text) }) { g in
                        Button { ui.page = .guide(g.id) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                PlacePicture(place: g.place(g.days[0][0]), size: 700).aspectRatio(0.92, contentMode: .fit)
                                    .overlay { LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .center, endPoint: .bottom) }
                                    .overlay(alignment: .topTrailing) { Text(Fmt.plural(g.days.count, L("день"), L("дня"), L("дней"))).font(.caption2.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 10).frame(height: 26).background(.ultraThinMaterial, in: .capsule).environment(\.colorScheme, .dark).padding(10) }
                                    .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 0) { Text(g.title).font(.headline); Text("\(Atlas.flag(g.code)) \(g.land), \(Fmt.plural(g.days.reduce(0) { $0 + $1.count }, L("место"), L("места"), L("мест")))").font(.caption).opacity(0.9).lineLimit(1).minimumScaleFactor(0.8) }.foregroundStyle(.white).padding(12) }
                                    .clipShape(.rect(cornerRadius: 24, style: .continuous))
                            }
                        }
                        .buttonStyle(Press())
                    }
                }
                Button { ui.searchText = text; ui.page = .newTrip } label: {
                    HStack(spacing: 12) { Plate(icon: "sparkle.magnifyingglass", hex: 0xE8501F, size: 40); VStack(alignment: .leading, spacing: 1) { Text(text.isEmpty ? L("Нет твоего города?") : L("Поездка в «\(text)»")).font(.subheadline.weight(.semibold)); Text(L("Создай поездку, а я покажу, что рядом известного")).font(.caption).foregroundStyle(DS.mut) }; Spacer(minLength: 0); Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }
                        .foregroundStyle(DS.ink).padding(12).card(22).contentShape(.rect)
                }
                .buttonStyle(Press())
            }
            .padding(.horizontal, 16).page()
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

struct GuideCityPage: View {
    var id: String
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var start = Date()

    var body: some View {
        if let g = CityGuide.all.first(where: { $0.id == id }) {
            let t = g.trip(start: DayText.text(start, tz: .current))
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    Hero(height: 320) { PlacePicture(place: t.places[0], size: 1200) } over: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(g.title).font(.face(34, .bold)).tracking(-1)
                            Text("\(Atlas.flag(g.code)) \(g.land), \(Fmt.plural(g.days.count, L("день"), L("дня"), L("дней"))), \(Fmt.plural(t.places.count, L("место"), L("места"), L("мест")))").font(.subheadline)
                        }
                    }
                    DatePicker(selection: $start, displayedComponents: .date) { Row(icon: "calendar", title: L("Первый день"), hex: 0xE8501F) }.padding(.horizontal, 12).padding(.vertical, 4).card()
                    HStack(spacing: 8) {
                        if let x = store.trip, x.reach(g.coord) < 40 { Button { store.savePlaces(t.places); dismiss() } label: { Text(L("В «\(x.title)»")) }.buttonStyle(Pill(wide: true)) }
                        Button { store.keep(t.places); dismiss() } label: { Label(L("В коллекцию"), systemImage: "bookmark") }.buttonStyle(Pill(wide: true))
                    }
                    RouteMini(days: t.days.indices.map { t.items($0).map(\.place) }, height: 190, trip: t)
                    ForEach(t.days.indices, id: \.self) { d in
                        let items = t.items(d)
                        DayCard(day: d, note: L("\(Fmt.km(Planner.totalKm(items))) пути"), rows: items.map { ($0.place, Fmt.time($0.stop.start), "\($0.place.kind.title), \(Fmt.span($0.stop.duration))") }) { _ in Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }
                    }
                    Note(text: L("Время примерное. Часы работы и билеты проверь на сайте места перед выходом."))
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
            }
            .safeAreaInset(edge: .bottom) { Button(L("Создать поездку")) { store.add(t); ui.segment = .plan; ui.tab = .plan; ui.detent = .mid; ui.page = nil; ui.whole = true }.buttonStyle(Pill(look: .dark, wide: true)).dock() }
        }
    }
}
