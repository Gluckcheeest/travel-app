import MapKit
import SwiftUI

struct AddPlaceView: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var found: [Place] = []
    @State private var state: Search = .idle
    @State private var local: PlaceSearch.Local?
    /// Без дня: место просто лежит в «Местах».
    @State private var loose = false
    @State private var here = false
    @FocusState private var typing: Bool
    @State private var peek: Place?
    @State private var mapped = false
    @State private var camera: MapCameraPosition = .automatic
    @State private var mine = false
    private enum Search { case idle, loading, done, failed }

    private let ideas: [(String, String, PlaceKind)] = [
        (L("Кофе"), "cup.and.saucer.fill", .cafe), (L("Ресторан"), "fork.knife", .food), (L("Музей"), "building.columns.fill", .museum), (L("Парк"), "tree.fill", .nature),
        (L("Смотровая площадка"), "binoculars.fill", .view), (L("Пляж"), "beach.umbrella.fill", .nature), (L("Рынок"), "basket.fill", .shop), (L("Церковь"), "building.fill", .sight),
        (L("Супермаркет"), "cart.fill", .shop), (L("Аптека"), "cross.fill", .other), (L("Отель"), "bed.double.fill", .stay), (L("Бар"), "wineglass.fill", .food)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Найти место")).title().padding(.top, 16)
            field
            if let t = store.trip { HStack(spacing: 8) { Text(L("Добавлять в")).font(.footnote).foregroundStyle(DS.mut); target(t); Spacer(minLength: 0); if !found.isEmpty { view } } }
            if mapped, !found.isEmpty { map } else {
            ScrollView {
                switch state {
                case .idle: suggestions
                case .loading where found.isEmpty: skeleton
                case .failed: message(L("Поиск не ответил"), L("Проверь интернет и попробуй ещё раз."))
                case .done where found.isEmpty: VStack(spacing: 10) {
                    message(L("Нигде не нашлось"), L("Искал рядом, по всей стране и в мире. Проверь, как написано, или попробуй адрес."))
                    if let u = URL(string: "https://www.google.com/maps/search/?api=1&query=" + (local?.text ?? text).appending(" ").appending(store.trip?.title ?? "").addingPercentEncoding(withAllowedCharacters: .alphanumerics)!) { Link(destination: u) { Label(L("Искать в Google Картах"), systemImage: "arrow.up.right") }.buttonStyle(Pill(look: .dark)) }
                }
                default: results
                }
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
            }
        }
        .padding(.horizontal, 16)
        .sheet(item: $peek) { LookPage(place: $0, day: loose ? nil : ui.day).fitted("look").sheetLook() }
        .onAppear {
            if ui.searchText.isEmpty { } else { text = ui.searchText; ui.searchText = "" }
            Whereabouts.shared.refresh()
        }
        .task(id: "\(text)|\(here)") { await search() }
        .overlay(alignment: .bottom) { if let t = store.toast { ToastView(toast: t).padding(.bottom, -70) } }
        .animation(DS.move, value: store.toast)
    }

    /// Списком или на карте.
    private var view: some View {
        Button { typing = false; withAnimation(DS.quick) { mapped.toggle() }; if mapped { camera = .rect(RouteMini.rect(Array(found.prefix(20)))) } } label: {
            Label(mapped ? L("Списком") : L("На карте"), systemImage: mapped ? "list.bullet" : "map.fill").font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 12).frame(height: 34).track(.capsule).contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(Press())
    }
    private var map: some View {
        Map(position: $camera) {
            ForEach(found) { p in
                Annotation(p.name, coordinate: p.coord.cl) {
                    Button { peek = p } label: { PlacePicture(place: p, fetch: false).frame(width: 40, height: 40).clipShape(.circle).overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }.shadow(color: .black.opacity(0.25), radius: 4, y: 2).contentShape(.circle) }.buttonStyle(Press()).accessibilityLabel(p.name)
                }
            }
            MeMark()
        }
        .mapStyle(.mine()).mapControlVisibility(.hidden)
        .overlay(alignment: .topTrailing) { LocateButton(on: mine) { c in mine.toggle(); withAnimation(.easeInOut(duration: 0.6)) { camera = mine ? .region(MKCoordinateRegion(center: c.cl, latitudinalMeters: 1500, longitudinalMeters: 1500)) : .rect(RouteMini.rect(Array(found.prefix(20)))) } }.environment(\.onMap, true).padding(12) }
        .clipShape(.rect(cornerRadius: 28, style: .continuous)).padding(.horizontal, -6).padding(.bottom, 8)
        .onChange(of: found) { camera = .rect(RouteMini.rect(Array(found.prefix(20)))) }
    }

    /// Поле показывает, что ищем на языке места.
    private var field: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut)
                TextField(L("Название или адрес"), text: $text).focused($typing).submitLabel(.search).autocorrectionDisabled()
                if !text.isEmpty {
                    Button { text = ""; typing = true } label: { Image(systemName: "xmark.circle.fill").font(.footnote).foregroundStyle(DS.mut).frame(width: 34, height: 36) }.accessibilityLabel(L("Очистить"))
                }
            }
            .frame(minHeight: 38)
            if let local, !text.isEmpty {
                HStack(spacing: 7) {
                    Image(systemName: "character.bubble.fill").font(.caption)
                    Text(local.text).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(local.language).font(.caption).foregroundStyle(DS.mut)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(DS.ink).padding(.bottom, 9).transition(.move(edge: .top).combined(with: .opacity)).accessibilityElement(children: .combine)
            }
        }
        .padding(.leading, 15).padding(.trailing, 4).padding(.vertical, 4).background(DS.card, in: .rect(cornerRadius: 18, style: .continuous)).clipShape(.rect(cornerRadius: 18, style: .continuous))
        .animation(DS.quick, value: local)
    }

    /// Куда добавлять и где искать: одна кнопка вместо строки настроек.
    private func target(_ t: Trip) -> some View {
        Menu {
            Section(L("Добавлять в")) {
                ForEach(t.days.indices, id: \.self) { i in Button { ui.day = i; loose = false } label: { Label(day(t, i), systemImage: !loose && ui.day == i ? "checkmark" : "calendar") } }
                Button { loose = true } label: { Label(L("Без дня"), systemImage: loose ? "checkmark" : "bookmark") }
            }
            if Whereabouts.shared.coord != nil {
                Section(L("Искать")) {
                    Button { here = false } label: { Label(t.title, systemImage: here ? "building.2" : "checkmark") }
                    Button { here = true } label: { Label(L("Рядом со мной"), systemImage: here ? "checkmark" : "location") }
                }
            }
        } label: {
            HStack(spacing: 5) { Image(systemName: loose ? "bookmark.fill" : "calendar"); Text(loose ? L("Без дня") : day(t, min(ui.day, t.days.count - 1))); Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)) }
                .font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 12).frame(height: 34).track(.capsule).contentShape(Rectangle().inset(by: -6))
        }
        .accessibilityLabel(L("Куда добавлять"))
    }
    private func day(_ t: Trip, _ i: Int) -> String { t.undated ? L("День \(i + 1)") : L("День \(i + 1), \(RuDate.short(t.date(ofDay: i), t.timeZone))") }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Виды мест: значок и слово. Фото сюда не ставим: чужой снимок сбивал с толку.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
                ForEach(ideas, id: \.0) { t, icon, _ in
                    Button { typing = false; text = t } label: {
                        VStack(spacing: 6) { Image(systemName: icon).font(.system(size: 18, weight: .semibold)).frame(height: 22); Text(t == L("Смотровая площадка") ? L("Вид") : t).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7) }
                            .foregroundStyle(DS.ink).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 66).card(20).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityLabel(t == L("Смотровая площадка") ? L("Вид") : t)
                }
            }
            .padding(.top, 4)
            shelf
            known
        }
        .padding(.bottom, 60)
        .task(id: ui.day) { await around() }
    }

    /// Из коллекции: сохранённое рядом с этим днём, чего ещё нет в поездке.
    @ViewBuilder private var shelf: some View {
        if let t = store.trip {
            let c = t.center(ui.day), list = store.world.shelf.spots.map(\.place).filter { p in p.kind != .stay && Planner.distance(p.coord, c) < 60 && !t.places.contains { Shelf.same($0, p) } }.sorted { Planner.distance($0.coord, c) < Planner.distance($1.coord, c) }
            if !list.isEmpty { Head(L("Из твоей коллекции")); strip(Array(list.prefix(12)), c) }
        }
    }
    /// Чего ещё нет в поездке: готовый маршрут, наследие, а если всё уже взято, то музеи и виды рядом.
    @ViewBuilder private var known: some View {
        if let t = store.trip {
            let c = t.center(ui.day)
            let guide = CityGuide.all.first { Planner.distance($0.coord, c) < 40 }.map { g in g.days.flatMap { $0 }.map(g.place) } ?? []
            let all = guide + Heritage.near(c, km: 40).prefix(12).map { $0.1.place($0.0) } + near
            let list = all.reduce(into: [Place]()) { r, p in if !t.places.contains(where: { Planner.distance($0.coord, p.coord) < 0.12 || $0.name == p.name }), !r.contains(where: { Planner.distance($0.coord, p.coord) < 0.12 }) { r.append(p) } }
            if !list.isEmpty {
                Head(L("Известное рядом"))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 10) { ForEach(list.prefix(12), id: \.name) { card($0, c, nil) } }
            }
        }
    }
    @State private var near: [Place] = []
    private func around() async {
        guard let t = store.trip else { return }
        let c = t.center(ui.day)
        var r: [Place] = []
        for q in ["музей", "смотровая площадка"] { r += ((try? await PlaceSearch.smart(q, near: c) { _ in }) ?? []).prefix(6) }
        if !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { near = r } }
    }
    private func strip(_ l: [Place], _ c: Coord) -> some View {
        ScrollView(.horizontal) { LazyHStack(spacing: 9) { ForEach(l) { card($0, c, 168) } }.padding(.horizontal, 16) }.frame(height: 138).scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
    }
    private func card(_ p: Place, _ c: Coord, _ w: CGFloat?) -> some View {
        Button { typing = false; peek = p } label: {
            PlacePicture(place: p, size: 500).frame(width: w, height: 138).frame(maxWidth: w == nil ? .infinity : nil)
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .center, endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 1) { Text(p.name).font(.footnote.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading); Text("\(p.kind.title), \(Fmt.km(Planner.distance(c, p.coord)))").font(.caption2).opacity(0.85).lineLimit(1) }.foregroundStyle(.white).padding(11) }
                .clipShape(.rect(cornerRadius: 22, style: .continuous)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityLabel(p.name)
        .overlay(alignment: .topTrailing) {
            Button { withAnimation(DS.move) { _ = store.plan(p, day: loose ? nil : ui.day) } } label: { RoundFace(icon: "plus", size: 34) }.buttonStyle(Press()).glass(.circle).padding(8).accessibilityLabel(L("Добавить «\(p.name)»"))
        }
    }

    private var skeleton: some View {
        VStack(spacing: 14) { ForEach(0..<7, id: \.self) { i in HStack(spacing: 12) { RoundedRectangle(cornerRadius: 12).fill(DS.fill).frame(width: 52, height: 52); VStack(alignment: .leading, spacing: 7) { Capsule().fill(DS.fill).frame(width: CGFloat(170 - i % 3 * 30), height: 11); Capsule().fill(DS.fill).frame(width: 110, height: 9) }; Spacer() } } }
            .padding(.top, 6).phaseAnimator([1, 0.45]) { v, o in v.opacity(o) } animation: { _ in .easeInOut(duration: 0.7) }.accessibilityLabel(L("Ищу"))
    }

    private var results: some View {
        let from = here ? Whereabouts.shared.coord ?? ui.spot(store) : ui.spot(store)
        let t = store.trip, c = here ? Whereabouts.shared.coord ?? t?.center(ui.day) : t?.center(ui.day)
        let away = c.flatMap { c in found.map { Planner.distance($0.coord, c) }.min() } ?? 0
        return LazyVStack(spacing: 0) {
            if away > 15 { Label(L("Рядом нет, ближайшее в \(Fmt.km(away))"), systemImage: "arrow.up.left.and.arrow.down.right").font(.footnote.weight(.medium)).foregroundStyle(DS.mut).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6) }
            ForEach(found) { p in
                let saved = store.trip?.places.contains { $0.name == p.name && Planner.distance($0.coord, p.coord) < 0.05 } ?? false
                HStack(spacing: 4) {
                  Button { typing = false; peek = p } label: { HStack(spacing: 12) {
                    PlacePicture(place: p, fetch: false).frame(width: 58, height: 58).clipShape(.rect(cornerRadius: 16, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                        Text(([from.map { Fmt.km(Planner.distance($0, p.coord)) }] + [p.address.isEmpty ? p.kind.title : p.address]).compactMap { $0 }.joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut).lineLimit(1)
                    }
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                  }.foregroundStyle(DS.ink).contentShape(.rect) }.buttonStyle(Press()).accessibilityHint(L("Открыть описание"))
                    PlusDot(done: saved, label: loose ? L("Сохранить без дня") : L("Добавить в день \(ui.day + 1)")) { store.plan(p, day: loose ? nil : ui.day) }
                }
                .padding(.vertical, 7)
            }
            if state == .loading { HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Ищу ещё")).font(.caption).foregroundStyle(DS.mut) }.padding(.vertical, 12) } else if OpenPlaces.shared.used(found), let u = URL(string: "https://www.openstreetmap.org/copyright") { Link(L("Часть мест: © участники OpenStreetMap"), destination: u).font(.caption2).foregroundStyle(DS.mut).padding(.vertical, 12) }
        }
        .padding(.bottom, 80)
        .sensoryFeedback(.success, trigger: store.trip?.places.count)
    }

    private func message(_ a: String, _ b: String) -> some View {
        VStack(spacing: 6) { Text(a).font(.subheadline.bold()); Text(b).foregroundStyle(DS.mut).multilineTextAlignment(.center) }.frame(maxWidth: .infinity).padding(40)
    }

    private func search() async {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard q.count > 1, let t = store.trip else { state = .idle; found = []; local = nil; return }
        found = []; state = .loading
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        let c = here ? Whereabouts.shared.coord ?? t.center(ui.day) : t.center(ui.day)
        do {
            // Остановки рядом с этим днём важнее дальних: от ближних к дальним.
            let r = try await PlaceSearch.broad(q, near: c, also: t.places.map(\.coord) + t.cities.map(\.coord), code: t.code) { w in if !Task.isCancelled { local = w } } step: { l in if !Task.isCancelled { withAnimation(DS.quick) { found = l } } }
            guard !Task.isCancelled else { return }
            withAnimation(DS.quick) { found = r; state = .done }
        } catch {
            guard !Task.isCancelled else { return }
            found = []
            state = (error as? MKError)?.code == .placemarkNotFound ? .done : .failed
        }
    }
}

