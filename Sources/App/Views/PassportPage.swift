import PhotosUI
import SwiftUI

/// Паспорт путешественника: обложка, данные, штампы, итоги. Листается, под подсветкой виден скрытый узор.
struct PassportPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var page: Int? = 0
    @State private var glow = false
    @State private var editing = false
    @State private var card: UIImage?
    @State private var photo: UIImage?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let w = store.world, all = w.all(store.trips, today: store.today)
        let been = all.filter { $0.value == .been }.keys.sorted { Atlas.name($0) < Atlas.name($1) }
        let sheets = max(1, (been.count + 5) / 6), count = 3 + sheets
        VStack(spacing: 18) {
            HStack {
                Text(L("Паспорт")).title().foregroundStyle(glow ? .white : DS.ink)
                Spacer()
                Button { editing = true } label: { RoundFace(icon: "pencil").environment(\.colorScheme, glow ? .dark : scheme) }.buttonStyle(Press()).glass(.circle).accessibilityLabel(L("Имя, фото и обложка"))
                if let card {
                    ShareLink(item: Image(uiImage: card), preview: SharePreview(L("Мой паспорт путешественника"), image: Image(uiImage: card))) { RoundFace(icon: "square.and.arrow.up").environment(\.colorScheme, glow ? .dark : scheme) }.buttonStyle(Press()).glass(.circle).accessibilityLabel(L("Поделиться паспортом"))
                }
            }.headRow()
            .foregroundStyle(glow ? .white : DS.ink).padding(.horizontal, 16).padding(.top, 24)
            Spacer(minLength: 0)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { i in
                        Group {
                            if i == 0 { PassportCover(glow: glow, skin: Skin(w.skin), emblem: w.emblem) } else if i == 1 { PassportData(world: w, photo: photo, countries: World.count(all), glow: glow) } else if i < 2 + sheets { PassportStamps(codes: Array(been.dropFirst((i - 2) * 6).prefix(6)), dates: dates, number: i - 1, glow: glow) } else { PassportTotals(stats: stats, codes: been, glow: glow) }
                        }
                        .aspectRatio(0.7, contentMode: .fit).padding(.horizontal, 26)
                        .containerRelativeFrame(.horizontal)
                        .scrollTransition(.interactive, axis: .horizontal) { c, p in
                            c.rotation3DEffect(.degrees(p.value * -62), axis: (x: 0, y: 1, z: 0), anchor: p.value < 0 ? .trailing : .leading, perspective: 0.55).brightness(-abs(p.value) * 0.18)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging).scrollPosition(id: $page).scrollIndicators(.hidden)
            HStack(spacing: 6) { ForEach(0..<count, id: \.self) { i in Capsule().fill(glow ? .white : DS.ink).opacity(page == i ? 1 : 0.2).frame(width: page == i ? 20 : 6, height: 6) } }.animation(DS.quick, value: page).accessibilityHidden(true)
            Button { withAnimation(.easeInOut(duration: 0.35)) { glow.toggle() } } label: { Label(L("Подсветка"), systemImage: glow ? "flashlight.on.fill" : "flashlight.off.fill").foregroundStyle(glow ? .white : DS.ink) }
                .buttonStyle(Pill(look: glow ? .clear : .soft)).accessibilityAddTraits(glow ? .isSelected : [])
            Spacer(minLength: 0)
        }
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { LinearGradient(colors: glow ? [Color(hex: 0x120A33), Color(hex: 0x2A1466)] : [DS.page, DS.page], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
        #if DEBUG
        .task { if UserDefaults.standard.string(forKey: "shot") == "passportglow" { glow = true; try? await Task.sleep(for: .seconds(0.8)); page = count - 1 } }
        #endif
        .sensoryFeedback(.selection, trigger: page).sensoryFeedback(.impact(weight: .medium), trigger: glow)
        .sheet(isPresented: $editing) { PassportEdit() }
        .task(id: "\(w.name)\(w.photo ?? "")\(glow)\(World.count(all))") {
            photo = if let f = w.photo { await Media.image(f, size: 600) } else { nil }
            let v = PassportData(world: w, photo: photo, countries: World.count(all), glow: glow).frame(width: 350, height: 500).padding(24).background(glow ? Color(hex: 0x1B0E48) : Color(hex: 0xDDE9E0)).environment(\.colorScheme, .light)
            let r = ImageRenderer(content: v); r.scale = 3
            card = r.uiImage
        }
    }

    private var stats: Stats { store.totals() }
    private var dates: [String: String] {
        var r: [String: String] = [:]
        for p in store.world.past { r[p.code] = max(r[p.code] ?? "", p.to) }
        for v in store.world.visits { r[v.code] = max(r[v.code] ?? "", v.to) }
        for t in store.trips where !t.isSample && t.start <= store.today { for l in t.lands where l.from <= store.today { if let c = l.code { r[c] = max(r[c] ?? "", l.from) } } }
        return r
    }
}

/// Защитный узор: розетка из сдвинутых волн.
private struct Rosette: Shape {
    var lobes: Double
    var rings = 9
    func path(in r: CGRect) -> Path {
        Path { p in
            let c = CGPoint(x: r.midX, y: r.midY), base = min(r.width, r.height) / 2
            for k in 0..<rings {
                let phase = Double(k) * 0.35, size = base * (1 - Double(k) * 0.045)
                for s in 0...240 {
                    let a = Double(s) / 240 * 2 * .pi
                    let d = size * (0.78 + 0.2 * cos(lobes * a + phase))
                    let q = CGPoint(x: c.x + d * cos(a), y: c.y + d * sin(a))
                    if s == 0 { p.move(to: q) } else { p.addLine(to: q) }
                }
                p.closeSubpath()
            }
        }
    }
}

private struct Paper: View {
    var glow: Bool
    /// Страница с цифрами: узор уходит в угол и бледнеет, чтобы текст читался.
    var quiet = false
    var body: some View {
        ZStack {
            LinearGradient(colors: glow ? [Color(hex: 0x24125C), Color(hex: 0x180B40)] : [Color(hex: 0xF7F3E6), Color(hex: 0xE4EFE4)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Rosette(lobes: 7).stroke(glow ? Color(hex: 0x54F0C0) : Color(hex: 0x1F6A50), lineWidth: 0.7).opacity(quiet ? (glow ? 0.16 : 0.09) : glow ? 0.75 : 0.16).padding(-40).offset(x: quiet ? 130 : 0, y: quiet ? 150 : 0)
            if glow { Rosette(lobes: 12, rings: 4).stroke(Color(hex: 0xFF6FD8), lineWidth: 1).opacity(quiet ? 0.18 : 0.8).padding(70).offset(x: quiet ? 130 : 0, y: quiet ? 150 : 0) }
        }
    }
}

/// Обложка: два тона кожи и цвет тиснения.
struct Skin: Identifiable, Equatable {
    var id: String
    var top: UInt32, low: UInt32, foil: UInt32
    static let all = [Skin(id: "forest", top: 0x14614A, low: 0x0B3B2E, foil: 0xF0CE7A), Skin(id: "navy", top: 0x1E3A6E, low: 0x101F40, foil: 0xE9D9A8), Skin(id: "wine", top: 0x7A1F3D, low: 0x4A1024, foil: 0xF3D08B), Skin(id: "ink", top: 0x2B2B30, low: 0x121215, foil: 0xD9DBE0), Skin(id: "rust", top: 0xB4471C, low: 0x74280B, foil: 0xFFE3B3), Skin(id: "sand", top: 0xDCCBA8, low: 0xBFA97E, foil: 0x5A4322)]
    static let emblems = ["globe", "airplane", "mountain.2.fill", "sailboat.fill", "safari.fill", "pawprint.fill"]
    init(id: String, top: UInt32, low: UInt32, foil: UInt32) { self.id = id; self.top = top; self.low = low; self.foil = foil }
    init(_ id: String) { self = Self.all.first { $0.id == id } ?? Self.all[0] }
}

struct PassportCover: View {
    var glow = false
    var skin: Skin
    var emblem: String
    /// Маленькая обложка в выборе: без надписей и тени.
    var tiny = false
    var body: some View {
        ZStack {
            LinearGradient(colors: glow ? [Color(hex: 0x1C0E4B), Color(hex: 0x0E0730)] : [Color(hex: skin.top), Color(hex: skin.low)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Rosette(lobes: 5, rings: tiny ? 5 : 14).stroke(glow ? Color(hex: 0x54F0C0) : .white, lineWidth: 0.8).opacity(glow ? 0.8 : 0.1).padding(-30)
            Group {
                if tiny { Image(systemName: icon).font(.system(size: 24, weight: .light)) } else {
                    VStack(spacing: 22) {
                        Text(L("ПАСПОРТ")).font(.system(size: 30, weight: .heavy, design: .serif)).tracking(6)
                        Image(systemName: icon).font(.system(size: 96, weight: .light)).frame(height: 112).contentTransition(.symbolEffect(.replace))
                        VStack(spacing: 4) { Text(L("путешественника")).font(.system(size: 19, weight: .semibold, design: .serif)); Text("Traveller’s passport").font(.system(size: 14, design: .serif)).opacity(0.75) }
                    }
                }
            }
            .foregroundStyle(glow ? Color(hex: 0xC9FFE9) : Color(hex: skin.foil))
            if !tiny { VStack { Spacer(); Image(systemName: "chevron.left.2").font(.footnote.bold()).foregroundStyle(.white.opacity(0.5)).padding(16) }.accessibilityHidden(true) }
        }
        .clipShape(.rect(cornerRadius: tiny ? 9 : 22)).shadow(color: .black.opacity(tiny ? 0 : 0.28), radius: 18, y: 12)
        .accessibilityElement(children: .combine)
    }
    private var icon: String { emblem == "globe" ? "globe.europe.africa.fill" : emblem }
}

struct PassportData: View {
    var world: World
    var photo: UIImage?
    var countries: Int
    var glow: Bool
    var body: some View {
        let ink = glow ? Color(hex: 0xEDE7FF) : Color(hex: 0x14342A)
        ZStack {
            Paper(glow: glow)
            VStack(alignment: .leading, spacing: 14) {
                HStack { Text(L("ПАСПОРТ")).font(.system(size: 13, weight: .heavy, design: .serif)).tracking(3); Spacer(); Image(systemName: "globe.europe.africa.fill") }
                HStack(alignment: .top, spacing: 16) {
                    Group { if let photo { Image(uiImage: photo).resizable().scaledToFill().allowsHitTesting(false) } else { Image(systemName: "person.fill").font(.system(size: 50)).foregroundStyle(ink.opacity(0.4)).frame(maxWidth: .infinity, maxHeight: .infinity).background(ink.opacity(0.08)) } }
                        .frame(width: 112, height: 142).clipShape(.rect(cornerRadius: 12)).overlay { RoundedRectangle(cornerRadius: 12).stroke(ink.opacity(0.25)) }
                    VStack(alignment: .leading, spacing: 11) {
                        field(L("Имя"), world.name.isEmpty ? L("Путешественник") : world.name)
                        field(L("Гражданство"), L("Мир"))
                        field(L("Дом"), world.home?.name ?? L("Не указан"))
                        field(L("Стран"), "\(countries)")
                    }
                }
                Spacer(minLength: 0)
                Text(world.name.isEmpty ? L("Путешественник") : world.name).font(.custom("SnellRoundhand", size: 30)).lineLimit(1).minimumScaleFactor(0.5).opacity(0.8)
                Text(code).font(.system(size: 12, weight: .medium, design: .monospaced)).lineLimit(2).minimumScaleFactor(0.6).opacity(0.75)
            }
            .foregroundStyle(ink).padding(20)
        }
        .clipShape(.rect(cornerRadius: 22)).shadow(color: .black.opacity(0.18), radius: 14, y: 8)
    }
    private func field(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 0) { Text(a).font(.system(size: 11)).opacity(0.65); Text(b).font(.face(16, .bold)).lineLimit(2).minimumScaleFactor(0.7) }
    }
    private var code: String {
        let n = (world.name.applyingTransform(.toLatin, reverse: false) ?? "").folding(options: .diacriticInsensitive, locale: nil).uppercased().map { $0.isASCII && $0.isLetter ? String($0) : "<" }.joined()
        func pad(_ s: String) -> String { String((s + String(repeating: "<", count: 32)).prefix(32)) }
        return pad("P<" + (n.isEmpty ? "TRAVELLER" : n)) + "\n" + pad("\(countries)COUNTRIES" + (world.home?.code ?? ""))
    }
}

private struct PassportStamps: View {
    var codes: [String]
    var dates: [String: String]
    var number: Int
    var glow: Bool
    var body: some View {
        ZStack {
            Paper(glow: glow)
            VStack {
                Text(L("Визы")).font(.system(size: 13, weight: .semibold, design: .serif)).opacity(0.6).padding(.top, 16)
                if codes.isEmpty {
                    Spacer(); Text(L("Здесь появятся штампы стран, где ты побывал")).font(.callout).multilineTextAlignment(.center).padding(30).opacity(0.7); Spacer()
                } else {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 18) { ForEach(codes, id: \.self) { Stamp(code: $0, date: dates[$0]).saturation(glow ? 0 : 1).brightness(glow ? 0.75 : 0) } }.padding(.horizontal, 10)
                    Spacer(minLength: 0)
                }
                Text("\(number)").font(.footnote).opacity(0.5).padding(.bottom, 12)
            }
            .foregroundStyle(glow ? Color(hex: 0xEDE7FF) : Color(hex: 0x14342A))
        }
        .clipShape(.rect(cornerRadius: 22)).shadow(color: .black.opacity(0.18), radius: 14, y: 8)
    }
}

private struct PassportTotals: View {
    var stats: Stats
    var codes: [String]
    var glow: Bool
    var body: some View {
        ZStack {
            Paper(glow: glow, quiet: true)
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Итоги")).font(.system(size: 26, weight: .heavy, design: .serif))
                line(Fmt.plural(stats.countries, L("страна"), L("страны"), L("стран")), Fmt.plural(stats.continents, L("континент"), L("континента"), L("континентов")) + (codes.count > stats.countries ? L(", ещё \(codes.count - stats.countries) вне списка ООН") : ""))
                line(Fmt.plural(stats.trips, L("поездка"), L("поездки"), L("поездок")), Fmt.plural(stats.days, L("день в пути"), L("дня в пути"), L("дней в пути")))
                if let k = stats.km { line(Fmt.km(k), String(format: "%.1f", k / 40075).replacingOccurrences(of: ".", with: Lang.decimal) + L(" оборота Земли")) }
                if let f = stats.furthest { line(L("Дальше всего: \(f.name)"), L("\(Fmt.km(f.value)) от дома")) }
                if let l = stats.longest, l.value > 1 { line(L("Дольше всего: \(l.name)"), Fmt.plural(Int(l.value), L("день"), L("дня"), L("дней"))) }
                Spacer(minLength: 0)
                Wrap(gap: 6, line: 4) { ForEach(codes.prefix(24), id: \.self) { Text(Atlas.flag($0)).font(.title2) } }
            }
            .frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(glow ? Color(hex: 0xEDE7FF) : Color(hex: 0x14342A)).padding(22)
        }
        .clipShape(.rect(cornerRadius: 22)).shadow(color: .black.opacity(0.18), radius: 14, y: 8)
    }
    private func line(_ a: String, _ b: String) -> some View { VStack(alignment: .leading, spacing: 1) { Text(a).font(.title3.bold()); Text(b).font(.subheadline).opacity(0.7) } }
}

private struct PassportEdit: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var pick: PhotosPickerItem?
    var body: some View {
        LowSheet {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Твой паспорт")).title()
                TextField(L("Имя"), text: $name).submitLabel(.done).field("person.fill")
                PhotosPicker(selection: $pick, matching: .images) { Label(store.world.photo == nil ? L("Выбрать фото") : L("Другое фото"), systemImage: "person.crop.square") }.buttonStyle(Pill(wide: true))
                Head(L("Обложка"))
                HStack(spacing: 9) {
                    ForEach(Skin.all) { s in
                        let on = Skin(store.world.skin) == s
                        Button { withAnimation(DS.move) { store.changeWorld(nil) { $0.skin = s.id } } } label: {
                            PassportCover(skin: s, emblem: store.world.emblem, tiny: true).aspectRatio(0.7, contentMode: .fit).padding(3).overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(on ? DS.solid : .clear, lineWidth: 2) }
                        }
                        .buttonStyle(Press()).accessibilityLabel(L("Обложка \((Skin.all.firstIndex(of: s) ?? 0) + 1)")).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                HStack(spacing: 8) {
                    ForEach(Skin.emblems, id: \.self) { e in
                        let on = store.world.emblem == e
                        Button { withAnimation(DS.move) { store.changeWorld(nil) { $0.emblem = e } } } label: { Image(systemName: e == "globe" ? "globe.europe.africa.fill" : e).font(.system(size: 18, weight: .medium)).foregroundStyle(on ? DS.onSolid : DS.ink).frame(maxWidth: .infinity, minHeight: 46).background(on ? DS.solid : DS.fill, in: .rect(cornerRadius: 14, style: .continuous)) }
                            .buttonStyle(Press()).accessibilityLabel(L("Рисунок \((Skin.emblems.firstIndex(of: e) ?? 0) + 1)")).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                Button(L("Готово")) { store.changeWorld(nil) { $0.name = name.trimmingCharacters(in: .whitespaces) }; dismiss() }.buttonStyle(Pill(look: .dark, wide: true))
            }
            .sensoryFeedback(.selection, trigger: store.world.skin + store.world.emblem)
        }
        .onAppear { name = store.world.name }
        .onChange(of: pick) {
            guard let pick else { return }
            Task { @MainActor in if let d = try? await pick.loadTransferable(type: Data.self), let n = await Task.detached(operation: { Media.save(d) }).value { store.changeWorld(nil) { $0.photo = n } } }
        }
    }
}

// MARK: статистика

struct StatsPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var card: UIImage?

    var body: some View {
        let w = store.world, s = store.totals()
        let marks = w.all(store.trips, today: store.today)
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text(L("Мои поездки")).title(); Spacer()
                    if let card { ShareLink(item: Image(uiImage: card), preview: SharePreview(L("Мои поездки"), image: Image(uiImage: card))) { Label(L("Поделиться"), systemImage: "square.and.arrow.up").font(.footnote.weight(.semibold)) } }
                }.headRow()
                StatsCard(stats: s, marks: marks).clipShape(.rect(cornerRadius: 22))
                if w.home == nil {
                    Button { ui.page = .home } label: { Label(L("Указать дом, чтобы посчитать километры"), systemImage: "house.fill") }.buttonStyle(Pill(wide: true))
                }
                VStack(spacing: 0) {
                if let l = s.longest { fact("calendar", L("Самая долгая поездка"), "\(l.name), \(Fmt.plural(Int(l.value), L("день"), L("дня"), L("дней")))") }
                if let f = s.furthest { fact("airplane", L("Дальше всего от дома"), "\(f.name), \(Fmt.km(f.value))") }
                if let h = w.home { Button { ui.page = .home } label: { fact("house.fill", L("Дом"), h.name) }.buttonStyle(Press()) }
                ForEach(Heritage.Kind.allCases) { k in
                    let n = Heritage.count(k, w.seen)
                    if n > 0 { fact(k.icon, k.title, L("\(n) из \(Heritage.all(k).count)")) }
                }
                }
                .padding(.vertical, 6).card()
                Text(L("Километры считаются по прямой от дома до места и обратно, поэтому это примерная цифра.")).font(.footnote).foregroundStyle(DS.mut)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .task(id: s) { let r = ImageRenderer(content: StatsCard(stats: s, marks: marks).frame(width: 390)); r.scale = 3; card = r.uiImage }
    }
    private func fact(_ icon: String, _ a: String, _ b: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).foregroundStyle(DS.ink).frame(width: 34, height: 34).background(DS.fill, in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 1) { Text(a).font(.caption).foregroundStyle(DS.mut); Text(b).font(.subheadline.weight(.semibold)) }
            Spacer()
        }
        .foregroundStyle(DS.ink).padding(.horizontal, 12).padding(.vertical, 7)
    }
}

