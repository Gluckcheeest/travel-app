import MapKit
import SwiftUI

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(Vault.self) private var vault
    @Environment(WeatherStore.self) private var weather
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        @Bindable var ui = ui
        GeometryReader { g in
            let full = g.size.height - 64
            let heights: [Detent: CGFloat] = [.low: 210, .mid: g.size.height * (store.trip != nil && ui.tab == .now ? 0.63 : 0.56), .full: full]
            ZStack(alignment: .bottom) {
                MapLayer(bottom: heights[ui.detent == .full ? .mid : ui.detent] ?? 300)
                if ui.tab == .world, let trip = store.trip { GlobeScreen(trip: trip, bottom: heights[ui.detent == .full ? .mid : ui.detent] ?? 300).transition(.opacity) }
                LinearGradient(colors: [(ui.night ? Color(hex: 0x141C33) : .white).opacity(0.85), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: g.safeAreaInsets.top + 26).frame(maxHeight: .infinity, alignment: .top)
                    .ignoresSafeArea().allowsHitTesting(false)
                if store.trip != nil, ui.tab != .feed {
                    TopBar().environment(\.colorScheme, ui.night ? .dark : .light).frame(maxHeight: .infinity, alignment: .top)
                }
                Group {
                    if let trip = store.trip, ui.tab == .feed {
                        FeedView(trip: trip).transition(.opacity)
                        NavBar()
                    } else if let trip = store.trip {
                        BottomSheet(detent: $ui.detent, heights: heights) {
                            SheetHeader(trip: trip)
                        } content: {
                            switch ui.tab {
                            case .now: NowView(trip: trip)
                            case .plan:
                                switch ui.segment {
                                case .plan: PlanView(trip: trip)
                                case .diary: DiaryView(trip: trip)
                                case .money: MoneyView(trip: trip)
                                }
                            case .places: PlacesView(trip: trip)
                            case .feed: EmptyView()
                            case .world: WorldView()
                            }
                        }
                        .transition(.move(edge: .bottom))
                        NavBar()
                    } else {
                        BottomSheet(detent: $ui.detent, heights: heights) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("Куда едем?")).font(.largeTitle.bold()).tracking(-0.8)
                                Text(L("Найди город и выбери даты")).foregroundStyle(DS.mut)
                            }
                        } content: { NewTripForm(first: true) }
                    }
                    if let t = store.toast { ToastView(toast: t) }
                }
                .environment(\.colorScheme, .light)
            }
            .animation(calm ? nil : DS.move, value: store.toast)
        }
        .ignoresSafeArea(.keyboard)
        .preferredColorScheme(ui.night ? .dark : .light)
        .sheet(item: $ui.page) { p in
            Group {
                switch p {
                case .add: AddPlaceView()
                case .trips: TripsView()
                case .newTrip: NewTripPage()
                case .docs: DocsView()
                case .budget: BudgetSettings()
                case .expense(let id, let scan): ExpenseView(id: id, scan: scan)
                case .entry(let id): EntryView(id: id)
                case .tool(let t): ToolPage(tool: t)
                case .country(let c): CountryPage(code: c)
                case .countries: CountriesPage()
                case .incoming: IncomingPage()
                case .place(let id, let day, let stop): PlaceView(placeID: id, day: day, stopID: stop)
                default: MorePages(page: p)
                }
            }
            .presentationCornerRadius(36)
            .presentationDragIndicator(.visible)
            .presentationBackground(.white)
            .environment(\.colorScheme, .light)
            .preferredColorScheme(.light)
        }
        .task {
            while !Task.isCancelled {
                store.tick()
                if let t = store.trip { await weather.load(t, now: store.now); await Roads.shared.load(t, first: ui.day) }
                try? await Task.sleep(for: .seconds(15))
            }
        }
        .onOpenURL { u in
            let ok = u.startAccessingSecurityScopedResource()
            defer { if ok { u.stopAccessingSecurityScopedResource() } }
            if u.pathExtension == Backup.ext { if let c = BackupPage.local(u) { store.incomingBackup = c; ui.page = nil; Task { @MainActor in try? await Task.sleep(for: .milliseconds(500)); ui.page = .backup } } else { store.toast = Toast(text: L("Файл не открылся."), undo: false) }; return }
            if let d = try? Data(contentsOf: u), let t = try? JSONDecoder().decode(Trip.self, from: d) { store.incoming = t; ui.page = .incoming } else if u.isFileURL { store.toast = Toast(text: L("Файл поездки не открылся"), undo: false) }
        }
        .onChange(of: phase, initial: true) { if phase == .active, store.trip != nil, let s = Inbox.take() { received(s) } }
        .onChange(of: phase, initial: true) { if phase == .active { Task { @MainActor in try? await Task.sleep(for: .seconds(6)); await AutoCopy.run(store) } } }
        .onAppear { Roads.shared.connect(); resetDay() }
        .onChange(of: store.trip?.id) { resetDay() }

        .onChange(of: store.trip?.days.count) { if let t = store.trip { ui.day = min(ui.day, t.days.count - 1) } }
        .onChange(of: ui.page) { if ui.page != .docs { vault.lock() } }
        .sensoryFeedback(.selection, trigger: ui.tab)
    }

    /// Ролики идут в ленту, всё остальное в импорт мест.
    private func received(_ s: String) {
        guard let t = store.trip else { return }
        let links = ClipLink.links(in: s).filter { ClipLink.parse($0) != nil }
        guard !links.isEmpty else { store.inbox = s; ui.page = .tool(.importer); return }
        ui.page = nil; ui.tab = .feed
        Task { @MainActor in _ = await store.addClips(links, trip: t) }
    }

    private func resetDay() {
        guard let t = store.trip else {
            ui.detent = .mid
            ui.camera = .camera(MapCamera(centerCoordinate: .init(latitude: 38, longitude: 18), distance: 24_000_000))
            return
        }
        if case .during(let d) = t.phase(at: store.now) { ui.day = d } else { ui.day = 0 }
        ui.preview = nil
        let places = t.items(ui.day).map(\.place)
        if places.isEmpty, t.places.isEmpty { ui.show(t.center, meters: 9000) } else { ui.fit(places.isEmpty ? t.places : places) }
    }
}

