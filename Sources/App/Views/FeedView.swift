import AVFoundation
import PhotosUI
import SwiftUI
import WebKit

struct FeedView: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var current: UUID?
    @State private var country: String?
    @State private var source: Clip.Source?
    @State private var kind: PlaceKind?
    @State private var places: Clip?
    @State private var browsing = false
    @State private var topic = 0
    @State private var pasting = false
    @State private var link = ""
    @State private var picked: PhotosPickerItem?
    @State private var busy = false
    @State private var gallery = false
    @State private var filtering = false
    /// Все ролики обложками. Удобно найти нужный, когда их уже много.
    @AppStorage("feedGrid") private var tiles = false
    @State private var fresh = VideoSearch.on
    @State private var search = VideoSearch()

    var body: some View {
        let mine = store.clips.filter(fits)
        let list = fresh ? search.clips : mine
        GeometryReader { o in
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            if list.isEmpty { if fresh, search.busy { ProgressView().tint(.white).controlSize(.large).frame(maxHeight: .infinity) } else { empty } } else if tiles, !fresh { wall(mine) } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(list) { c in
                            ClipPage(clip: c, active: (current ?? list.first?.id) == c.id && ui.page == nil && ui.look == nil && places == nil && !browsing, saved: store.clips.contains { $0.ref == c.ref }, head: o.safeAreaInsets.top + 54, keep: { keep(c) }) { keep(c); places = store.clips.first { $0.ref == c.ref } }
                                .containerRelativeFrame([.horizontal, .vertical]).id(c.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging).scrollPosition(id: $current).scrollIndicators(.hidden).ignoresSafeArea()
            }
            top(mine)
        }
        }
        .foregroundStyle(.white)
        .overlay { if busy { ProgressView().tint(.white).controlSize(.large).padding(30).background(.black.opacity(0.7), in: .rect(cornerRadius: 18)) } }
        .sheet(item: $places) { ClipPlaces(clipID: $0.id, trip: trip).presentationDetents([.medium, .large]).sheetLook() }
        .fullScreenCover(isPresented: $browsing) { VideoBrowser(city: trip.title, saved: Set(store.clips.map(\.ref)), topic: topic) { c in keep(c) } }
        .sheet(isPresented: $pasting) {
            LowSheet { VStack(alignment: .leading, spacing: 14) { Text(L("Ссылка на видео")).title(L("YouTube, TikTok или Instagram")); LinkField(text: $link) { pasting = false; link = ""; add(ClipLink.links(in: $0)) } } }
        }
        .onChange(of: picked) {
            guard let p = picked else { return }
            picked = nil; busy = true
            Task { @MainActor in
                if let m = try? await p.loadTransferable(type: PickedMovie.self) {
                    let c = Clip(source: .own, ref: m.name, title: trip.title, code: trip.code, date: DayText.text(store.now, tz: .current))
                    store.addClip(c); fresh = false; current = c.id
                } else { store.toast = Toast(text: L("Видео не открылось"), undo: false) }
                busy = false
            }
        }
        .task(id: trip.title) { if VideoSearch.on { await search.find(L("\(trip.title) что посмотреть")) } }
        .sensoryFeedback(.selection, trigger: current).sensoryFeedback(.success, trigger: store.clips.count)
        .onChange(of: ui.clip, initial: true) { if let c = ui.clip { country = nil; source = nil; kind = nil; fresh = false; tiles = false; current = c; ui.clip = nil } }
    }

    private func keep(_ c: Clip) {
        guard !store.clips.contains(where: { $0.ref == c.ref }) else { return }
        var x = c; x.code = trip.code; x.date = DayText.text(store.now, tz: .current)
        store.addClip(x)
    }
    private func add(_ links: [URL]) {
        guard !links.isEmpty else { store.toast = Toast(text: L("Здесь нет ссылки"), undo: false); return }
        busy = true
        Task { @MainActor in
            let n = await store.addClips(links, trip: trip)
            busy = false
            if n == 0 { store.toast = Toast(text: L("Это не ролик YouTube, TikTok или Instagram"), undo: false) } else { fresh = false; current = store.clips.first?.id }
        }
    }

    private func top(_ mine: [Clip]) -> some View {
        HStack(spacing: 8) {
            if VideoSearch.on {
                HStack(spacing: 2) { tab(L("Для тебя"), true); tab(L("Моё"), false) }.padding(3).background(.black.opacity(0.35), in: .capsule)
            } else if !store.clips.isEmpty { Text(L("Лента")).font(.title2.bold()).tracking(-0.5) }
            Spacer(minLength: 0)
            if !fresh, !store.clips.isEmpty { round(tiles ? "rectangle.portrait.fill" : "square.grid.2x2.fill", tiles ? L("Листать по одному") : L("Показать сеткой")) { withAnimation(DS.move) { tiles.toggle() } } }
            if !fresh, !store.clips.isEmpty { filter }
            round("magnifyingglass", L("Искать видео")) { browsing = true }
            Menu {
                Button { pasting = true } label: { Label(L("Вставить ссылку"), systemImage: "link") }
                Button { gallery = true } label: { Label(L("Моё видео"), systemImage: "photo.on.rectangle") }
            } label: { Image(systemName: "plus").font(.subheadline.weight(.semibold)).frame(width: 38, height: 38).background(.white.opacity(0.14), in: .circle) }.accessibilityLabel(L("Добавить видео"))
        }
        .padding(.horizontal, 14).frame(height: 50)
        .photosPicker(isPresented: $gallery, selection: $picked, matching: .videos)
    }
    private func tab(_ t: String, _ v: Bool) -> some View {
        Button { withAnimation(DS.quick) { fresh = v; current = nil } } label: { Text(t).font(.footnote.weight(.semibold)).foregroundStyle(fresh == v ? Color(hex: 0x14161B) : .white).padding(.horizontal, 13).frame(height: 30).background(fresh == v ? .white : .clear, in: .capsule) }.accessibilityAddTraits(fresh == v ? .isSelected : [])
    }
    private func round(_ i: String, _ t: String, _ go: @escaping () -> Void) -> some View { Button(action: go) { Image(systemName: i).font(.subheadline.weight(.semibold)).frame(width: 38, height: 38).background(.white.opacity(0.14), in: .circle) }.buttonStyle(Press()).accessibilityLabel(t) }

    /// Обложки по странам: нажал, и лента открылась на этом ролике.
    private func wall(_ l: [Clip]) -> some View {
        let groups = Dictionary(grouping: l) { $0.code ?? $0.places.lazy.compactMap { Atlas.country(at: $0.coord) }.first ?? "" }.sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(groups, id: \.key) { k, l in
                    HStack { Text(k.isEmpty ? L("Без места") : "\(Atlas.flag(k)) \(Atlas.name(k))").font(.headline); Spacer(); Text("\(l.count)").font(.subheadline).monospacedDigit().foregroundStyle(.white.opacity(0.6)) }.padding(.top, 8)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach(l) { c in
                            Button { withAnimation(DS.move) { tiles = false }; current = c.id } label: { tile(c) }.buttonStyle(Press())
                                .contextMenu {
                                    Button { places = c } label: { Label(L("Места из ролика"), systemImage: "mappin.and.ellipse") }
                                    if let p = c.page { ShareLink(item: p) }
                                    Button(role: .destructive) { store.removeClip(c.id) } label: { Label(L("Убрать из ленты"), systemImage: "trash") }
                                }
                        }
                    }
                }
            }
            .padding(.horizontal, 14).padding(.top, 54).padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
        .mask(alignment: .top) { VStack(spacing: 0) { Color.clear.frame(height: 48); LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 12); Color.black }.ignoresSafeArea(edges: .bottom) }
    }
    private func tile(_ c: Clip) -> some View {
        Color(hex: 0x1B1B1F).aspectRatio(0.66, contentMode: .fit)
            .overlay { ClipCover(clip: c) }
            .overlay { LinearGradient(colors: [.clear, .clear, .black.opacity(0.78)], startPoint: .top, endPoint: .bottom) }
            .overlay(alignment: .topTrailing) { if !c.places.isEmpty { HStack(spacing: 3) { Image(systemName: "mappin"); Text("\(c.places.count)").monospacedDigit() }.font(.caption2.bold()).foregroundStyle(Color(hex: 0x14161B)).padding(.horizontal, 7).frame(height: 21).background(.white, in: .capsule).padding(6) } }
            .overlay(alignment: .bottomLeading) { Text(c.title.isEmpty ? c.source.title : c.title).font(.caption2.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading).padding(8) }
            .foregroundStyle(.white).clipShape(.rect(cornerRadius: 16, style: .continuous)).contentShape(.rect)
    }

    /// Все фильтры в одной кнопке.
    private var filter: some View {
        let codes = Set(store.clips.flatMap { c in [c.code].compactMap { $0 } + c.places.compactMap { Atlas.country(at: $0.coord) } }).sorted { Atlas.name($0) < Atlas.name($1) }
        let kinds = PlaceKind.allCases.filter { k in store.clips.contains { $0.places.contains { $0.kind == k } } }, on = country != nil || source != nil || kind != nil
        return Button { filtering = true } label: { Image(systemName: "line.3.horizontal.decrease").font(.subheadline.weight(.semibold)).foregroundStyle(on ? Color(hex: 0x14161B) : .white).frame(width: 38, height: 38).background(on ? .white : .white.opacity(0.14), in: .circle) }.buttonStyle(Press()).accessibilityLabel(L("Фильтр"))
            .sheet(isPresented: $filtering) {
                LowSheet {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(L("Показать")).title(on ? L("Подходит: \(left)") : L("Все ролики: \(store.clips.count)"))
                        choice(L("Откуда"), [(nil, L("Все"), nil)] + [Clip.Source.own, .youtube, .tiktok, .instagram].filter { s in store.clips.contains { $0.source == s } }.map { ($0, $0.title, nil) }, $source)
                        if codes.count > 1 { choice(L("Страна"), [(nil, L("Все страны"), nil)] + codes.map { ($0, "\(Atlas.flag($0)) \(Atlas.name($0))", nil) }, $country) }
                        if !kinds.isEmpty { choice(L("Что в ролике"), [(nil, L("Всё подряд"), nil)] + kinds.map { ($0, $0.title, $0.icon) }, $kind) }
                        HStack(spacing: 8) {
                            if on { Button(L("Сбросить")) { withAnimation(DS.quick) { country = nil; source = nil; kind = nil } }.buttonStyle(Pill(wide: true)) }
                            Button(L("Готово")) { filtering = false }.buttonStyle(Pill(look: .dark, wide: true))
                        }
                    }
                    .sensoryFeedback(.selection, trigger: "\(country ?? "")\(source?.rawValue ?? "")\(kind?.rawValue ?? "")")
                }
            }
    }

    private var left: Int { store.clips.filter(fits).count }
    private func fits(_ c: Clip) -> Bool { (country == nil || c.code == country || c.places.contains { Atlas.country(at: $0.coord) == country }) && (source == nil || c.source == source) && (kind == nil || c.places.contains { $0.kind == kind }) }
    private func choice<T: Hashable>(_ t: String, _ all: [(T?, String, String?)], _ on: Binding<T?>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Head(t)
            Wrap(gap: 8, line: 8) { ForEach(all, id: \.1) { x in Chip(title: x.1, icon: x.2, on: on.wrappedValue == x.0) { withAnimation(DS.quick) { on.wrappedValue = x.0 } } } }
        }
    }

    private var empty: some View {
        VStack(spacing: 14) {
            if store.clips.isEmpty || fresh {
                Text(L("Твоя лента путешествий")).font(.title2.bold()).tracking(-0.5)
                Text(L("Сохраняй ролики о местах и листай их здесь. Из подписи приложение достанет места и поставит в план.")).font(.subheadline).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                    ForEach(Array(VideoBrowser.topics.prefix(4).enumerated()), id: \.offset) { i, t in
                        let art = trip.places.filter { [[.sight, .view], [.food, .cafe], [.view, .nature], [.museum, .shop]][i].contains($0.kind) }
                        Button { topic = i; browsing = true } label: {
                            ZStack {
                                Color(hex: [0x7A2E5C, 0xA34A06, 0x1463B5, 0x4338B8][i])
                                if let p = art.dropFirst(i == 2 ? 1 : 0).first ?? art.first { PlacePicture(place: p) }
                                LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                                Image(systemName: "play.fill").font(.footnote).frame(width: 34, height: 34).background(.white.opacity(0.22), in: .circle).background(.ultraThinMaterial, in: .circle).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(10)
                                Text(LocalWord.upper(t)).font(.headline).multilineTextAlignment(.leading).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(12)
                            }
                            .foregroundStyle(.white).frame(height: 138).clipShape(.rect(cornerRadius: 24, style: .continuous)).contentShape(.rect)
                        }
                        .buttonStyle(Press()).rise(i)
                    }
                }
                .padding(.top, 4)
                Button { topic = 0; browsing = true } label: { Label(L("Найти видео: \(trip.title)"), systemImage: "magnifyingglass") }.buttonStyle(Pill(look: .white, wide: true)).padding(.top, 4)
                HStack(spacing: 8) {
                    Button { pasting = true } label: { Label(L("Ссылка"), systemImage: "link") }.buttonStyle(Pill(look: .clear, wide: true))
                    Button { gallery = true } label: { Label(L("Моё видео"), systemImage: "photo.on.rectangle") }.buttonStyle(Pill(look: .clear, wide: true))
                }
                Text(L("Ещё можно нажать «Поделиться» в YouTube, TikTok или Instagram и выбрать Daleko.")).font(.caption).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center).padding(.top, 4)
            } else { Text(L("Таких видео нет")).font(.title3.bold()); Button(L("Показать все")) { country = nil; source = nil; kind = nil }.buttonStyle(Pill(look: .clear)) }
        }
        .padding(.horizontal, 20).padding(.top, 60).padding(.bottom, 60).frame(maxHeight: .infinity)
    }
}

