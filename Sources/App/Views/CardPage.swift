import PhotosUI
import SwiftUI

/// Открытка или коллаж из снимков поездки.
struct CardPage: View {
    @State var key: String?
    @Environment(Store.self) private var store
    @State private var names: [Store.TaleName] = []
    @State private var tale: Tale?
    @State private var pics: [Pic] = []
    @State private var chosen: [String] = []
    @State private var kind = CardArt.Kind.card
    @State private var tone = 0
    @State private var tall = false
    @State private var text = ""
    @State private var picked: [PhotosPickerItem] = []
    @State private var card: UIImage?
    @State private var loaded = false
    struct Pic: Identifiable, Equatable { var id: String; var image: UIImage }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Открытка")).title()
                if names.count > 0 { TalePick(names: names, key: $key) }
                deck
                DialPick(items: CardArt.Kind.allCases.map { .init(value: $0, title: $0.title, face: .icon($0.icon)) }, value: $kind)
                strip
                TextField(L("Пара слов"), text: $text, axis: .vertical).lineLimit(1...3).field("pencil.line", tall: true)
                    .onChange(of: text) { if text.count > 110 { text = String(text.prefix(110)) } }
                HStack(spacing: 0) {
                    ForEach(CardArt.tones.indices, id: \.self) { i in
                        Button { withAnimation(DS.quick) { tone = i } } label: { Circle().fill(Color(hex: CardArt.tones[i].0)).overlay { Circle().strokeBorder(DS.line, lineWidth: 1) }.padding(4).overlay { Circle().strokeBorder(tone == i ? DS.solid : .clear, lineWidth: 2) }.frame(width: 38, height: 38).contentShape(.rect) }
                            .buttonStyle(Press()).accessibilityLabel(L("Бумага \(i + 1)")).accessibilityAddTraits(tone == i ? .isSelected : [])
                    }
                    Spacer(minLength: 8)
                    DialPick(items: [.init(value: false, title: L("Пост"), face: .frame(4 / 5)), .init(value: true, title: L("Истории"), face: .frame(9 / 16))], value: $tall.animation(DS.move), tight: true)
                    Button(action: mix) { Image(systemName: "shuffle").font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).frame(width: 44, height: 44).track(.circle).symbolEffect(.bounce, value: mixed) }.buttonStyle(Press()).disabled(pics.count < 2).padding(.leading, 8).accessibilityLabel(L("Перемешать снимки"))
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Group {
                if let card { ShareLink(item: Image(uiImage: card), preview: SharePreview(tale?.title ?? "Daleko", image: Image(uiImage: card))) { Label(L("Отправить картинку"), systemImage: "square.and.arrow.up") } } else if use.isEmpty { PhotosPicker(selection: $picked, maxSelectionCount: 6, matching: .images) { Label(L("Выбрать снимки"), systemImage: "photo.on.rectangle.angled") } } else { Button {} label: { ProgressView().tint(DS.onSolid) } }
            }
            .buttonStyle(Pill(look: .dark, wide: true)).dock()
        }
        .onAppear { names = store.taleNames(); if key == nil || !names.contains(where: { $0.id == key }) { key = names.first?.id }
            #if DEBUG
            if let s = UserDefaults.standard.string(forKey: "shot"), s.hasPrefix("card") { text = L("Тут тепло даже в январе"); kind = .init(rawValue: String(s.dropFirst(4))) ?? .card; tone = kind == .film ? 1 : kind == .ticket ? 3 : 0 }
            #endif
        }
        .onChange(of: Library.shared.outings.count) { names = store.taleNames() }
        .task(id: key) { await load() }
        .onChange(of: picked) { Task { @MainActor in await own() } }
        .task(id: "\(kind)\(tone)\(tall)\(text)\(chosen)\(pics.count)\(key ?? "")") {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled, !use.isEmpty else { card = nil; return }
            let r = ImageRenderer(content: art.frame(width: 360).environment(\.colorScheme, .light)); r.scale = 3
            card = r.uiImage
        }
        .sensoryFeedback(.selection, trigger: chosen)
    }

    @State private var mixed = 0
    /// Другие снимки в другом порядке, но столько же.
    private func mix() { mixed += 1; let n = max(4, chosen.count); withAnimation(DS.move) { chosen = Array(pics.map(\.id).shuffled().prefix(n)) } }

    /// Все виды рядом: листаешь и сразу видишь свои снимки в каждом.
    private var deck: some View {
        let w: CGFloat = tall ? 224 : 292
        return ScrollView(.horizontal) {
            HStack(spacing: 16) {
                ForEach(CardArt.Kind.allCases) { k in
                    paper(k).frame(width: w).clipShape(.rect(cornerRadius: 7)).shadow(color: .black.opacity(0.18), radius: 14, y: 8)
                        .scrollTransition(.interactive, axis: .horizontal) { v, p in v.scaleEffect(p.isIdentity ? 1 : 0.92).rotationEffect(.degrees(p.value * 2.5)) }
                        .contentShape(.rect).onTapGesture { withAnimation(DS.move) { kind = k } }.id(k)
                        .overlay { if use.isEmpty, k == kind, loaded { PhotosPicker(selection: $picked, maxSelectionCount: 6, matching: .images) { Color.clear.contentShape(.rect) }.accessibilityLabel(L("Выбрать снимки")) } }
                }
            }
            .scrollTargetLayout().padding(.vertical, 12)
        }
        .scrollTargetBehavior(.viewAligned).scrollPosition(id: Binding(get: { kind }, set: { if let x = $0, x != kind { kind = x } }), anchor: .center)
        .contentMargins(.horizontal, max(16, (UIScreen.main.bounds.width - w) / 2), for: .scrollContent)
        .scrollIndicators(.hidden).scrollClipDisabled().frame(height: (tall ? w * 16 / 9 : w * 5 / 4) + 24).padding(.horizontal, -16).padding(.vertical, -6)
        .sensoryFeedback(.selection, trigger: kind)
    }
    private var use: [UIImage] { chosen.compactMap { c in pics.first { $0.id == c }?.image } }
    private var art: CardArt { paper(kind) }
    private func paper(_ kind: CardArt.Kind) -> CardArt { CardArt(kind: kind, photos: use, title: tale?.title ?? "", dates: tale?.dates ?? "", day: tale?.from, code: tale?.code, from: store.world.home, days: tale?.days.count ?? 0, text: text, tone: tone, tall: tall) }

    private var strip: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 7) {
                PhotosPicker(selection: $picked, maxSelectionCount: 6, matching: .images) { Image(systemName: "plus").font(.title3.weight(.semibold)).foregroundStyle(DS.ink).frame(width: 66, height: 66).background(DS.fill, in: .rect(cornerRadius: 14, style: .continuous)) }.buttonStyle(Press()).accessibilityLabel(L("Добавить из галереи"))
                ForEach(pics) { p in
                    let n = chosen.firstIndex(of: p.id)
                    Button { withAnimation(DS.quick) { tap(p.id) } } label: {
                        Image(uiImage: p.image).resizable().scaledToFill().frame(width: 66, height: 66).clipShape(.rect(cornerRadius: 14, style: .continuous)).contentShape(.rect)
                            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(n == nil ? .clear : DS.solid, lineWidth: 3) }
                            .overlay(alignment: .topTrailing) { if let n { Text("\(n + 1)").font(.caption2.bold()).foregroundStyle(DS.onSolid).frame(width: 20, height: 20).background(DS.solid, in: .circle).padding(5) } }
                    }
                    .buttonStyle(Press()).accessibilityLabel(L("Снимок \((pics.firstIndex(of: p) ?? 0) + 1)")).accessibilityAddTraits(n == nil ? [] : .isSelected)
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 66).scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
    }
    /// Лишний снимок вытесняет самый старый выбранный.
    private func tap(_ id: String) { if let i = chosen.firstIndex(of: id) { chosen.remove(at: i) } else { chosen.append(id); if chosen.count > 6 { chosen.removeFirst() } } }

    private func load() async {
        guard let key, let t = store.tale(key) else { return }
        withAnimation(DS.quick) { tale = t; pics.removeAll { !$0.id.hasPrefix("own") }; chosen = []; loaded = false }
        defer { if !Task.isCancelled { loaded = true } }
        let all = t.frames, step = max(1, all.count / 24)
        for i in stride(from: 0, to: all.count, by: step).prefix(24) {
            guard let p = await all[i].shot.image(1200), !Task.isCancelled else { if Task.isCancelled { return }; continue }
            let x = Pic(id: "\(key)#\(i)", image: p)
            withAnimation(DS.quick) { pics.append(x); if chosen.count < 4 { chosen.append(x.id) } }
        }
    }
    private func own() async {
        for x in picked { if let d = try? await x.loadTransferable(type: Data.self), let i = Media.shrink(d, to: 1200) { let p = Pic(id: "own-\(UUID())", image: i); withAnimation(DS.quick) { pics.insert(p, at: 0); tap(p.id) } } }
        picked = []
    }
}