/// Маленький плюс для списков: после добавления сам становится галочкой.
struct PlusDot: View {
    var done: Bool
    var label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: done ? "checkmark" : "plus").font(.system(size: 13, weight: .bold)).contentTransition(.symbolEffect(.replace))
                .foregroundStyle(done ? Color.tint(0x16834F) : DS.ink).frame(width: 30, height: 30).background(done ? Color.soft(0x16834F) : DS.fill, in: .circle)
                .frame(width: 40, height: 44).contentShape(.rect)
        }
        .buttonStyle(Press()).disabled(done).accessibilityLabel(done ? L("Уже в поездке") : label)
    }
}

struct City: Identifiable, Hashable { let id = UUID(); var name: String; var country: String; var region: String; var coord: Coord; var tz: String; var currency = "EUR"; var code: String? }

@MainActor
enum PlaceSearch {
    /// Поиск главнее фоновой загрузки дорог. При лимите Apple один раз ждём и повторяем.
    static func run(_ s: MKLocalSearch) async throws -> [MKMapItem] {
        Roads.quiet = Date().addingTimeInterval(8)
        do { return try await s.start().mapItems } catch let e as MKError where e.code == .loadingThrottled || e.code == .serverFailure {
            try await Task.sleep(for: .seconds(4))
            Roads.quiet = Date().addingTimeInterval(8)
            return try await s.start().mapItems
        }
    }

