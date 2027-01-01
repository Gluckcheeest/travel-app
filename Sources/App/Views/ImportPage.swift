import SwiftUI
import UniformTypeIdentifiers

/// Импорт мест: одно поле для всего, живой поиск на карте и проверка перед сохранением.
struct ImportPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    private let imp = Importing.shared
    var body: some View {
        Group {
            switch imp.stage {
            case .idle: ImportStart()
            case .reading, .finding: ImportScan()
            case .ready: ImportResult()
            case .empty: ImportEmpty()
            }
        }
        .transition(.opacity)
        .sensoryFeedback(.success, trigger: imp.stage) { $1 == .ready }
        .onAppear { if let t = store.inbox { store.inbox = nil; imp.start(text: t, near: ui.spot(store)) } }
    }
}

// MARK: начало

private struct ImportStart: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var text = ""
    @State private var teach = false
    @State private var browsing = false
    @State private var filing = false
    @State private var scanning = false
    @FocusState private var typing: Bool
    private let imp = Importing.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Импорт мест")).title()
                box.rise()
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                    way("play.rectangle.fill", L("Из видео"), L("Найти ролик и забрать места")) { browsing = true }.rise(1)
                    way("list.star", L("Список Google"), L("Весь список одной ссылкой")) { typing = false; teach = true }.rise(2)
                    ScreenshotPicker(tile: true) { imp.start(images: $0, near: ui.spot(store)) }.rise(3)
                    way("map.fill", L("Файл карты"), L("KML, GPX, GeoJSON или CSV")) { filing = true }.rise(4)
                    way("photo.stack.fill", L("Мои фото"), L("Поездки по геометкам снимков")) { ui.page = .tool(.photos) }.rise(5)
                    way("magnifyingglass", L("Найти самому"), L("По названию, в любой стране")) { ui.page = .find }.rise(6)
                }
                if ScanCode.works { Button { scanning = true } label: { Row(icon: "qrcode.viewfinder", title: L("Код друга"), sub: L("Снять камерой его список или маршрут")) { Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(DS.mut) }.padding(.horizontal, 13).padding(.vertical, 5).card() }.buttonStyle(Press()).fullScreenCover(isPresented: $scanning) { ScanCode() } }
                recent
                Label(L("Ещё быстрее: в любом приложении нажми «Поделиться» и выбери Daleko."), systemImage: "square.and.arrow.up").font(.footnote).foregroundStyle(DS.mut)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
        .fullScreenCover(isPresented: $browsing) { VideoBrowser(city: store.trip?.title ?? "", saved: Set(store.clips.map(\.ref))) { c in store.addClip(c); store.toast = nil; browsing = false; if let u = c.page { imp.start(text: u.absoluteString, near: ui.spot(store)) } } }
        // Как взять список: отдельным листом и сразу с нужными кнопками.
        .sheet(isPresented: $teach) {
            LowSheet {
                VStack(alignment: .leading, spacing: 16) {
                    Text(L("Список Google")).title()
                    PhoneDemo()
                    HStack(spacing: 8) {
                        if let u = URL(string: "https://www.google.com/maps") { Link(destination: u) { Label(L("Google Карты"), systemImage: "arrow.up.forward") }.buttonStyle(Pill(wide: true)) }
                        PasteKey(wide: true) { teach = false; imp.start(text: $0, near: ui.spot(store)) }
                    }
                }
            }
        }
        .fileImporter(isPresented: $filing, allowedContentTypes: Self.types) { if case .success(let u) = $0 { imp.start(file: u, near: ui.spot(store)) } }
    }
    private static let types: [UTType] = ["kml", "gpx", "geojson", "csv"].compactMap { UTType(filenameExtension: $0) } + [.json, .xml, .commaSeparatedText, .plainText]

    /// Ссылка, список и заметка идут в одно поле: приложение само понимает, что это.
    private var box: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(L("Вставь ссылку, список или заметку"), text: $text, axis: .vertical).lineLimit(2...9).autocorrectionDisabled().textInputAutocapitalization(.never).focused($typing).font(.body.weight(.medium))
            HStack(spacing: 8) {
                if text.isEmpty {
                    Hints()
                    Spacer(minLength: 4)
                    PasteKey(pictures: { typing = false; imp.start(images: $0, near: ui.spot(store)) }) { typing = false; imp.start(text: $0, near: ui.spot(store)) }
                } else {
                    Button { withAnimation(DS.quick) { text = "" } } label: { Text(L("Очистить")) }.buttonStyle(Pill())
                    Spacer(minLength: 4)
                    Button { typing = false; imp.start(text: text, near: ui.spot(store)) } label: { Label(L("Найти места"), systemImage: "sparkle.magnifyingglass") }.buttonStyle(Pill(look: .dark))
                }
            }
        }
        .padding(16).card(26).contentShape(.rect).onTapGesture { typing = true }.animation(DS.quick, value: text.isEmpty)
    }
    private func way(_ i: String, _ t: String, _ s: String, _ go: @escaping () -> Void) -> some View { Button(action: go) { WayTile(icon: i, hex: 0, title: t, sub: s) }.buttonStyle(Press()) }

    @ViewBuilder private var recent: some View {
        let l = store.world.shelf.origins.prefix(10)
        if !l.isEmpty {
            Head(L("Уже импортировано"))
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) { ForEach(Array(l)) { o in Button { ui.page = .source(o.id) } label: { OriginCard(origin: o, places: store.world.shelf.spots(from: o.id).map(\.place)) }.buttonStyle(Press()) } }.padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
    }

    /// По очереди подсказывает, что понимает поле.
    private struct Hints: View {
        @State private var i = 0
        @Environment(\.accessibilityReduceMotion) private var calm
        private var l: [(String, String)] { [("play.rectangle.fill", "TikTok, Reels, YouTube"), ("doc.richtext.fill", L("Статья или блог")), ("list.star", L("Список Google Карт")), ("note.text", L("Просто названия"))] }
        var body: some View {
            Label(l[i].1, systemImage: l[i].0).font(.footnote).foregroundStyle(DS.mut).lineLimit(1).minimumScaleFactor(0.8).id(i).transition(.push(from: .bottom)).clipped()
                .task { guard !calm else { return }; while !Task.isCancelled { try? await Task.sleep(for: .seconds(2.2)); if Task.isCancelled { return }; withAnimation(DS.move) { i = (i + 1) % 4 } } }
        }
    }
}

