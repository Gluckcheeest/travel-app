import MapKit
import PhotosUI
import SwiftUI

/// Из чего собрать поездку: список, ролик или часть коллекции.
struct Draft: Equatable { var title: String; var places: [Place] }

/// Весь маршрут одним взглядом: точки и линии цветами дней. Не двигается, по нему только смотрят.
struct RouteMini: View {
    var days: [[Place]]
    var height: CGFloat = 170
    /// Поездка, если она уже собрана: для неё загружаются настоящие дороги.
    var trip: Trip?
    @State private var open = false
    var body: some View {
        let all = days.flatMap { $0 }
        if all.count > 1 {
            Map(initialPosition: .rect(Self.rect(all)), interactionModes: []) {
                ForEach(Array(days.enumerated()), id: \.offset) { d, l in
                    if l.count > 1 { MapPolyline(coordinates: l.map(\.coord.cl)).stroke(DS.day(d), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)) }
                }
                MeMark()
                ForEach(Array(days.enumerated()).flatMap { d, l in l.map { (d, $0) } }, id: \.1.id) { d, p in
                    Annotation(p.name, coordinate: p.coord.cl) { Circle().fill(DS.day(d)).frame(width: 13, height: 13).overlay { Circle().strokeBorder(.white, lineWidth: 2.5) } }.annotationTitles(.hidden)
                }
            }
            .mapStyle(.mine()).mapControlVisibility(.hidden)
            .id(all.map(\.name)).frame(height: height).allowsHitTesting(false).accessibilityHidden(true)
            .overlay(alignment: .bottomTrailing) { Label(L("Открыть карту"), systemImage: "arrow.up.left.and.arrow.down.right").font(.caption.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 12).frame(height: 32).glass(.capsule).padding(10) }
            .clipShape(.rect(cornerRadius: 24, style: .continuous)).contentShape(.rect).onTapGesture { open = true }
            .accessibilityElement(children: .ignore).accessibilityLabel(L("Открыть карту маршрута")).accessibilityAddTraits(.isButton).accessibilityAction { open = true }
            .fullScreenCover(isPresented: $open) { RouteMap(days: days, trip: trip) }
            #if DEBUG
            .task { if UserDefaults.standard.string(forKey: "shot") == "routemap" { try? await Task.sleep(for: .seconds(1.5)); open = true } }
            #endif
        }
    }
    static func rect(_ p: [Place]) -> MKMapRect {
        var r = MKMapRect.null
        for x in p { let m = MKMapPoint(x.coord.cl); r = r.union(MKMapRect(x: m.x, y: m.y, width: 1, height: 1)) }
        let pad = max(r.width, r.height) * 0.14 + 3000
        return r.insetBy(dx: -pad, dy: -pad)
    }
}

/// День маршрута карточкой: места по времени.
struct DayCard<T: View>: View {
    var day: Int
    var note: String
    var rows: [(place: Place, time: String?, sub: String)]
    @ViewBuilder var tail: (Place) -> T
    @State private var look: Place?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(L("День \(day + 1)")).font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 11).padding(.vertical, 5).background(DS.day(day), in: .capsule)
                Spacer(); Text(note).font(.caption).foregroundStyle(DS.mut)
            }
            .padding(.bottom, 2)
            ForEach(rows, id: \.place.name) { r in
                HStack(spacing: 10) {
                    if let t = r.time { Text(t).font(.caption.bold()).monospacedDigit().foregroundStyle(DS.mut).frame(width: 40, alignment: .leading) }
                    PlaceLine(place: r.place, sub: r.sub, size: 46) { tail(r.place) }
                }
                .contentShape(.rect).onTapGesture { look = r.place }.accessibilityAddTraits(.isButton).accessibilityAction { look = r.place }
            }
        }
        .padding(13).card(24)
        .sheet(item: $look) { LookPage(place: $0, day: nil).fitted("look").sheetLook() }
    }
}

