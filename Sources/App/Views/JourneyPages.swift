import CoreImage.CIFilterBuiltins
import MapKit
import SwiftUI
import VisionKit

/// Вторая половина страниц: один большой switch компилятор разбирает слишком долго.
struct WorldPages: View {
    var page: Page
    var body: some View {
        switch page {
        case .milestones: MilestonesPage()
        case .milestone(let id): MilestonePage(id: id)
        case .goals: GoalsPage()
        case .temper: TemperPage()
        case .calendar: CalendarPage()
        case .lit: LitPage()
        case .compare(let l): ComparePage(link: l)
        case .source(let id): SourcePage(id: id)
        case .when: TripEdit()
        case .ready: ReadyPage()
        case .why: WhyPage()
        case .send(let w): SendPage(what: w)
        case .parcel(let s): ParcelPage(code: s)
        case .kits: KitsPage()
        case .widgets: WidgetsPage()
        case .kit(let k): KitPage(kit: k)
        case .chip: ChipPage()
        case .stamps: StampsPage()
        case .agenda: AgendaPage()
        case .welcome: WelcomePage()
        case .cities: CitiesPage()
        case .memo(let id, let d, let p): MemoPage(id: id, day: d, place: p)
        case .limits: LimitsPage()
        case .borders: BordersPage()
        case .export: ExportPage()
        case .film(let k): FilmPage(key: k)
        case .card(let k): CardPage(key: k)
        case .year(let y): YearPage(first: y)
        default: EmptyView()
        }
    }
}

extension Store {
    func journeys() -> [Journey] { Journey.all(trips, world, today: today, center: { Atlas.byCode[$0]?.coord }) }
    /// Итоги поездок с учётом найденных по фото. Один счёт на всё приложение: в паспорте, вехах и статистике числа совпадают.
    func totals() -> Stats {
        let lib = Library.shared, home = world.home?.code ?? lib.homeTown.map { String($0.prefix(2)) }
        var s = Stats.make(trips, world, today: today, center: { Atlas.byCode[$0]?.coord }, continent: Regions.continent)
        s.trips = max(s.trips, lib.outings.count)
        s.days = max(s.days, DayMap.make(journeys(), snaps: lib.snaps).filter { $0.value != home }.count)
        return s
    }
    /// Сводка для вех и характера.
    func lore() -> Lore {
        let lib = Library.shared, home = world.home?.code ?? lib.homeTown.map { String($0.prefix(2)) }
        let s = totals()
        var l = Lore()
        l.been = Set(world.all(trips, today: today).filter { $0.value == .been }.keys)
        l.continents = s.continents; l.trips = s.trips; l.km = s.km ?? 0
        l.days = s.days
        l.regions = world.regions.union(world.visits.flatMap { $0.regions }).count
        let t = lib.towns.filter { !$0.passing }
        let trip = Set(trips.filter { !$0.isSample && $0.start <= today }.map(\.title))
        l.towns = max(t.count, trip.count)
        let caps = Set(Facts.all.compactMap { k, f in f.k.map { "\(k)/\($0.e)/" } })
        l.capitals = t.filter { x in caps.contains { x.id.hasPrefix($0) } }.count
        l.unesco = Heritage.count(.unesco, world.seen); l.wonders = Heritage.count(.wonder, world.seen); l.parks = Heritage.count(.park, world.seen)
        l.peaks = Heritage.count(.peak, world.seen); l.airports = Heritage.count(.air, world.seen)
        l.photos = lib.lore
        for j in journeys() { if let c = j.code, c != home { l.years[c, default: []].insert(DayText.parts(j.from).0) } }
        return l
    }
}

// MARK: вехи