/// Обложка источника: кадр ролика, картинка статьи или фото первых мест.
struct OriginFace: View {
    var origin: Origin
    var places: [Place]
    var body: some View {
        ZStack {
            if let p = places.first(where: { PhotoStore.shared.shown($0) }) ?? places.first { PlacePicture(place: p) } else { DS.knob }
            if let u = origin.thumb.flatMap(URL.init) { Color.clear.overlay { AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear }.allowsHitTesting(false) }.clipped() }
        }
        .clipped().contentShape(.rect)
    }
}
struct OriginCard: View {
    var origin: Origin
    var places: [Place]
    var width: CGFloat? = 150
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            OriginFace(origin: origin, places: places).frame(width: width).frame(maxWidth: width == nil ? .infinity : nil).frame(height: 104).clipShape(.rect(cornerRadius: 20, style: .continuous))
                .overlay(alignment: .topLeading) { Image(systemName: origin.kind.icon).font(.caption.weight(.semibold)).foregroundStyle(.white).frame(width: 28, height: 28).background(.black.opacity(0.45), in: .circle).padding(8) }
                .overlay(alignment: .bottomTrailing) { if !places.isEmpty { Text("\(places.count)").font(.caption.bold()).monospacedDigit().foregroundStyle(.white).padding(.horizontal, 9).frame(height: 24).background(.black.opacity(0.45), in: .capsule).padding(8) } }
            VStack(alignment: .leading, spacing: 1) { Text(origin.name).font(.footnote.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading); Text(origin.kind.title).font(.caption).foregroundStyle(DS.mut) }.padding(.horizontal, 3)
        }
        .foregroundStyle(DS.ink).frame(width: width, alignment: .topLeading).contentShape(.rect)
    }
}

// MARK: поиск

