import Photos
import SwiftUI

/// Выбор поездки для фильма и открытки: список листом, по годам.
struct TalePick: View {
    var names: [Store.TaleName]
    @Binding var key: String?
    @State private var open = false
    var body: some View {
        let now = names.first { $0.id == key }
        Button { open = true } label: {
            line(now, title: now?.title ?? L("Выбери поездку")) { if names.count > 1 { Image(systemName: "chevron.up.chevron.down").font(.caption2.bold()).foregroundStyle(DS.mut) } }
                .padding(.horizontal, 10).frame(minHeight: 58).card(20).contentShape(.rect)
        }
        .buttonStyle(Press()).allowsHitTesting(names.count > 1)
        .sheet(isPresented: $open) { list }
    }
    private var list: some View {
        let years = names.reduce(into: [(String, [Store.TaleName])]()) { r, n in
            let y = n.from.count > 4 && !n.from.hasPrefix("2099") ? String(n.from.prefix(4)) : ""
            if let i = r.firstIndex(where: { $0.0 == y }) { r[i].1.append(n) } else { r.append((y, [n])) }
        }
        return LowSheet {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Поездка")).title()
                ForEach(years, id: \.0) { y, l in
                    Head(y.isEmpty ? L("Без дат") : y)
                    LazyVStack(spacing: 0) {
                        ForEach(Array(l.enumerated()), id: \.element.id) { i, n in
                            if i > 0 { Divider().padding(.leading, 64) }
                            Button { key = n.id; open = false } label: { line(n, title: n.title) { if n.id == key { Image(systemName: "checkmark").font(.subheadline.bold()).foregroundStyle(DS.ink) } }.padding(.horizontal, 10).padding(.vertical, 8).contentShape(.rect) }
                                .buttonStyle(Press()).accessibilityAddTraits(n.id == key ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 3).card()
                }
            }
        }
    }
    private func line<T: View>(_ n: Store.TaleName?, title: String, @ViewBuilder _ tail: () -> T) -> some View {
        HStack(spacing: 11) {
            Text(n?.flags ?? "🌍").font(.title2).lineLimit(1).minimumScaleFactor(0.4).padding(.horizontal, 4).frame(width: 42, height: 42).background(DS.fill, in: .rect(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 1) { Text(title).font(.subheadline.weight(.semibold)).lineLimit(1); if let l = n?.line, !l.isEmpty { Text(l).font(.caption).foregroundStyle(DS.mut).lineLimit(1) } }
            Spacer(minLength: 0)
            tail()
        }
        .foregroundStyle(DS.ink)
    }
}

struct FilmPage: View {
    @State var key: String?
    @Environment(Store.self) private var store
    @State private var names: [Store.TaleName] = []
    @State private var loaded = false
    @State private var options = Film.Options()
    @State private var film: Film?
    /// Черновик по новым настройкам ещё собирается.
    @State private var busy = true
    @State private var began = Date()
    /// Где остановились, секунды. nil: играет.
    @State private var held: Double?
    @State private var saving: Double?
    @State private var file: URL?
    @State private var problem: String?
    @State private var job: Task<Void, Never>?
    @State private var kept = false
    @State private var round = 0
    @State private var shown: Want?

    private struct Want: Equatable { var key: String?; var options: Film.Options; var loaded: Int }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Фильм поездки")).title()
                // Пока список поездок не прочитан, держим место: иначе лист успевал встать низким.
                if !loaded { Color.clear.frame(height: 760) } else if names.isEmpty {
                    Blank(icons: [("film.stack", 0xC02860), ("airplane", 0x1669C0), ("photo.fill", 0x9A2C8F)], hex: 0xC02860, title: L("Пока нечего показывать"), text: L("Создай поездку или собери прошлые из фото."))
                } else {
                    TalePick(names: names, key: $key)
                    screen
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            DialPick(items: [.init(value: Film.Format.story, title: L("Истории"), face: .frame(9 / 16)), .init(value: .post, title: L("Пост"), face: .frame(4 / 5)), .init(value: .wide, title: L("Экран"), face: .frame(16 / 9))], value: $options.format)
                            DialPick(items: [.init(value: Film.Look.night, title: L("Ночь"), face: .icon("moon.fill")), .init(value: .day, title: L("День"), face: .icon("sun.max.fill")), .init(value: .space, title: L("Спутник"), face: .icon("globe.europe.africa.fill"))], value: $options.look)
                        }
                        HStack(spacing: 8) {
                            switcher(L("Снимки"), "photo.fill", $options.photos)
                            switcher(L("Короткий"), "hare.fill", $options.short)
                        }
                    }
                    if let problem { Note(text: problem, icon: "exclamationmark.triangle.fill", bad: true) }
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if !names.isEmpty { action.dock() } }
        