struct BuildPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var title = ""
    @State private var code: String?
    @State private var off = Set<UUID>()
    @State private var days = 1
    @State private var dated = false
    @State private var start = Date()
    @State private var busy = false
    @State private var codes: [UUID: String] = [:]

    var body: some View {
        let all = (ui.draft?.places ?? []).filter { $0.kind != .stay && $0.kind != .move }
        let pool = all.filter { code == nil || codes[$0.id] == code }, use = pool.filter { !off.contains($0.id) }
        let plan = TripBuilder.split(use, days: days)
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                Text(L("Собрать план")).title()
                NameField(text: $title, code: code)
                let list = Dictionary(grouping: codes.values) { $0 }.mapValues(\.count).sorted { ($0.value, $1.key) > ($1.value, $0.key) }
                if list.count > 1 {
                    ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(list, id: \.key) { c, n in Chip(title: "\(Atlas.flag(c)) \(Atlas.name(c)) \(n)", on: code == c) { withAnimation(DS.quick) { code = code == c ? nil : c; fit(all) } } } }.padding(.horizontal, 16) }.scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
                }
                VStack(spacing: 0) {
                    HStack { VStack(alignment: .leading, spacing: 1) { Text(L("Сколько дней")).font(.subheadline.weight(.semibold)); Text(L("примерно \(max(1, Int((Double(use.count) / Double(max(1, days))).rounded()))) в день, всего \(Fmt.plural(use.count, L("место"), L("места"), L("мест")))")).font(.caption).foregroundStyle(DS.mut).contentTransition(.numericText()) }; Spacer(); Steps(title: L("Сколько дней"), value: $days, range: TripBuilder.least(use.count)...max(TripBuilder.least(use.count), min(60, max(1, use.count)))) }.frame(minHeight: 56)
                    Divider()
                    Toggle(L("Знаю даты"), isOn: $dated.animation(DS.quick)).tint(Color(hex: 0x16A35F)).frame(minHeight: 44)
                    if dated { Divider(); DatePicker(L("Первый день"), selection: $start, displayedComponents: .date).frame(minHeight: 44) }
                }
                .padding(.horizontal, 16).card()
                if far(use) { Note(text: L("Места далеко друг от друга. Выбери одну страну или убери лишние."), icon: "exclamationmark.triangle.fill", bad: true) }
                RouteMini(days: plan)
                if let t = store.trip, let f = use.first, t.reach(f.coord) < 150 { Button(L("Разложить по дням в «\(t.title)»")) { spread(plan, t) }.buttonStyle(Pill(wide: true)).disabled(use.isEmpty) }
                ForEach(plan.indices, id: \.self) { d in
                    let day = TripBuilder.day(plan[d])
                    DayCard(day: d, note: Fmt.plural(plan[d].count, L("место"), L("места"), L("мест")), rows: plan[d].enumerated().map { ($1, Fmt.time(day.stops[$0].start), $1.kind.title) }) { p in
                        Button { off.insert(p.id) } label: { Image(systemName: "minus").font(.caption.bold()).foregroundStyle(DS.mut).frame(width: 30, height: 30).track(.circle).contentShape(Rectangle().inset(by: -7)) }.buttonStyle(Press()).accessibilityLabel(L("Не брать «\(p.name)»"))
                    }
                }
                let out = pool.filter { off.contains($0.id) }
                if !out.isEmpty {
                    Head(L("Не берём"))
                    VStack(spacing: 0) { ForEach(out) { p in PlaceLine(place: p, sub: p.kind.title, size: 46) { Button { off.remove(p.id) } label: { Image(systemName: "plus").font(.caption.bold()).frame(width: 30, height: 30).track(.circle).contentShape(Rectangle().inset(by: -7)) }.buttonStyle(Press()).accessibilityLabel(L("Вернуть «\(p.name)»")) } } }.padding(.horizontal, 13).padding(.vertical, 4).card()
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page().animation(DS.move, value: plan)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if !use.isEmpty { Button { create(plan) } label: { if busy { ProgressView() } else { Text(L("Создать поездку")) } }.buttonStyle(Pill(look: .dark, wide: true)).disabled(busy).dock() }
        }
        .onAppear {
            guard title.isEmpty else { return }
            title = ui.draft?.title ?? ""
            for p in all { if let c = Atlas.country(at: p.coord) { codes[p.id] = c } }
            let n = Dictionary(grouping: codes.values) { $0 }
            if n.count > 1 { code = n.max { $0.value.count < $1.value.count }?.key }
            fit(all)
        }
        .onChange(of: off) { days = min(max(days, TripBuilder.least(use.count)), max(1, use.count)) }
    }

    private func fit(_ all: [Place]) { days = TripBuilder.usual(all.filter { (code == nil || codes[$0.id] == code) && !off.contains($0.id) }.count) }
    private func far(_ p: [Place]) -> Bool { let c = TripBuilder.center(p); return p.contains { Planner.distance($0.coord, c) > 300 } }

    /// Свои номера: то же место может лежать в коллекции и в других поездках.
    private func fresh(_ plan: [[Place]]) -> [[Place]] { plan.map { $0.map { var p = $0; p.id = UUID(); p.list = nil; return p } } }

    private func create(_ plan: [[Place]]) {
        busy = true
        Task { @MainActor in await store.make(title: title, days: plan, start: dated ? DayText.text(start, tz: .current) : nil); busy = false; ui.landed() }
    }
    private func spread(_ plan: [[Place]], _ t: Trip) {
        let days = fresh(plan)
        store.spread(days, from: min(ui.day, t.days.count - 1))
        ui.page = nil; ui.segment = .plan; ui.tab = .plan; ui.whole = true
    }
}