    /// Слова с плиток ищем по типу места: обычный поиск на «Кофе» отвечает посёлком Кофе в США.
    private static func category(_ q: String) -> [MKPointOfInterestCategory]? {
        switch q.lowercased() {
        case "кофе", "кафе", "coffee", "cafe": [.cafe, .bakery]
        case "ресторан", "рестораны", "еда", "restaurant", "food": [.restaurant]
        case "музей", "музеи", "museum": [.museum]
        case "парк", "парки", "park": [.park, .nationalPark]
        case "супермаркет", "продукты", "supermarket": [.foodMarket]
        case "аптека", "аптеки", "pharmacy": [.pharmacy]
        case "отель", "отели", "hotel": [.hotel]
        default: nil
        }
    }

    static func places(_ q: String, near c: Coord) async throws -> [Place] {
        let items: [MKMapItem]
        if let cats = category(q) {
            let r = MKLocalPointsOfInterestRequest(center: c.cl, radius: 5000)
            r.pointOfInterestFilter = MKPointOfInterestFilter(including: cats)
            items = try await run(MKLocalSearch(request: r))
        } else {
            let r = MKLocalSearch.Request()
            r.naturalLanguageQuery = q.lowercased() == "смотровая площадка" ? "viewpoint" : q
            r.region = MKCoordinateRegion(center: c.cl, latitudinalMeters: 30000, longitudinalMeters: 30000)
            r.resultTypes = [.pointOfInterest, .address]
            items = try await run(MKLocalSearch(request: r))
        }
        return convert(items, q)
        // Дальше 150 км от города поездки: почти всегда случайное совпадение имени.
        .filter { Planner.distance($0.coord, c) < 150 }
    }