struct BottomSheet<Header: View, Content: View>: View {
    @Binding var detent: Detent
    var heights: [Detent: CGFloat]
    @ViewBuilder var header: Header
    @ViewBuilder var content: Content
    @State private var pull: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var calm

    private var height: CGFloat {
        let h = (heights[detent] ?? 300) - pull
        let top = heights[.full] ?? 700
        return h > top ? top + (h - top) * 0.12 : max(150, h)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Capsule().fill(Color(hex: 0xCFD2D7)).frame(width: 44, height: 5).frame(maxWidth: .infinity).padding(.vertical, 10)
                header.padding(.horizontal, 18).padding(.bottom, 12)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .global)
                .onChanged { pull = $0.translation.height }
                .onEnded { v in
                    let want = (heights[detent] ?? 300) - v.predictedEndTranslation.height
                    let near = heights.min { abs($0.value - want) < abs($1.value - want) }?.key ?? .mid
                    withAnimation(calm ? nil : DS.move) { detent = near; pull = 0 }
                })
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: L("Развернуть панель")) { detent = .full }
            .accessibilityAction(named: L("Свернуть панель")) { detent = .low }
            ScrollView { content.padding(.horizontal, 18).padding(.bottom, 130) }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
        }
        .frame(height: height, alignment: .top)
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous)
                .fill(.white).ignoresSafeArea(edges: .bottom)
                .shadow(color: Color(hex: 0x102030).opacity(0.13), radius: 22, y: -8)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: detent)
    }
}

struct SheetHeader: View {
    var trip: Trip
    @Environment(WeatherStore.self) private var weather
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            switch ui.tab {
            case .now:
                HStack(spacing: 6) {
                    Text(nowTitle).title().contentTransition(.numericText())
                    Spacer(minLength: 4)
                    if case .during(let d) = trip.phase(at: store.now), let s = weather.sky(trip, day: d) {
                        SkyIcon(sky: s).font(.title3)
                        Text(Sky.deg(s.high)).font(.title3.bold()).monospacedDigit().accessibilityLabel(L("днём \(Sky.deg(s.high))"))
                    }
                }
                Text(trip.isSample ? (isLive ? L("Поездка-пример. Подвинь солнце по шкале") : L("Поездка-пример")) : trip.country.isEmpty ? trip.title : "\(trip.title), \(trip.country)")
                    .font(.subheadline).foregroundStyle(DS.mut)
            case .plan: SegmentBar()
            case .places:
                switch ui.shown {
                case .trip: Text(trip.places.isEmpty ? L("Места") : Fmt.plural(trip.places.count, L("место"), L("места"), L("мест"))).title()
                case .shelf:
                    let n = store.world.shelf.spots.count
                    Text(n == 0 ? L("Коллекция") : L("\(Fmt.plural(n, L("место"), L("места"), L("мест"))) в коллекции")).title().contentTransition(.numericText())
                case .near: Text(L("Что рядом")).title()
                }
            case .feed: EmptyView()
            case .world: WorldHeader()
            }
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var isLive: Bool { if case .during = trip.phase(at: store.now) { true } else { false } }

