import MapKit
import SwiftUI

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(Vault.self) private var vault
    @Environment(WeatherStore.self) private var weather
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var calm
    private let prefs = Prefs.shared

    /// Место под экран без полей системы.
    private struct Room: Equatable { var high: CGFloat; var top: CGFloat; var low: CGFloat }
    @State private var room: Room = {
        let i = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.windows.first?.safeAreaInsets ?? UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)
        return Room(high: UIScreen.main.bounds.height - i.top - i.bottom, top: i.top, low: i.bottom)
    }()

    var body: some View {
        watching.sensoryFeedback(.selection, trigger: ui.tab)
    }
    /// Длинную цепочку событий компилятор одним выражением не берёт, поэтому она в трёх частях.
    private var sheets: some View {
        @Bindable var ui = ui
        // Всё читаем прямо здесь. Внутри GeometryReader система теряла обновления: панель «Добавить» вставала в угол, а шапка помнила старое число дней.
        return screen(adding: ui.plus, toast: store.toast)
        .ignoresSafeArea(.keyboard)
        .preferredColorScheme(ui.night ? .dark : .light)
        .sheet(isPresented: Binding(get: { ui.page != nil }, set: { if !$0 { ui.page = nil } })) { SheetPages() }
        .background { Color.clear.sheet(item: $ui.look) { LookPage(place: $0, day: ui.day).fitted("look").sheetLook() } }
        .task {
            while !Task.isCancelled {
                store.tick()
                if let t = store.trip { await weather.load(t, now: store.now); await Roads.shared.load(t, first: ui.day) }
                try? await Task.sleep(for: .seconds(15))
            }
        }
        .onOpenURL(perform: open)
    }
    private var waking: some View {
        sheets
        .onChange(of: phase, initial: true) { if phase == .active { prefs.look() } }
        .onChange(of: phase, initial: true) { if phase == .active, store.trip != nil, let s = Inbox.take() { received(s) } }
        .onChange(of: phase, initial: true) { if phase == .active { Task { @MainActor in try? await Task.sleep(for: .seconds(6)); await AutoCopy.run(store) } } }
        .onChange(of: store.trip?.id, initial: true) { PageFit.shared.trip = store.trip.map { String($0.id.uuidString.prefix(8)) } ?? "" }
        .onChange(of: ui.page == nil) { if ui.page == nil { PageFit.shared.closed() } }
    }
    private var watching: some View {
        waking
        .onAppear {
            Directions.store = store; Whereabouts.shared.refresh(); Roads.shared.connect(); resetDay(); prefs.look()
            if store.trips.isEmpty, store.world == World(), !UserDefaults.standard.bool(forKey: "welcomed"), UserDefaults.standard.string(forKey: "shot") == nil { ui.page = .welcome }
        }
        .onChange(of: phase, initial: true) { if phase == .active { Whereabouts.shared.refresh(); border() } }
        .onChange(of: store.world.crossings) { border() }
        // Большую базу городов читаем заранее, вдали от главного потока.
        .task { try? await Task.sleep(for: .seconds(1)); _ = await Task.detached(priority: .utility) { Cities.shared.top(1) }.value }
        .task { if !Library.shared.demo { await Library.shared.open(home: store.world.home?.coord) } }
        .onChange(of: store.trip?.id) { resetDay() }
        // Вид карты сменили: камера сразу показывает разницу.
        .onChange(of: prefs.map) { if let t = store.trip { let l = t.items(ui.day).map(\.place); if l.isEmpty, t.places.isEmpty { ui.show(t.center, meters: 9000) } else { ui.fit(l.isEmpty ? t.places : l) } } }

        .onChange(of: store.trip?.days.count) { if let t = store.trip { ui.day = min(ui.day, t.days.count - 1) } }
        .onChange(of: ui.page) { if ui.page != .docs { vault.lock() } }
    }

    private func open(_ u: URL) {
        // Нажатие на виджет или полосу на экране блокировки.
        if u.scheme == "daleko", u.host() == "open" {
            switch u.lastPathComponent {
            case "passport": ui.page = .passport; return
            case "limits": ui.page = .limits; return
            case "trips": ui.page = store.trips.isEmpty ? .newTrip : .trips; return
            default: break
            }
            guard store.trip != nil else { ui.page = nil; return }
            switch u.lastPathComponent {
            case "expense": ui.page = .expense(nil, scan: false)
            case "receipt": ui.page = .expense(nil, scan: true)
            case "plan": ui.page = nil; ui.tab = .plan; ui.segment = .plan; if case .during(let d)? = store.trip?.phase(at: store.now) { ui.day = d }
            default: ui.page = nil; ui.tab = .now
            }
            return
        }
        if u.scheme == "daleko", u.host() == "list" { ui.page = .parcel(u.absoluteString); return }
        if u.scheme == "daleko" { ui.page = .compare(u.absoluteString); return }
        let ok = u.startAccessingSecurityScopedResource()
        defer { if ok { u.stopAccessingSecurityScopedResource() } }
        if u.pathExtension == Backup.ext { if let c = BackupPage.local(u) { store.incomingBackup = c; ui.page = nil; Task { @MainActor in try? await Task.sleep(for: .milliseconds(500)); ui.page = .backup } } else { store.toast = Toast(text: L("Файл не открылся."), undo: false) }; return }
        if let d = try? Data(contentsOf: u), d.count < 100_000, case let s = String(decoding: d, as: UTF8.self), Parcel(text: s) != nil { ui.page = .parcel(s); return }
        if let d = try? Data(contentsOf: u), let t = try? JSONDecoder().decode(Trip.self, from: d) { store.incoming = t; ui.page = .incoming } else if u.isFileURL { store.toast = Toast(text: L("Файл поездки не открылся"), undo: false) }
    }

    private func screen(adding: Bool, toast: Toast?) -> some View {
        // Если что-то внутри выше экрана, лишнее уходит вниз, а не сдвигает шапку под часы.
        stage.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .overlay { GeometryReader { g in Text("t\(Int(g.safeAreaInsets.top)) b\(Int(g.safeAreaInsets.bottom)) h\(Int(g.size.height)) y\(Int(g.frame(in: .global).minY)) r\(Int(room.high))").font(.system(size: 16, weight: .bold)).foregroundStyle(.red).offset(x: 130, y: 0) }.allowsHitTesting(false) }
            .overlay { PlusPanel(open: adding).environment(\.colorScheme, prefs.dark ? .dark : .light) }
            .overlay(alignment: .bottom) { if let toast { ToastView(toast: toast).environment(\.colorScheme, prefs.dark ? .dark : .light) } }
            .animation(calm ? nil : DS.move, value: toast)
            .toggleStyle(Switch())
    }
    /// Карта и всё, что на ней лежит.
    private var stage: some View {
        @Bindable var ui = ui
        let full = room.high - 56
        let heights: [Detent: CGFloat] = [.low: 186, .mid: room.high * (store.trip != nil && ui.tab == .now ? 0.63 : 0.56), .full: full]
        return ZStack(alignment: .bottom) {
            Color.clear.onGeometryChange(for: Room.self) { Room(high: $0.size.height, top: $0.safeAreaInsets.top, low: $0.safeAreaInsets.bottom) } action: { if $0.high > 200 { room = $0 } }
            // Google отдаёт список только странице в открытом окне: она работает под картой.
            if let r = Importing.shared.reader { Color.clear.overlay { GoogleWeb(reader: r).frame(width: 390, height: 640) }.allowsHitTesting(false).accessibilityHidden(true) }
            MapLayer(bottom: ui.detent == .low ? 200 : room.high * 0.6)
            if ui.tab == .world { GlobeScreen(trip: store.trip, bottom: heights[ui.detent == .full ? .mid : ui.detent] ?? 300).transition(.opacity) }
            LinearGradient(colors: [(ui.night ? Color(hex: 0x101012) : .white).opacity(0.75), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: room.top + 26).frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea().allowsHitTesting(false)
            if store.trip != nil, ui.tab != .feed {
                TopBar().environment(\.colorScheme, ui.night ? .dark : .light).frame(maxHeight: .infinity, alignment: .top)
            }
            Group {
                if let trip = store.trip, ui.tab == .feed {
                    FeedView(trip: trip).transition(.opacity)
                    NavBar(low: room.low > 0)
                } else if let trip = store.trip {
                    BottomSheet(detent: $ui.detent, heights: heights, low: room.low, fade: true) {
                        SheetHeader(trip: trip)
                    } pinned: {
                        if ui.tab == .plan, ui.segment == .plan { DayBar(trip: trip).font(.subheadline).foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.bottom, 10) }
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
                    NavBar(low: room.low > 0)
                } else {
                    BottomSheet(detent: $ui.detent, heights: heights, low: room.low) {
                        if ui.tab == .world { WorldHeader() } else { HStack(spacing: 12) {
                            Plate(icon: "airplane.departure", hex: 0x0E8A66, size: 44)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(L("Куда едем?")).font(.title2.bold()).tracking(-0.5)
                                Text(L("Найди город и выбери даты")).font(.footnote).foregroundStyle(DS.mut)
                            }
                        } }
                    } content: {
                        if ui.tab == .world {
                            Button { withAnimation(DS.move) { ui.tab = .now } } label: { Label(L("Новая поездка"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true)).padding(.bottom, 12)
                            WorldView()
                        } else {
                            VStack(alignment: .leading, spacing: 12) {
                                NewTripForm()
                                Button { withAnimation(DS.move) { ui.tab = .world } } label: { Label(L("Мой мир"), systemImage: "globe.europe.africa.fill") }.buttonStyle(Pill(wide: true))
                            }
                        }
                    }
                }
                ImportPill().frame(maxHeight: .infinity, alignment: .top)
            }
            .environment(\.colorScheme, prefs.dark ? .dark : .light)
        }
    }

    /// Телефон в новой стране: страница со штампом открывается сама, но один раз и не поверх дела.
    private func border() {
        guard let x = store.world.crossings.last, x.state == .asked, x.to >= store.today, ui.page == nil, !ui.plus, UserDefaults.standard.string(forKey: "bordered") != x.id.uuidString else { return }
        UserDefaults.standard.set(x.id.uuidString, forKey: "bordered")
        ui.page = .borders
    }

    /// Всё, чем поделились с приложением, идёт в один импорт: ролик, статья, список или заметка.
    private func received(_ s: String) {
        store.inbox = nil
        Importing.shared.start(text: s, near: ui.spot(store))
        ui.page = .tool(.importer)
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

/// Все экраны поверх карты в одном листе: смена экрана не закрывает лист, поэтому нажатия не теряются.
private struct SheetPages: View {
    @Environment(UIState.self) private var ui
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        // Пока лист уезжает, экран остаётся прежним, а не пустеет.
        if let p = ui.page ?? ui.last {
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
            .id(p.id).transition(.opacity).environment(\.leave, { if ui.trail.isEmpty { ui.page = nil } else { ui.back() } }).fitted(p.name, key: p.id)
            .sheetLook(p.lesson, close: p.closes, back: ui.trail.isEmpty ? nil : { ui.back() })
            .animation(calm ? nil : .easeOut(duration: 0.2), value: p.id)
        }
    }
}

struct BottomSheet<Header: View, Pinned: View, Content: View>: View {
    @Binding var detent: Detent
    var heights: [Detent: CGFloat]
    /// Место полоски «домой».
    var low: CGFloat = 0
    /// Снизу лежат кнопки: список под ними тает.
    var fade = false
    @ViewBuilder var header: Header
    /// Под шапкой, но не ездит со списком и не тянет панель.
    @ViewBuilder var pinned: Pinned
    @ViewBuilder var content: Content
    @State private var pull: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(UIState.self) private var ui
    @Environment(Store.self) private var store

    /// Поле вокруг панели: одинаковое слева, справа и снизу.
    private let edge: CGFloat = 6
    private var shape: UnevenRoundedRectangle { let r = Floor.round - edge; return UnevenRoundedRectangle(topLeadingRadius: 36, bottomLeadingRadius: r, bottomTrailingRadius: r, topTrailingRadius: 36, style: .continuous) }
    private var height: CGFloat {
        let h = (heights[detent] ?? 300) - pull
        let top = heights[.full] ?? 700
        return h > top ? top + (h - top) * 0.12 : max(150, h)
    }

    private func settle(by d: CGFloat) {
        let want = (heights[detent] ?? 300) - d, near = heights.min { abs($0.value - want) < abs($1.value - want) }?.key ?? .mid
        withAnimation(calm ? nil : DS.move) { detent = near; pull = 0 }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Capsule().fill(DS.grab).frame(width: 36, height: 4).frame(maxWidth: .infinity).padding(.top, 7).padding(.bottom, 8)
                header.padding(.horizontal, 16).padding(.bottom, 10)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .global)
                .onChanged { pull = $0.translation.height }
                .onEnded { settle(by: $0.predictedEndTranslation.height) })
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: L("Развернуть панель")) { detent = .full }
            .accessibilityAction(named: L("Свернуть панель")) { detent = .low }
            pinned
            ScrollViewReader { r in
                ScrollView { content.font(.subheadline).controlSize(.small).foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.bottom, 98).background { PullDown { pull = $0 } ended: { settle(by: pull + $0 * 0.22) } }.id("start") }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    // Другой раздел, день или поездка начинаются сверху, а не там, где остановился прошлый список.
                    .onChange(of: "\(ui.tab)|\(ui.segment)|\(ui.whole)|\(ui.day)|\(ui.landing)|\(store.trip?.id.uuidString ?? "")") {
                        r.scrollTo("start", anchor: .top)
                        Task { @MainActor in try? await Task.sleep(for: .milliseconds(80)); r.scrollTo("start", anchor: .top) }
                    }
            }
        }
        .frame(height: height + low - edge, alignment: .top)
        .frame(maxWidth: .infinity)
        // Под кнопками список тает: сквозь стекло не видно текста и фото.
        .overlay(alignment: .bottom) {
            if fade {
                LinearGradient(stops: [.init(color: DS.page.opacity(0), location: 0), .init(color: DS.page.opacity(0.85), location: 0.4), .init(color: DS.page.opacity(0.97), location: 0.7)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 112).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .clipShape(shape)
        .background { PanelBack(shape: shape) }
        .padding(.horizontal, edge).padding(.bottom, edge - low)
        .sensoryFeedback(.impact(weight: .light), trigger: detent)
    }
}

extension BottomSheet where Pinned == EmptyView {
    init(detent: Binding<Detent>, heights: [Detent: CGFloat], low: CGFloat = 0, fade: Bool = false, @ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content) {
        self.init(detent: detent, heights: heights, low: low, fade: fade, header: header, pinned: { EmptyView() }, content: content)
    }
}

/// Панель над картой: ровная и непрозрачная, поэтому карта не окрашивает списки.
private struct PanelBack: View {
    var shape: UnevenRoundedRectangle
    var body: some View { shape.fill(DS.page).overlay { shape.strokeBorder(DS.line, lineWidth: 0.7) }.shadow(color: .black.opacity(0.14), radius: 22, y: -4) }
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
                        SkyIcon(sky: s).font(.body)
                        Text(Sky.deg(s.high)).font(.headline).monospacedDigit().accessibilityLabel(L("днём \(Sky.deg(s.high))"))
                    }
                }.headRow()
                Text(trip.isSample ? (isLive ? L("Поездка-пример. Подвинь солнце по шкале") : L("Поездка-пример")) : trip.country.isEmpty || trip.country == trip.title ? trip.title : "\(trip.title), \(trip.country)")
                    .font(.footnote).foregroundStyle(DS.mut)
            case .plan:
                SegmentBar()
            case .places:
                switch ui.shown {
                case .trip: Text(trip.places.isEmpty ? L("Места") : Fmt.plural(trip.places.count, L("место"), L("места"), L("мест"))).title()
                case .shelf:
                    let n = store.world.shelf.spots.count
                    Text(n == 0 ? L("Пока ни одного места") : L("\(Fmt.plural(n, L("место"), L("места"), L("мест"))) в коллекции")).title().contentTransition(.numericText())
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
    var body: some View {
        @Bindable var ui = ui
        Segments(Segment.allCases.map { ($0, Lang.word($0.rawValue)) }, $ui.segment)
    }
}