/// Своя картинка по имени файла в Media.
struct StoredImage: View {
    var file: String
    var size = 420
    @State private var image: UIImage?
    var body: some View {
        Color.clear.overlay { if let image { Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false) } else { DS.fill } }.clipped().contentShape(.rect)
            .task(id: file) { image = await Media.image(file, size: size) }.accessibilityHidden(true)
    }
}

/// Выбор обложки. Для меню и строк настроек.
struct CoverRow: View {
    var file: String?
    var set: (String?) -> Void
    @State private var pick: PhotosPickerItem?
    var body: some View {
        HStack(spacing: 12) {
            if let file { StoredImage(file: file).frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 13)) }
            PhotosPicker(selection: $pick, matching: .images) { Label(file == nil ? L("Выбрать обложку") : L("Другая обложка"), systemImage: "photo") }.buttonStyle(Pill(wide: true))
            if file != nil { Button { set(nil) } label: { Image(systemName: "xmark").font(.subheadline.bold()).frame(width: 36, height: 36).track(.circle) }.buttonStyle(Press()).accessibilityLabel(L("Убрать обложку")) }
        }
        .onChange(of: pick) {
            guard let p = pick else { return }
            pick = nil
            Task { @MainActor in if let d = try? await p.loadTransferable(type: Data.self), let n = await Task.detached(operation: { Media.save(d) }).value { set(n) } }
        }
    }
}

/// Свой порядок списков.
struct ArrangePage: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("shelfSort") private var sort = Shelf.Sort.recent.rawValue
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(L("Порядок списков")).title(); Spacer() }.padding(.horizontal, 16).padding(.top, 16)
            Text(L("Потяни список за полоски справа.")).font(.footnote).foregroundStyle(DS.mut).padding(.horizontal, 16)
            List {
                ForEach(store.world.shelf.lists) { l in
                    HStack { Text(l.title).font(.subheadline.weight(.semibold)); Spacer(); if let f = l.folder { Text(f).font(.caption).foregroundStyle(DS.mut) } }.frame(minHeight: 44)
                }
                .onMove { a, b in store.changeWorld(nil) { $0.shelf.lists.move(fromOffsets: a, toOffset: b) } }
            }
            .listStyle(.plain).environment(\.editMode, .constant(.active))
        }
        .foregroundStyle(DS.ink)
        .onAppear {
            // Начинаем с того порядка, который сейчас на экране.
            if let s = Shelf.Sort(rawValue: sort), s != .manual { let l = store.world.shelf.sorted(s); store.changeWorld(nil) { $0.shelf.lists = l }; sort = Shelf.Sort.manual.rawValue }
        }
    }
}