    private var nowTitle: String { trip.undated ? L("Даты пока не выбраны") : phaseTitle }
    private var phaseTitle: String {
        switch trip.phase(at: store.now) {
        case .before(let d): d == 1 ? L("Завтра в путь") : L("До поездки \(Fmt.plural(d, L("день"), L("дня"), L("дней")))")
        case .during(let d): L("\(RuDate.weekday(trip.date(ofDay: d), trip.timeZone)), день \(d + 1) из \(trip.days.count)")
        case .after: L("Поездка завершена")
        }
    }
}

struct SegmentBar: View {
    @Environment(UIState.self) private var ui
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Segment.allCases) { s in
                Button { withAnimation(DS.quick) { ui.segment = s } } label: {
                    Text(Lang.word(s.rawValue)).font(.callout.weight(.semibold)).foregroundStyle(ui.segment == s ? DS.ink : DS.mut)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background { if ui.segment == s { Capsule().fill(.white).shadow(color: .black.opacity(0.1), radius: 4, y: 2).matchedGeometryEffect(id: "s", in: ns) } }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(ui.segment == s ? .isSelected : [])
            }
        }
        .padding(4).background(Color(hex: 0xECEEF1), in: .capsule)
        .sensoryFeedback(.selection, trigger: ui.segment)
    }
}

enum RuDate {
    private static func f(_ d: Date, _ tz: TimeZone, _ format: String) -> String {
        let x = DateFormatter()
        x.locale = Lang.locale; x.timeZone = tz; x.dateFormat = format
        return x.string(from: d)
    }
    static func weekday(_ d: Date, _ tz: TimeZone) -> String { let s = f(d, tz, "EEEE"); return s.prefix(1).uppercased() + s.dropFirst() }
    /// У поездки без дат вместо числа номер дня.
    private static func number(_ d: Date, _ tz: TimeZone) -> String? {
        let s = DayText.text(d, tz: tz)
        return s.hasPrefix("2099") ? L("День \(DayText.days(from: Trip.someday, to: s) + 1)") : nil
    }
    static func short(_ d: Date, _ tz: TimeZone) -> String { if let n = number(d, tz) { return n }; let s = f(d, tz, "EE d"); return s.prefix(1).uppercased() + s.dropFirst() }
    static func long(_ d: Date, _ tz: TimeZone) -> String { number(d, tz) ?? f(d, tz, "d MMMM") }
    static func range(_ t: Trip) -> String {
        if t.undated { return L("\(Fmt.plural(t.days.count, L("день"), L("дня"), L("дней"))), без дат") }
        let a = t.date(ofDay: 0), b = t.date(ofDay: t.days.count - 1)
        if t.days.count == 1 { return long(a, t.timeZone) }
        let same = f(a, t.timeZone, "MMyyyy") == f(b, t.timeZone, "MMyyyy")
        return (same ? f(a, t.timeZone, "d") : long(a, t.timeZone)) + (same ? "–" : " – ") + long(b, t.timeZone)
    }
}