struct TopBar: View {
    @State private var mine = false
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui

    var body: some View {
        if let t = store.trip {
            HStack(alignment: .top) {
                Button { ui.page = .trips } label: {
                    HStack(spacing: 8) {
                        Group {
                            if let c = t.cover { StoredImage(file: c, size: 120).frame(width: 30, height: 30).clipShape(.circle) } else {
                                // Вместо значка: снимок самого заметного места поездки.
                                if let p = t.places.first(where: { $0.kind == .sight }) ?? t.places.first { PlacePicture(place: p).frame(width: 30, height: 30).clipShape(.circle) } else { Image(systemName: "suitcase.rolling.fill").font(.footnote.weight(.semibold)).foregroundStyle(DS.onSolid).frame(width: 30, height: 30).background(DS.solid, in: .circle) }
                            }
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(t.title).font(.subheadline.weight(.semibold)).foregroundStyle(ui.night ? .white : DS.ink)
                            Text(RuDate.range(t)).font(.caption).foregroundStyle(ui.night ? Color(hex: 0xC3CBDB) : DS.mut)
                        }
                        .lineLimit(1)
                    }
                    .padding(5).padding(.trailing, 12).contentShape(.capsule)
                }
                .buttonStyle(.plain).glass(.capsule)
                .accessibilityHint(L("Все поездки и даты"))
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                HStack(spacing: 8) {
                Button { ui.page = .docs } label: {
                    Image(systemName: "lock.doc.fill").font(.subheadline.weight(.semibold)).foregroundStyle(ui.night ? .white : DS.ink)
                        .frame(width: 40, height: 40).contentShape(.circle)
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
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.subheadline.weight(.semibold)).foregroundStyle(ui.night ? .white : DS.ink)
                        .frame(width: 40, height: 40).contentShape(.circle)
                }
                .buttonStyle(.plain).glass(.circle)
                .accessibilityLabel(ui.tab == .world ? L("Показать весь мир") : L("Показать все места на карте"))
                }
                if ui.tab != .world {
                    LocateButton(on: mine) { c in
                        mine.toggle()
                        if ui.detent == .full { withAnimation(DS.move) { ui.detent = .mid } }
                        if mine { ui.focus = nil; ui.show(c) } else { ui.fit(t.items(ui.day).isEmpty ? t.places : t.items(ui.day).map(\.place)) }
                    }
                    .foregroundStyle(ui.night ? .white : DS.ink)
                }
                }
                .onChange(of: "\(ui.day)\(ui.tab)\(ui.whole)") { mine = false }
            }
            .padding(.horizontal, 14).padding(.top, 6).environment(\.onMap, true)
        }
    }
}

