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
    @State private var pasting = false
    @State private var picked: PhotosPickerItem?
    @State private var busy = false

    var body: some View {
        let list = store.clips.filter { c in (country == nil || c.code == country || c.places.contains { Atlas.country(at: $0.coord) == country }) && (source == nil || c.source == source) && (kind == nil || c.places.contains { $0.kind == kind }) }
        ZStack(alignment: .top) {
            Color(hex: 0x0B0E16).ignoresSafeArea()
            if list.isEmpty { empty } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(list) { c in
                            ClipPage(clip: c, active: (current ?? list.first?.id) == c.id && ui.page == nil && places == nil && !browsing) { places = c }
                                .containerRelativeFrame([.horizontal, .vertical]).id(c.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging).scrollPosition(id: $current).scrollIndicators(.hidden)
            }
            top
        }
        .foregroundStyle(.white)
        .overlay { if busy { ProgressView().tint(.white).controlSize(.large).padding(30).background(.black.opacity(0.7), in: .rect(cornerRadius: 24)) } }
        .sheet(item: $places) { ClipPlaces(clipID: $0.id, trip: trip).presentationCornerRadius(36).presentationDetents([.medium, .large]).presentationDragIndicator(.visible).presentationBackground(.white).environment(\.colorScheme, .light).preferredColorScheme(.light) }
        .fullScreenCover(isPresented: $browsing) { VideoBrowser(query: trip.title) { u in add([u]) } }
        .alert(L("Ссылка на видео"), isPresented: $pasting) { PasteAlert { add(ClipLink.links(in: $0)) } } message: { Text(L("YouTube, TikTok или Instagram")) }
        .onChange(of: picked) {
            guard let p = picked else { return }
            picked = nil; busy = true
            Task { @MainActor in
                if let m = try? await p.loadTransferable(type: PickedMovie.self) {
                    let c = Clip(source: .own, ref: m.name, title: trip.title, code: trip.code, date: DayText.text(store.now, tz: .current))
                    store.addClip(c); current = c.id
                } else { store.toast = Toast(text: L("Видео не открылось"), undo: false) }
                busy = false
            }
        }
        .sensoryFeedback(.selection, trigger: current)
        .onChange(of: ui.clip, initial: true) { if let c = ui.clip { country = nil; source = nil; kind = nil; current = c; ui.clip = nil } }
    }

    private func add(_ links: [URL]) {
        guard !links.isEmpty else { store.toast = Toast(text: L("Здесь нет ссылки"), undo: false); return }
        busy = true
        Task { @MainActor in
            let n = await store.addClips(links, trip: trip)
            busy = false
            if n == 0 { store.toast = Toast(text: L("Это не ролик YouTube, TikTok или Instagram"), undo: false) } else { current = store.clips.first?.id }
        }
    }

    private var top: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) { HStack(spacing: 8) {
            if !store.clips.isEmpty {
                let codes = Set(store.clips.flatMap { c in [c.code].compactMap { $0 } + c.places.compactMap { Atlas.country(at: $0.coord) } }).sorted { Atlas.name($0) < Atlas.name($1) }
                Menu {
                    Button(L("Все страны")) { country = nil }
                    ForEach(codes, id: \.self) { c in Button("\(Atlas.flag(c)) \(Atlas.name(c))") { country = c } }
                } label: { chip(country.map(Atlas.name) ?? L("Страна"), "globe.europe.africa.fill") }
                Menu {
                    Button(L("Все")) { source = nil }
                    ForEach([Clip.Source.own, .youtube, .tiktok, .instagram], id: \.self) { s in Button(s.title) { source = s } }
                } label: { chip(source?.title ?? L("Откуда"), "line.3.horizontal.decrease") }
                let kinds = PlaceKind.allCases.filter { k in store.clips.contains { $0.places.contains { $0.kind == k } } }
                if !kinds.isEmpty {
                    Menu {
                        Button(L("Всё подряд")) { kind = nil }
                        ForEach(kinds) { k in Button { kind = k } label: { Label(k.title, systemImage: k.icon) } }
                    } label: { chip(kind?.title ?? L("Что"), kind?.icon ?? "mappin") }
                }
            }
            } }.scrollIndicators(.hidden)
            Spacer(minLength: 0)
            Button { browsing = true } label: { Image(systemName: "magnifyingglass").font(.body.weight(.semibold)).frame(width: 46, height: 46).background(.white.opacity(0.16), in: .circle) }.accessibilityLabel(L("Искать видео"))
            Menu {
                Button { pasting = true } label: { Label(L("Вставить ссылку"), systemImage: "link") }
                Button { gallery = true } label: { Label(L("Моё видео"), systemImage: "photo.on.rectangle") }
            } label: { Image(systemName: "plus").font(.body.weight(.semibold)).frame(width: 46, height: 46).background(.white.opacity(0.16), in: .circle) }.accessibilityLabel(L("Добавить видео"))
        }
        .buttonStyle(Press()).padding(.horizontal, 14).padding(.top, 6)
        .photosPicker(isPresented: $gallery, selection: $picked, matching: .videos)
    }
    @State private var gallery = false

    private func chip(_ t: String, _ i: String) -> some View { Label(t, systemImage: i).font(.subheadline.weight(.semibold)).lineLimit(1).padding(.horizontal, 15).frame(minHeight: 46).background(.white.opacity(0.16), in: .capsule) }

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: "play.rectangle.on.rectangle.fill").font(.system(size: 56)).foregroundStyle(DS.sun)
            Text(store.clips.isEmpty ? L("Твоя лента путешествий") : L("Таких видео нет")).font(.title2.bold())
            if store.clips.isEmpty {
                Text(L("Сохраняй ролики о местах и листай их здесь. Из подписи приложение достанет места и поставит в план.")).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
                Button { browsing = true } label: { Label(L("Найти видео: \(trip.title)"), systemImage: "magnifyingglass") }.buttonStyle(Pill(look: .white, wide: true)).padding(.top, 8)
                HStack(spacing: 8) {
                    Button { pasting = true } label: { Label(L("Ссылка"), systemImage: "link") }.buttonStyle(Pill(look: .clear, wide: true))
                    Button { gallery = true } label: { Label(L("Моё видео"), systemImage: "photo.on.rectangle") }.buttonStyle(Pill(look: .clear, wide: true))
                }
                Text(L("Ещё можно нажать «Поделиться» в YouTube, TikTok или Instagram и выбрать «В поездку».")).font(.footnote).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center).padding(.top, 4)
            } else { Button(L("Показать все")) { country = nil; source = nil; kind = nil }.buttonStyle(Pill(look: .clear)) }
        }
        .padding(.horizontal, 28).padding(.bottom, 60).frame(maxHeight: .infinity)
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