/// Обложка ролика. Ссылки TikTok и Instagram на картинку живут пару дней, поэтому храним копию, а старую спрашиваем заново.
struct ClipCover: View {
    var clip: Clip
    var fill = true
    @State private var image: UIImage?
    private static let dir: URL = { let d = URL.cachesDirectory.appending(path: "Covers"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return d }()
    var body: some View {
        Color.clear.overlay {
            if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: fill ? .fill : .fit).allowsHitTesting(false).transition(.opacity) } else { Image(systemName: "play.rectangle.fill").font(.title3).foregroundStyle(.white.opacity(0.25)) }
        }
        .clipped()
        .task(id: clip.ref) {
            let f = Self.dir.appending(path: clip.ref.filter { $0.isLetter || $0.isNumber || "-_".contains($0) } + ".jpg")
            if let i = await Media.image(at: f, size: 700) { image = i; return }
            if clip.source == .own {
                let g = AVAssetImageGenerator(asset: AVURLAsset(url: Media.dir.appending(path: clip.ref))); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 700, height: 700)
                if let c = try? await g.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image { withAnimation { image = UIImage(cgImage: c) } }
                return
            }
            var d: Data?
            // У обычной обложки YouTube чёрные полосы сверху и снизу, у этих их нет.
            if clip.source == .youtube { for n in ["maxresdefault", "hq720", "mqdefault"] where d == nil { d = await Self.load("https://i.ytimg.com/vi/\(clip.ref)/\(n).jpg") } }
            if d == nil { d = await Self.load(clip.thumb) }
            if d == nil, let p = clip.page { d = await Self.load(await ClipLoader.load(p)?.thumb) }
            guard let d, let i = await Heavy.decode({ Media.shrink(d, to: 700) }), !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { image = i }
            try? i.jpegData(compressionQuality: 0.85)?.write(to: f)
        }
    }
    private static func load(_ s: String?) async -> Data? {
        guard let u = s.flatMap(URL.init), let (d, r) = try? await URLSession.shared.data(for: URLRequest(url: u, timeoutInterval: 12)), (r as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return d
    }
}