struct NavBar: View {
    /// Есть полоска «домой»: панель опускается ближе к краю.
    var low = true
    @Environment(UIState.self) private var ui
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(Tab.allCases) { t in
                    Button {
                        withAnimation(DS.quick) { ui.plus = false; ui.tab = t; if ui.detent == .low { ui.detent = .mid } }
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: t.icon).font(.system(size: 17, weight: .semibold)).symbolEffect(.bounce, value: ui.tab == t)
                            Text(t.title).font(.face(10, .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .foregroundStyle(ui.tab == .feed ? .white.opacity(ui.tab == t ? 1 : 0.7) : ui.tab == t ? DS.accent : DS.mut)
                        .background { if ui.tab == t { Capsule().fill(ui.tab == .feed ? Color.white.opacity(0.18) : DS.ink.opacity(0.06)).matchedGeometryEffect(id: "t", in: ns) } }
                        .contentShape(.rect)
                    }
                    .buttonStyle(Press())
                    .accessibilityAddTraits(ui.tab == t ? .isSelected : [])
                }
            }
            .padding(4).glass(.capsule)
            Button { withAnimation(.spring(duration: 0.38, bounce: 0.22)) { ui.plus.toggle() } } label: {
                Image(systemName: "plus").font(.title3.weight(.semibold)).foregroundStyle(ui.tab == .feed ? .white : DS.onSolid).rotationEffect(.degrees(ui.plus ? 45 : 0))
                    .frame(width: 54, height: 54).background(ui.tab == .feed ? Color.white.opacity(0.2) : DS.solid, in: .circle)
            }
            .buttonStyle(Press()).accessibilityLabel(L("Добавить"))
        }
        .environment(\.colorScheme, ui.tab == .feed || Prefs.shared.dark ? .dark : .light)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 17).padding(.bottom, low ? -17 : 15).environment(\.onMap, true)
    }
}

