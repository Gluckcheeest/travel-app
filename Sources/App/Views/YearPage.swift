import SwiftUI

/// Год карточками: листаешь, каждая отправляется отдельной картинкой.
struct YearPage: View {
    var first: Int?
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.colorScheme) private var scheme
    @State private var years: [Int] = []
    @State private var year = 0
    @State private var sum: YearSum?
    @State private var page: Int? = 0
    @State private var image: UIImage?

    var body: some View {
        let kinds = sum.map(YearCard.kinds) ?? []
        VStack(spacing: 14) {
            HStack {
                Text(L("Итоги года")).title(); Spacer()
                if let image { ShareLink(item: Image(uiImage: image), preview: SharePreview(L("Мой \(String(year)) год"), image: Image(uiImage: image))) { RoundFace(icon: "square.and.arrow.up") }.buttonStyle(Press()).background(DS.knob, in: .circle).accessibilityLabel(L("Отправить карточку")) }
            }
            .headRow().padding(.horizontal, 16).padding(.top, 24)
            if years.count > 1 {
                ScrollView(.horizontal) { HStack(spacing: 6) { ForEach(years, id: \.self) { y in Chip(title: String(y), on: y == year) { withAnimation(DS.move) { pick(y) } } } }.padding(.horizontal, 16) }.scrollIndicators(.hidden)
            }
            if let sum {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(Array(kinds.enumerated()), id: \.offset) { i, k in
                            YearCard(kind: k, sum: sum, marks: marks(sum), live: page == i).clipShape(.rect(cornerRadius: 30, style: .continuous)).padding(.horizontal, 16).containerRelativeFrame(.horizontal)
                                .scrollTransition(.interactive, axis: .horizontal) { c, p in c.scaleEffect(1 - abs(p.value) * 0.08).opacity(1 - abs(p.value) * 0.35) }
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging).scrollPosition(id: $page).scrollIndicators(.hidden).id(year)
                HStack(spacing: 6) { ForEach(kinds.indices, id: \.self) { i in Capsule().fill(DS.ink).opacity(page == i ? 1 : 0.2).frame(width: page == i ? 20 : 6, height: 6) } }.animation(DS.quick, value: page).accessibilityHidden(true)
            } else {
                Spacer()
                Blank(icons: [("sparkles", 0xA35C00), ("airplane", 0x1669C0), ("calendar", 0xB4470B)], hex: 0xA35C00, title: L("Год ещё впереди"), text: L("Запиши поездку или собери прошлые из фото, и здесь появятся итоги.")) {
                    Button { ui.page = .photos } label: { Label(L("Собрать из фото"), systemImage: "photo.stack.fill") }.buttonStyle(Pill(look: .dark, wide: true))
                }
                .padding(.horizontal, 16)
                Spacer()
            }
        }
        .foregroundStyle(DS.ink).padding(.bottom, 18).frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            let map = days
            years = YearSum.years(map, home: store.world.home?.code)
            if let y = first ?? years.first { pick(years.contains(y) ? y : years.first ?? y) }
            #if DEBUG
            if let s = UserDefaults.standard.string(forKey: "shot"), s.hasPrefix("year"), let n = Int(s.dropFirst(4)) { Task { @MainActor in try? await Task.sleep(for: .seconds(0.6)); page = n } }
            #endif
        }
        .task(id: "\(year)\(page ?? 0)\(scheme)") {
            guard let sum, let k = kinds.indices.contains(page ?? 0) ? kinds[page ?? 0] : nil else { image = nil; return }
            let r = ImageRenderer(content: YearCard(kind: k, sum: sum, marks: marks(sum), live: true, still: true).frame(width: 360, height: 640)); r.scale = 3
            image = r.uiImage
        }
        .sensoryFeedback(.selection, trigger: page)
    }
    private var days: [String: String] { DayMap.make(store.journeys(), snaps: Library.shared.snaps) }
    private func pick(_ y: Int) { year = y; page = 0; sum = years.isEmpty ? nil : YearSum.make(y, store.journeys(), days: days, home: store.world.home) }
    private func marks(_ s: YearSum) -> [String: Mark] { Dictionary(uniqueKeysWithValues: s.countries.map { ($0, Mark.been) }) }
}