/// Пока ищем: найденные места встают фотографиями туда, где они есть на самом деле, и соединяются дорогой.
struct ScanMap: View {
    var places: [Place]
    var live: Bool
    @State private var sweep = false
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        GeometryReader { g in
            let pts = Self.spots(places, g.size)
            ZStack {
                Canvas { c, z in
                    var grid = Path()
                    for x in stride(from: CGFloat(14), to: z.width, by: 22) { for y in stride(from: CGFloat(14), to: z.height, by: 22) { grid.addEllipse(in: CGRect(x: x, y: y, width: 2, height: 2)) } }
                    c.fill(grid, with: .color(DS.ink.opacity(0.13)))
                }
                Path { p in for (i, q) in pts.enumerated() { if i == 0 { p.move(to: q) } else { p.addLine(to: q) } } }.stroke(DS.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [5, 6]))
                if live, !calm {
                    LinearGradient(colors: [DS.accent.opacity(0), DS.accent.opacity(0.2)], startPoint: .leading, endPoint: .trailing).frame(width: 90).overlay(alignment: .trailing) { DS.accent.frame(width: 1.5) }
                        .position(x: sweep ? g.size.width + 50 : -50, y: g.size.height / 2)
                        .onAppear { withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: false)) { sweep = true } }
                }
                ForEach(Array(places.prefix(30).enumerated()), id: \.element.id) { i, p in
                    PlacePicture(place: p).frame(width: 46, height: 46).clipShape(.circle).overlay { Circle().strokeBorder(DS.card, lineWidth: 3) }.shadow(color: .black.opacity(0.18), radius: 6, y: 3)
                        .transition(calm ? .opacity : .scale(scale: 0.1).combined(with: .offset(y: -30)).combined(with: .opacity)).position(pts[i])
                }
                if places.isEmpty { Image(systemName: "sparkle.magnifyingglass").font(.system(size: 34, weight: .medium)).foregroundStyle(DS.mut).symbolEffect(.pulse, isActive: live) }
            }
        }
        .background(DS.card).clipShape(.rect(cornerRadius: 28, style: .continuous)).accessibilityHidden(true)
    }
    /// Настоящее взаимное расположение, растянутое на карточку. Далёкие друг от друга города сближаем корнем.
    static func spots(_ p: [Place], _ z: CGSize) -> [CGPoint] {
        let l = Array(p.prefix(30))
        guard l.count > 1 else { return l.map { _ in CGPoint(x: z.width / 2, y: z.height / 2) } }
        let c = TripBuilder.center(l)
        func soft(_ v: Double) -> Double { v < 0 ? -(-v).squareRoot() : v.squareRoot() }
        let q = l.map { (soft(($0.coord.lon - c.lon) * cos(c.lat * .pi / 180)), -soft($0.coord.lat - c.lat)) }
        let x0 = q.map(\.0).min()!, x1 = q.map(\.0).max()!, y0 = q.map(\.1).min()!, y1 = q.map(\.1).max()!
        var r = q.map { CGPoint(x: 38 + (x1 - x0 < 0.0001 ? 0.5 : ($0.0 - x0) / (x1 - x0)) * (z.width - 76), y: 36 + (y1 - y0 < 0.0001 ? 0.5 : ($0.1 - y0) / (y1 - y0)) * (z.height - 72)) }
        // Соседи расходятся, пока фото не перестанут закрывать друг друга.
        let gap = min(50, (z.width * z.height / CGFloat(r.count)).squareRoot() * 0.7)
        for _ in 0..<60 {
            for i in r.indices { for j in r.indices where j > i {
                var dx = r[j].x - r[i].x, dy = r[j].y - r[i].y
                if abs(dx) + abs(dy) < 0.5 { dx = CGFloat(j - i); dy = CGFloat(i % 3) - 1 }
                let d = max(0.1, (dx * dx + dy * dy).squareRoot()), push = (gap - d) / 2
                guard push > 0 else { continue }
                r[i].x -= dx / d * push; r[i].y -= dy / d * push; r[j].x += dx / d * push; r[j].y += dy / d * push
            } }
            for i in r.indices { r[i].x = min(z.width - 32, max(32, r[i].x)); r[i].y = min(z.height - 32, max(32, r[i].y)) }
        }
        return r
    }
}