/// Что добавить: стеклянная панель вырастает из плюса.
struct PlusPanel: View {
    var open: Bool
    @Environment(UIState.self) private var ui
    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear.allowsHitTesting(false)
            if open { panel }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
    @ViewBuilder private var panel: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.22).ignoresSafeArea().onTapGesture(perform: close).accessibilityHidden(true).transition(.opacity)
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                    tile(0, "mappin.and.ellipse", 0x1669C0, L("Место"), L("Найти и поставить в план")) { ui.page = .add }
                    tile(1, "square.and.arrow.down.fill", 0x4338B8, L("Импорт"), L("Ссылка, заметка, скриншот")) { ui.page = .tool(.importer) }
                    tile(2, "creditcard.fill", 0x16834F, L("Трата"), L("В любой валюте")) { ui.page = .expense(nil, scan: false) }
                    tile(3, "doc.text.viewfinder", 0x0F6170, L("Трата по чеку"), L("Камера прочитает сумму")) { ui.page = .expense(nil, scan: true) }
                    tile(4, "book.fill", 0xD0326A, L("Запись"), L("Фото, голос или пара слов")) { ui.page = .entry(nil) }
                    tile(5, "play.rectangle.fill", 0xC02860, L("Видео"), L("Места из роликов")) { ui.tab = .feed }
                }
                Button { close(); ui.page = .newTrip } label: {
                    HStack(spacing: 12) { Plate(icon: "airplane.departure", hex: 0xE8501F, size: 38); VStack(alignment: .leading, spacing: 0) { Text(L("Новая поездка")).font(.headline); Text(L("Город, даты и первые места")).font(.caption).foregroundStyle(DS.mut) }; Spacer(); Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(DS.mut) }
                        .foregroundStyle(DS.ink).padding(11).card(20).contentShape(.rect)
                }
                .buttonStyle(Press()).rise(6)
            }
            .padding(12).background { PanelGlass() }.padding(.horizontal, 12).padding(.bottom, 58)
            .transition(.scale(scale: 0.3, anchor: .bottomTrailing).combined(with: .opacity))
        }
        .accessibilityAddTraits(.isModal)
    }
    private func close() { withAnimation(.spring(duration: 0.3, bounce: 0)) { ui.plus = false } }
    private func tile(_ i: Int, _ icon: String, _ hex: UInt32, _ t: String, _ s: String, _ go: @escaping () -> Void) -> some View {
        Button { close(); go() } label: {
            HStack(spacing: 10) {
                Plate(icon: icon, hex: hex, size: 38)
                VStack(alignment: .leading, spacing: 1) { Text(t).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75); Text(s).font(.caption2).foregroundStyle(DS.mut).lineLimit(2).multilineTextAlignment(.leading) }
                Spacer(minLength: 0)
            }
            .foregroundStyle(DS.ink).padding(10).frame(maxWidth: .infinity, minHeight: 66).card(20).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityLabel(t).rise(i)
    }
}
private struct PanelGlass: View {
    var body: some View {
        let r = RoundedRectangle(cornerRadius: 32, style: .continuous)
        r.fill(DS.page).shadow(color: .black.opacity(0.18), radius: 28, y: 10)
    }
}

struct ToastView: View {
    var toast: Toast
    @Environment(Store.self) private var store
    var body: some View {
        HStack(spacing: 12) {
            Text(toast.text).font(.footnote).foregroundStyle(DS.ink).frame(maxWidth: .infinity, alignment: .leading)
            if toast.undo {
                Button(L("Отменить")) { store.undo() }.font(.footnote.bold()).foregroundStyle(DS.accent).frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 6).frame(minHeight: 48)
        .background(DS.card, in: .rect(cornerRadius: 24, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(DS.line, lineWidth: 0.7) }.shadow(color: .black.opacity(0.16), radius: 16, y: 5)
        .padding(.horizontal, 16).padding(.bottom, 56)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .id(toast.id)
        .task(id: toast.id) {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled, store.toast?.id == toast.id { store.toast = nil }
        }
    }
}