struct TimelinePage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    var body: some View {
        let j = Journey.all(store.trips, store.world, today: store.today, center: { _ in nil }).sorted { $0.from > $1.from }
        let years = Dictionary(grouping: j) { String($0.from.prefix(4)) }.sorted { $0.key > $1.key }
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                Text(L("Хроника")).title()
                if j.isEmpty {
                    Blank(icons: [("photo.stack.fill", 0x9A2C8F), ("clock.arrow.circlepath", 0x6A45C8), ("flag.fill", 0xC76A00)], hex: 0x6A45C8, title: L("Твоя история в дороге"), text: L("Здесь соберутся все поездки по годам. Запиши прошлые вручную или найди их по фото.")) { Button { ui.page = .tool(.photos) } label: { Label(L("Из фото"), systemImage: "photo.stack") }.buttonStyle(Pill(look: .dark, wide: true)) }
                }
                ForEach(years, id: \.key) { y, list in
                    HStack(alignment: .firstTextBaseline) {
                        Text(y).font(.face(24, .bold))
                        Spacer()
                        Text("\(Fmt.plural(list.count, L("поездка"), L("поездки"), L("поездок"))), \(Fmt.plural(Set(list.compactMap(\.code)).count, L("страна"), L("страны"), L("стран")))").font(.caption).foregroundStyle(DS.mut)
                    }
                    .padding(.top, 6)
                    ForEach(list) { x in
                        Button { open(x) } label: {
                            HStack(spacing: 14) {
                                VStack(spacing: 0) { Circle().fill(DS.ink).frame(width: 10, height: 10); Rectangle().fill(DS.line).frame(width: 2) }.frame(width: 10)
                                Text(x.code.map(Atlas.flag) ?? "🏳️").font(.title3)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(x.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                                    Text("\(dates(x)), \(Fmt.plural(DayText.days(from: x.from, to: x.to) + 1, L("день"), L("дня"), L("дней")))").font(.caption).foregroundStyle(DS.mut)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: icon(x)).font(.caption).foregroundStyle(DS.mut)
                            }
                            .frame(minHeight: 48).contentShape(.rect)
                        }
                        .buttonStyle(Press())
                    }
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
    }
    private func dates(_ x: Journey) -> String {
        let utc = TimeZone(secondsFromGMT: 0)!, a = RuDate.long(DayText.date(x.from, tz: utc), utc)
        return x.from == x.to ? a : "\(a) – \(RuDate.long(DayText.date(x.to, tz: utc), utc))"
    }
    private func icon(_ x: Journey) -> String { switch x.kind { case .trip: "suitcase.rolling.fill"; case .visit: "pencil"; case .photos: "photo.fill" } }
    private func open(_ x: Journey) {
        switch x.kind {
        case .trip(let id): store.select(id); ui.page = nil; ui.segment = .diary; ui.tab = .plan
        case .visit(let id): if let c = x.code { ui.page = .visit(id, c) }
        case .photos: if let c = x.code { ui.page = .country(c) }
        }
    }
}