    struct Local: Equatable { var text: String; var language: String }

    /// Поиск на языке места. Известные места приходят из Википедии вместе с фото, остальное от Apple.
    static func smart(_ q: String, near c: Coord, tell: @escaping (Local?) -> Void) async throws -> [Place] {
        let lang = LocalWord.language(Atlas.country(at: c), c), topic = LocalWord.topic(q)
        func local(_ w: String) -> Local? { w.lowercased() == q.lowercased() ? nil : Local(text: LocalWord.upper(w), language: Lang.locale.localizedString(forLanguageCode: lang) ?? lang) }
        if let topic {
            let word = await WikiPlaces.word(topic, lang)
            tell(word.flatMap(local))
            async let known: [(Place, String)] = topic.famous && word != nil ? ((try? await WikiPlaces.famous(word!, lang, topic, near: c)) ?? []) : []
            async let around: [Place] = nearby(topic.id, c)
            // Одно слово часто не даёт ничего: пробуем местное, английское и как написал человек, пока не наберётся список.
            var apple: [Place] = [], failure: Error?
            for w in LocalWord.tries(q, local: word, topic: topic, lang: lang) {
                do { add(try await natural(w, near: c, only: topic.q.isEmpty ? nil : only(topic.id)), to: &apple) } catch { failure = error }
                if Task.isCancelled { return [] }
                if apple.count >= 8 { break }
            }
            add(await around, to: &apple)
            // «Hotel Vista» не смотровая.
            if topic.kind == .view { apple.removeAll { $0.kind == .stay || $0.kind == .food || $0.kind == .cafe || $0.kind == .shop } }
            if topic.q.isEmpty { apple = apple.map { var p = $0; if p.kind == .other || p.kind == .sight { p.kind = topic.kind }; return p }.sorted { Planner.distance($0.coord, c) < Planner.distance($1.coord, c) } }
            var r: [Place] = []
            for (p, photo) in await known.prefix(14) {
                // У Apple то же место бывает с телефоном и адресом: берём его, а фото оставляем.
                let twin = apple.first { Planner.distance($0.coord, p.coord) < 0.6 && PhotoMatch.score($0.name, p.name) >= 0.6 }
                var x = twin ?? p
                x.kind = topic.kind
                guard !r.contains(where: { $0.name == x.name }) else { continue }
                PhotoStore.shared.hint(x, photo)
                r.append(x)
            }
            let junk = ["parking", "aparcament", "aparcamiento", "parquing"]
            r += apple.filter { a in !r.contains { $0.name == a.name || (Planner.distance($0.coord, a.coord) < 0.3 && PhotoMatch.score($0.name, a.name) >= 0.6) } && (topic.id == "parking" || !junk.contains { a.name.lowercased().contains($0) }) }
            if r.isEmpty, let failure { throw failure }
            return Array(r.prefix(40))
        }
        let hit = q.count > 2 ? try? await WikiPlaces.resolve(q, lang, near: c) : nil
        let word = hit?.local
        tell(word.flatMap(local))
        var r: [Place] = [], failure: Error?
        for w in LocalWord.tries(q, local: word, topic: nil, lang: lang) {
            do { add(try await natural(w, near: c, only: nil), to: &r) } catch { failure = error }
            if !r.isEmpty { break }
        }
        if r.isEmpty, hit?.coord == nil, let failure { throw failure }
        if let hit, let at = hit.coord, let name = hit.local {
            let twin = r.firstIndex { Planner.distance($0.coord, at) < 0.6 && PhotoMatch.score($0.name, name) >= 0.6 }
            let p = twin.map { r.remove(at: $0) } ?? Place(name: name, kind: .sight, coord: at)
            if let f = hit.photo, !PhotoMatch.weak(f) { PhotoStore.shared.hint(p, f) }
            r.insert(p, at: 0)
        }
        return Array(r.prefix(40))
    }