/// Один ролик: видео целиком в своей рамке, действия рядом, подпись и места под ним.
/// Поверх плеера ничего не лежит: у TikTok и YouTube там свои автор, лайки и кнопки.
struct ClipPage: View {
    var clip: Clip
    var active: Bool
    var saved: Bool
    /// Сколько занимает шапка вместе с вырезом экрана.
    var head: CGFloat = 60
    /// Отступ снизу под панель вкладок.
    var foot: CGFloat = 84
    var keep: () -> Void
    var show: () -> Void
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.openURL) private var openURL
    @State private var full = false
    @State private var remote = Remote()

    var body: some View {
        GeometryReader { g in
            let info: CGFloat = 104, room = max(200, g.size.height - head - foot - info), side: CGFloat = 52
            let w = clip.tall ? min(g.size.width - 10 - 8 - side - 8, room * 9 / 16) : g.size.width - 20, h = clip.tall ? min(room, max(w * 16 / 9, 420)) : w * 9 / 16
            ZStack(alignment: .top) {
                ClipCover(clip: clip).frame(width: g.size.width, height: g.size.height).blur(radius: 46, opaque: true).overlay(.black.opacity(0.5)).clipped()
                VStack(spacing: 0) {
                    if clip.tall {
                        HStack(alignment: .bottom, spacing: 8) { player(w, h); VStack(spacing: 14) { actions }.frame(width: side) }.frame(maxWidth: .infinity).frame(height: room)
                    } else {
                        VStack(spacing: 16) { player(w, h); HStack(alignment: .top, spacing: 22) { actions } }.frame(maxWidth: .infinity).frame(height: room)
                    }
                    caption.frame(height: info, alignment: .top)
                }
                .padding(.top, head)
            }
            .foregroundStyle(.white)
        }
    }

    private func player(_ w: CGFloat, _ h: CGFloat) -> some View {
        ZStack {
            Color.black
            ClipCover(clip: clip, fill: clip.tall)
            if active { if let e = clip.embed { if clip.remote { small(w, h) { Reel(url: e, remote: remote) } } else { WebPlayer(url: e) } } else { OwnPlayer(file: clip.ref) } }
        }
        .frame(width: w, height: h).clipShape(.rect(cornerRadius: 22, style: .continuous))
    }

    /// Плеер TikTok не умещается в рамку уже 325 точек и съезжает. Рисуем его крупнее и уменьшаем целиком.
    private func small<V: View>(_ w: CGFloat, _ h: CGFloat, @ViewBuilder _ v: () -> V) -> some View {
        let k = max(1, 336 / w, 598 / h)
        return v().frame(width: w * k, height: h * k).scaleEffect(1 / k).frame(width: w, height: h)
    }

    @ViewBuilder private var actions: some View {
        if clip.remote { act(remote.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", L("Звук")) { remote.sound() }.accessibilityLabel(remote.muted ? L("Включить звук") : L("Выключить звук")) }
        act("mappin.and.ellipse", clip.places.isEmpty ? L("Места") : "\(clip.places.count)", on: true, show).accessibilityLabel(clip.places.isEmpty ? L("Достать места") : Fmt.plural(clip.places.count, L("место"), L("места"), L("мест")))
        if clip.source != .own || !saved { act(saved ? "bookmark.fill" : "bookmark", saved ? L("В ленте") : L("Сохранить"), tint: saved ? DS.sun : .white, keep).disabled(saved) }
        if let p = clip.page { ShareLink(item: p) { face("paperplane.fill", L("Отдать")) }.buttonStyle(Press()) }
        Menu {
            if let p = clip.page { Button { openURL(p) } label: { Label(L("Открыть в \(clip.source.title)"), systemImage: "arrow.up.right.square") } }
            if saved { Button(role: .destructive) { if let i = store.clips.first(where: { $0.ref == clip.ref })?.id { store.removeClip(i) } } label: { Label(L("Убрать из ленты"), systemImage: "trash") } }
        } label: { face("ellipsis", L("Ещё")) }.accessibilityLabel(L("Действия с видео"))
    }
    private func act(_ i: String, _ t: String, on: Bool = false, tint: Color = .white, _ go: @escaping () -> Void) -> some View { Button(action: go) { face(i, t, on: on, tint: tint) }.buttonStyle(Press()) }
    private func face(_ i: String, _ t: String, on: Bool = false, tint: Color = .white) -> some View {
        VStack(spacing: 4) {
            Image(systemName: i).font(.body.weight(.semibold)).contentTransition(.symbolEffect(.replace)).foregroundStyle(on ? Color(hex: 0x14161B) : tint).frame(width: 46, height: 46).background(on ? .white : .white.opacity(0.16), in: .circle)
            Text(t).font(.system(size: 10, weight: .semibold)).monospacedDigit().foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
        }
        .contentShape(.rect)
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 1) {
                Text(clip.title.isEmpty ? clip.source.title : clip.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text([clip.author, clip.source.title].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            }
            .contentShape(.rect).onTapGesture { full = true }.padding(.horizontal, 16)
            if clip.places.isEmpty {
                Button(action: show) { Label(L("Достать места из подписи"), systemImage: "sparkle.magnifyingglass").font(.footnote.weight(.semibold)).padding(.horizontal, 14).frame(height: 40).background(.white.opacity(0.16), in: .capsule).contentShape(.capsule) }.buttonStyle(Press()).padding(.horizontal, 16)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 7) {
                        ForEach(clip.places) { p in
                            Button { ui.look = p } label: {
                                HStack(spacing: 7) { PlacePicture(place: p).frame(width: 30, height: 30).clipShape(.circle); Text(p.name).font(.footnote.weight(.semibold)).lineLimit(1) }
                                    .padding(.leading, 5).padding(.trailing, 13).frame(height: 40).background(.white.opacity(0.16), in: .capsule).contentShape(.capsule)
                            }
                            .buttonStyle(Press())
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
        .sheet(isPresented: $full) { LowSheet { VStack(alignment: .leading, spacing: 10) { Text(clip.author.isEmpty ? clip.source.title : clip.author).title(clip.source.title); Text(clip.title).font(.body).textSelection(.enabled) } } }
    }
}

/// Пауза, звук и время вертикального ролика. Команды площадок описаны в их справке для встроенного плеера.
@MainActor @Observable final class Remote: NSObject, WKScriptMessageHandler {
    /// Звук включён или выключен сразу для всей ленты.
    private static var quiet = false
    private(set) var paused = false
    private(set) var muted = Remote.quiet
    private(set) var part = 0.0
    @ObservationIgnored weak var web: WKWebView?
    /// Новый показ ролика начинается с игры и с нуля.
    func fresh(_ w: WKWebView) { web = w; paused = false; part = 0; muted = Self.quiet }
    func toggle() { paused.toggle(); run("go('\(paused ? "pause" : "play")')") }
    func sound() { muted.toggle(); Self.quiet = muted; run("go('\(muted ? "mute" : "unMute")')") }
    private func run(_ s: String) { web?.evaluateJavaScript(s) }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        if let p = m.body as? Double { part = min(1, max(0, p)) } else if m.body as? String == "ready" { run("go('\(muted ? "mute" : "unMute")')") }
    }
    static let script = """
    var f=document.querySelector('iframe'),yt=f.src.indexOf('youtube')>0;
    function go(t){var y={play:'playVideo',pause:'pauseVideo',mute:'mute',unMute:'unMute'};
      yt?f.contentWindow.postMessage(JSON.stringify({event:'command',func:y[t],args:[]}),'*'):f.contentWindow.postMessage({type:t,value:null,'x-tiktok-player':true},'*')}
    function say(x){try{webkit.messageHandlers.clip.postMessage(x)}catch(e){}}
    f.addEventListener('load',function(){if(yt)f.contentWindow.postMessage(JSON.stringify({event:'listening',id:1}),'*')});
    addEventListener('message',function(e){var d=e.data;if(typeof d=='string'){try{d=JSON.parse(d)}catch(x){return}}if(!d)return;
      if(d.type=='onPlayerReady'||d.event=='onReady'||d.event=='initialDelivery')say('ready');
      if(d.type=='onCurrentTime'&&d.value&&d.value.duration)say(d.value.currentTime/d.value.duration);
      if(d.event=='infoDelivery'&&d.info&&d.info.currentTime!=null){if(d.info.duration)window.long=d.info.duration;if(window.long)say(d.info.currentTime/window.long)}});
    """
}

struct WebPlayer: UIViewRepresentable {
    var url: String
    var remote: Remote?
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        if let remote { c.userContentController.add(remote, name: "clip") }
        let w = WKWebView(frame: .zero, configuration: c)
        w.isOpaque = false; w.backgroundColor = .black
        w.scrollView.isScrollEnabled = false
        w.scrollView.contentInsetAdjustmentBehavior = .never
        // Касания берёт лента: взмах листает, нажатие ставит на паузу.
        w.isUserInteractionEnabled = remote == nil
        if let remote { Task { @MainActor in remote.fresh(w) } }
        // Площадки проверяют, какое приложение встроило плеер: передаём свой адрес.
        w.loadHTMLString("""
        <!doctype html><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><meta name="referrer" content="strict-origin-when-cross-origin">
        <style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style>
        <iframe src="\(url)" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe>
        \(remote == nil ? "" : "<script>\(Remote.script)</script>")
        """, baseURL: URL(string: "https://com.stanislav.travelapp"))
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) {}
    static func dismantleUIView(_ w: WKWebView, coordinator: ()) { w.configuration.userContentController.removeAllScriptMessageHandlers(); w.stopLoading(); w.loadHTMLString("", baseURL: nil) }
}

/// Вертикальный ролик площадки с нашими паузой и полоской времени.
private struct Reel: View {
    var url: String
    var remote: Remote
    var body: some View {
        WebPlayer(url: url, remote: remote)
            .overlay {
                Color.clear.contentShape(.rect).onTapGesture { remote.toggle() }
                    .accessibilityElement().accessibilityLabel(remote.paused ? L("Играть") : L("Пауза")).accessibilityAddTraits(.isButton)
            }
            .overlay { if remote.paused { Image(systemName: "play.fill").font(.title).frame(width: 66, height: 66).background(.black.opacity(0.45), in: .circle).allowsHitTesting(false).transition(.scale(scale: 0.7).combined(with: .opacity)) } }
            .overlay(alignment: .bottom) { GeometryReader { g in Capsule().fill(.white).frame(width: g.size.width * remote.part) }.frame(height: 3).background(.white.opacity(0.25)).allowsHitTesting(false).animation(.linear(duration: 0.25), value: remote.part) }
            .animation(DS.quick, value: remote.paused)
    }
}

private struct OwnPlayer: View {
    var file: String
    @State private var player: AVQueuePlayer?
    @State private var looper: AVPlayerLooper?
    @State private var paused = false
    var body: some View {
        ZStack {
            if let player { Layer(player: player) }
            if paused { Image(systemName: "play.fill").font(.system(size: 40)).shadow(radius: 10) }
        }
        .contentShape(.rect)
        .onTapGesture { paused.toggle(); if paused { player?.pause() } else { player?.play() } }
        .onAppear {
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            let q = AVQueuePlayer()
            looper = AVPlayerLooper(player: q, templateItem: AVPlayerItem(url: Media.dir.appending(path: file)))
            player = q; q.play()
        }
        .onDisappear { player?.pause(); looper = nil; player = nil }
        .accessibilityElement().accessibilityLabel(L("Моё видео")).accessibilityAddTraits(.isButton)
    }
    private struct Layer: UIViewRepresentable {
        var player: AVPlayer
        final class V: UIView { override class var layerClass: AnyClass { AVPlayerLayer.self } }
        func makeUIView(context: Context) -> V { let v = V(); (v.layer as? AVPlayerLayer)?.player = player; (v.layer as? AVPlayerLayer)?.videoGravity = .resizeAspect; return v }
        func updateUIView(_ v: V, context: Context) { (v.layer as? AVPlayerLayer)?.player = player }
    }
}

/// Поиск роликов. С ключом YouTube показываем обложки сеткой, без ключа страницу YouTube, а сам ролик всегда открывается нашим плеером.
struct VideoBrowser: View {
    var city: String
    var saved: Set<String>
    @State var topic = 0
    var save: (Clip) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var url: URL?
    @State private var text = ""
    @State private var load = 0
    @State private var back = 0
    @State private var playing: Clip?
    @State private var kept = Set<String>()
    @State private var search = VideoSearch()
    static var topics: [String] { [L("что посмотреть"), L("где поесть"), L("смотровые площадки"), L("необычные места"), L("бесплатно"), L("за 1 день"), L("пляжи")] }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                // У страницы YouTube своя строка поиска, вторую сверху не ставим.
                if !VideoSearch.on { Text(city.isEmpty ? L("Видео") : L("Видео: \(city)")).font(.title2.bold()).tracking(-0.5).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading) } else { HStack(spacing: 8) { Image(systemName: "magnifyingglass").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut); TextField(L("Что посмотреть"), text: $text).submitLabel(.search).autocorrectionDisabled().onSubmit { topic = -1; go() } }.padding(.horizontal, 13).frame(minHeight: 40).track(.capsule) }
                Button { dismiss() } label: { Image(systemName: "xmark").font(.footnote.bold()).frame(width: 38, height: 38).track(.circle) }.buttonStyle(Press()).accessibilityLabel(L("Закрыть"))
            }
            .padding(.horizontal, 14)
            ScrollView(.horizontal) { HStack(spacing: 7) { ForEach(Self.topics.indices, id: \.self) { i in Chip(title: LocalWord.upper(Self.topics[i]), on: topic == i) { topic = i; text = "\(city) \(Self.topics[i])"; go() } } }.padding(.horizontal, 14) }.scrollIndicators(.hidden)
            if VideoSearch.on { grid } else { Browser(start: address, load: load, back: back, url: $url).ignoresSafeArea(edges: .bottom) }
        }
        .foregroundStyle(DS.ink).padding(.top, 8).background(DS.page).preferredColorScheme(Prefs.shared.dark ? .dark : .light)
        .onAppear { if text.isEmpty { text = "\(city) \(Self.topics[max(0, topic)])"; go() } }
        .onChange(of: url) {
            // Открыли ролик на странице: показываем его своим плеером, а страницу возвращаем к списку.
            guard !VideoSearch.on, playing == nil, let u = url, case .clip(let s, let id, let tall)? = ClipLink.parse(u) else { return }
            back += 1
            playing = Clip(source: s, ref: id, thumb: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg", tall: tall)
            Task { @MainActor in if let c = await ClipLoader.load(u), playing?.ref == id { playing?.title = c.title; playing?.author = c.author } }
        }
        .fullScreenCover(item: $playing) { p in
            let c = playing ?? p
            ZStack(alignment: .topLeading) {
                Color.black.ignoresSafeArea()
                ClipPage(clip: c, active: true, saved: saved.contains(c.ref) || kept.contains(c.ref), foot: 20, keep: { kept.insert(c.ref); save(c) }) { kept.insert(c.ref); save(c) }
                Button { playing = nil } label: { Image(systemName: "chevron.down").font(.subheadline.bold()).foregroundStyle(.white).frame(width: 38, height: 38).background(.black.opacity(0.4), in: .circle) }.padding(14).accessibilityLabel(L("Закрыть"))
            }
        }
        .sensoryFeedback(.success, trigger: kept)
    }

    private func go() { if VideoSearch.on { Task { await search.find(text) } } else { load += 1 } }
    private var address: URL? { URL(string: "https://m.youtube.com/results?search_query=\(text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")") }

    private var grid: some View {
        ScrollView {
            if search.busy { ProgressView().padding(40) }
            if search.failed { Text(L("Поиск не ответил. Попробуй позже.")).foregroundStyle(DS.mut).padding(40) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(search.clips) { c in
                    Button { playing = c } label: {
                        Color.black.aspectRatio(0.62, contentMode: .fit)
                            .overlay { AsyncImage(url: c.thumb.flatMap(URL.init)) { $0.resizable().scaledToFill().allowsHitTesting(false) } placeholder: { DS.fill } }
                            .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 1) { Text(c.title).font(.caption.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading); Text(c.author).font(.caption2).opacity(0.8).lineLimit(1) }.foregroundStyle(.white).padding(10).frame(maxWidth: .infinity, alignment: .leading).background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)) }
                            .clipShape(.rect(cornerRadius: 16))
                    }
                    .buttonStyle(Press())
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 30)
        }
        .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
    }

    private struct Browser: UIViewRepresentable {
        var start: URL?
        var load: Int
        var back: Int
        @Binding var url: URL?
        func makeCoordinator() -> C { C() }
        func makeUIView(context: Context) -> WKWebView {
            let c = WKWebViewConfiguration(); c.allowsInlineMediaPlayback = true
            let w = WKWebView(frame: .zero, configuration: c)
            // Пока сайт грузится, фон страницы, а не белая вспышка.
            w.isOpaque = false; w.backgroundColor = UIColor(DS.page); w.scrollView.backgroundColor = UIColor(DS.page)
            w.allowsBackForwardNavigationGestures = true
            w.navigationDelegate = context.coordinator
            // Эти сайты меняют адрес без загрузки страницы, поэтому следим за самим адресом.
            context.coordinator.watch = w.observe(\.url, options: [.new]) { v, _ in DispatchQueue.main.async { url = v.url } }
            return w
        }
        func updateUIView(_ w: WKWebView, context: Context) {
            if context.coordinator.back != back { context.coordinator.back = back; w.pauseAllMediaPlayback(); if w.canGoBack { w.goBack() } }
            guard context.coordinator.done != load, let start else { return }
            context.coordinator.done = load
            w.load(URLRequest(url: start))
        }
        final class C: NSObject, WKNavigationDelegate {
            var watch: NSKeyValueObservation?
            var done = 0
            var back = 0
            /// Остаёмся в браузере: ссылки вида tiktok:// в другие приложения не уводят.
            func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy { ["http", "https", "about"].contains(a.request.url?.scheme ?? "") ? .allow : .cancel }
        }
    }
}