private struct ImportScan: View {
    private let imp = Importing.shared
    @Environment(UIState.self) private var ui
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(imp.origin.title.isEmpty ? L("Ищу места") : imp.origin.title).title(imp.origin.kind.title).lineLimit(2)
                ScanMap(places: imp.places, live: true).frame(height: 300)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(Int(imp.part * 100)) %").font(.face(38, .bold)).monospacedDigit().contentTransition(.numericText(value: imp.part))
                        Spacer()
                        Text(Fmt.plural(imp.places.count, L("место"), L("места"), L("мест"))).font(.headline).foregroundStyle(DS.mut).contentTransition(.numericText(value: Double(imp.places.count)))
                    }
                    Bar(part: imp.part, color: DS.accent)
                    line(imp.stage == .finding, L("Открываю источник"), imp.stage == .reading && imp.total == 0)
                    line(imp.stage == .finding, imp.total > 0 && imp.stage == .reading ? L("Читаю: \(imp.step) из \(imp.total)") : L("Читаю названия"), imp.stage == .reading && imp.total > 0)
                    line(false, imp.stage == .finding ? L("Ставлю на карту: \(min(imp.step + 1, imp.total)) из \(imp.total)") : L("Ставлю на карту"), imp.stage == .finding)
                }
                .padding(16).card(26)
                Text(L("Лист можно закрыть: поиск продолжится, пока приложение открыто.")).font(.footnote).foregroundStyle(DS.mut)
                HStack(spacing: 8) {
                    Button { withAnimation(DS.move) { imp.reset() } } label: { Text(L("Остановить")) }.buttonStyle(Pill(wide: true))
                    Button { ui.page = nil } label: { Text(L("Свернуть")) }.buttonStyle(Pill(look: .dark, wide: true))
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
        }
    }
    private func line(_ done: Bool, _ t: String, _ now: Bool) -> some View {
        HStack(spacing: 10) {
            ZStack { if done { Image(systemName: "checkmark.circle.fill").transition(.scale) } else if now { ProgressView().controlSize(.small) } else { Image(systemName: "circle").foregroundStyle(DS.grab) } }.frame(width: 20, height: 20)
            Text(t).font(.subheadline.weight(now ? .semibold : .regular)).foregroundStyle(now || done ? DS.ink : DS.mut).contentTransition(.numericText())
        }
    }
}

