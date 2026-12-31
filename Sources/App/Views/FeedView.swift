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
    @State private var picked: PhotosPickerItem?
    @State private var busy = false
    @State private var gallery = false
    @State private var filtering = false
    @State private var fresh = VideoSearch.on
    @State private var search = VideoSearch()

    var body: some View {
        let mine = store.clips.filter(fits)
        let list = fresh ? search.clips : mine
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            if list.isEmpty { if fresh, search.busy { ProgressView().tint(.white).controlSize(.large).frame(maxHeight: .infinity) } else { empty } } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(list) { c in
                            ClipPage(clip: c, active: (current ?? list.first?.id) == c.id && ui.page == nil && places == nil && !browsing, saved: store.clips.contains { $0.ref == c.ref }, keep: { keep(c) }) { keep(c); places = store.clips.first { $0.ref == c.ref } }
                                .containerRelativeFrame([.horizontal, .vertical]).id(c.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging).scrollPosition(id: $current).scrollIndicators(.hidden).ignoresSafeArea()
            }
            top(mine)
        }
        .foregroundStyle(.white)
        .overlay { if busy { ProgressView().tint(.white).controlSize(.large).padding(30).background(.black.opacity(0.7), in: .rect(cornerRadius: 18)) } }
        .sheet(item: $places) { ClipPlaces(clipID: $0.id, trip: trip).presentationDetents([.medium, .large]).sheetLook() }
        .fullScreenCover(isPresented: $browsing) { VideoBrowser(city: trip.title, saved: Set(store.clips.map(\.ref)), topic: topic) { c in keep(c) } }
        .alert(L("Ссылка на видео"), isPresented: $pasting) { PasteAlert { add(ClipLink.links(in: $0)) } } message: { Text(L("YouTube, TikTok или Instagram")) }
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
        .onChange(of: ui.clip, initial: true) { if let c = ui.clip { country = nil; source = nil; kind = nil; fresh = false; current = c; ui.clip = nil } }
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
            } else if !store.clips.isEmpty { Text(L("Моя лента")).font(.headline).shadow(radius: 6) }
            Spacer(minLength: 0)
            if !fresh, !store.clips.isEmpty { filter }
            round("magnifyingglass", L("Искать видео")) { browsing = true }
            Menu {
                Button { pasting = true } label: { Label(L("Вставить ссылку"), systemImage: "link") }
                Button { gallery = true } label: { Label(L("Моё видео"), systemImage: "photo.on.rectangle") }
            } label: { Image(systemName: "plus").font(.subheadline.weight(.semibold)).frame(width: 36, height: 36).background(.black.opacity(0.35), in: .circle) }.accessibilityLabel(L("Добавить видео"))
        }
        .padding(.horizontal, 14).padding(.top, 6)
        .photosPicker(isPresented: $gallery, selection: $picked, matching: .videos)
    }
    private func tab(_ t: String, _ v: Bool) -> some View {
        Button { withAnimation(DS.quick) { fresh = v; current = nil } } label: { Text(t).font(.footnote.weight(.semibold)).foregroundStyle(fresh == v ? Color(hex: 0x14161B) : .white).padding(.horizontal, 13).frame(height: 30).background(fresh == v ? .white : .clear, in: .capsule) }.accessibilityAddTraits(fresh == v ? .isSelected : [])
    }
    private func round(_ i: String, _ t: String, _ go: @escaping () -> Void) -> some View { Button(action: go) { Image(systemName: i).font(.subheadline.weight(.semibold)).frame(width: 36, height: 36).background(.black.opacity(0.35), in: .circle) }.buttonStyle(Press()).accessibilityLabel(t) }

    /// Все фильтры в одной кнопке.
    private var filter: some View {
        let codes = Set(store.clips.flatMap { c in [c.code].compactMap { $0 } + c.places.compactMap { Atlas.country(at: $0.coord) } }).sorted { Atlas.name($0) < Atlas.name($1) }
        let kinds = PlaceKind.allCases.filter { k in store.clips.contains { $0.places.contains { $0.kind == k } } }, on = country != nil || source != nil || kind != nil
        return Button { filtering = true } label: { Image(systemName: "line.3.horizontal.decrease").font(.subheadline.weight(.semibold)).foregroundStyle(on ? Color(hex: 0x14161B) : .white).frame(width: 36, height: 36).background(on ? .white : .black.opacity(0.35), in: .circle) }.buttonStyle(Press()).accessibilityLabel(L("Фильтр"))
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

private struct PasteAlert: View {
    var done: (String) -> Void
    @State private var text = ""
    var body: some View {
        TextField("https://", text: $text).textInputAutocapitalization(.never).autocorrectionDisabled()
        Button(L("Добавить")) { done(text) }
        Button(L("Отмена"), role: .cancel) {}
    }
}

/// Один ролик на весь экран: видео от края до края, подпись и действия под ним.
struct ClipPage: View {
    var clip: Clip
    var active: Bool
    var saved: Bool
    /// Отступ снизу под панель вкладок.
    var foot: CGFloat = 80
    var keep: () -> Void
    var show: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, tall = min(w * 16 / 9, g.size.height - foot - 58)
            ZStack(alignment: .top) {
                if let t = clip.thumb.flatMap(URL.init) { AsyncImage(url: t) { $0.resizable().scaledToFill().allowsHitTesting(false) } placeholder: { Color.black }.frame(width: w, height: g.size.height).clipped().blur(radius: 40).opacity(0.45) }
                ZStack {
                    Color.black
                    if let t = clip.thumb.flatMap(URL.init) { AsyncImage(url: t) { $0.resizable().aspectRatio(contentMode: clip.tall ? .fill : .fit).allowsHitTesting(false) } placeholder: { Color.clear } }
                    if active { if let e = clip.embed { WebPlayer(url: e) } else { OwnPlayer(file: clip.ref) } }
                }
                .frame(width: w, height: clip.tall ? tall : w * 9 / 16).clipped()
                .frame(height: tall, alignment: .center)
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        if !clip.title.isEmpty { Text(clip.title).font(.footnote.weight(.semibold)).lineLimit(2) }
                        Text([clip.author, clip.source.title].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption2).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button(action: show) { Label(clip.places.isEmpty ? L("Места") : "\(clip.places.count)", systemImage: "mappin.and.ellipse").font(.footnote.bold()).foregroundStyle(Color(hex: 0x14161B)).padding(.horizontal, 13).frame(height: 36).background(.white, in: .capsule) }.buttonStyle(Press()).accessibilityLabel(clip.places.isEmpty ? L("Достать места") : Fmt.plural(clip.places.count, L("место"), L("места"), L("мест")))
                    if clip.source != .own || !saved { Button(action: keep) { Image(systemName: saved ? "bookmark.fill" : "bookmark").contentTransition(.symbolEffect(.replace)).font(.subheadline.weight(.semibold)).foregroundStyle(saved ? DS.sun : .white).frame(width: 36, height: 36).background(.white.opacity(0.16), in: .circle) }.disabled(saved).buttonStyle(Press()).accessibilityLabel(saved ? L("В ленте") : L("Сохранить в ленту")) }
                    Menu {
                        if let p = clip.page { Button { openURL(p) } label: { Label(L("Открыть в \(clip.source.title)"), systemImage: "arrow.up.right.square") }; ShareLink(item: p) }
                        if saved { Button(role: .destructive) { if let i = store.clips.first(where: { $0.ref == clip.ref })?.id { store.removeClip(i) } } label: { Label(L("Убрать из ленты"), systemImage: "trash") } }
                    } label: { Image(systemName: "ellipsis").font(.subheadline.weight(.bold)).frame(width: 36, height: 36).background(.white.opacity(0.16), in: .circle) }.accessibilityLabel(L("Действия с видео"))
                }
                .padding(.horizontal, 14).frame(height: 58).offset(y: tall)
            }
            .foregroundStyle(.white)
        }
    }
}