/// Места из ролика.
struct ClipPlaces: View {
    var clipID: UUID
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var chosen = Set<UUID>()
    @State private var text = ""
    @State private var busy = false
    @State private var note: String?

    var body: some View {
        let clip = store.clips.first { $0.id == clipID }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Места из ролика")).title()
                if let c = clip, !c.title.isEmpty { Text(c.title).font(.footnote).foregroundStyle(DS.mut).lineLimit(4) }
                if busy { ProgressView(L("Ищу места на карте")).frame(maxWidth: .infinity).padding(8) }
                if let note { Text(note).font(.footnote).foregroundStyle(DS.mut) }
                ForEach(clip?.places ?? []) { p in
                    let on = chosen.contains(p.id)
                    HStack(spacing: 12) {
                        Button { if on { chosen.remove(p.id) } else { chosen.insert(p.id) } } label: {
                            HStack(spacing: 12) {
                                PlacePicture(place: p).frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 12))
                                VStack(alignment: .leading, spacing: 3) { Text(p.name).font(.subheadline.weight(.semibold)); Text(p.address.isEmpty ? p.kind.title : p.address).font(.caption).foregroundStyle(DS.mut).lineLimit(1) }
                                Spacer(minLength: 0)
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? DS.ink : DS.mut)
                            }
                            .multilineTextAlignment(.leading).contentShape(.rect)
                        }
                        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                    }
                    .contextMenu { Button(role: .destructive) { store.changeClip(clipID) { $0.places.removeAll { $0.id == p.id } } } label: { Label(L("Убрать"), systemImage: "trash") } }
                }
                HStack { TextField(L("Добавить место из видео"), text: $text).submitLabel(.search).onSubmit(find); Button(action: find) { Image(systemName: "arrow.right.circle.fill").font(.title3).foregroundStyle(DS.ink).frame(width: 44, height: 44) }.accessibilityLabel(L("Найти место")) }.padding(.leading, 16).frame(minHeight: 46).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous))
                if (clip?.places ?? []).isEmpty, !busy {
                    HStack(spacing: 12) {
                        Text(L("Скопируй подпись ролика, места найдутся сами.")).font(.caption).foregroundStyle(DS.mut).frame(maxWidth: .infinity, alignment: .leading)
                        PasteKey(look: .soft) { read($0) }
                    }
                }
                if !chosen.isEmpty, let c = clip {
                    let list = c.places.filter { chosen.contains($0.id) }
                    Button(L("В «Места» поездки: \(list.count)")) { store.savePlaces(list); dismiss() }.buttonStyle(Pill(look: .dark, wide: true))
                    Button(L("В коллекцию")) { store.keep(list); dismiss() }.buttonStyle(Pill(wide: true))
                    if list.count > 1 { Button(L("Собрать план по дням")) { ui.draft = Draft(title: "", places: list); dismiss(); Task { @MainActor in try? await Task.sleep(for: .milliseconds(600)); ui.page = .build } }.buttonStyle(Pill(wide: true)) }
                    if list.count == 1 { Button(L("В план, день \(ui.day + 1)")) { store.plan(list[0], day: ui.day); dismiss() }.buttonStyle(Pill(wide: true)) }
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .task {
            guard let c = clip else { return }
            chosen = Set(c.places.map(\.id))
            guard c.places.isEmpty else { return }
            guard !ClipLink.names(in: c.title).isEmpty else { note = c.source == .own ? L("Отметь, где снято.") : L("В подписи названий не видно. Впиши место, которое показали в ролике."); return }
            busy = true
            let r = await ClipLoader.places(c.title, near: ui.spot(store) ?? trip.center)
            busy = false
            if r.isEmpty { note = L("Названия из подписи на карте не нашлись. Впиши место сам.") } else { store.changeClip(clipID) { $0.places = r }; chosen = Set(r.map(\.id)) }
        }
    }

    /// Места из вставленной подписи. Заодно подпись остаётся у ролика.
    private func read(_ t: String) {
        guard !ClipLink.names(in: t).isEmpty else { note = L("В этом тексте названий не видно. Впиши место сам."); return }
        busy = true; note = nil
        store.changeClip(clipID) { if $0.title.isEmpty { $0.title = t.trimmingCharacters(in: .whitespacesAndNewlines) } }
        Task { @MainActor in
            let r = await ClipLoader.places(t, near: ui.spot(store) ?? trip.center)
            busy = false
            if r.isEmpty { note = L("Названия из подписи на карте не нашлись. Впиши место сам.") } else { store.changeClip(clipID) { $0.places = r }; chosen = Set(r.map(\.id)) }
        }
    }

    private func find() {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard q.count > 1 else { return }
        busy = true; note = nil
        Task { @MainActor in
            var p = (try? await PlaceSearch.places(q, near: ui.spot(store) ?? trip.center))?.first
            if p == nil { p = (try? await PlaceSearch.anywhere(q))?.first }
            busy = false
            if let p { store.changeClip(clipID) { $0.places.append(p) }; chosen.insert(p.id); text = "" } else { note = L("Ничего не нашлось. Попробуй название на местном языке.") }
        }
    }
}