/// Один ролик на весь экран. Плеер не перекрываем: так требуют площадки.
private struct ClipPage: View {
    var clip: Clip
    var active: Bool
    var show: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.black
                if let t = clip.thumb.flatMap(URL.init) { AsyncImage(url: t) { $0.resizable().scaledToFit() } placeholder: { Color.clear } }
                if active { if let e = clip.embed { WebPlayer(url: e) } else { OwnPlayer(file: clip.ref) } }
            }
            .clipShape(.rect(cornerRadius: 22)).padding(.horizontal, clip.tall ? 0 : 8)
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text([clip.author, clip.source.title].filter { !$0.isEmpty }.joined(separator: ", ")).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                    if !clip.title.isEmpty { Text(clip.title).font(.subheadline).lineLimit(2) }
                    Button(action: show) { Label(clip.places.isEmpty ? L("Достать места") : Fmt.plural(clip.places.count, L("место"), L("места"), L("мест")), systemImage: "mappin.and.ellipse").font(.subheadline.bold()).foregroundStyle(DS.ink).padding(.horizontal, 16).frame(minHeight: 44).background(.white, in: .capsule) }.buttonStyle(Press()).padding(.top, 2)
                }
                Spacer(minLength: 0)
                Menu {
                    if let p = clip.page { Button { openURL(p) } label: { Label(L("Открыть в \(clip.source.title)"), systemImage: "arrow.up.right.square") }; ShareLink(item: p) }
                    Button(role: .destructive) { store.removeClip(clip.id) } label: { Label(L("Убрать из ленты"), systemImage: "trash") }
                } label: { Image(systemName: "ellipsis").font(.title3.bold()).frame(width: 46, height: 46).background(.white.opacity(0.16), in: .circle) }.accessibilityLabel(L("Действия с видео"))
            }
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 84)
        }
        .padding(.top, 60)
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
            if paused { Image(systemName: "play.fill").font(.system(size: 54)).shadow(radius: 10) }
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