/// Плоская карта мира картинкой и список стран текстом.
struct AtlasPage: View {
    @Environment(Store.self) private var store
    @State private var legend = true
    @State private var card: UIImage?
    var body: some View {
        let marks = store.world.all(store.trips, today: store.today)
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                Text(L("Карта мира")).title()
                AtlasCard(marks: marks, legend: legend).clipShape(.rect(cornerRadius: 18))
                Toggle(L("Список стран на картинке"), isOn: $legend.animation(DS.quick)).tint(Color(hex: 0x16A35F)).padding(.horizontal, 16).frame(minHeight: 44).card()
                if let card { ShareLink(item: Image(uiImage: card), preview: SharePreview(L("Моя карта мира"), image: Image(uiImage: card))) { Label(L("Отправить картинку"), systemImage: "photo") }.buttonStyle(Pill(look: .dark, wide: true)) }
                ShareLink(item: Self.text(marks)) { Label(L("Список стран текстом"), systemImage: "list.bullet") }.buttonStyle(Pill(wide: true))
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .task(id: "\(legend)\(marks.count)") { let r = ImageRenderer(content: AtlasCard(marks: marks, legend: legend).frame(width: 720)); r.scale = 2; card = r.uiImage }
    }
    static func text(_ m: [String: Mark]) -> String {
        Mark.allCases.compactMap { k in
            let c = m.filter { $0.value == k }.keys.map { "\(Atlas.flag($0)) \(Atlas.name($0))" }.sorted { $0.dropFirst(2) < $1.dropFirst(2) }
            return c.isEmpty ? nil : "\(k.title): \(c.count)\n" + c.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }
}

struct AtlasCard: View {
    /// Долготы без скачка через 180°: соседние точки контура всегда рядом.
    static func unwrap(_ r: [Double]) -> [Double] {
        var out: [Double] = []
        for i in stride(from: 0, to: r.count - 1, by: 2) {
            var x = r[i]
            if let last = out.last { while x - last > 180 { x -= 360 }; while last - x > 180 { x += 360 } }
            out.append(x)
        }
        return out
    }
    var marks: [String: Mark]
    var legend: Bool
    var body: some View {
        let been = marks.filter { $0.value == .been }.keys.sorted { Atlas.name($0) < Atlas.name($1) }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(Fmt.plural(been.filter { Atlas.un.contains($0) }.count, L("страна"), L("страны"), L("стран"))).font(.title2.bold())
                Spacer()
                ForEach(Mark.allCases) { m in let n = marks.filter { $0.value == m }.count; if n > 0 { HStack(spacing: 4) { Circle().fill(Color(cgColor: Globe.color(m))).frame(width: 9, height: 9); Text("\(m.title) \(n)").font(.caption) } } }
            }
            Canvas { c, z in
                // Без Антарктиды: широты от −57 до 84.
                func pt(_ lon: Double, _ lat: Double) -> CGPoint { CGPoint(x: (lon + 180) / 360 * z.width, y: (84 - lat) / 141 * z.height) }
                for x in Atlas.countries where x.i != "AQ" {
                    let m = marks[x.i]
                    let path = Path { p in
                        for r in x.p {
                            let l = Self.unwrap(r)
                            // Контур через 180-й меридиан рисуем у обоих краёв карты.
                            for d in l.contains(where: { $0 > 180 }) ? [0.0, -360] : l.contains(where: { $0 < -180 }) ? [0.0, 360] : [0.0] {
                                for (n, i) in stride(from: 0, to: r.count - 1, by: 2).enumerated() { let q = pt(l[n] + d, r[i + 1]); if n == 0 { p.move(to: q) } else { p.addLine(to: q) } }
                                p.closeSubpath()
                            }
                        }
                    }
                    c.fill(path, with: .color(m == nil ? Color(hex: 0x3A3F4A) : Color(cgColor: Globe.color(m))))
                    c.stroke(path, with: .color(Color(hex: 0x16171B)), lineWidth: 0.5)
                    if x.p.isEmpty, m != nil { let q = pt(x.o[0], x.o[1]); c.fill(Path(ellipseIn: CGRect(x: q.x - 2.5, y: q.y - 2.5, width: 5, height: 5)), with: .color(Color(cgColor: Globe.color(m)))) }
                }
            }
            .aspectRatio(360 / 141, contentMode: .fit).clipped()
            if legend, !been.isEmpty {
                Wrap(gap: 12, line: 5) { ForEach(been, id: \.self) { Text(verbatim: "\(Atlas.flag($0)) \(Atlas.name($0))") } }
                    .font(.caption).opacity(0.9)
            }
        }
        .foregroundStyle(.white).padding(14).background(Color(hex: 0x16171B))
        .accessibilityElement(children: .combine)
    }
}

/// Элементы в строку с переносом целиком: название не рвётся посередине.
struct Wrap: Layout {
    var gap: CGFloat = 8
    var line: CGFloat = 8

    private func place(_ views: Subviews, _ width: CGFloat) -> (spots: [CGRect], size: CGSize) {
        var out: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, high: CGFloat = 0, wide: CGFloat = 0
        for v in views {
            let s = v.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + s.width > width { x = 0; y += high + line; high = 0 }
            out.append(CGRect(x: x, y: y, width: s.width, height: s.height))
            x += s.width + gap
            high = max(high, s.height)
            wide = max(wide, x - gap)
        }
        return (out, CGSize(width: wide, height: y + high))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(subviews, proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, r) in zip(subviews, place(subviews, bounds.width + 0.5).spots) {
            v.place(at: CGPoint(x: bounds.minX + r.minX, y: bounds.minY + r.minY), proposal: ProposedViewSize(r.size))
        }
    }
}