    /// Поиск, который не сдаётся: рядом, у других остановок поездки, на открытой карте мира, по всей стране и наконец везде.
    static func broad(_ q: String, near c: Coord, also: [Coord] = [], code: String? = nil, tell: @escaping (Local?) -> Void = { _ in }, step: @escaping ([Place]) -> Void = { _ in }) async throws -> [Place] {
        let topic = LocalWord.topic(q), enough = topic == nil ? 1 : 6
        var r: [Place] = [], failure: Error?, answered = false
        // Видов мест, которых Apple не различает, на открытой карте больше: её спрашиваем сразу.
        let early = topic.flatMap { only($0.id) == nil ? $0 : nil }
        async let open = early == nil ? [] : OpenPlaces.around(early!, near: c, km: 15)
        do { r = try await smart(q, near: c, tell: tell); answered = true } catch { failure = error }
        if Task.isCancelled { return [] }
        if !r.isEmpty { step(r) }
        blend(await open, into: &r)
        func near(_ km: Double) -> Int { r.filter { Planner.distance($0.coord, c) < km }.count }
        if let topic {
            if near(20) < enough, only(topic.id) != nil { blend(await OpenPlaces.around(topic, near: c, km: 15), into: &r) }
            if !r.isEmpty, !Task.isCancelled { step(r) }
            if near(40) < enough, !Task.isCancelled {
                for x in Nearby.centers(c, also, limit: 3) { if let l = try? await natural(topic.words.first { $0.unicodeScalars.allSatisfy(\.isASCII) } ?? q, near: x, only: only(topic.id)) { answered = true; blend(l.filter { topic.kind != .view || $0.kind != .stay && $0.kind != .food }.map { var p = $0; if p.kind == .other { p.kind = topic.kind }; return p }, into: &r) } }
                blend(await OpenPlaces.around(topic, near: c, km: 70), into: &r)
            }
            if r.isEmpty, !Task.isCancelled, let l = try? await natural(q, near: c, only: only(topic.id), span: 300_000, limit: 300) { answered = true; r = l }
            // Ближние выше, но известные места, с которых начинается список, не трогаем.
            let first = r.filter { Planner.distance($0.coord, c) < 20 }, rest = r.filter { Planner.distance($0.coord, c) >= 20 }.sorted { Planner.distance($0.coord, c) < Planner.distance($1.coord, c) }
            r = first + rest
        } else if r.isEmpty {
            // Имя или адрес: весь край вокруг, со страной в запросе, потом весь мир.
            let land = code.flatMap { Locale(identifier: "en").localizedString(forRegionCode: $0) }
            for (w, span) in [(q, 900_000.0)] + (land.map { [(q + " " + $0, 1_500_000.0)] } ?? []) where r.isEmpty && !Task.isCancelled {
                if let l = try? await natural(w, near: c, only: nil, span: span, limit: 2000) { answered = true; r = l.filter { code == nil || Atlas.country(at: $0.coord) == code } }
            }
            if r.isEmpty, !Task.isCancelled, let l = try? await OpenPlaces.named(q, near: c) { answered = true; r = l }
            if r.isEmpty, !Task.isCancelled, let l = try? await anywhere(q) { answered = true; r = l }
            r.sort { Planner.distance($0.coord, c) < Planner.distance($1.coord, c) }
        }
        if r.isEmpty, !answered, let failure { throw failure }
        return Array(r.prefix(60))
    }
    /// Одно место из двух карт не повторяем.
    private static func blend(_ new: [Place], into r: inout [Place]) {
        for p in new where !r.contains(where: { let d = Planner.distance($0.coord, p.coord); return d < 0.05 || d < 0.5 && PhotoMatch.score($0.name, p.name) >= 0.6 }) { r.append(p) }
    }