/// Поиск роликов прямо в приложении. Кнопка сохранения оживает на странице ролика.
struct VideoBrowser: View {
    var query: String
    var save: (URL) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var site = 0
    @State private var url: URL?
    @State private var text = ""
    @State private var load = 0
    @State private var saved = Set<String>()

    var body: some View {
        let video = url.flatMap { u -> String? in if case .clip(let s, let id, _)? = ClipLink.parse(u) { "\(s.rawValue)\(id)" } else { nil } }
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack { Image(systemName: "magnifyingglass").foregroundStyle(DS.mut); TextField(L("Что посмотреть"), text: $text).submitLabel(.search).onSubmit { load += 1 } }.padding(.horizontal, 14).frame(minHeight: 46).background(DS.fill, in: .capsule)
                Button(L("Готово")) { dismiss() }.fontWeight(.semibold).frame(minHeight: 44)
            }
            HStack(spacing: 8) { Chip(title: "YouTube", on: site == 0) { site = 0; load += 1 }; Chip(title: "Shorts", on: site == 1) { site = 1; load += 1 }; Chip(title: "TikTok", on: site == 2) { site = 2; load += 1 }; Spacer() }
            Browser(start: address, load: load, url: $url).clipShape(.rect(cornerRadius: 20))
            Button { if let url, let video { saved.insert(video); save(url) } } label: {
                Label(video == nil ? L("Открой ролик, чтобы сохранить") : saved.contains(video!) ? L("В ленте") : L("Сохранить в ленту"), systemImage: video.map(saved.contains) == true ? "checkmark" : "bookmark.fill")
            }
            .buttonStyle(Pill(look: .dark, wide: true)).disabled(video == nil || saved.contains(video ?? "")).opacity(video == nil ? 0.45 : 1)
        }
        .foregroundStyle(DS.ink).padding(.horizontal, 12).padding(.vertical, 8).background(.white).environment(\.colorScheme, .light)
        .onAppear { if text.isEmpty { text = L("\(query) что посмотреть"); load = 1 } }
        .sensoryFeedback(.success, trigger: saved)
    }
    private var address: URL? {
        let q = text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return URL(string: site == 2 ? "https://www.tiktok.com/search?q=\(q)" : "https://m.youtube.com/results?search_query=\(q)\(site == 1 ? "%20%23shorts" : "")")
    }

    private struct Browser: UIViewRepresentable {
        var start: URL?
        var load: Int
        @Binding var url: URL?
        func makeCoordinator() -> C { C() }
        func makeUIView(context: Context) -> WKWebView {
            let c = WKWebViewConfiguration(); c.allowsInlineMediaPlayback = true
            let w = WKWebView(frame: .zero, configuration: c)
            w.allowsBackForwardNavigationGestures = true
            w.navigationDelegate = context.coordinator
            // Эти сайты меняют адрес без загрузки страницы, поэтому следим за самим адресом.
            context.coordinator.watch = w.observe(\.url, options: [.new]) { v, _ in DispatchQueue.main.async { url = v.url } }
            return w
        }
        func updateUIView(_ w: WKWebView, context: Context) {
            guard context.coordinator.done != load, let start else { return }
            context.coordinator.done = load
            w.load(URLRequest(url: start))
        }
        final class C: NSObject, WKNavigationDelegate {
            var watch: NSKeyValueObservation?
            var done = 0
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
                if let c = clip, !c.title.isEmpty { Text(c.title).font(.subheadline).foregroundStyle(DS.mut).lineLimit(4) }
                if busy { ProgressView(L("Ищу места на карте")).frame(maxWidth: .infinity).padding(8) }
                if let note { Text(note).font(.subheadline).foregroundStyle(DS.mut) }
                ForEach(clip?.places ?? []) { p in
                    let on = chosen.contains(p.id)
                    HStack(spacing: 12) {
                        Button { if on { chosen.remove(p.id) } else { chosen.insert(p.id) } } label: {
                            HStack(spacing: 12) {
                                PlacePicture(place: p).frame(width: 54, height: 54).clipShape(.rect(cornerRadius: 16))
                                VStack(alignment: .leading, spacing: 3) { Text(p.name).font(.callout.weight(.semibold)); Text(p.address.isEmpty ? p.kind.title : p.address).font(.footnote).foregroundStyle(DS.mut).lineLimit(1) }
                                Spacer(minLength: 0)
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(on ? DS.blue : DS.mut)
                            }
                            .multilineTextAlignment(.leading).contentShape(.rect)
                        }
                        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                    }
                    .contextMenu { Button(role: .destructive) { store.changeClip(clipID) { $0.places.removeAll { $0.id == p.id } } } label: { Label(L("Убрать"), systemImage: "trash") } }
                }
                HStack { TextField(L("Добавить место из видео"), text: $text).submitLabel(.search).onSubmit(find); Button(action: find) { Image(systemName: "arrow.right.circle.fill").font(.title2).foregroundStyle(DS.blue).frame(width: 44, height: 44) }.accessibilityLabel(L("Найти место")) }.padding(.leading, 16).frame(minHeight: 52).background(DS.fill, in: .rect(cornerRadius: 18))
                if (clip?.places ?? []).isEmpty, !busy {
                    HStack(spacing: 12) {
                        Text(L("Скопируй подпись ролика, места найдутся сами.")).font(.footnote).foregroundStyle(DS.mut).frame(maxWidth: .infinity, alignment: .leading)
                        PasteButton(payloadType: String.self) { s in Task { @MainActor in if let t = s.first { read(t) } } }.buttonBorderShape(.capsule).tint(DS.ink)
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
            .foregroundStyle(DS.ink).padding(.horizontal, 18).padding(.top, 30).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .task {
            guard let c = clip else { return }
            chosen = Set(c.places.map(\.id))
            guard c.places.isEmpty else { return }
            guard !ClipLink.names(in: c.title).isEmpty else { note = c.source == .own ? L("Отметь, где снято.") : L("В подписи названий не видно. Впиши место, которое показали в ролике."); return }
            busy = true
            let r = await ClipLoader.places(c.title, near: trip.center)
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
            let r = await ClipLoader.places(t, near: trip.center)
            busy = false
            if r.isEmpty { note = L("Названия из подписи на карте не нашлись. Впиши место сам.") } else { store.changeClip(clipID) { $0.places = r }; chosen = Set(r.map(\.id)) }
        }
    }

    private func find() {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard q.count > 1 else { return }
        busy = true; note = nil
        Task { @MainActor in
            var p = (try? await PlaceSearch.places(q, near: trip.center))?.first
            if p == nil { p = (try? await PlaceSearch.anywhere(q))?.first }
            busy = false
            if let p { store.changeClip(clipID) { $0.places.append(p) }; chosen.insert(p.id); text = "" } else { note = L("Ничего не нашлось. Попробуй название на местном языке.") }
        }
    }
}