struct YearCard: View {
    enum Kind: Equatable { case cover, days, far, fresh, all }
    static func kinds(_ s: YearSum) -> [Kind] { [.cover, .days] + (s.furthest == nil && s.longest == nil ? [] : [.far]) + (s.fresh.isEmpty ? [] : [.fresh]) + [.all] }
    var kind: Kind
    var sum: YearSum
    var marks: [String: Mark]
    /// Карточка на экране: числа набегают, глобус поворачивается.
    var live: Bool
    var still = false
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let go = still || calm || on, back = Self.paint(kind)
        ZStack {
            LinearGradient(colors: [Color(hex: back.0), Color(hex: back.1)], startPoint: .top, endPoint: .bottom)
            Group {
                switch kind {
                case .cover: cover(go)
                case .days: calendar(go)
                case .far: far(go)
                case .fresh: fresh(go)
                case .all: total(go)
                }
            }
            .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Text("Daleko").font(.face(12, .semibold)).opacity(0.55).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(20)
        }
        .foregroundStyle(.white).dynamicTypeSize(.large)
        .onAppear { if live { run() } }
        .onChange(of: live) { if live { run() } else { on = false } }
        .accessibilityElement(children: .combine)
    }
    private func run() { withAnimation(calm ? nil : .spring(duration: 1.1, bounce: 0.05).delay(0.1)) { on = true } }
    private static func paint(_ k: Kind) -> (UInt32, UInt32) { switch k { case .cover: (0x1C1C1F, 0x101012); case .days: (0xB4471C, 0x7A2C0D); case .far: (0x1E3A6E, 0x0F1F42); case .fresh: (0x14614A, 0x0B3B2E); case .all: (0x5A2546, 0x2E1026) } }

    private func big(_ n: Int, _ word: String, _ go: Bool) -> some View {
        VStack(alignment: .leading, spacing: -4) { Text(Fmt.whole(Double(go ? n : 0))).font(.face(92, .heavy)).tracking(-4).monospacedDigit().contentTransition(.numericText(value: Double(go ? n : 0))).lineLimit(1).minimumScaleFactor(0.5); Text(word).font(.face(24, .bold)) }
    }
    private func cover(_ go: Bool) -> some View {
        let c = sum.countries.first.flatMap { Atlas.byCode[$0]?.coord } ?? Coord(lat: 30, lon: 15)
        return VStack(alignment: .leading, spacing: 10) {
            Text(L("Твой \(String(sum.year))")).font(.face(20, .semibold)).opacity(0.75)
            big(sum.countries.count, Fmt.word(sum.countries.count, L("страна"), L("страны"), L("стран")), go)
            GeometryReader { g in GlobeCanvas(look: .init(lat: c.lat * 0.7, lon: go ? c.lon : c.lon - 80, zoom: 1), marks: marks, center: CGPoint(x: g.size.width / 2, y: g.size.height / 2), radius: min(g.size.width, g.size.height) * 0.46, pin: nil) }.padding(.horizontal, -24)
            Text(sum.countries.prefix(14).map(Atlas.flag).joined(separator: " ")).font(.title2).lineLimit(2).padding(.bottom, 14)
        }
    }
    private func calendar(_ go: Bool) -> some View {
        let top = max(1, sum.months.max() ?? 1), best = sum.months.firstIndex(of: top) ?? 0
        let f = DateFormatter(); f.locale = Lang.locale
        return VStack(alignment: .leading, spacing: 10) {
            big(sum.days, Fmt.word(sum.days, L("день в пути"), L("дня в пути"), L("дней в пути")), go)
            if sum.days > 0 { Text(L("Больше всего в месяце: \(f.standaloneMonthSymbols[best].lowercased())")).font(.face(16, .medium)).opacity(0.85) }
            Spacer()
            HStack(alignment: .bottom, spacing: 7) {
                ForEach(0..<12, id: \.self) { m in
                    VStack(spacing: 6) {
                        if sum.months[m] > 0 { Text("\(sum.months[m])").font(.face(12, .bold)).opacity(go ? 1 : 0) }
                        Capsule().fill(.white.opacity(sum.months[m] == 0 ? 0.18 : m == best ? 1 : 0.62)).frame(height: go ? max(8, 210 * CGFloat(sum.months[m]) / CGFloat(top)) : 8)
                        Text(f.veryShortStandaloneMonthSymbols[m].uppercased()).font(.face(12, .semibold)).opacity(0.7)
                    }
                }
            }
            .padding(.bottom, 34)
        }
    }
    private func far(_ go: Bool) -> some View {
        VStack(alignment: .leading, spacing: 26) {
            if let x = sum.furthest { fact(L("Дальше всего"), x.name, L("\(Fmt.km(x.value)) от дома"), "airplane", go, 0) }
            if let x = sum.longest { fact(L("Дольше всего"), x.name, Fmt.plural(Int(x.value), L("день"), L("дня"), L("дней")), "calendar", go, 1) }
            if sum.km > 100 { fact(L("В дороге"), Fmt.km(sum.km), L("туда и обратно, по прямой от дома"), "point.topleft.down.to.point.bottomright.curvepath", go, 2) }
            Spacer()
        }
    }
    private func fact(_ a: String, _ b: String, _ c: String, _ icon: String, _ go: Bool, _ i: Int) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.system(size: 20, weight: .semibold)).frame(width: 46, height: 46).background(.white.opacity(0.14), in: .circle)
            VStack(alignment: .leading, spacing: 1) { Text(a).font(.face(15, .medium)).opacity(0.7); Text(b).font(.face(28, .bold)).tracking(-0.7).lineLimit(2).minimumScaleFactor(0.6); Text(c).font(.face(15, .medium)).opacity(0.85) }
        }
        .opacity(go ? 1 : 0).offset(y: go ? 0 : 24).animation(still ? nil : .spring(duration: 0.6, bounce: 0.1).delay(Double(i) * 0.14), value: go)
    }
    private func fresh(_ go: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            big(sum.fresh.count, Fmt.word(sum.fresh.count, L("новая страна"), L("новые страны"), L("новых стран")), go)
            Spacer()
            Wrap(gap: 14, line: 16) {
                ForEach(Array(sum.fresh.prefix(6).enumerated()), id: \.element) { i, c in
                    Stamp(code: c, date: nil).environment(\.colorScheme, .light).background(Color(hex: 0xF7F3E6), in: .rect(cornerRadius: 12))
                        .scaleEffect(go ? 1 : 2.2).opacity(go ? 1 : 0).animation(still ? nil : .spring(duration: 0.35, bounce: 0.25).delay(0.2 + Double(i) * 0.16), value: go)
                }
            }
            .padding(.bottom, 38)
        }
    }
    private func total(_ go: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(sum.year)).font(.face(64, .heavy)).tracking(-2)
            ForEach(Array([(Fmt.plural(sum.countries.count, L("страна"), L("страны"), L("стран")), "flag.fill"), (Fmt.plural(sum.trips, L("поездка"), L("поездки"), L("поездок")), "suitcase.rolling.fill"), (Fmt.plural(sum.days, L("день в пути"), L("дня в пути"), L("дней в пути")), "calendar"), (Fmt.km(sum.km), "airplane")].enumerated()), id: \.offset) { i, x in
                if i < 3 || sum.km > 100 {
                    HStack(spacing: 14) { Image(systemName: x.1).font(.system(size: 18, weight: .semibold)).frame(width: 30); Text(x.0).font(.face(25, .bold)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.6) }
                        .opacity(go ? 1 : 0).offset(x: go ? 0 : -24).animation(still ? nil : .spring(duration: 0.5, bounce: 0.1).delay(Double(i) * 0.1), value: go)
                }
            }
            Spacer()
            Text(sum.countries.prefix(21).map(Atlas.flag).joined(separator: " ")).font(.title2).lineLimit(3).padding(.bottom, 30)
        }
    }
}