struct MilestonesPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var group: Milestone.Group?
    @State private var all: [Milestone] = []
    var body: some View {
        let near = Milestones.near(all), done = all.filter(\.done).count
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text(L("Вехи")).title(all.isEmpty ? nil : L("Пройдено \(done) из \(all.count)"))
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        Chip(title: L("Все"), on: group == nil) { withAnimation(DS.quick) { group = nil } }
                        ForEach(Milestone.Group.allCases) { g in Chip(title: g.title, on: group == g) { withAnimation(DS.quick) { group = g } } }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
                if group == nil, !near.isEmpty {
                    Head(L("Почти готово"))
                    ScrollView(.horizontal) { HStack(spacing: 10) { ForEach(near) { soon($0) } }.padding(.horizontal, 16) }.scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
                }
                ForEach(Milestone.Group.allCases.filter { group == nil || $0 == group }) { g in
                    let list = all.filter { m in m.group == g && (group != nil || !near.contains { $0.id == m.id }) }.sorted { ($0.done ? 1 : 0, $1.part) < ($1.done ? 1 : 0, $0.part) }
                    if group == nil, !list.isEmpty { Head(g.title) }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 2), spacing: 8) { ForEach(list) { badge($0) } }
                }
                Text(L("Вехи видишь только ты. Здесь нет очков и сравнения с другими.")).font(.caption).foregroundStyle(DS.mut)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .onAppear { all = Milestones.all(store.lore(), town: townName) }
    }
    /// Веха, до которой рукой подать: крупно, сколько осталось.
    private func soon(_ m: Milestone) -> some View {
        Button { ui.page = .milestone(m.id) } label: {
            VStack(alignment: .leading, spacing: 12) {
                Ring3(part: m.part, icon: m.icon, hex: m.hex, size: 54)
                VStack(alignment: .leading, spacing: 1) { Text(m.title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8); Text(left(m)).font(.caption).foregroundStyle(DS.mut).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading) }
            }
            .padding(14).frame(width: 148, alignment: .leading).card(24).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine)
    }
    private func left(_ m: Milestone) -> String {
        let miss = m.missing(store.lore().been)
        return m.codes.isEmpty ? L("\(Fmt.whole(m.now)) из \(Fmt.whole(m.goal))") : L("Осталось: \(miss.prefix(3).map(Atlas.name).joined(separator: ", "))")
    }
    private func badge(_ m: Milestone) -> some View {
        Button { ui.page = .milestone(m.id) } label: {
            HStack(spacing: 10) {
                Ring3(part: m.part, icon: m.icon, hex: m.hex, size: 42)
                VStack(alignment: .leading, spacing: 1) {
                    Text(m.title).font(.footnote.weight(.semibold)).multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.8)
                    Text(m.done ? L("пройдено") : L("\(Fmt.whole(m.now)) из \(Fmt.whole(m.goal))")).font(.caption).foregroundStyle(DS.mut)
                }
                Spacer(minLength: 0)
            }
            .padding(10).frame(maxWidth: .infinity, minHeight: 64).card(20).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine)
    }
}