/// Сам рисунок. Ширина задаётся снаружи, всё внутри считается от 360.
struct CardArt: View {
    enum Kind: String, CaseIterable, Identifiable {
        case card, mosaic, film, ticket
        var id: String { rawValue }
        var title: String { switch self { case .card: L("Открытка"); case .mosaic: L("Коллаж"); case .film: L("Плёнка"); case .ticket: L("Талон") } }
        var icon: String { switch self { case .card: "envelope.fill"; case .mosaic: "square.grid.2x2.fill"; case .film: "film"; case .ticket: "ticket.fill" } }
    }
    /// Бумага и краска.
    static let tones: [(UInt32, UInt32)] = [(0xFFFFFF, 0x161618), (0xF5EEDC, 0x3A2A17), (0x1C1C1F, 0xF5F5F6), (0x14614A, 0xF7EFD6), (0xC4481F, 0xFFF3DF)]
    var kind: Kind
    var photos: [UIImage]
    var title: String
    var dates: String
    /// День на почтовом гашении.
    var day: String?
    var code: String?
    var from: Home?
    var days: Int
    var text: String
    var tone: Int
    var tall: Bool

    var body: some View {
        Color(hex: Self.tones[tone].0).aspectRatio(tall ? 9 / 16 : 4 / 5, contentMode: .fit)
            .overlay { GeometryReader { g in let u = g.size.width / 360; Group { switch kind { case .card: postcard(g.size, u); case .mosaic: mosaic(g.size, u); case .film: reel(g.size, u); case .ticket: ticket(g.size, u) } }.frame(width: g.size.width, height: g.size.height) } }
            .foregroundStyle(ink).clipped().dynamicTypeSize(.large)
            .accessibilityElement(children: .ignore).accessibilityLabel(L("\(kind.title): \(title)"))
    }
    private var ink: Color { Color(hex: Self.tones[tone].1) }