/// Маленькая плашка над панелью, пока импорт идёт без листа.
struct ImportPill: View {
    @Environment(UIState.self) private var ui
    private let imp = Importing.shared
    var body: some View {
        if imp.stage != .idle, ui.page == nil {
            Button { ui.page = .tool(.importer) } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Circle().stroke(DS.ink.opacity(0.12), lineWidth: 3)
                        Circle().trim(from: 0, to: imp.part).stroke(DS.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                        Image(systemName: imp.busy ? "sparkle.magnifyingglass" : imp.stage == .ready ? "checkmark" : "exclamationmark").font(.caption2.bold()).contentTransition(.symbolEffect(.replace))
                    }
                    .frame(width: 26, height: 26)
                    Text(imp.busy ? L("Ищу места: \(imp.places.count)") : imp.stage == .ready ? L("Готово, проверь: \(imp.places.count)") : L("Мест не нашлось")).font(.footnote.weight(.semibold)).contentTransition(.numericText())
                }
                .foregroundStyle(DS.ink).padding(.leading, 9).padding(.trailing, 15).frame(height: 44).background(DS.card, in: .capsule).shadow(color: .black.opacity(0.14), radius: 12, y: 4).contentShape(.capsule)
            }
            .buttonStyle(Press()).padding(.top, 58).transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

private struct ImportEmpty: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var text = ""
    private let imp = Importing.shared
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(imp.origin.title.isEmpty ? L("Мест не нашлось") : imp.origin.title).title().lineLimit(2)
                if let c = imp.clip { ClipHead(clip: c, count: 0) }
                Note(text: imp.why, icon: "text.magnifyingglass")
                TextField(L("Каждое место с новой строки"), text: $text, axis: .vertical).lineLimit(3...9).autocorrectionDisabled().field()
                HStack(spacing: 8) {
                    PasteKey(look: .soft, wide: true) { text = $0 }
                    Button { imp.start(text: text, near: ui.spot(store)) } label: { Label(L("Найти места"), systemImage: "sparkle.magnifyingglass") }.buttonStyle(Pill(look: .dark, wide: true)).disabled(text.isEmpty)
                }
                if !imp.missing.isEmpty { Lost(names: imp.missing) }
                AddByHand()
                Button { withAnimation(DS.move) { imp.reset() } } label: { Label(L("Другой способ"), systemImage: "arrow.uturn.backward") }.buttonStyle(Pill(wide: true))
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

/// Чего не нашлось: каждое можно поискать самому, и оно встанет в этот же импорт.
private struct Lost: View {
    var names: [String]
    @State private var finding: String?
    @State private var all = false
    private let imp = Importing.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("Не нашлось на карте: \(names.count)")).font(.subheadline.weight(.semibold))
            ForEach(all ? names : Array(names.prefix(4)), id: \.self) { n in
                HStack { Text(n).font(.subheadline).foregroundStyle(DS.mut).lineLimit(1); Spacer(); Button(L("Найти")) { finding = n }.font(.footnote.weight(.semibold)).padding(.horizontal, 13).frame(height: 32).track(.capsule).contentShape(Rectangle().inset(by: -5)).buttonStyle(Press()) }.frame(minHeight: 38)
            }
            if names.count > 4, !all { Button(L("Показать все")) { withAnimation(DS.move) { all = true } }.font(.footnote.weight(.semibold)).frame(minHeight: 36) }
        }
        .foregroundStyle(DS.ink).padding(14).card(22)
        .sheet(isPresented: Binding(get: { finding != nil }, set: { if !$0 { finding = nil } })) {
            PickPlace(start: finding ?? "") { p in if let n = finding { imp.found(n) }; imp.add(p); finding = nil }.sheetLook(Page.find.lesson)
        }
    }
}
private struct AddByHand: View {
    @State private var open = false
    var body: some View {
        Button { open = true } label: { Label(L("Добавить место поиском"), systemImage: "plus") }.buttonStyle(Pill(wide: true))
            .sheet(isPresented: $open) { PickPlace { p in Importing.shared.add(p); open = false }.sheetLook(Page.find.lesson) }
    }
}

/// Поиск одного места по всему миру: нажал, и оно выбрано.
struct PickPlace: View {
    var start = ""
    var near: Coord?
    var pick: (Place) -> Void
    @State private var text = ""
    @State private var found: [Place] = []
    @State private var busy = false
    @State private var asked = false
    @FocusState private var typing: Bool
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Найти место")).title()
                TextField(L("Название и город"), text: $text).autocorrectionDisabled().submitLabel(.search).focused($typing).field("magnifyingglass")
                if busy { ProgressView().frame(maxWidth: .infinity) }
                if !found.isEmpty { VStack(spacing: 0) { ForEach(found) { p in Button { pick(p) } label: { PlaceLine(place: p, sub: p.address.isEmpty ? p.kind.title : p.address) { Image(systemName: "plus").font(.footnote.bold()).foregroundStyle(DS.mut) } }.buttonStyle(Press()) } }.padding(.horizontal, 12).padding(.vertical, 4).card(24) }
                if asked, found.isEmpty, !busy { Text(L("Ничего не нашлось. Попробуй название на местном языке.")).foregroundStyle(DS.mut) }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
        }
        .onAppear { if text.isEmpty { text = start }; if start.isEmpty { typing = true } }
        .task(id: text) {
            let q = text.trimmingCharacters(in: .whitespaces); asked = false
            guard q.count > 1 else { found = []; return }
            try? await Task.sleep(for: .milliseconds(350)); guard !Task.isCancelled else { return }
            busy = true
            var r: [Place] = []
            if let near { r = (try? await PlaceSearch.places(q, near: near)) ?? [] }
            if r.isEmpty { r = (try? await PlaceSearch.anywhere(q)) ?? [] }
            guard !Task.isCancelled else { return }
            found = Array(r.prefix(20)); busy = false; asked = true
        }
    }
}