/// Кольцо прогресса со значком. Пройденное закрашено целиком.
struct Ring3: View {
    var part: Double
    var icon: String
    var hex: UInt32
    var size: CGFloat
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        ZStack {
            if part >= 1 { Circle().fill(DS.accent) } else {
                Circle().stroke(DS.fill, lineWidth: size / 13)
                Circle().trim(from: 0, to: shown).stroke(DS.accent, style: StrokeStyle(lineWidth: size / 13, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            Image(systemName: icon).font(.system(size: size * 0.36, weight: .semibold)).symbolRenderingMode(.hierarchical).foregroundStyle(part >= 1 ? .white : part > 0 ? DS.ink : DS.mut)
        }
        .frame(width: size, height: size).padding(size / 26)
        .onAppear { withAnimation(calm ? nil : .spring(duration: 0.8, bounce: 0.1)) { shown = part } }
        .onChange(of: part) { withAnimation(DS.move) { shown = part } }
    }
}

struct MilestonePage: View {
    var id: String
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var look = Globe.Look()
    var body: some View {
        let lore = store.lore()
        if let m = Milestones.all(lore, town: townName).first(where: { $0.id == id }) {
            let miss = m.missing(lore.been)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 13) {
                        Ring3(part: m.part, icon: m.icon, hex: m.hex, size: 58)
                        Text(m.title).title(m.sub)
                    }
                    if m.codes.isEmpty { ladder(m) } else {
                        // Набор на глобусе: где был и чего не хватает.
                        MiniGlobe(marks: Dictionary(uniqueKeysWithValues: m.codes.map { ($0, lore.been.contains($0) ? Mark.been : .plan) }), focus: center(m.codes)).frame(height: 250).clipShape(.rect(cornerRadius: 20))
                        HStack(spacing: 14) { dot(.been, L("Был: \(m.codes.count - miss.count)")); if !miss.isEmpty { dot(.plan, L("Осталось: \(miss.count)")) } }.font(.footnote)
                        Wrap(gap: 6, line: 6) {
                            ForEach(m.codes.sorted { Atlas.name($0) < Atlas.name($1) }, id: \.self) { c in
                                let on = lore.been.contains(c)
                                Button { ui.page = .country(c) } label: { HStack(spacing: 5) { Text(Atlas.flag(c)); Text(Atlas.name(c)).font(.footnote.weight(.medium)); if on { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(DS.accent) } }.padding(.horizontal, 10).frame(minHeight: 32).background(on ? DS.accent.opacity(0.13) : DS.fill, in: .capsule) }.buttonStyle(Press())
                            }
                        }
                        if !miss.isEmpty { Button { plan(m, miss) } label: { Label(L("Собрать поездку"), systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill") }.buttonStyle(Pill(look: .dark, wide: true)) }
                        if let u = m.url, let s = m.source { SourceLink(title: L("\(s). Состав сверен \(DocDate.text(Milestones.checked))"), url: u) }
                    }
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
            }
        }
    }
    private func dot(_ m: Mark, _ t: String) -> some View { HStack(spacing: 5) { Circle().fill(Color(cgColor: Globe.color(m))).frame(width: 8, height: 8); Text(t) } }
    private func center(_ c: [String]) -> Coord {
        // Среднее по сфере, чтобы набор через 180° не уехал.
        var x = 0.0, y = 0.0, z = 0.0
        for p in c.compactMap({ Facts.all[$0]?.capitalCoord ?? Atlas.byCode[$0]?.coord }) { let a = p.lat * .pi / 180, o = p.lon * .pi / 180; x += cos(a) * cos(o); y += cos(a) * sin(o); z += sin(a) }
        return Coord(lat: atan2(z, (x * x + y * y).squareRoot()) * 180 / .pi, lon: atan2(y, x) * 180 / .pi)
    }
    private func ladder(_ m: Milestone) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) { Text(Fmt.whole(m.now)).font(.face(36, .bold)); if !m.done { Text(L("до следующей ступени \(Fmt.whole(m.goal - m.now))")).font(.footnote).foregroundStyle(DS.mut) } }
            Bar(part: m.part, color: DS.accent)
            Wrap(gap: 6, line: 6) {
                ForEach(m.passed, id: \.self) { Tag(text: Fmt.whole(Double($0)), icon: "checkmark", bg: DS.accent.opacity(0.13), fg: DS.accent) }
                if !m.done { Tag(text: Fmt.whole(m.goal)) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).card()
    }
    /// Столицы недостающих стран в порядке от ближайшей к дому.
    private func plan(_ m: Milestone, _ miss: [String]) {
        var rest = miss.compactMap { c in Facts.all[c].flatMap { f in f.capitalCoord.map { Place(name: f.capital ?? Atlas.name(c), kind: .sight, coord: $0, address: Atlas.name(c)) } } }
        var at = store.world.home?.coord ?? rest.first?.coord ?? Coord(lat: 48, lon: 15), path: [Place] = []
        while !rest.isEmpty, path.count < 12 { let i = rest.indices.min { Planner.distance(at, rest[$0].coord) < Planner.distance(at, rest[$1].coord) }!; at = rest[i].coord; path.append(rest.remove(at: i)) }
        ui.draft = Draft(title: m.title, places: path)
        ui.page = .build
    }
}

struct MiniGlobe: View {
    var marks: [String: Mark]
    var focus: Coord
    @State private var look = Globe.Look()
    @State private var from: Globe.Look?
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        GeometryReader { g in
            let r = min(g.size.width, g.size.height) * 0.62
            ZStack {
                RadialGradient(colors: [Color(hex: 0x1F2229), Color(hex: 0x0A0A0C)], center: .top, startRadius: 0, endRadius: g.size.width)
                GlobeCanvas(look: look, marks: marks, center: CGPoint(x: g.size.width / 2, y: g.size.height / 2), radius: r, pin: nil)
            }
            .gesture(DragGesture(minimumDistance: 6).onChanged { v in let s = from ?? look; if from == nil { from = s }; let k = 57 / (r * s.zoom); look = .init(lat: min(80, max(-80, s.lat + v.translation.height * k)), lon: s.lon - v.translation.width * k, zoom: s.zoom) }.onEnded { _ in from = nil })
        }
        .onAppear { look = .init(lat: focus.lat * 0.5, lon: focus.lon - 50, zoom: 0.9); withAnimation(calm ? nil : .easeOut(duration: 1.1)) { look = .init(lat: focus.lat, lon: focus.lon, zoom: 1.15) } }
        .accessibilityHidden(true)
    }
}

// MARK: цели и характер

struct GoalsPage: View {
    @Environment(Store.self) private var store
    @State private var year = 2026
    var body: some View {
        let j = store.journeys(), home = store.world.home?.code, now = Int(store.today.prefix(4)) ?? 2026
        let mine = store.world.goals.filter { $0.year == year }.map { ($0, Goal.progress($0.kind, year: year, j, home: home, snaps: Library.shared.snaps)) }
        let free = Goal.Kind.allCases.filter { k in !mine.contains { $0.0.kind == k } }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Цели на \(String(year))")).title().contentTransition(.numericText())
                HStack(spacing: 10) {
                    Round(icon: "chevron.left", label: L("Прошлый год"), size: 34) { withAnimation(DS.move) { year = max(now - 10, year - 1) } }
                    Text(String(year)).font(.title3.weight(.bold)).monospacedDigit().contentTransition(.numericText(value: Double(year))).frame(maxWidth: .infinity)
                    Round(icon: "chevron.right", label: L("Следующий год"), size: 34) { withAnimation(DS.move) { year = min(now + 5, year + 1) } }
                }
                if mine.isEmpty {
                    Blank(icons: [("flag.fill", 0xC76A00), ("target", 0xD0326A), ("building.2.fill", 0x1669C0)], hex: 0xD0326A, title: L("Каким будет твой \(String(year))?"), text: L("Выбери, чего хочется, а приложение само посчитает прогресс.")).rise()
                } else {
                    GoalRings(goals: mine.map { ($0.0.kind, Double($0.1) / Double(max(1, $0.0.target))) }, left: left(now)).rise().id(year)
                    ForEach(Array(mine.enumerated()), id: \.element.0.id) { i, x in card(x.0, x.1).rise(i + 1) }
                }
                if !free.isEmpty {
                    Head(mine.isEmpty ? L("Чего хочется в этом году?") : L("Добавить ещё"))
                    VStack(spacing: 0) {
                        ForEach(Array(free.enumerated()), id: \.element) { i, k in
                            if i > 0 { Divider().padding(.leading, 48) }
                            Button { withAnimation(DS.move) { store.changeWorld(nil) { $0.goals.append(Goal(year: year, kind: k, target: k.usual)) } } } label: {
                                Row(icon: k.icon, title: k.title, sub: L("например, \(k.usual)")) { Image(systemName: "plus").font(.footnote.bold()).foregroundStyle(DS.ink).frame(width: 32, height: 32).background(DS.fill, in: .circle) }.padding(.vertical, 5)
                            }
                            .buttonStyle(Press()).accessibilityLabel(L("Добавить цель: \(k.title)"))
                        }
                    }
                    .padding(.horizontal, 12).card().rise(2)
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .onAppear { year = now }
        .sensoryFeedback(.success, trigger: store.world.goals.count)
    }

    private func left(_ now: Int) -> String {
        if year < now { return L("Год закончился") }
        if year > now { return L("Год ещё впереди") }
        let d = DayText.days(from: store.today, to: "\(year)-12-31")
        return L("До конца года \(Fmt.plural(d, L("день"), L("дня"), L("дней")))")
    }
    private func card(_ g: Goal, _ v: Int) -> some View {
        let done = v >= g.target
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 12) {
                Plate(icon: done ? "checkmark" : g.kind.icon, hex: g.kind.hex, size: 40)
                VStack(alignment: .leading, spacing: 0) {
                    Text(g.kind.title).font(.headline)
                    Text(done ? L("Готово: \(v) из \(g.target)") : L("Осталось \(g.target - v)")).font(.footnote).foregroundStyle(DS.mut).contentTransition(.numericText())
                }
                Spacer()
                Steps(title: g.kind.title, value: Binding(get: { g.target }, set: { t in store.changeWorld(nil) { w in if let i = w.goals.firstIndex(where: { $0.id == g.id }) { w.goals[i].target = t } } }), range: 1...365)
            }
            Ruler(part: Double(v) / Double(max(1, g.target)), color: DS.accent)
        }
        .padding(13).card()
        .contextMenu { Button(role: .destructive) { withAnimation(DS.move) { store.changeWorld(L("Цель убрана")) { $0.goals.removeAll { $0.id == g.id } } } } label: { Label(L("Убрать цель"), systemImage: "trash") } }
    }
}