    private static func add(_ new: [Place], to r: inout [Place]) {
        for p in new where !r.contains(where: { $0.name == p.name && Planner.distance($0.coord, p.coord) < 0.1 }) { r.append(p) }
    }
    /// По виду места, без слов: язык карты тут не важен.
    private static func nearby(_ topic: String, _ c: Coord) async -> [Place] {
        guard let o = only(topic), !["bar", "market", "mall"].contains(topic) else { return [] }
        let r = MKLocalPointsOfInterestRequest(center: c.cl, radius: 6000)
        r.pointOfInterestFilter = MKPointOfInterestFilter(including: o)
        return convert((try? await run(MKLocalSearch(request: r))) ?? [])
    }

    private static func natural(_ q: String, near c: Coord, only: [MKPointOfInterestCategory]?, span: Double = 16000, limit: Double = 150) async throws -> [Place] {
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = q
        r.region = MKCoordinateRegion(center: c.cl, latitudinalMeters: span, longitudinalMeters: span)
        r.resultTypes = only == nil ? [.pointOfInterest, .address] : .pointOfInterest
        if let only { r.pointOfInterestFilter = MKPointOfInterestFilter(including: only) }
        do { return convert(try await run(MKLocalSearch(request: r)), q).filter { Planner.distance($0.coord, c) < limit } } catch let e as MKError where e.code == .placemarkNotFound { return [] }
    }
    private static func only(_ topic: String) -> [MKPointOfInterestCategory]? {
        switch topic {
        case "park", "garden": return [.park, .nationalPark]
        case "museum": return [.museum]
        case "beach": return [.beach]
        case "cafe": return [.cafe, .bakery]
        case "bakery": return [.bakery, .cafe]
        case "food": return [.restaurant]
        case "bar": return [.nightlife, .brewery, .winery, .restaurant]
        case "super": return [.foodMarket]
        case "pharmacy": return [.pharmacy]
        case "hotel": return [.hotel]
        case "market", "mall": return [.foodMarket, .store]
        case "hospital": return [.hospital]
        case "atm": return [.atm]
        case "bank": return [.bank]
        case "gas": return [.gasStation]
        case "charge": return [.evCharger]
        case "parking": return [.parking]
        case "police": return [.police]
        case "post": return [.postOffice]
        case "laundry": return [.laundry]
        case "gym": return [.fitnessCenter]
        case "cinema": return [.movieTheater]
        case "theatre": return [.theater]
        case "zoo": return [.zoo]
        case "aquarium": return [.aquarium]
        case "metro", "station": return [.publicTransport]
        case "airport": return [.airport]
        case "rent": return [.carRental]
        case "vet": if #available(iOS 18, *) { return [.animalService] } else { return nil }
        case "hair": if #available(iOS 18, *) { return [.beauty] } else { return nil }
        case "spa": if #available(iOS 18, *) { return [.spa] } else { return nil }
        default: return nil
        }
    }