// MARK: результат

/// Ролик рядом с итогом: по нажатию раскрывается и играет здесь же.
struct ClipHead: View {
    var clip: Clip
    var count: Int
    @State private var play = false
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if play, let e = clip.embed {
                WebPlayer(url: e).frame(height: clip.tall ? 430 : 215).frame(maxWidth: .infinity).background(.black).clipShape(.rect(cornerRadius: 20, style: .continuous))
                    .overlay(alignment: .topTrailing) { Button { withAnimation(DS.move) { play = false } } label: { Image(systemName: "arrow.down.right.and.arrow.up.left").font(.footnote.bold()).foregroundStyle(.white).frame(width: 36, height: 36).background(.black.opacity(0.55), in: .circle) }.buttonStyle(Press()).padding(10).accessibilityLabel(L("Свернуть видео")) }
                    .transition(calm ? .opacity : .scale(scale: 0.4, anchor: .topLeading).combined(with: .opacity))
            }
            HStack(spacing: 14) {
                if !play {
                    Button { withAnimation(DS.move) { play = true } } label: {
                        ZStack {
                            Color(hex: 0x26262A)
                            if let u = clip.thumb.flatMap(URL.init) { AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear }.allowsHitTesting(false) }
                            Image(systemName: "play.fill").font(.headline).foregroundStyle(.white).frame(width: 44, height: 44).background(.black.opacity(0.5), in: .circle)
                        }
                        .frame(width: 92, height: 124).clipShape(.rect(cornerRadius: 18, style: .continuous)).contentShape(.rect)
                    }
                    .buttonStyle(Press()).disabled(clip.embed == nil).accessibilityLabel(L("Смотреть ролик"))
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(clip.title.isEmpty ? L("Ролик") : clip.title).font(.subheadline.weight(.semibold)).lineLimit(play ? 2 : 4)
                    Text([clip.source.title, clip.author].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .foregroundStyle(DS.ink).padding(12).card(26)
    }
}

struct ImportResult: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var route = false
    @State private var days = 1
    /// Место перенесли в другой день руками.
    @State private var moved: [UUID: Int] = [:]
    @State private var list: UUID?
    @State private var toTrip = false
    @State private var saving = false
    private let imp = Importing.shared