/// Линейка: пройденное сплошным, остаток делениями.
struct Ruler: View {
    var part: Double
    var color: Color
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        GeometryReader { g in
            let w = g.size.width * min(1, max(0, shown))
            ZStack(alignment: .leading) {
                HStack(spacing: 0) { ForEach(0..<41, id: \.self) { i in Rectangle().fill(DS.ink.opacity(i % 10 == 0 ? 0.35 : 0.14)).frame(width: 1.5, height: i % 10 == 0 ? 10 : 6); if i < 40 { Spacer(minLength: 0) } } }
                Capsule().fill(color).frame(width: max(shown > 0 ? 8 : 0, w), height: 8)
                Capsule().fill(DS.ink).frame(width: 3, height: 14).offset(x: max(0, w - 1.5))
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 14).accessibilityHidden(true)
        .onAppear { withAnimation(calm ? nil : .spring(duration: 0.8, bounce: 0.1).delay(0.15)) { shown = part } }
        .onChange(of: part) { withAnimation(DS.move) { shown = part } }
    }
}

/// Год одним рисунком: по кольцу на каждую цель, дорожки как на стадионе.
private struct GoalRings: View {
    var goals: [(Goal.Kind, Double)]
    var left: String
    /// Кольца от главного цвета к спокойным.
    private static func hue(_ i: Int) -> Color { [DS.accent, DS.ink, DS.sun, Color(hex: 0x2C7BE0), DS.mut][i % 5] }
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        let done = goals.filter { $0.1 >= 1 }.count
        HStack(spacing: 18) {
            ZStack {
                ForEach(goals.indices, id: \.self) { i in
                    let c = Self.hue(i), size = 150 - CGFloat(i) * 27
                    ZStack {
                        Circle().stroke(DS.fill, lineWidth: 10)
                        Circle().trim(from: 0, to: on ? min(1, max(0.015, goals[i].1)) : 0).stroke(c, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90))
                            .animation(calm ? nil : .spring(duration: 1, bounce: 0.12).delay(Double(i) * 0.12), value: on)
                    }
                    .frame(width: size, height: size)
                }
            }
            .frame(width: 160, height: 160).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(done == goals.count ? L("Всё выполнено") : L("Готово \(done) из \(goals.count)")).font(.title3.weight(.bold)).tracking(-0.4).contentTransition(.numericText())
                Text(left).font(.footnote).foregroundStyle(DS.mut)
                VStack(alignment: .leading, spacing: 4) { ForEach(goals.indices, id: \.self) { i in HStack(spacing: 6) { Circle().fill(Self.hue(i)).frame(width: 7, height: 7); Text(goals[i].0.title).font(.caption).lineLimit(1).minimumScaleFactor(0.8) } } }
            }
            Spacer(minLength: 0)
        }
        .padding(16).card(28).onAppear { on = true }
    }
}