    static func convert(_ items: [MKMapItem], _ q: String = L("Место")) -> [Place] {
        items.map { m in
            let l = m.placemark.coordinate
            let a = [m.placemark.thoroughfare, m.placemark.subThoroughfare, m.placemark.locality].compactMap { $0 }.joined(separator: ", ")
            return Place(name: m.name ?? q, kind: kind(m.pointOfInterestCategory), coord: Coord(lat: l.latitude, lon: l.longitude),
                         address: a.isEmpty ? m.placemark.title ?? "" : a, phone: m.phoneNumber, url: m.url?.absoluteString)
        }
    }

    /// Поиск без ограничения расстояния: посольство бывает в другом городе.
    static func far(_ q: String, near c: Coord) async throws -> [Place] {
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = q
        r.region = MKCoordinateRegion(center: c.cl, latitudinalMeters: 900_000, longitudinalMeters: 900_000)
        r.resultTypes = .pointOfInterest
        return try await run(MKLocalSearch(request: r)).map { m in
            Place(name: m.name ?? q, kind: .other, coord: Coord(lat: m.placemark.coordinate.latitude, lon: m.placemark.coordinate.longitude), address: m.placemark.title ?? "", phone: m.phoneNumber, url: m.url?.absoluteString)
        }
    }

    static func anywhere(_ q: String) async throws -> [Place] {
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = q
        r.region = MKCoordinateRegion(.world)
        r.resultTypes = .pointOfInterest
        return try await run(MKLocalSearch(request: r)).map { m in
            Place(name: m.name ?? q, kind: kind(m.pointOfInterestCategory), coord: Coord(lat: m.placemark.coordinate.latitude, lon: m.placemark.coordinate.longitude), address: m.placemark.title ?? "", phone: m.phoneNumber, url: m.url?.absoluteString)
        }
    }