    var body: some View {
        let use = imp.chosen, plan = Self.plan(use, days: days, moved: moved)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(imp.origin.title.isEmpty || imp.clip != nil ? L("Нашлось!") : imp.origin.title).title(Cluster.line(Cluster.make(imp.places))).lineLimit(2)
                if let c = imp.clip { ClipHead(clip: c, count: imp.places.count).rise() } else if imp.origin.thumb != nil { OriginFace(origin: imp.origin, places: imp.places).frame(height: 150).clipShape(.rect(cornerRadius: 26, style: .continuous)).rise() }
                if imp.places.count > 2 { Segments([(false, L("Места")), (true, L("Маршрут"))], $route.animation(DS.move)) }
                if route { itinerary(plan, use) } else { spots }
                if !imp.missing.isEmpty { Lost(names: imp.missing) }
                if !route { AddByHand() }
                Button { withAnimation(DS.move) { imp.reset() } } label: { Label(L("Начать заново"), systemImage: "arrow.counterclockwise") }.buttonStyle(Pill(wide: true))
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) { dock(use, plan) }
        .onAppear {
            #if DEBUG
            if UserDefaults.standard.string(forKey: "shot") == "foundroute" { route = true }
            #endif
            days = TripBuilder.usual(use.count); if let t = store.trip, !use.isEmpty { toTrip = use.filter { t.reach($0.coord) < 150 }.count * 2 > use.count }
        }
        .onChange(of: use.count) { days = min(max(days, TripBuilder.least(use.count)), max(1, use.count)) }
        .sensoryFeedback(.selection, trigger: imp.off)
    }

    static func plan(_ p: [Place], days k: Int, moved: [UUID: Int]) -> [[Place]] {
        var r = TripBuilder.split(p, days: k)
        for (id, d) in moved where r.indices.contains(d) { for i in r.indices { if i != d, let j = r[i].firstIndex(where: { $0.id == id }) { r[d].append(r[i].remove(at: j)); break } } }
        return r
    }

    // MARK: места по городам

    @ViewBuilder private var spots: some View {
        ScanMap(places: imp.chosen, live: false).frame(height: 190)
        ForEach(Cluster.make(imp.places)) { c in
            let ids = Set(c.places.map(\.id)), on = ids.subtracting(imp.off).count
            VStack(alignment: .leading, spacing: 4) {
                Button { withAnimation(DS.quick) { if on == ids.count { imp.off.formUnion(ids) } else { imp.off.subtract(ids) } } } label: {
                    HStack(spacing: 9) {
                        Text(c.code.map(Atlas.flag) ?? "📍").font(.title3)
                        VStack(alignment: .leading, spacing: 0) { Text(c.name).font(.headline); Text(on == ids.count ? Fmt.plural(ids.count, L("место"), L("места"), L("мест")) : L("выбрано \(on) из \(ids.count)")).font(.caption).foregroundStyle(DS.mut).contentTransition(.numericText()) }
                        Spacer()
                        Check(on: on == ids.count)
                    }
                    .frame(minHeight: 46).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityHint(L("Выбрать или снять весь город"))
                ForEach(c.places) { p in
                    Divider().padding(.leading, 74)
                    let on = !imp.off.contains(p.id)
                    Button { withAnimation(DS.quick) { if on { imp.off.insert(p.id) } else { imp.off.remove(p.id) } } } label: { FoundRow(place: p, on: on, about: imp.places.count < 25) }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 13).padding(.vertical, 7).card(26)
        }
    }

    // MARK: маршрут по дням

    @ViewBuilder private func itinerary(_ plan: [[Place]], _ use: [Place]) -> some View {
        let towns = Cluster.make(use)
        HStack {
            VStack(alignment: .leading, spacing: 1) { Text(L("Сколько дней")).font(.subheadline.weight(.semibold)); Text(towns.count > 1 ? L("Близкие места собраны в один день, городов: \(towns.count)") : L("Близкие места собраны в один день")).font(.caption).foregroundStyle(DS.mut) }
            Spacer(minLength: 6)
            Steps(title: L("Сколько дней"), value: $days, range: TripBuilder.least(use.count)...max(TripBuilder.least(use.count), min(60, max(1, use.count))))
        }
        .padding(.horizontal, 14).padding(.vertical, 10).card()
        RouteMini(days: plan, height: 200)
        ForEach(plan.indices, id: \.self) { d in
            let l = plan[d], km = zip(l, l.dropFirst()).reduce(0) { $0 + Planner.leg($1.0, $1.1).km }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(L("День \(d + 1)")).font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 11).padding(.vertical, 5).background(DS.day(d), in: .capsule)
                    Text(Cluster.make(l).map(\.name).prefix(2).joined(separator: ", ")).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text("\(Fmt.plural(l.count, L("место"), L("места"), L("мест"))), \(Fmt.km(km))").font(.caption).foregroundStyle(DS.mut).lineLimit(1).layoutPriority(1)
                }
                ForEach(l) { p in
                    PlaceLine(place: p, sub: p.kind.title, size: 46) {
                        Menu {
                            ForEach(plan.indices.filter { $0 != d }, id: \.self) { k in Button(L("В день \(k + 1)")) { withAnimation(DS.move) { moved[p.id] = k } } }
                            Button(role: .destructive) { withAnimation(DS.move) { _ = imp.off.insert(p.id) } } label: { Label(L("Не брать"), systemImage: "minus.circle") }
                        } label: { Image(systemName: "ellipsis").font(.footnote.bold()).foregroundStyle(DS.mut).frame(width: 40, height: 40).contentShape(.rect) }.accessibilityLabel(L("Перенести «\(p.name)»"))
                    }
                }
            }
            .padding(13).card(24)
        }
        .animation(DS.move, value: plan)
    }

    // MARK: сохранение

    @ViewBuilder private func dock(_ use: [Place], _ plan: [[Place]]) -> some View {
        if !use.isEmpty {
            HStack(spacing: 8) {
                Button { if route { trip(plan) } else { keep(use) } } label: {
                    if saving { ProgressView().tint(DS.onSolid) } else if route { Text(L("Создать поездку на \(Fmt.plural(plan.count, L("день"), L("дня"), L("дней")))")).contentTransition(.numericText()) } else {
                        VStack(spacing: 0) { Text(L("Сохранить: \(Fmt.plural(use.count, L("место"), L("места"), L("мест")))")).contentTransition(.numericText()); Text(target).font(.caption.weight(.medium)).opacity(0.7).contentTransition(.opacity) }
                    }
                }
                .buttonStyle(Pill(look: .dark, wide: true)).disabled(saving)
                if !route {
                    Menu {
                        if let t = store.trip { Button { toTrip = true } label: { Label(L("В поездку «\(t.title)»"), systemImage: "suitcase.rolling.fill") } }
                        Button { toTrip = false; list = nil } label: { Label(L("В новый список"), systemImage: "plus") }
                        ForEach(store.world.shelf.sorted(.recent)) { l in Button { toTrip = false; list = l.id } label: { Label(l.title, systemImage: "bookmark") } }
                    } label: { Image(systemName: toTrip ? "suitcase.rolling.fill" : "bookmark.fill").font(.body.weight(.semibold)).foregroundStyle(DS.ink).frame(width: 52, height: 48).background(DS.knob, in: .capsule).contentShape(.capsule) }
                        .accessibilityLabel(L("Куда сохранить: \(target)"))
                }
            }
            .dock()
        }
    }
    private var name: String { let t = imp.origin.title.components(separatedBy: CharacterSet(charactersIn: "📍#\n|"))[0].trimmingCharacters(in: .whitespaces); return String((t.isEmpty ? Cluster.make(imp.places).first?.name ?? L("Импорт") : t).prefix(40)) }
    private var target: String { toTrip ? store.trip.map { L("В поездку «\($0.title)»") } ?? "" : list.flatMap { id in store.world.shelf.lists.first { $0.id == id }?.title } ?? L("Новый список «\(name)»") }

    /// Источник остаётся в коллекции, ролик ещё и в ленте.
    private func clip() { if var c = imp.clip { c.places = imp.chosen; store.addClip(c) } }
    private func keep(_ use: [Place]) {
        clip()
        if toTrip, store.trip != nil {
            store.savePlaces(use, origin: imp.origin); imp.reset(); ui.page = nil; ui.shown = .trip; ui.tab = .places
        } else {
            let id = list ?? store.newList(name)
            store.keep(use, list: id, origin: imp.origin); imp.reset(); ui.shown = .shelf; ui.tab = .places; ui.page = .list(id)
        }
    }
    private func trip(_ plan: [[Place]]) {
        saving = true; clip()
        let o = imp.origin
        Task { @MainActor in await store.make(title: "", days: plan, origin: o); saving = false; imp.reset(); ui.landed() }
    }
}

/// Найденное место: фото, адрес и пара слов, если они есть.
private struct FoundRow: View {
    var place: Place
    var on: Bool
    var about: Bool
    @State private var text: String?
    @Environment(Store.self) private var store
    var body: some View {
        let known = store.world.shelf.has(place)
        HStack(spacing: 12) {
            PlacePicture(place: place).frame(width: 62, height: 62).clipShape(.rect(cornerRadius: 17, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                HStack(spacing: 4) { Image(systemName: known ? "bookmark.fill" : place.kind.icon).foregroundStyle(known ? DS.accent : place.kind.tint); Text(known ? L("Уже в коллекции") : place.address.isEmpty ? place.kind.title : place.address).lineLimit(1) }.font(.caption).foregroundStyle(DS.mut)
                if let text { Text(text).font(.caption).foregroundStyle(DS.mut).lineLimit(2).transition(.opacity) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Check(on: on)
        }
        .foregroundStyle(DS.ink).opacity(on ? 1 : 0.45).padding(.vertical, 7).contentShape(.rect)
        .task { if about, text == nil, let t = await About.of(place) { withAnimation(DS.move) { text = t.text } } }
    }
}