        .onAppear { names = store.taleNames(); loaded = true; if key == nil || !names.contains(where: { $0.id == key }) { key = names.first?.id } }
        .onChange(of: Library.shared.outings.count) { names = store.taleNames() }
        .task(id: Want(key: key, options: options, loaded: round)) { await prepare() }
        // Дороги догрузились: черновик по ним точнее. Готовое видео и запись не трогаем.
        .onChange(of: Roads.shared.book.count / 20) { if saving == nil, file == nil { round += 1 } }
        .onDisappear { job?.cancel() }
        .sensoryFeedback(.success, trigger: file)
    }

    private func switcher(_ t: String, _ icon: String, _ on: Binding<Bool>) -> some View {
        Button { withAnimation(DS.quick) { on.wrappedValue.toggle() } } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.footnote.weight(.semibold)); Text(t).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 0)
                Image(systemName: on.wrappedValue ? "checkmark.circle.fill" : "circle").font(.body).foregroundStyle(on.wrappedValue ? DS.ink : DS.mut.opacity(0.6)).contentTransition(.symbolEffect(.replace))
            }
            .foregroundStyle(DS.ink).padding(.leading, 15).padding(.trailing, 11).frame(maxWidth: .infinity).frame(height: 44).track(.capsule).contentShape(.capsule)
        }
        .buttonStyle(Press()).accessibilityAddTraits(on.wrappedValue ? .isSelected : []).sensoryFeedback(.selection, trigger: on.wrappedValue)
    }

    private var screen: some View {
        let z = options.format.size
        return ZStack {
            Color(hex: 0x0E0E11)
            if let film, film.size == z {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: held != nil)) { c in
                    Canvas { g, box in
                        // Пока сняты не все карты, фильм доходит до конца готового и ждёт там продолжения.
                        let run = c.date.timeIntervalSince(began), t = held ?? (busy ? min(run, film.seconds - 0.01) : run.truncatingRemainder(dividingBy: film.seconds))
                        g.withCGContext { x in
                            x.scaleBy(x: box.width / z.width, y: box.height / z.height)
                            UIGraphicsPushContext(x); film.draw(x, at: max(0, t)); UIGraphicsPopContext()
                        }
                    }
                }
                if held != nil { Image(systemName: "play.fill").font(.title).foregroundStyle(.white).frame(width: 66, height: 66).background(.black.opacity(0.45), in: .circle).allowsHitTesting(false) }
                if busy { HStack(spacing: 7) { ProgressView().controlSize(.small).tint(.white); Text(L("Собираю карту")).font(.caption.weight(.medium)).foregroundStyle(.white) }.padding(.horizontal, 12).frame(height: 32).background(.black.opacity(0.5), in: .capsule).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 14).allowsHitTesting(false).transition(.opacity) }
            }
        }
        .frame(width: options.format == .wide ? nil : 440 * z.width / z.height, height: options.format == .wide ? nil : 440).aspectRatio(options.format == .wide ? z.width / z.height : nil, contentMode: .fit).clipShape(.rect(cornerRadius: 24, style: .continuous))
        .contentShape(.rect).onTapGesture(perform: toggle)
        // Смахнуть по кадру: следующая карта.
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { g in
            guard abs(g.translation.width) > abs(g.translation.height) * 1.5, saving == nil else { return }
            let l: [Film.Look] = [.night, .day, .space], i = l.firstIndex(of: options.look) ?? 0
            withAnimation(DS.move) { options.look = l[(i + (g.translation.width < 0 ? 1 : 2)) % 3] }
        })
        .frame(maxWidth: .infinity)
        .accessibilityElement().accessibilityLabel(L("Черновик фильма")).accessibilityAddTraits(.isButton).accessibilityAction { toggle() }
    }
    private func toggle() {
        guard let film else { return }
        if let h = held { began = Date().addingTimeInterval(-h); held = nil } else { held = Date().timeIntervalSince(began).truncatingRemainder(dividingBy: film.seconds) }
    }

    @ViewBuilder private var action: some View {
        if let saving {
            HStack(spacing: 12) {
                ProgressView(value: saving).tint(DS.ink)
                Text("\(Int(saving * 100))%").font(.subheadline.weight(.semibold)).monospacedDigit()
                Button(L("Стоп")) { job?.cancel(); self.saving = nil }.font(.footnote.weight(.semibold)).padding(.horizontal, 13).frame(height: 34).background(DS.knob, in: .capsule).buttonStyle(Press())
            }
            .padding(.horizontal, 16).frame(minHeight: 48).background(DS.card, in: .capsule)
        } else if let file {
            HStack(spacing: 8) {
                Button { keep(file) } label: { Label(kept ? L("В галерее") : L("В галерею"), systemImage: kept ? "checkmark" : "square.and.arrow.down") }.buttonStyle(Pill(wide: true)).background(DS.card, in: .capsule).disabled(kept)
                ShareLink(item: file) { Label(L("Отправить"), systemImage: "square.and.arrow.up") }.buttonStyle(Pill(look: .dark, wide: true))
            }
        } else {
            Button(action: save) { Label(film.flatMap { busy ? nil : L("Сохранить видео, \(Int($0.seconds.rounded())) с") } ?? L("Сохранить видео"), systemImage: "film") }.buttonStyle(Pill(look: .dark, wide: true)).disabled(film == nil || busy)
        }
    }

    private func prepare() async {
        job?.cancel(); saving = nil; file = nil; kept = false; problem = nil
        // Из-за дорог черновик меняется на ходу, без экрана ожидания.
        let now = Want(key: key, options: options, loaded: 0)
        let anew = shown != now
        if anew { busy = true; shown = now }
        guard let key, let t = store.tale(key) else { return }
        // Формат меняется сразу, а старый черновик в новой рамке не показываем.
        let f = await Film.make(t, home: store.world.home?.coord, marks: store.world.all(store.trips, today: store.today), options, draft: true, part: !anew ? nil : { f in
            guard !Task.isCancelled, shown == now else { return }
            if f.scenes.count == 1 { began = Date(); held = nil } else { catchUp() }
            film = f
        })
        guard !Task.isCancelled else { return }
        catchUp()
        withAnimation(.easeOut(duration: 0.25)) { film = f; busy = false }
        #if DEBUG
        if let s = UserDefaults.standard.string(forKey: "shot"), s.hasPrefix("film"), let n = Double(s.dropFirst(4)) { held = n }
        #endif
    }
    /// Продолжение идёт с того места, где черновик остановился ждать.
    private func catchUp() { if busy, held == nil, let n = film?.seconds, Date().timeIntervalSince(began) > n { began = Date().addingTimeInterval(-n) } }
    private func save() {
        guard let key, let t = store.tale(key) else { return }
        held = held ?? 0; saving = 0; problem = nil
        let o = options, home = store.world.home?.coord, m = store.world.all(store.trips, today: store.today)
        job = Task { @MainActor in
            do {
                let f = await Film.make(t, home: home, marks: m, o, draft: false) { saving = $0 * 0.15 }
                try Task.checkCancellation()
                let u = try await f.write { if !Task.isCancelled { saving = 0.15 + $0 * 0.85 } }
                withAnimation(DS.move) { file = u; saving = nil }
            } catch { saving = nil; if !Task.isCancelled { problem = L("Фильм не собрался. Проверь свободное место и попробуй ещё раз.") } }
        }
    }
    private func keep(_ u: URL) {
        Task { @MainActor in
            guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) != .denied else { problem = L("Нет доступа к галерее. Разреши его в Настройках iPhone: Приложения, Daleko, Фото."); return }
            do { try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: u) }; withAnimation { kept = true } } catch { problem = L("Не сохранилось в галерею. Попробуй кнопку «Отправить».") }
        }
    }
}