struct TopBar: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui

    var body: some View {
        if let t = store.trip {
            HStack {
                Button { ui.page = .trips } label: {
                    HStack(spacing: 10) {
                        Group {
                            if let c = t.cover { StoredImage(file: c, size: 160).frame(width: 38, height: 38).clipShape(.circle) } else {
                                Image(systemName: "suitcase.rolling.fill").font(.callout.weight(.semibold)).foregroundStyle(.white).frame(width: 38, height: 38).background(DS.day(ui.day), in: .circle)
                            }
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(t.title).font(.callout.bold()).foregroundStyle(ui.night ? .white : DS.ink)
                            Text(RuDate.range(t)).font(.caption).foregroundStyle(ui.night ? Color(hex: 0xD5DBEA) : Color(hex: 0x50555E))
                        }
                        .lineLimit(1)
                    }
                    .padding(5).padding(.trailing, 12).contentShape(.capsule)
                }
                .buttonStyle(.plain).glass(.capsule)
                .accessibilityHint(L("Все поездки и даты"))
                Spacer()
                Button { ui.page = .docs } label: {
                    Image(systemName: "lock.doc.fill").font(.body.weight(.semibold)).foregroundStyle(ui.night ? .white : DS.ink)
                        .frame(width: 48, height: 48).contentShape(.circle)
                }
                .buttonStyle(.plain).glass(.circle)
                .accessibilityLabel(L("Документы"))
                Button {
                    ui.focus = nil
                    if ui.tab == .world { withAnimation(.easeInOut(duration: 0.8)) { ui.globe = .init(lat: 25, lon: t.center.lon, zoom: 1) }; return }
                    if ui.tab == .places, ui.shown != .trip { ui.fit(ui.shown == .near ? ui.near : store.world.shelf.spots.map(\.place)); return }
                    let day = (ui.whole && ui.tab == .plan ? t.days.indices.flatMap { t.items($0) } : t.items(ui.day)).map(\.place)
                    ui.fit(ui.tab == .places || day.isEmpty ? t.places : day)
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.body.weight(.semibold)).foregroundStyle(ui.night ? .white : DS.ink)
                        .frame(width: 48, height: 48).contentShape(.circle)
                }
                .buttonStyle(.plain).glass(.circle)
                .accessibilityLabel(ui.tab == .world ? L("Показать весь мир") : L("Показать все места на карте"))
            }
            .padding(.horizontal, 14).padding(.top, 6)
        }
    }
}

struct NavBar: View {
    @Environment(UIState.self) private var ui
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(Tab.allCases) { t in
                    Button {
                        withAnimation(DS.quick) { ui.tab = t; if ui.detent == .low { ui.detent = .mid } }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: t.icon).font(.system(size: 21, weight: .semibold))
                            Text(t.title).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity).frame(height: 56)
                        .foregroundStyle(ui.tab == .feed ? .white.opacity(ui.tab == t ? 1 : 0.7) : ui.tab == t ? DS.blue : Color(hex: 0x50555E))
                        .background { if ui.tab == t { Capsule().fill(ui.tab == .feed ? Color.white.opacity(0.18) : DS.blue.opacity(0.1)).matchedGeometryEffect(id: "t", in: ns) } }
                        .contentShape(.rect)
                    }
                    .buttonStyle(Press())
                    .accessibilityAddTraits(ui.tab == t ? .isSelected : [])
                }
            }
            .padding(5).glass(.capsule)
            Menu {
                Button { ui.page = .entry(nil) } label: { Label(L("Запись в дневник"), systemImage: "book.fill") }
                Button { ui.page = .expense(nil, scan: true) } label: { Label(L("Трата по чеку"), systemImage: "doc.text.viewfinder") }
                Button { ui.page = .expense(nil, scan: false) } label: { Label(L("Трата"), systemImage: "creditcard.fill") }
                Button { ui.tab = .feed } label: { Label(L("Видео"), systemImage: "play.rectangle.fill") }
                Button { ui.page = .add } label: { Label(L("Место"), systemImage: "mappin.and.ellipse") }
            } label: {
                Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 60, height: 60).background(ui.tab == .feed ? Color.white.opacity(0.2) : DS.ink, in: .circle)
            }
            .buttonStyle(Press()).accessibilityLabel(L("Добавить"))
        }
        .environment(\.colorScheme, ui.tab == .feed ? .dark : .light)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 14).padding(.bottom, 4)
    }
}

struct ToastView: View {
    var toast: Toast
    @Environment(Store.self) private var store
    var body: some View {
        HStack(spacing: 12) {
            Text(toast.text).font(.subheadline).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading)
            if toast.undo {
                Button(L("Отменить")) { store.undo() }.font(.subheadline.bold()).foregroundStyle(Color(hex: 0x8CC4FF)).frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 6).frame(minHeight: 56)
        .background(Color(hex: 0x202329), in: .rect(cornerRadius: 24))
        .padding(.horizontal, 16).padding(.bottom, 84)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .id(toast.id)
        .task(id: toast.id) {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled, store.toast?.id == toast.id { store.toast = nil }
        }
    }
}
