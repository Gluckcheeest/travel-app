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

    private var center: Coord? { city ? trip.center : me.coord }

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
            Text(L("Твои места")).font(.subheadline.bold())
            ForEach(Array(own.prefix(4))) { p in row(p, c, own: true) }
        }
        if !known.isEmpty {
            Text(L("Известное вокруг")).font(.subheadline.bold())
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(known), id: \.1.id) { k, l, d in
                        let p = l.place(k)
                        Button { ui.near = [p]; ui.detent = .mid } label: {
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
            .scrollIndicators(.hidden).padding(.horizontal, -16)
        }
        ScrollView(.horizontal) {
            HStack(spacing: 8) { ForEach(Self.groups.indices, id: \.self) { i in Chip(title: Self.groups[i].0, icon: Self.groups[i].1, on: group == i) { group = i } } }.padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden).padding(.horizontal, -16)
        if state == 1 { ProgressView().frame(maxWidth: .infinity).padding(16) }
        if state == 2, found.isEmpty { Text(L("В радиусе 3 км ничего такого нет.")).foregroundStyle(DS.mut) }
        if state == 3 { Text(L("Поиск не ответил. Проверь интернет.")).foregroundStyle(DS.mut) }
        ForEach(found) { p in row(p, c, own: false) }
    }

    private func row(_ p: Place, _ c: Coord, own: Bool) -> some View {
        let km = Planner.distance(p.coord, c), saved = own || store.world.shelf.has(p)
        return HStack(spacing: 12) {
            Button { ui.focus = p.id; ui.near = [p]; ui.show(p.coord) } label: {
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
                Button { store.keep([p]) } label: { Image(systemName: saved ? "bookmark.fill" : "bookmark").contentTransition(.symbolEffect(.replace)).foregroundStyle(saved ? DS.blue : DS.ink).frame(width: 40, height: 44) }.disabled(saved).accessibilityLabel(L("В коллекцию"))
            }
            Button { Directions.open(p, walk: km < 2) } label: { Image(systemName: "location.north.fill").foregroundStyle(DS.blue).frame(width: 44, height: 44).background(DS.fill, in: .circle) }.buttonStyle(Press()).accessibilityLabel(L("Маршрут"))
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
                TextField(L("Город"), text: $text).autocorrectionDisabled().padding(.horizontal, 16).frame(minHeight: 42).background(DS.fill, in: .rect(cornerRadius: 13))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 16) {
                    ForEach(CityGuide.all.filter { text.isEmpty || $0.city.localizedCaseInsensitiveContains(text) || $0.en.localizedCaseInsensitiveContains(text) || $0.country.localizedCaseInsensitiveContains(text) }) { g in
                        Button { ui.page = .guide(g.id) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                PlacePicture(place: g.place(g.days[0][0])).aspectRatio(1.05, contentMode: .fit).clipShape(.rect(cornerRadius: 16))
                                    .overlay(alignment: .bottomLeading) { Tag(text: Fmt.plural(g.days.count, L("день"), L("дня"), L("дней")), bg: DS.page.opacity(0.92), fg: DS.ink).padding(8) }
                                Text(g.title).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink)
                                Text("\(Atlas.flag(g.code)) \(g.land)").font(.caption).foregroundStyle(DS.mut)
                            }
                        }
                        .buttonStyle(Press())
                    }
                }
                Text(L("Первый проход по главным местам города. Его можно менять как любой план.")).font(.caption).foregroundStyle(DS.mut)
            }
            .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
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
                    PlacePicture(place: t.places[0], size: 1200).frame(height: 210).clipShape(.rect(cornerRadius: 18))
                    Text(g.title).font(.title.bold()).tracking(-0.8)
                    Text("\(g.land), \(Fmt.plural(g.days.count, L("день"), L("дня"), L("дней"))), \(Fmt.plural(t.places.count, L("место"), L("места"), L("мест")))").foregroundStyle(DS.mut)
                    DatePicker(L("Первый день"), selection: $start, displayedComponents: .date).padding(.horizontal, 16).frame(minHeight: 44).card()
                    Button(L("Создать поездку")) { store.add(t); ui.segment = .plan; ui.tab = .plan; ui.detent = .mid; ui.page = nil; ui.whole = true }.buttonStyle(Pill(look: .dark, wide: true))
                    HStack(spacing: 8) {
                        if let x = store.trip, Planner.distance(x.center, g.coord) < 40 { Button { store.savePlaces(t.places); dismiss() } label: { Text(L("В «\(x.title)»")) }.buttonStyle(Pill(wide: true)) }
                        Button { store.keep(t.places); dismiss() } label: { Label(L("В коллекцию"), systemImage: "bookmark") }.buttonStyle(Pill(wide: true))
                    }
                    ForEach(t.days.indices, id: \.self) { d in
                        let items = t.items(d)
                        HStack { Text(L("День \(d + 1)")).font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 5).background(DS.day(d), in: .rect(cornerRadius: 9)); Text(Fmt.km(Planner.totalKm(items))).font(.caption).foregroundStyle(DS.mut) }.padding(.top, 8)
                        ForEach(items) { e in
                            HStack(spacing: 12) {
                                Text(Fmt.time(e.stop.start)).font(.caption.bold()).monospacedDigit().foregroundStyle(DS.mut).frame(width: 44, alignment: .leading)
                                PlacePicture(place: e.place).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 2) { Text(e.place.name).font(.subheadline.weight(.semibold)); Text("\(e.place.kind.title), \(Fmt.span(e.stop.duration))").font(.caption).foregroundStyle(DS.mut) }
                            }
                        }
                    }
                    Note(text: L("Время примерное. Часы работы и билеты проверь на сайте места перед выходом."))
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
            }
        }
    }
}