struct TemperPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var card: UIImage?
    var body: some View {
        let l = store.lore()
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L("Твой характер")).title(); Spacer()
                    if let card { ShareLink(item: Image(uiImage: card), preview: SharePreview(L("Какой я путешественник"), image: Image(uiImage: card))) { Image(systemName: "square.and.arrow.up").font(.subheadline.bold()).frame(width: 36, height: 36).track(.circle) } }
                }.headRow()
                if let t = Temper.make(l) {
                    TemperCard(t: t).clipShape(.rect(cornerRadius: 28, style: .continuous))
                        .task { let r = ImageRenderer(content: TemperCard(t: t).frame(width: 360)); r.scale = 3; card = r.uiImage }
                    VStack(spacing: 0) {
                        ForEach(Array(t.traits.enumerated()), id: \.element.id) { i, x in
                            if i > 0 { Divider() }
                            VStack(spacing: 6) {
                                HStack { Image(systemName: x.icon).font(.footnote).foregroundStyle(DS.mut).frame(width: 22); Text(x.title).font(.subheadline.weight(.medium)); Spacer(); Text(x.why).font(.caption).foregroundStyle(DS.mut).multilineTextAlignment(.trailing) }
                                Bar(part: x.part, color: i == 0 ? DS.accent : DS.grab)
                            }
                            .padding(.vertical, 10)
                        }
                    }
                    .padding(.horizontal, 13).card()
                    Text(L("Это не тест: только твои поездки и снимки.")).font(.caption).foregroundStyle(DS.mut)
                } else {
                    Blank(icons: [("mountain.2.fill", 0x187A3B), ("building.2.fill", 0x1669C0), ("beach.umbrella.fill", 0xE8501F)], hex: 0x8B2C6B, title: L("Горы, города или море?"), text: L("Характер станет виден, когда на карте будет три страны. Сейчас: \(l.been.count).")) { Button { ui.page = .photos } label: { Label(L("Собрать из фото"), systemImage: "photo.stack.fill") }.buttonStyle(Pill(look: .dark, wide: true)) }
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
    }
}
private struct TemperCard: View {
    var t: Temper
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) { Text(t.title).font(.title2.bold()).tracking(-0.4); Text(t.line).font(.subheadline).opacity(0.85) }
            Spacer(minLength: 0)
            Image(systemName: t.icon).font(.system(size: 40, weight: .light)).symbolRenderingMode(.hierarchical)
        }
        .foregroundStyle(.white).padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.night)
    }
}

// MARK: календарь