struct WebPlayer: UIViewRepresentable {
    var url: String
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        let w = WKWebView(frame: .zero, configuration: c)
        w.isOpaque = false; w.backgroundColor = .black
        w.scrollView.isScrollEnabled = false
        w.scrollView.contentInsetAdjustmentBehavior = .never
        // Площадки проверяют, какое приложение встроило плеер: передаём свой адрес.
        w.loadHTMLString("""
        <!doctype html><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><meta name="referrer" content="strict-origin-when-cross-origin">
        <style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style>
        <iframe src="\(url)" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe>
        """, baseURL: URL(string: "https://com.stanislav.travelapp"))
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) {}
    static func dismantleUIView(_ w: WKWebView, coordinator: ()) { w.stopLoading(); w.loadHTMLString("", baseURL: nil) }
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
                HStack(spacing: 8) { Image(systemName: "magnifyingglass").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut); TextField(L("Что посмотреть"), text: $text).submitLabel(.search).autocorrectionDisabled().onSubmit { topic = -1; go() } }.padding(.horizontal, 13).frame(minHeight: 40).track(.capsule)
                Button { dismiss() } label: { Image(systemName: "xmark").font(.footnote.bold()).frame(width: 38, height: 38).track(.circle) }.buttonStyle(Press()).accessibilityLabel(L("Закрыть"))
            }
            .padding(.horizontal, 14)
            ScrollView(.horizontal) { HStack(spacing: 7) { ForEach(Self.topics.indices, id: \.self) { i in Chip(title: LocalWord.upper(Self.topics[i]), on: topic == i) { topic = i; text = "\(city) \(Self.topics[i])"; go() } } }.padding(.horizontal, 14) }.scrollIndicators(.hidden)
            if VideoSearch.on { grid } else { Browser(start: address, load: load, back: back, url: $url).ignoresSafeArea(edges: .bottom) }
        }
        .foregroundStyle(DS.ink).padding(.top, 8).background(DS.page)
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
                ClipPage(clip: c, active: true, saved: saved.contains(c.ref) || kept.contains(c.ref), foot: 40, keep: { kept.insert(c.ref); save(c) }) { kept.insert(c.ref); save(c) }.ignoresSafeArea(edges: .top)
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