    static func cities(_ q: String) async throws -> [City] {
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = q
        r.resultTypes = .address
        r.region = MKCoordinateRegion(.world)
        var seen = Set<String>()
        return try await run(MKLocalSearch(request: r)).compactMap { m in
            let p = m.placemark
            guard let name = p.locality ?? p.administrativeArea ?? m.name, seen.insert(name + (p.country ?? "") + (p.administrativeArea ?? "")).inserted else { return nil }
            return City(name: name, country: p.country ?? "", region: p.administrativeArea ?? "", coord: Coord(lat: p.coordinate.latitude, lon: p.coordinate.longitude),
                        tz: (m.timeZone ?? p.timeZone)?.identifier ?? "",
                        currency: p.isoCountryCode.flatMap { Locale(identifier: "und_\($0)").currency?.identifier } ?? "EUR", code: p.isoCountryCode)
        }
    }

    /// Город, страна, валюта и пояс по точке.
    static func about(_ c: Coord) async -> City? {
        guard let p = (try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: c.lat, longitude: c.lon), preferredLocale: Lang.locale))?.first else { return nil }
        return City(name: p.locality ?? p.administrativeArea ?? p.country ?? "", country: p.country ?? "", region: p.administrativeArea ?? "", coord: c, tz: p.timeZone?.identifier ?? TimeZone.current.identifier,
                    currency: p.isoCountryCode.flatMap { Locale(identifier: "und_\($0)").currency?.identifier } ?? "EUR", code: p.isoCountryCode)
    }

    /// Полный адрес на языке страны: его читает таксист.
    static func full(_ c: Coord) async -> String {
        let lang = LocalWord.language(Atlas.country(at: c), c)
        guard let p = (try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: c.lat, longitude: c.lon), preferredLocale: Locale(identifier: lang)))?.first else { return "" }
        return [[p.thoroughfare, p.subThoroughfare].compactMap { $0 }.joined(separator: " "), p.locality ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }
    /// Улица и район по точке, когда у места нет адреса.
    static func street(_ c: Coord) async -> String {
        guard let p = (try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: c.lat, longitude: c.lon), preferredLocale: Lang.locale))?.first else { return "" }
        return [p.thoroughfare, p.subLocality ?? p.locality].compactMap { $0 }.joined(separator: ", ")
    }

    static func kind(_ c: MKPointOfInterestCategory?) -> PlaceKind {
        switch c {
        case .restaurant?, .brewery?, .winery?, .nightlife?: .food
        case .cafe?, .bakery?: .cafe
        case .park?, .nationalPark?, .beach?, .campground?, .marina?: .nature
        case .museum?, .library?: .museum
        case .hotel?: .stay
        case .airport?, .publicTransport?, .carRental?: .move
        case .store?, .pharmacy?, .foodMarket?: .shop
        case .theater?, .movieTheater?, .aquarium?, .zoo?, .amusementPark?, .stadium?: .sight
        case nil: .other
        default: .other
        }
    }
}
