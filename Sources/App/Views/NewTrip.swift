import MapKit
import SwiftUI

/// Куда едем: поиск города, свои страны и списки, готовые города.
struct CityPicker: View {
    var first = false
    var done: (City, Bool) -> Void
    /// Вся страна или список из коллекции.
    var mine: ((String, [Place]) -> Void)?
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var text = ""
    @State private var cities: [City] = []
    @State private var failed = false
    @State private var searched = false
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                TextField(L("Город"), text: $text).focused($typing).autocorrectionDisabled().submitLabel(.done)
                if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(DS.mut).frame(width: 30, height: 24) }.accessibilityLabel(L("Очистить")) }
            }
            .field("magnifyingglass")
            if text.trimmingCharacters(in: .whitespaces).count < 2 { if mine != nil { own }; popular } else { results; if !first, searched, cities.count < 4 { popular } }
        }
        .onAppear { if !first, !ui.searchText.isEmpty { text = ui.searchText; ui.searchText = "" } }
        .onChange(of: typing) { if typing, first { withAnimation(DS.move) { ui.detent = .full } } }
        .task(id: text) { await search() }
    }

    /// Там, где уже сохранены места, поездка начинается не с нуля.
    @ViewBuilder private var own: some View {
        let s = store.world.shelf, lands = Dictionary(grouping: s.spots.filter { $0.code != nil }) { $0.code! }.sorted { ($1.value.count, $0.key) < ($0.value.count, $1.key) }.prefix(12)
        let lists = s.sorted(.recent).map { ($0, s.spots(in: $0.id)) }.filter { $0.1.count > 1 }.prefix(10)
        if !lands.isEmpty {
            Head(L("Где у тебя есть места"))
            ScrollView(.horizontal) {
                HStack(spacing: 8) { ForEach(Array(lands), id: \.key) { c, l in
                    Button { mine?(Atlas.name(c), l.map(\.place)) } label: {
                        HStack(spacing: 10) { Text(Atlas.flag(c)).font(.title2); VStack(alignment: .leading, spacing: 0) { Text(Atlas.name(c)).font(.subheadline.weight(.semibold)).lineLimit(1); Text(Fmt.plural(l.count, L("место"), L("места"), L("мест"))).font(.caption).foregroundStyle(DS.mut) } }.foregroundStyle(DS.ink).padding(.horizontal, 13).frame(height: 56).card(18).contentShape(.rect)
                    }.buttonStyle(Press())
                } }.padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
        if !lists.isEmpty {
            Head(L("Из своего списка"))
            ScrollView(.horizontal) {
                HStack(spacing: 10) { ForEach(Array(lists), id: \.0.id) { l, p in
                    Button { mine?(l.title, p.map(\.place)) } label: {
                        PlacePicture(place: p[p.count - 1].place).frame(width: 138, height: 96).overlay { LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom) }
                            .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 0) { Text(l.title).font(.footnote.weight(.semibold)).lineLimit(1); Text(Fmt.plural(p.count, L("место"), L("места"), L("мест"))).font(.caption2) }.foregroundStyle(.white).padding(10) }
                            .clipShape(.rect(cornerRadius: 18, style: .continuous)).contentShape(.rect)
                    }.buttonStyle(Press())
                } }.padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
    }

    private func take(_ g: CityGuide) { typing = false; done(City(name: g.title, country: g.land, region: "", coord: g.coord, tz: g.tz, currency: g.cur, code: g.code), true) }
    private var popular: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Или начни с готового города")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.mut)
            if first {
                ScrollView(.horizontal) { HStack(spacing: 10) { ForEach(CityGuide.all) { g in Button { take(g) } label: { CityCard(guide: g) }.buttonStyle(Press()) } }.padding(.horizontal, 16) }
                    .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) { ForEach(Array(CityGuide.all.enumerated()), id: \.element.id) { i, g in Button { take(g) } label: { CityCard(guide: g, wide: true) }.buttonStyle(Press()).rise(i) } }
            }
        }
    }

    @ViewBuilder private var results: some View {
        VStack(spacing: 0) {
            ForEach(Array(cities.prefix(6).enumerated()), id: \.element.id) { i, c in
                if i > 0 { Divider().padding(.leading, 60) }
                Button { typing = false; done(c, false) } label: {
                    HStack(spacing: 12) {
                        PlacePicture(place: Place(name: c.name, kind: .sight, coord: c.coord)).frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.name).font(.headline).foregroundStyle(DS.ink)
                            Text((c.code.map { Atlas.flag($0) + " " } ?? "") + (c.region.isEmpty || c.region == c.name ? c.country : "\(c.region), \(c.country)")).font(.footnote).foregroundStyle(DS.mut).lineLimit(1)
                        }
                        Spacer(); Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(DS.mut)
                    }
                    .padding(.vertical, 8).contentShape(.rect)
                }
                .buttonStyle(Press())
            }
        }
        .padding(.horizontal, 12).modifier(CardIf(on: !cities.isEmpty))
        if failed { Text(L("Поиск не ответил. Проверь интернет и попробуй ещё раз.")).foregroundStyle(DS.mut) } else if searched, cities.isEmpty {
            Text(L("Такого города не нашлось. Проверь название.")).foregroundStyle(DS.mut)
        }
    }

    private struct CardIf: ViewModifier { var on: Bool; func body(content: Content) -> some View { if on { content.card() } else { content } } }

    private func search() async {
        let q = text.trimmingCharacters(in: .whitespaces)
        failed = false; searched = false
        guard q.count > 1 else { if q.isEmpty { cities = [] }; return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        do {
            let r = try await PlaceSearch.cities(q)
            guard !Task.isCancelled else { return }
            cities = r; searched = true
        } catch {
            guard !Task.isCancelled else { return }
            cities = []
            if (error as? MKError)?.code == .placemarkNotFound { searched = true } else { failed = true }
        }
    }
}