struct StatsCard: View {
    var stats: Stats
    var marks: [String: Mark]
    var body: some View {
        VStack(spacing: 11) {
            Canvas { c, z in c.withCGContext { Globe.draw($0, center: CGPoint(x: z.width / 2, y: z.height / 2), r: min(z.width, z.height) * 0.43, look: .init(lat: 28, lon: 18), marks: marks) } }.frame(height: 180)
            HStack(alignment: .firstTextBaseline, spacing: 8) { Text("\(stats.countries)").font(.face(42, .bold)); Text(L("из 193 стран")).font(.subheadline.weight(.semibold)).opacity(0.8) }
            HStack {
                cell("\(stats.continents)", L("континенты")); cell("\(stats.trips)", L("поездки")); cell("\(stats.days)", L("дни в пути"))
            }
            if let k = stats.km { Text(L("\(Fmt.km(k)) в дороге")).font(.subheadline.weight(.semibold)) }
        }
        .foregroundStyle(.white).padding(16).frame(maxWidth: .infinity)
        .background(DS.night)
        .accessibilityElement(children: .combine)
    }
    private func cell(_ a: String, _ b: String) -> some View { VStack(spacing: 0) { Text(a).font(.title3.bold()); Text(b).font(.caption).opacity(0.75) }.frame(maxWidth: .infinity) }
}