struct CalendarPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var year = 2026
    @State private var map: [String: String] = [:]
    @State private var day: String?
    var body: some View {
        let y = String(year), home = store.world.home?.code
        let mine = map.filter { $0.key.hasPrefix(y) }
        let count = Dictionary(grouping: mine.values.filter { $0 != home }) { $0 }.mapValues(\.count).sorted { ($0.value, $1.key) > ($1.value, $0.key) }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L("Календарь")).title(); Spacer()
                    HStack(spacing: 4) {
                        Button { withAnimation(DS.quick) { year -= 1; day = nil } } label: { Image(systemName: "chevron.left").frame(width: 34, height: 34) }.accessibilityLabel(L("Предыдущий год"))
                        Text(y).font(.subheadline.bold()).monospacedDigit().contentTransition(.numericText())
                        Button { withAnimation(DS.quick) { year += 1; day = nil } } label: { Image(systemName: "chevron.right").frame(width: 34, height: 34) }.accessibilityLabel(L("Следующий год"))
                    }
                    .font(.footnote.bold()).track(.capsule)
                }.headRow()
                if count.isEmpty { Blank(icons: [("calendar", 0xB4470B), ("airplane", 0x1669C0), ("photo.fill", 0x9A2C8F)], hex: 0xB4470B, title: L("В \(y) пока тихо"), text: L("За этот год поездок не записано.")) } else {
                    Text(L("\(Fmt.plural(count.reduce(0) { $0 + $1.value }, L("день"), L("дня"), L("дней"))) в пути")).font(.subheadline.bold())
                    Wrap(gap: 10, line: 6) { ForEach(count, id: \.key) { c, n in Button { ui.page = .country(c) } label: { HStack(spacing: 5) { RoundedRectangle(cornerRadius: 3).fill(Self.color(c)).frame(width: 11, height: 11); Text("\(Atlas.name(c)) \(n)").font(.footnote) } }.buttonStyle(Press()) } }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 2), spacing: 16) { ForEach(1...12, id: \.self) { m in Month(year: year, month: m, map: map, home: home, day: $day, today: store.today) } }
                if let day { picked(day) }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .onAppear { map = DayMap.make(store.journeys(), snaps: Library.shared.snaps); year = Int(store.today.prefix(4)) ?? 2026; if !map.keys.contains(where: { $0.hasPrefix(String(year)) }), let l = map.keys.max() { year = Int(l.prefix(4)) ?? year } }
    }
    @ViewBuilder private func picked(_ d: String) -> some View {
        let s = Library.shared.snaps.filter { $0.d == d && !$0.screen }
        VStack(alignment: .leading, spacing: 8) {
            Text([map[d].map { "\(Atlas.flag($0)) \(Atlas.name($0))" }, DocDate.text(d)].compactMap { $0 }.joined(separator: ", ")).font(.subheadline.bold())
            if s.isEmpty { Text(L("Снимков за этот день нет.")).font(.footnote).foregroundStyle(DS.mut) } else { Grid3(snaps: Array(s.prefix(16))) }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).card().transition(.opacity)
    }
    /// У страны всегда один цвет.
    static func color(_ c: String) -> Color {
        let p: [UInt32] = [0xE8703A, 0x2F86DE, 0x1F9D6B, 0x8B5BD6, 0xD0486F, 0xC79A1E, 0x2AA0A8, 0x7A8B2E, 0xB2552F, 0x5470C6]
        return Color(hex: p[c.unicodeScalars.reduce(3) { $0 * 7 + Int($1.value) } % p.count])
    }
    private struct Month: View {
        var year: Int, month: Int
        var map: [String: String]
        var home: String?
        @Binding var day: String?
        var today: String
        var body: some View {
            let utc = TimeZone(secondsFromGMT: 0)!, first = DayText.date(String(format: "%04d-%02d-01", year, month), tz: utc)
            let cal = DayText.calendar(utc), n = cal.range(of: .day, in: .month, for: first)?.count ?? 30, lead = (cal.component(.weekday, from: first) + 5) % 7
            VStack(alignment: .leading, spacing: 5) {
                Text(MonthText.title(String(format: "%04d-%02d", year, month)).components(separatedBy: " ").first ?? "").font(.footnote.weight(.semibold))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                    ForEach(0..<lead, id: \.self) { i in Color.clear.aspectRatio(1, contentMode: .fit).id("e\(i)") }
                    ForEach(1...n, id: \.self) { d in
                        let k = String(format: "%04d-%02d-%02d", year, month, d), c = map[k], away = c != nil && c != home
                        Button { withAnimation(DS.quick) { day = day == k ? nil : k } } label: {
                            Text("\(d)").font(.face(10.5, away ? .bold : .regular)).foregroundStyle(away ? .white : c != nil ? DS.ink : DS.mut)
                                .frame(maxWidth: .infinity, maxHeight: .infinity).aspectRatio(1, contentMode: .fit)
                                .background(away ? CalendarPage.color(c!) : c != nil ? DS.fill : .clear, in: .rect(cornerRadius: 5))
                                .overlay { if day == k { RoundedRectangle(cornerRadius: 5).strokeBorder(DS.ink, lineWidth: 1.5) } else if k == today { RoundedRectangle(cornerRadius: 5).strokeBorder(DS.ink, lineWidth: 1) } }
                        }
                        .buttonStyle(.plain).accessibilityLabel([DocDate.text(k), c.map(Atlas.name)].compactMap { $0 }.joined(separator: ", "))
                    }
                }
            }
        }
    }
}

// MARK: карта, которая загорается

struct LitPage: View {
    @Environment(Store.self) private var store
    @State private var cells = Set<Snaps.Cell>()
    @State private var points: [Coord] = []
    var body: some View {
        ZStack(alignment: .top) {
            LitMap(points: points).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 2) {
                Text(points.isEmpty ? L("Карта пока тёмная") : L("Открыто \(Fmt.whole(Double(cells.count))) км²")).font(.title3.bold()).contentTransition(.numericText()).padding(.trailing, 40)
                Text(points.isEmpty ? L("Она загорится там, где есть твои снимки и места.") : L("Светится там, где ты снимал и куда ездил")).font(.footnote).opacity(0.75)
                if !cells.isEmpty {
                    let next = [100, 1000, 5000, 10000, 50000, 100000].first { $0 > cells.count } ?? 100000
                    Bar(part: Double(cells.count) / Double(next), color: DS.sun).padding(.top, 6)
                    Text(L("До \(Fmt.whole(Double(next))) км² осталось \(Fmt.whole(Double(max(0, next - cells.count))))")).font(.caption).opacity(0.75)
                }
            }
            .foregroundStyle(.white).padding(14).frame(maxWidth: .infinity, alignment: .leading).environment(\.colorScheme, .dark).background(.ultraThinMaterial.opacity(0.9), in: .rect(cornerRadius: 20)).environment(\.colorScheme, .dark).padding(.horizontal, 14).padding(.top, 22)
        }
        .task {
            let s = Library.shared.snaps.compactMap { $0.air ? nil : $0.coord }
            let t = store.trips.filter { !$0.isSample && $0.start <= store.today }.flatMap { $0.places.map(\.coord) }
            let r = await Task.detached { () -> (Set<Snaps.Cell>, [Coord]) in
                let all = s + t
                // Для рисунка хватает одной точки на клетку.
                var seen = Set<Snaps.Cell>()
                return (Snaps.open(all), all.filter { seen.insert(Snaps.cell($0)).inserted })
            }.value
            withAnimation { cells = r.0 }; points = r.1
        }
    }
}