/// Первый экран без поездок: выбери город, остальное спросит мастер.
struct NewTripForm: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CityPicker(first: true) { c, g in ui.show(c.coord, meters: 20000); ui.city = (c, g); ui.page = .newTrip }
            Button { withAnimation(DS.move) { store.addSample() } } label: { Label(L("Посмотреть на примере"), systemImage: "sparkles") }.buttonStyle(Pill(wide: true))
        }
    }
}

/// Новая поездка по шагам. Обязателен только город: остальное можно пропустить, а пройденный шаг открыть снова.
struct NewTripPage: View {
    enum Step: Int, CaseIterable { case place, when, taste, stay, spots, wish
        var title: String { switch self { case .place: L("Куда едем?"); case .when: L("Когда?"); case .taste: L("Что любишь?"); case .stay: L("Где ночуем?"); case .spots: L("Что берём с собой?"); case .wish: L("Есть пожелания?") } }
        var sub: String { switch self {
            case .place: L("Город, страна или свой список"); case .when: L("Можно просто число дней"); case .taste: L("По этому доберём места, если своих мало"); case .stay: L("Дорога каждого дня начнётся отсюда")
            case .spots: L("Места из коллекции рядом с этим городом"); case .wish: L("Они поменяют раскладку по дням") } }
        var icon: String { switch self { case .place: "mappin"; case .when: "calendar"; case .taste: "heart.fill"; case .stay: "bed.double.fill"; case .spots: "bookmark.fill"; case .wish: "sparkles" } }
    }
    struct Stay: Identifiable { var id = UUID(); var place: Place; var from: Int; var nights: Int }

    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var step = Step.place
    @State private var seen = Step.place
    @State private var city: City?
    @State private var name = ""
    /// Места страны или списка, с которых начали. nil: берём всё рядом с городом.
    @State private var base: [Place]?
    @State private var loose = false
    @State private var count = 4
    @State private var from: Date? = Date()
    @State private var to: Date? = Calendar.current.date(byAdding: .day, value: 3, to: Date())
    @State private var tastes: [Interest] = []
    @State private var stays: [Stay] = []
    @State private var picking = false
    @State private var chosen = Set<UUID>()
    @State private var guided = false
    @State private var tiles = true
    @State private var wishes = Set<Wish>()
    @State private var note = ""
    @State private var building: [Place]?
    @State private var log: [String] = []
    @State private var locating = false
    /// Следующие города и дни в них. Первому достаётся остальное.
    @State private var more: [TripCity] = []
    @State private var further = false

    private var days: Int {
        if loose { return count }
        guard let from else { return 1 }
        return max(1, min(60, DayText.days(from: DayText.text(from, tz: .current), to: DayText.text(to ?? from, tz: .current)) + 1))
    }
    private var guide: CityGuide? { city.flatMap { c in CityGuide.all.first { Planner.distance($0.coord, c.coord) < 30 } } }
    private var pool: [Place] {
        if let base { return base.filter { $0.kind != .stay && $0.kind != .move } }
        guard let city else { return [] }
        return store.world.shelf.spots.map(\.place).filter { p in ([city.coord] + more.map(\.coord)).contains { Planner.distance($0, p.coord) < 150 } && p.kind != .stay && p.kind != .move }
    }