    @ViewBuilder private func photo(_ i: Int) -> some View {
        if photos.isEmpty { ZStack { ink.opacity(0.08); Image(systemName: "photo").font(.title).foregroundStyle(ink.opacity(0.35)) } } else { Color.clear.overlay { Image(uiImage: photos[i % photos.count]).resizable().scaledToFill() }.clipped() }
    }
    private func sign(_ u: CGFloat, _ size: CGFloat = 24) -> some View {
        VStack(alignment: .leading, spacing: 1 * u) {
            Text(title).font(.face(size * u, .bold)).tracking(-0.5 * u).lineLimit(2).minimumScaleFactor(0.6)
            if !dates.isEmpty { Text(dates).font(.face(11.5 * u, .medium)).opacity(0.65).lineLimit(1).minimumScaleFactor(0.7) }
        }
    }

    // Снимок во всю открытку, марка с флагом и гашение поверх угла.
    private func postcard(_ z: CGSize, _ u: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 13 * u) {
            photo(0).clipShape(.rect(cornerRadius: 4 * u)).overlay(alignment: .topTrailing) { mark(u).padding(12 * u) }
            HStack(alignment: .bottom, spacing: 12 * u) {
                VStack(alignment: .leading, spacing: 7 * u) {
                    if !text.isEmpty { Text(text).font(.system(size: 16.5 * u, design: .serif).italic()).lineLimit(4).minimumScaleFactor(0.7) }
                    sign(u)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(16 * u)
    }
    private func mark(_ u: CGFloat) -> some View {
        ZStack {
            Perforated(step: 7 * u).fill(.white).frame(width: 66 * u, height: 80 * u)
                .overlay { VStack(spacing: 2 * u) { Text(code.map(Atlas.flag) ?? "🌍").font(.system(size: 31 * u)); Text(code.map(Atlas.name) ?? "Daleko").font(.face(8 * u, .bold)).foregroundStyle(Color(hex: 0x161618)).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.6) }.padding(8 * u) }
                .shadow(color: .black.opacity(0.25), radius: 3 * u, y: 1 * u)
            ZStack {
                Circle().stroke(.white, lineWidth: 1.6 * u); Circle().inset(by: 5 * u).stroke(.white, lineWidth: 0.8 * u)
                Text(day.map { let p = DayText.parts($0); return String(format: "%02d.%02d.%02d", p.2, p.1, p.0 % 100) } ?? "DALEKO").font(.system(size: 9 * u, weight: .bold, design: .monospaced)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5).padding(8 * u)
            }
            .frame(width: 58 * u, height: 58 * u).rotationEffect(.degrees(-14)).offset(x: -48 * u, y: 30 * u).shadow(color: .black.opacity(0.5), radius: 2 * u)
        }
        .rotationEffect(.degrees(3))
    }

    // От двух до шести снимков: первый крупнее остальных.
    private func mosaic(_ z: CGSize, _ u: CGFloat) -> some View {
        let n = max(1, photos.count), s = 5 * u, foot = (text.isEmpty ? 62 : 92) * u, w = z.width - 2 * s, h = z.height - foot - s
        let rest = Array(1..<max(1, n)), cols = rest.count == 4 ? 2 : max(1, min(3, rest.count)), rows = rest.isEmpty ? 0 : (rest.count + cols - 1) / cols
        let low = rows == 0 ? 0 : min(h * (rows == 1 ? 0.36 : 0.5), h)
        return VStack(spacing: s) {
            photo(0).frame(width: w, height: h - low - (rows == 0 ? 0 : s))
            if rows > 0 {
                VStack(spacing: s) { ForEach(0..<rows, id: \.self) { r in
                    let part = rest.dropFirst(r * cols).prefix(cols)
                    HStack(spacing: s) { ForEach(Array(part), id: \.self) { photo($0) } }
                } }.frame(width: w, height: low)
            }
            VStack(alignment: .leading, spacing: 4 * u) { sign(u, 20); if !text.isEmpty { Text(text).font(.face(12 * u)).lineLimit(2).minimumScaleFactor(0.8) } }.padding(.horizontal, 9 * u).frame(width: w, height: foot - s, alignment: .leading)
        }
        .padding(.top, s)
    }

    // Три кадра на плёнке, чуть под наклоном.
    private func reel(_ z: CGSize, _ u: CGFloat) -> some View {
        let count = tall ? 4 : 3, h = z.height * 1.06 / CGFloat(count)
        return ZStack(alignment: .bottomLeading) {
            HStack(spacing: 9 * u) {
                holes(u)
                VStack(spacing: 8 * u) { ForEach(0..<count, id: \.self) { photo($0).frame(height: h).clipShape(.rect(cornerRadius: 3 * u)) } }
                holes(u)
            }
            .padding(.horizontal, 9 * u).frame(width: 262 * u).background(Color(hex: 0x121214)).rotationEffect(.degrees(-5)).position(x: z.width * 0.6, y: z.height / 2)
            VStack(alignment: .leading, spacing: 4 * u) { sign(u, 26); if !text.isEmpty { Text(text).font(.face(12.5 * u)).lineLimit(3) } }
                .padding(13 * u).frame(maxWidth: 230 * u, alignment: .leading).background(Color(hex: Self.tones[tone].0), in: .rect(cornerRadius: 10 * u)).padding(16 * u)
        }
    }
    private func holes(_ u: CGFloat) -> some View { VStack(spacing: 9 * u) { ForEach(0..<46, id: \.self) { _ in RoundedRectangle(cornerRadius: 2 * u).fill(.white.opacity(0.85)).frame(width: 8 * u, height: 11 * u) } }.frame(maxHeight: .infinity) }

    // Посадочный талон: откуда, куда и сколько дней.
    private func ticket(_ z: CGSize, _ u: CGFloat) -> some View {
        VStack(spacing: 0) {
            photo(0).frame(height: z.height * 0.56)
            HStack(spacing: 0) { Circle().frame(width: 22 * u); Line().stroke(style: StrokeStyle(lineWidth: 1.5 * u, dash: [6 * u, 5 * u])).frame(height: 2).foregroundStyle(ink.opacity(0.35)); Circle().frame(width: 22 * u) }
                .foregroundStyle(ink.opacity(0.14)).padding(.horizontal, -11 * u).frame(height: 24 * u)
            VStack(alignment: .leading, spacing: 11 * u) {
                HStack(alignment: .firstTextBaseline, spacing: 10 * u) {
                    if let f = from?.name { Text(f).lineLimit(1).minimumScaleFactor(0.5); Image(systemName: "airplane").font(.system(size: 17 * u, weight: .semibold)).opacity(0.6) }
                    Text(title).lineLimit(1).minimumScaleFactor(0.5)
                }
                .font(.face(25 * u, .bold)).tracking(-0.6 * u)
                HStack(spacing: 20 * u) { if !dates.isEmpty { cell(L("Когда"), dates, u) }; cell(L("В пути"), Fmt.plural(days, L("день"), L("дня"), L("дней")), u); Spacer(minLength: 0); Text(code.map(Atlas.flag) ?? "").font(.system(size: 28 * u)) }
                if !text.isEmpty { Text(text).font(.face(12.5 * u)).lineLimit(tall ? 4 : 2).minimumScaleFactor(0.8) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20 * u).padding(.top, 6 * u)
        }
    }
    private func cell(_ a: String, _ b: String, _ u: CGFloat) -> some View { VStack(alignment: .leading, spacing: 0) { Text(a).font(.face(10 * u)).opacity(0.6); Text(b).font(.face(13.5 * u, .semibold)).lineLimit(1).minimumScaleFactor(0.6) } }
    private struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: 0, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }
}

/// Марка с зубчиками.
struct Perforated: Shape {
    var step: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path(r), d = step * 0.3
        func bite(_ x: CGFloat, _ y: CGFloat) { p = p.subtracting(Path(ellipseIn: CGRect(x: x - d, y: y - d, width: d * 2, height: d * 2))) }
        let nx = max(1, Int(r.width / step)), ny = max(1, Int(r.height / step))
        d = min(r.width / CGFloat(nx), r.height / CGFloat(ny)) * 0.3
        for i in 0...nx { let x = r.minX + r.width * CGFloat(i) / CGFloat(nx); bite(x, r.minY); bite(x, r.maxY) }
        for i in 1..<max(2, ny) { let y = r.minY + r.height * CGFloat(i) / CGFloat(ny); bite(r.minX, y); bite(r.maxX, y) }
        return p
    }
}