private struct LitMap: UIViewRepresentable {
    var points: [Coord]
    func makeCoordinator() -> C { C() }
    func makeUIView(context: Context) -> MKMapView {
        let m = MKMapView()
        m.overrideUserInterfaceStyle = .light
        m.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .default)
        m.pointOfInterestFilter = .excludingAll; m.showsCompass = false; m.isPitchEnabled = false; m.isRotateEnabled = false
        m.layoutMargins = .init(top: 0, left: 8, bottom: 30, right: 8)
        m.delegate = context.coordinator
        return m
    }
    func updateUIView(_ m: MKMapView, context: Context) {
        guard context.coordinator.count != points.count else { return }
        context.coordinator.count = points.count
        m.removeOverlays(m.overlays)
        m.addOverlay(Fog(points), level: .aboveLabels)
        // Сразу показываем место, где снято больше всего.
        let lons = points.map(\.lon)
        let near = (lons.max() ?? 0) - (lons.min() ?? 0) < 60 ? points : Dictionary(grouping: points) { "\(Int($0.lat / 4)),\(Int($0.lon / 6))" }.values.max { $0.count < $1.count } ?? points
        guard !near.isEmpty else { return }
        var r = MKMapRect.null
        for p in near { r = r.union(MKMapRect(origin: MKMapPoint(p.cl), size: MKMapSize(width: 1, height: 1))) }
        m.setVisibleMapRect(r.insetBy(dx: -max(60_000, r.width * 0.3), dy: -max(60_000, r.height * 0.3)), edgePadding: .init(top: 150, left: 20, bottom: 40, right: 20), animated: true)
    }
    final class C: NSObject, MKMapViewDelegate {
        var count = -1
        func mapView(_ m: MKMapView, rendererFor o: MKOverlay) -> MKOverlayRenderer { FogRenderer(overlay: o) }
    }
    final class Fog: NSObject, MKOverlay {
        let coordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)
        let boundingMapRect = MKMapRect.world
        /// Точки по квадратам карты, чтобы плитка не перебирала все.
        let grid: [Int: [MKMapPoint]]
        static let side = MKMapRect.world.width / 512
        init(_ p: [Coord]) { grid = Dictionary(grouping: p.map { MKMapPoint($0.cl) }) { Int($0.y / Fog.side) * 1000 + Int($0.x / Fog.side) } }
    }
    final class FogRenderer: MKOverlayRenderer {
        override func draw(_ rect: MKMapRect, zoomScale z: MKZoomScale, in g: CGContext) {
            guard let fog = overlay as? Fog else { return }
            g.setFillColor(UIColor(red: 0.02, green: 0.03, blue: 0.09, alpha: 0.8).cgColor)
            g.fill(self.rect(for: rect))
            // Радиус: километр на земле, но не меньше 9 точек на экране.
            let mid = MKMapPoint(x: rect.midX, y: rect.midY).coordinate.latitude
            let r = max(MKMapPointsPerMeterAtLatitude(mid) * 1100, Double(15 / z)), wide = rect.insetBy(dx: -r, dy: -r)
            var list: [MKMapPoint] = []
            let s = Fog.side
            let y0 = Int(wide.minY / s), y1 = Int(wide.maxY / s), x0 = Int(wide.minX / s), x1 = Int(wide.maxX / s)
            if (y1 - y0) * (x1 - x0) > 4000 { list = fog.grid.values.flatMap { $0 } } else { for y in y0...max(y0, y1) { for x in x0...max(x0, x1) { list += fog.grid[y * 1000 + x] ?? [] } } }
            list = list.filter { wide.contains($0) }
            guard !list.isEmpty, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return }
            let hole = CGGradient(colorsSpace: space, colors: [UIColor(white: 0, alpha: 1).cgColor, UIColor(white: 0, alpha: 0.85).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray, locations: [0, 0.55, 1])!
            let glow = CGGradient(colorsSpace: space, colors: [UIColor(red: 1, green: 0.8, blue: 0.35, alpha: 0.26).cgColor, UIColor(red: 1, green: 0.7, blue: 0.3, alpha: 0).cgColor] as CFArray, locations: [0, 1])!
            let d = CGFloat(r)
            g.setBlendMode(.destinationOut)
            for p in list { let c = point(for: p); g.drawRadialGradient(hole, startCenter: c, startRadius: 0, endCenter: c, endRadius: d, options: []) }
            g.setBlendMode(.normal)
            // Свечение по одному на пятно, иначе соседние снимки сливаются в сплошную краску.
            var seen = Set<Int>()
            let spots = list.filter { seen.insert(Int($0.y / (r * 0.8)) &* 1_000_003 &+ Int($0.x / (r * 0.8))).inserted }
            if spots.count < 1500 { for p in spots { let c = point(for: p); g.drawRadialGradient(glow, startCenter: c, startRadius: 0, endCenter: c, endRadius: d, options: []) } }
        }
    }
}

// MARK: сравнение карт