    var body: some View {
        if let b = building { build(b) } else {
            ScrollViewReader { r in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(L("Новая поездка")).title()
                        if resumed { DraftNote { withAnimation(DS.move) { restart() } } }
                        track
                        // Ответы одной строкой: новый встаёт справа, высота не растёт.
                        if step != .place {
                            ScrollViewReader { h in
                                ScrollView(.horizontal) { HStack(spacing: 6) { ForEach(Step.allCases.filter { $0.rawValue < step.rawValue && ($0 != .spots || hasSpots) }, id: \.self) { past($0).id($0) } }.padding(.horizontal, 16) }
                                    .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
                                    .onChange(of: step, initial: true) { withAnimation(DS.move) { h.scrollTo(Step.allCases.last { $0.rawValue < step.rawValue && ($0 != .spots || hasSpots) }, anchor: .trailing) } }
                            }
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) { Text(step.title).font(.title2.bold()).tracking(-0.5); Text(step.sub).font(.subheadline).foregroundStyle(DS.mut) }.padding(.top, 4)
                            content
                        }
                        .id(step).transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                    }
                    .foregroundStyle(DS.ink).padding(.horizontal, 16).page().id("top")
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) { if step != .place { dock.dock() } }
                .onChange(of: step) { r.scrollTo("top", anchor: .top) }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: step)
            .onAppear(perform: open).onDisappear { keep(); if building == nil { fit?.face(page, nil) } }
            .overlay { if locating { ProgressView().controlSize(.large).padding(28).background(.regularMaterial, in: .rect(cornerRadius: 20)) } }
        }
    }

    /// Начатая поездка ждёт в памяти, если лист закрыли или ушли в другой раздел.
    private struct Left { var step, seen: Step; var city: City; var name: String; var base: [Place]?; var loose: Bool; var count: Int; var from, to: Date?; var tastes: [Interest]; var stays: [Stay]; var chosen: Set<UUID>; var guided: Bool; var wishes: Set<Wish>; var note: String; var more: [TripCity] }
    private static var kept: Left?
    @State private var resumed = false
    private func restart() { resumed = false; city = nil; name = ""; base = nil; more = []; stays = []; tastes = []; chosen = []; wishes = []; note = ""; guided = false; seen = .place; go(.place) }
    private func keep() { Self.kept = building == nil ? city.map { Left(step: step, seen: seen, city: $0, name: name, base: base, loose: loose, count: count, from: from, to: to, tastes: tastes, stays: stays, chosen: chosen, guided: guided, wishes: wishes, note: note, more: more) } : nil }
    private func again(_ x: Left) { city = x.city; name = x.name; base = x.base; loose = x.loose; count = x.count; from = x.from; to = x.to; tastes = x.tastes; stays = x.stays; chosen = x.chosen; guided = x.guided; wishes = x.wishes; note = x.note; more = x.more; seen = x.seen; go(x.step) }

    private func open() {
        #if DEBUG
        if let d = UserDefaults.standard.string(forKey: "stepDemo"), let g = CityGuide.all.first {
            UserDefaults.standard.removeObject(forKey: "stepDemo")
            city = City(name: g.title, country: g.land, region: "", coord: g.coord, tz: g.tz, currency: g.cur, code: g.code)
            tastes = [.popular, .food, .view]; chosen = Set(pool.prefix(4).map(\.id)); wishes = [.calm, .late]
            stays = [Stay(place: Place(name: "Hotel Jazz", kind: .stay, coord: g.coord), from: 0, nights: 2)]
            go(Step(rawValue: Int(d) ?? 1) ?? .when); return
        }
        #endif
        if let (c, g) = ui.city { ui.city = nil; pick(c, g) } else if let d = ui.draft, city == nil { ui.draft = nil; start(d.title, d.places) } else if city == nil, let x = Self.kept { Self.kept = nil; again(x); resumed = true }
    }
    @Environment(\.pageFit) private var fit
    @Environment(\.pageName) private var page
    /// Рядом есть что взять. Иначе шаг «Что берём с собой» только отнимает время.
    private var hasSpots: Bool { guide != nil || !pool.isEmpty }
    private func go(_ to: Step) {
        let s = to == .spots && !hasSpots ? .wish : to
        fit?.face(page, s == .place ? nil : "\(s.rawValue)")
        withAnimation(DS.move) { step = s; if s.rawValue > seen.rawValue { seen = s } }
    }
    /// Выбрали страну: плану нужен город, иначе места ищутся посреди полей.
    @State private var land: City?
    @State private var towns: [Town] = []
    private func pick(_ c: City, _ g: Bool) {
        if !g, let code = c.code, c.name == c.country || c.name == Atlas.name(code) {
            Task { @MainActor in
                let l = await Task.detached(priority: .userInitiated) { Cities.shared.of(code, 12) }.value
                // Город-государство спрашивать не о чем.
                if l.count > 1, l[0].name != c.name { withAnimation(DS.move) { towns = l; land = c } } else { take(c, g) }
            }
            return
        }
        take(c, g)
    }
    private func take(_ c: City, _ g: Bool) {
        land = nil
        city = c; name = ""; base = nil; guided = g; more = []
        if g, let n = guide?.days.count { count = n; to = from.flatMap { Calendar.current.date(byAdding: .day, value: n - 1, to: $0) } }
        ui.show(c.coord, meters: 20000); go(.when)
    }
    /// Начали со страны или списка: город узнаём по середине этих мест.
    private func start(_ title: String, _ p: [Place]) {
        guard !p.isEmpty else { return }
        locating = true
        Task { @MainActor in
            let big = Cluster.make(p)[0].places, c = await PlaceSearch.about(TripBuilder.center(big))
            locating = false
            city = c ?? City(name: title, country: "", region: "", coord: TripBuilder.center(big), tz: "", code: Atlas.country(at: TripBuilder.center(big)))
            name = title; base = p; chosen = Set(p.prefix(40).map(\.id)); guided = false
            count = TripBuilder.usual(p.count); to = from.flatMap { Calendar.current.date(byAdding: .day, value: count - 1, to: $0) }
            go(.when)
        }
    }

    // MARK: шапка

    private var track: some View {
        HStack(spacing: 5) { ForEach(Step.allCases, id: \.self) { s in Capsule().fill(s.rawValue <= step.rawValue ? DS.accent : DS.fill).frame(height: 4) } }.accessibilityElement().accessibilityLabel(L("Шаг \(step.rawValue + 1) из \(Step.allCases.count)"))
    }
    private func past(_ s: Step) -> some View {
        Button { go(s) } label: {
            HStack(spacing: 6) { Image(systemName: s.icon).font(.caption.weight(.semibold)).foregroundStyle(DS.mut); Text(answer(s)).font(.footnote.weight(.semibold)).lineLimit(1) }
                .foregroundStyle(DS.ink).padding(.horizontal, 12).frame(height: 36).background(DS.card, in: .capsule).contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(Press()).accessibilityHint(L("Изменить")).transition(.opacity.combined(with: .move(edge: .bottom)))
    }
    private func answer(_ s: Step) -> String {
        switch s {
        case .place: base != nil && !name.isEmpty ? name : !more.isEmpty ? ([city?.name ?? ""] + more.map(\.name)).joined(separator: ", ") : [city?.name ?? "", city?.country == city?.name ? "" : city?.country ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
        case .when: Fmt.plural(days, L("день"), L("дня"), L("дней")) + (loose || from == nil ? "" : L(", с \(RuDate.long(from!, .current))"))
        case .taste: tastes.isEmpty ? L("Всё главное") : tastes.map(\.title).joined(separator: ", ")
        case .stay: stays.isEmpty ? L("Жильё добавлю позже") : stays.map(\.place.name).joined(separator: ", ")
        case .spots: chosen.isEmpty && !guided ? L("Без своих мест") : [guided ? L("Готовый маршрут") : "", chosen.isEmpty ? "" : L("Своих мест: \(chosen.count)")].filter { !$0.isEmpty }.joined(separator: ", ")
        case .wish: ""
        }
    }

    // MARK: шаги

    @ViewBuilder private var content: some View {
        switch step {
        case .place: if let land { cities(of: land) } else { CityPicker(done: pick, mine: start) }
        case .when: WhenPicker(loose: $loose, count: $count, from: $from, to: $to).onChange(of: days) { squeeze() }; route
        case .taste: taste
        case .stay: stay
        case .spots: spots
        case .wish: wish
        }
    }

    private func cities(of c: City) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(c.code.map(Atlas.flag) ?? "").font(.title3); Text(L("С какого города начнём?")).font(.headline); Spacer(minLength: 4)
                Button { withAnimation(DS.move) { land = nil } } label: { Text(L("Назад")).font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 13).frame(height: 34).track(.capsule) }.buttonStyle(Press())
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible())], spacing: 9) {
                ForEach(Array(towns.enumerated()), id: \.element.id) { i, t in
                    Button { take(City(name: t.name, country: Atlas.name(t.code), region: "", coord: t.coord, tz: t.zone, currency: c.currency, code: t.code), false) } label: {
                        PlacePicture(place: Place(name: t.name, kind: .sight, coord: t.coord), size: 500).frame(height: 104).frame(maxWidth: .infinity)
                            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom) }
                            .overlay(alignment: .bottomLeading) { Text(t.name).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(1).padding(11) }
                            .clipShape(.rect(cornerRadius: 22, style: .continuous)).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityLabel(t.name).rise(i)
                }
            }
            Text(L("Другие города добавишь на следующем шаге.")).font(.caption).foregroundStyle(DS.mut)
        }
    }

    /// Города после первого: каждый со своими днями.
    @ViewBuilder private var route: some View {
        if let city, base == nil {
            VStack(spacing: 0) {
                line(city.code, city.name, first) { Text(Fmt.plural(first, L("день"), L("дня"), L("дней"))).font(.headline).monospacedDigit().contentTransition(.numericText()) }
                ForEach($more) { $c in
                    Divider().padding(.leading, 40)
                    line(c.code, c.name, c.days) {
                        Steps(title: L("Дней в городе \(c.name)"), value: Binding(get: { c.days }, set: { v in withAnimation(DS.quick) { c.days = v; grow() } }), range: 1...30)
                        Button { withAnimation(DS.move) { more.removeAll { $0.id == c.id } } } label: { Image(systemName: "xmark").font(.caption2.bold()).foregroundStyle(DS.mut).frame(width: 30, height: 40).contentShape(.rect) }.accessibilityLabel(L("Убрать город"))
                    }
                }
                if !more.isEmpty { Divider().padding(.leading, 40) }
                Button { further = true } label: { Label(L("Ещё город"), systemImage: "plus").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 48).contentShape(.rect) }.buttonStyle(Press())
            }
            .padding(.horizontal, 14).card(24)
            .sheet(isPresented: $further) { CityAdd { c in further = false; withAnimation(DS.move) { more.append(c); grow() } } }
        }
    }
    private func line<T: View>(_ code: String?, _ name: String, _ n: Int, @ViewBuilder _ tail: () -> T) -> some View {
        HStack(spacing: 11) { Text(code.map(Atlas.flag) ?? "📍").font(.title3); Text(name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7); Spacer(minLength: 4); tail() }.frame(minHeight: 52)
    }
    private var first: Int { max(1, days - more.reduce(0) { $0 + $1.days }) }
    /// Дней не хватает на новые города: поездка становится длиннее, у первого города остаётся хотя бы два дня.
    private func grow() {
        let need = more.reduce(min(2, max(1, days))) { $0 + $1.days }
        guard need > days else { return }
        if loose { count = min(60, need) } else if let from { to = Calendar.current.date(byAdding: .day, value: min(60, need) - 1, to: from) }
    }
    /// Поездку укоротили: лишние дни уходят у последних городов.
    private func squeeze() {
        while more.reduce(1, { $0 + $1.days }) > days, let l = more.indices.last { if more[l].days > 1 { more[l].days -= 1 } else { more.removeLast() } }
    }
    private var parts: [(coord: Coord, days: Int)] { (city.map { [($0.coord, first)] } ?? []) + more.map { ($0.coord, $0.days) } }
    /// Город, в котором ночуем в этот день.
    private func place(night d: Int) -> Coord? { var at = 0; for p in parts { at += p.days; if d < at { return p.coord } }; return parts.last?.coord }

    private var taste: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(Interest.allCases) { t in
                let on = tastes.contains(t)
                Button { withAnimation(DS.quick) { if on { tastes.removeAll { $0 == t } } else { tastes.append(t) } } } label: {
                    HStack(spacing: 10) { Image(systemName: t.icon).font(.body.weight(.semibold)).symbolEffect(.bounce, value: on).frame(width: 26); Text(t.title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 0) }
                        .foregroundStyle(on ? DS.onSolid : DS.ink).padding(.horizontal, 14).frame(height: 58).background(on ? DS.solid : DS.card, in: .rect(cornerRadius: 20, style: .continuous)).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: tastes)
    }

    @ViewBuilder private var stay: some View {
        ForEach($stays) { $s in
            HStack(spacing: 12) {
                PlacePicture(place: s.place).frame(width: 58, height: 58).clipShape(.rect(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top) { Text(s.place.name).font(.subheadline.weight(.semibold)).lineLimit(2); Spacer(minLength: 4); Button { withAnimation(DS.move) { stays.removeAll { $0.id == s.id }; line() } } label: { Image(systemName: "xmark").font(.caption2.bold()).foregroundStyle(DS.mut).frame(width: 30, height: 26).contentShape(Rectangle().inset(by: -7)) }.accessibilityLabel(L("Убрать «\(s.place.name)»")) }
                    HStack { Text(L("Дни \(s.from + 1)–\(s.from + s.nights + 1)")).font(.caption).foregroundStyle(DS.mut).contentTransition(.numericText()); Spacer(); Steps(title: L("Ночей"), value: $s.nights, range: 1...max(1, days - 1 - s.from)) { Fmt.plural($0, L("ночь"), L("ночи"), L("ночей")) } }
                }
            }
            .padding(11).card(24).onChange(of: s.nights) { line() }
        }
        let busy = stays.last.map { $0.from + $0.nights } ?? 0, saved = store.world.shelf.spots.map(\.place).filter { p in p.kind == .stay && parts.contains { Planner.distance($0.coord, p.coord) < 150 } && !stays.contains { $0.place.id == p.id } }
        if days < 2 { Note(text: L("Поездка на один день, ночлег не нужен.")) } else if busy < days - 1 {
            Button { picking = true } label: {
                HStack(spacing: 12) { Plate(icon: "bed.double.fill", hex: 0x5B35B8, size: 40); VStack(alignment: .leading, spacing: 1) { Text(stays.isEmpty ? L("Найти отель или адрес") : L("Ещё жильё")).font(.subheadline.weight(.semibold)); Text(stays.isEmpty ? L("Можно несколько, если переезжаешь") : L("С дня \(busy + 1)")).font(.caption).foregroundStyle(DS.mut) }; Spacer(); Image(systemName: "plus").font(.subheadline.bold()) }
                    .foregroundStyle(DS.ink).padding(13).overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(DS.grab, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])) }.contentShape(.rect)
            }
            .buttonStyle(Press()).sheet(isPresented: $picking) { PickPlace(near: place(night: busy)) { p in picking = false; live(p) }.sheetLook(Page.hotel(nil).lesson) }
            if !saved.isEmpty { Head(L("Из коллекции")); VStack(spacing: 0) { ForEach(saved.prefix(6)) { p in Button { live(p) } label: { PlaceLine(place: p, sub: p.address) { Image(systemName: "plus").font(.footnote.bold()).foregroundStyle(DS.mut) } }.buttonStyle(Press()) } }.padding(.horizontal, 12).padding(.vertical, 4).card(24) }
        }
    }
    private func live(_ p: Place) {
        let a = stays.last.map { $0.from + $0.nights } ?? 0
        guard a < days - 1 else { return }
        var x = p; x.kind = .stay
        // Жильё занимает ночи своего города, а не всю поездку.
        var end = 0
        if !more.isEmpty { for p in parts { end += p.days; if a < end { break } } } else { end = days - 1 }
        withAnimation(DS.move) { stays.append(Stay(place: x, from: a, nights: max(1, min(days - 1, end) - a))) }
    }
    /// Жильё идёт друг за другом и не выходит за последний день.
    private func line() {
        var at = 0
        for i in stays.indices { stays[i].from = at; stays[i].nights = max(1, min(stays[i].nights, days - 1 - at)); at += stays[i].nights }
        stays.removeAll { $0.from >= days - 1 }
    }

    @ViewBuilder private var spots: some View {
        if let g = guide {
            let p = g.days.flatMap { $0 }.map(g.place)
            Button { withAnimation(DS.quick) { guided.toggle() } } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack { VStack(alignment: .leading, spacing: 1) { Text(L("Готовый маршрут")).font(.headline); Text("\(g.title), \(Fmt.plural(p.count, L("место"), L("места"), L("мест")))").font(.footnote).foregroundStyle(DS.mut) }; Spacer(); Check(on: guided) }
                    HStack(spacing: 6) { ForEach(0..<min(5, p.count), id: \.self) { PlacePicture(place: p[$0]).frame(maxWidth: .infinity).frame(height: 54).clipShape(.rect(cornerRadius: 12, style: .continuous)) } }
                }
                .foregroundStyle(DS.ink).padding(14).card(24).contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityAddTraits(guided ? .isSelected : [])
        }
        let all = pool, lists = store.world.shelf.lists.map { l in (l, Set(store.world.shelf.spots(in: l.id).map(\.id)).intersection(all.map(\.id))) }.filter { !$0.1.isEmpty }
        if all.isEmpty { Note(text: guide == nil ? L("В коллекции пока нет мест рядом. Подберу сам по твоим интересам.") : L("Своих мест рядом пока нет."), icon: "bookmark") } else {
            HStack {
                Text(L("Выбрано: \(chosen.count) из \(all.count)")).font(.headline).contentTransition(.numericText())
                Spacer()
                Button { withAnimation(DS.move) { tiles.toggle() } } label: { Image(systemName: tiles ? "list.bullet" : "square.grid.2x2").font(.subheadline.weight(.semibold)).foregroundStyle(DS.mut).frame(width: 40, height: 40) }.accessibilityLabel(tiles ? L("Показать строками") : L("Показать сеткой"))
            }
            if !lists.isEmpty {
                ScrollView(.horizontal) { HStack(spacing: 7) { ForEach(lists, id: \.0.id) { l, ids in let on = ids.isSubset(of: chosen); Chip(title: "\(l.title) \(ids.count)", icon: on ? "checkmark" : "bookmark.fill", on: on) { withAnimation(DS.quick) { if on { chosen.subtract(ids) } else { chosen.formUnion(ids) } } } } }.padding(.horizontal, 16) }.scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
            }
            ForEach(Cluster.make(all)) { c in
                let ids = Set(c.places.map(\.id)), full = ids.isSubset(of: chosen)
                Button { withAnimation(DS.quick) { if full { chosen.subtract(ids) } else { chosen.formUnion(ids) } } } label: { HStack(spacing: 8) { Text(c.code.map(Atlas.flag) ?? "📍"); Text(c.name).font(.subheadline.weight(.semibold)); Text("\(ids.intersection(chosen).count)/\(ids.count)").font(.footnote).monospacedDigit().foregroundStyle(DS.mut); Spacer(); Check(on: full) }.frame(minHeight: 40).contentShape(.rect) }.buttonStyle(Press()).accessibilityHint(L("Выбрать или снять весь город"))
                if tiles {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 3), spacing: 10) { ForEach(c.places) { p in Button { flip(p) } label: { SpotTile(place: p, on: chosen.contains(p.id)) }.buttonStyle(Press()).contextMenu { Button { flip(p) } label: { Label(chosen.contains(p.id) ? L("Не брать") : L("Взять"), systemImage: "checkmark.circle") } } preview: { Peek(place: p) } } }
                } else {
                    VStack(spacing: 0) { ForEach(c.places) { p in Button { flip(p) } label: { PlaceLine(place: p, sub: p.kind.title) { Check(on: chosen.contains(p.id)) } }.buttonStyle(Press()) } }.padding(.horizontal, 12).padding(.vertical, 4).card(24)
                }
            }
        }
    }
    private func flip(_ p: Place) { withAnimation(DS.quick) { if chosen.remove(p.id) == nil { chosen.insert(p.id) } } }

    @ViewBuilder private var wish: some View {
        VStack(spacing: 0) {
            ForEach(Wish.allCases) { w in
                let on = wishes.contains(w)
                if w != Wish.allCases.first { Divider().padding(.leading, 46) }
                Button { withAnimation(DS.quick) { if wishes.remove(w) == nil { wishes.insert(w); if let r = w.rival { wishes.remove(r) } } } } label: { Row(icon: w.icon, title: w.title, sub: w.sub) { Check(on: on) }.padding(.vertical, 5) }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 13).padding(.vertical, 3).card(24).sensoryFeedback(.selection, trigger: wishes)
        TextField(L("Заметка для себя: бронь, просьбы попутчиков"), text: $note, axis: .vertical).lineLimit(1...6).field("note.text", tall: true)
    }

    // MARK: кнопки

    @ViewBuilder private var dock: some View {
        if step == .wish {
            VStack(spacing: 8) {
                Button { create(true) } label: { Label(L("Собрать план за меня"), systemImage: "wand.and.stars") }.buttonStyle(Pill(look: .dark, wide: true))
                Button { create(false) } label: { Text(L("Разложу по дням сам")) }.buttonStyle(Pill(wide: true))
            }
        } else {
            let blank = switch step { case .taste: tastes.isEmpty; case .stay: stays.isEmpty; case .spots: chosen.isEmpty && !guided; default: false }
            Button { go(Step(rawValue: step.rawValue + 1) ?? .wish) } label: { Text(blank ? L("Пропустить") : L("Дальше")).contentTransition(.numericText()) }.buttonStyle(Pill(look: .dark, wide: true)).disabled(step == .when && !loose && from == nil)
        }
    }

    /// Собираем: места появляются на карточке по мере того, как находятся.
    private func build(_ b: [Place]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Собираю поездку")).title([answer(.place), answer(.when)].filter { !$0.isEmpty }.joined(separator: ", "))
                ScanMap(places: b, live: true).frame(height: 250)
                // Найденное появляется лентой: видно, из чего складывается план.
                ScrollViewReader { r in
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(b.suffix(20), id: \.name) { p in
                                PlacePicture(place: p).frame(width: 92, height: 72).overlay { LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom) }
                                    .overlay(alignment: .bottomLeading) { Text(p.name).font(.caption2.weight(.semibold)).foregroundStyle(.white).lineLimit(1).padding(7) }
                                    .clipShape(.rect(cornerRadius: 17, style: .continuous)).id(p.name).transition(.scale(scale: 0.6).combined(with: .opacity))
                            }
                            if b.count < 4 { ForEach(0..<(4 - b.count), id: \.self) { _ in RoundedRectangle(cornerRadius: 17, style: .continuous).fill(DS.fill).frame(width: 92, height: 72) } }
                        }
                        .padding(.horizontal, 16)
                    }
                    .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
                    .onChange(of: b.count) { if let l = b.last { withAnimation(DS.move) { r.scrollTo(l.name, anchor: .trailing) } } }
                }
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(Array(log.enumerated()), id: \.offset) { i, s in
                        let live = i == log.count - 1
                        HStack(spacing: 10) { ZStack { if live { ProgressView().controlSize(.small) } else { Image(systemName: "checkmark.circle.fill").transition(.scale) } }.frame(width: 20, height: 20); Text(s).font(.subheadline.weight(live ? .semibold : .regular)).foregroundStyle(live ? DS.ink : DS.mut) }.transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                // Место под все шаги сразу: карточка не растёт рывками.
                .padding(15).frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading).card(24)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .onAppear { fit?.face(page, "build") }.onDisappear { fit?.face(page, nil) }
    }
    private func create(_ auto: Bool) {
        guard let city else { return }
        let n = days, w = wishes, mine = pool.filter { chosen.contains($0.id) } + (guided ? guide.map { g in g.days.flatMap { $0 }.map(g.place) } ?? [] : [])
        let own = mine.reduce(into: [Place]()) { r, p in if !r.contains(where: { Shelf.same($0, p) }) { r.append(p) } }
        line()
        withAnimation(DS.move) { building = Array(own.prefix(20)) }
        Task { @MainActor in
            var all = own
            func say(_ s: String) { withAnimation(DS.move) { log.append(s) } }
            log = []; if !own.isEmpty { say(L("Беру твои места: \(own.count)")) }
            let live = n - (w.contains(.free) && n > 2 ? 1 : 0), want = live * (w.contains(.calm) ? 3 : 4)
            let far = !more.isEmpty
            if auto, !far, all.count < want { say(tastes.isEmpty ? L("Ищу главное в городе") : L("Ищу по интересам: \(tastes.map { $0.title.lowercased() }.joined(separator: ", "))")); all += await Suggest.fill(city.coord, tastes: tastes, need: want - all.count, have: all) { p in withAnimation(.spring(duration: 0.45, bounce: 0.25)) { if building?.contains(where: { $0.name == p.name }) == false { building?.append(p) } } } }
            // Городов несколько: каждый наполняем и раскладываем сам по себе.
            var each: (days: [[Place]], left: [Place]) = ([], [])
            if far {
                let route = parts, names = [city.name] + more.map(\.name)
                func near(_ p: Place) -> Int { route.indices.min { Planner.distance(route[$0].coord, p.coord) < Planner.distance(route[$1].coord, p.coord) } ?? 0 }
                for (i, r) in route.enumerated() {
                    var l = own.filter { near($0) == i }
                    let k = r.days * (w.contains(.calm) ? 3 : 4)
                    if auto, l.count < k { say(L("Ищу места: \(names[i])")); l += await Suggest.fill(r.coord, tastes: tastes, need: k - l.count, have: l) { p in withAnimation(.spring(duration: 0.45, bounce: 0.25)) { if building?.contains(where: { $0.name == p.name }) == false { building?.append(p) } } } }
                    let x = auto ? TripBuilder.arrange(l, days: r.days, wishes: w) : (days: Array(repeating: [], count: r.days), left: l)
                    each.days += x.days; each.left += x.left
                }
                all = each.days.flatMap { $0 } + each.left
            }
            say(auto ? L("Раскладываю \(Fmt.plural(all.count, L("место"), L("места"), L("мест"))) по дням, близкие вместе") : L("Готовлю дни"))
            let plan = far ? each : auto ? TripBuilder.arrange(all, days: n, wishes: w) : (days: Array(repeating: [], count: n), left: all)
            let cities = far ? [TripCity(city, days: first)] + more : []
            await store.make(title: !name.isEmpty ? name : far ? Trip.auto(cities) : city.name, days: plan.days, left: plan.left, start: loose ? nil : from.map { DayText.text($0, tz: .current) }, city: city, wishes: w, note: note.trimmingCharacters(in: .whitespacesAndNewlines), hotels: stays.map { ($0.place, $0.from, $0.from + $0.nights) }, cities: cities)
            ui.landed()
            if auto { ui.page = .why }
        }
    }
}

/// Место крупно при долгом нажатии.
struct Peek: View {
    var place: Place
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlacePicture(place: place, size: 900).frame(width: 300, height: 220)
            VStack(alignment: .leading, spacing: 3) { Text(place.name).font(.headline); Label(place.address.isEmpty ? place.kind.title : place.address, systemImage: place.kind.icon).font(.footnote).foregroundStyle(DS.mut).lineLimit(2) }.padding(14)
        }
        .foregroundStyle(DS.ink).frame(width: 300, alignment: .leading).background(DS.card)
    }
}