struct ComparePage: View {
    var link: String?
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var other: MapCard?
    @State private var scanning = false
    @State private var bad = false
    var body: some View {
        let m = store.world.all(store.trips, today: store.today)
        let me = MapCard(name: store.world.name, been: Set(m.filter { $0.value == .been }.keys), dream: Set(m.filter { $0.value == .dream || $0.value == .plan }.keys))
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Сравнить карты")).title()
                if let o = other { result(me, o) } else {
                    Text(L("Покажи код другу с Daleko. В нём только имя и список стран, без сервера и аккаунтов. Ничего не сохраняется.")).foregroundStyle(DS.mut)
                    if let q = Self.qr(me.link) { Image(uiImage: q).interpolation(.none).resizable().scaledToFit().padding(14).frame(maxWidth: 230).background(.white, in: .rect(cornerRadius: 20)).frame(maxWidth: .infinity).accessibilityLabel(L("Код твоей карты")) }
                    if DataScannerViewController.isSupported { Button { scanning = true } label: { Label(L("Сканировать код друга"), systemImage: "qrcode.viewfinder") }.buttonStyle(Pill(look: .dark, wide: true)) }
                    if let u = URL(string: me.link) { ShareLink(item: u) { Label(L("Отправить ссылкой"), systemImage: "square.and.arrow.up") }.buttonStyle(Pill(wide: true)) }
                    if bad { Text(L("Это не код карты Daleko.")).font(.footnote).foregroundStyle(DS.bad) }
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .onAppear { if let link { other = MapCard(link) } }
        .fullScreenCover(isPresented: $scanning) { CodeScanner { s in scanning = false; if let c = MapCard(s) { withAnimation(DS.move) { other = c }; bad = false } else { bad = true } }.ignoresSafeArea().overlay(alignment: .topTrailing) { Button { scanning = false } label: { Image(systemName: "xmark").font(.subheadline.bold()).foregroundStyle(.white).frame(width: 44, height: 44).background(.black.opacity(0.5), in: .circle) }.padding(16).accessibilityLabel(L("Закрыть")) } }
    }
    @ViewBuilder private func result(_ me: MapCard, _ o: MapCard) -> some View {
        let name = o.name.isEmpty ? L("Друг") : o.name
        var marks: [String: Mark] { var r: [String: Mark] = [:]; for c in me.been { r[c] = .been }; for c in o.been { r[c] = me.been.contains(c) ? .dream : .plan }; return r }
        MiniGlobe(marks: marks, focus: Coord(lat: 42, lon: 15)).frame(height: 240).clipShape(.rect(cornerRadius: 20))
        group(L("Были оба"), me.been.intersection(o.been), .dream)
        group(L("Только ты"), me.been.subtracting(o.been), .been)
        group(L("Только \(name)"), o.been.subtracting(me.been), .plan)
        let both = me.dream.intersection(o.dream)
        if !both.isEmpty { group(L("Хотите вместе"), both, nil) }
        Button(L("Сравнить с другим")) { withAnimation(DS.move) { other = nil } }.buttonStyle(Pill(wide: true))
    }
    private func group(_ t: String, _ c: Set<String>, _ m: Mark?) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) { if let m { Circle().fill(Color(cgColor: Globe.color(m))).frame(width: 9, height: 9) } else { Image(systemName: "sparkles").font(.caption) }; Text("\(t): \(c.count)").font(.subheadline.bold()) }
            if !c.isEmpty { Text(c.sorted { Atlas.name($0) < Atlas.name($1) }.map { "\(Atlas.flag($0)) \(Atlas.name($0))" }.joined(separator: "   ")).font(.footnote).foregroundStyle(DS.mut) }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).card()
    }
    static func qr(_ s: String, level: String = "M") -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8); f.correctionLevel = level
        guard let o = f.outputImage?.transformed(by: .init(scaleX: 8, y: 8)), let c = CIContext().createCGImage(o, from: o.extent) else { return nil }
        return UIImage(cgImage: c)
    }
}

struct CodeScanner: UIViewControllerRepresentable {
    /// Не останавливаться на первом коде: у длинного маршрута их несколько.
    var keep = false
    var done: (String) -> Void
    func makeCoordinator() -> C { C(done, keep) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let v = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
        v.delegate = context.coordinator
        try? v.startScanning()
        return v
    }
    func updateUIViewController(_ v: DataScannerViewController, context: Context) {}
    final class C: NSObject, DataScannerViewControllerDelegate {
        let done: (String) -> Void
        private let keep: Bool
        private var sent = false
        init(_ d: @escaping (String) -> Void, _ k: Bool) { done = d; keep = k }
        func dataScanner(_ s: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            if keep { tell(items); return }
            guard !sent, case .barcode(let b)? = items.first, let t = b.payloadStringValue else { return }
            sent = true; s.stopScanning(); done(t)
        }
        func dataScanner(_ s: DataScannerViewController, didUpdate items: [RecognizedItem], allItems: [RecognizedItem]) { if keep { tell(items) } }
        private func tell(_ l: [RecognizedItem]) { for x in l { if case .barcode(let b) = x, let t = b.payloadStringValue { done(t) } } }
    }
}
