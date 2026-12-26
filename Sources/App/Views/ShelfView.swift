import MapKit
import SwiftUI

/// Коллекция: места из всех поездок и планов, списки и папки.
struct ShelfView: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @AppStorage("shelfSort") private var sort = Shelf.Sort.recent.rawValue
    @State private var text = ""
    @State private var code: String?
    @State private var kind: PlaceKind?
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        let s = store.world.shelf
        VStack(alignment: .leading, spacing: 11) {
            if s.spots.isEmpty && s.lists.isEmpty { empty } else {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(DS.mut)
                    TextField(L("Искать в коллекции"), text: $text).autocorrectionDisabled()
                    if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(DS.mut).frame(width: 44, height: 44) }.accessibilityLabel(L("Очистить")) }
                }
                .padding(.leading, 16).padding(.trailing, 4).frame(minHeight: 46).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous))
                filters(s)
                if text.isEmpty, code == nil, kind == nil { main(s) } else { results(s) }
            }
        }
        .alert(L("Новый список"), isPresented: $naming) {
            TextField(L("Кофейни, Рим, На выходные"), text: $name)
            Button(L("Создать")) { let n = name.trimmingCharacters(in: .whitespaces); if !n.isEmpty { ui.page = .list(store.newList(n)) }; name = "" }
            Button(L("Отмена"), role: .cancel) { name = "" }
        }
    }

    private var fromTrips: [Place] { store.trips.filter { !$0.isSample || store.trips.count == 1 }.flatMap(\.places).filter { $0.kind != .stay && $0.kind != .move && !store.world.shelf.has($0) } }

    private var empty: some View {
        Blank(icons: [("bookmark.fill", 0x6A45C8), ("list.star", 0x1669C0), ("suitcase.rolling.fill", 0x0E8A66)], hex: 0x6A45C8, title: L("Все места в одной коллекции"), text: L("Сохраняй места впрок, раскладывай по спискам и папкам, а потом бери в поездку.")) {
            Button { ui.page = .find } label: { Label(L("Найти место"), systemImage: "magnifyingglass") }.buttonStyle(Pill(look: .dark, wide: true))
            take
        }
    }

    @ViewBuilder private var take: some View {
        let p = fromTrips
        if !p.isEmpty { Button { store.keep(p) } label: { Label(L("Взять из поездок: \(p.count)"), systemImage: "suitcase.rolling.fill") }.buttonStyle(Pill(wide: true)) }
    }

    private func filters(_ s: Shelf) -> some View {
        let codes = Dictionary(grouping: s.spots.compactMap(\.code)) { $0 }.mapValues(\.count)
        let kinds = PlaceKind.allCases.filter { k in s.spots.contains { $0.place.kind == k } }
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Menu {
                    Picker(L("Страна"), selection: $code) {
                        Text(L("Все страны")).tag(String?.none)
                        ForEach(codes.keys.sorted { Atlas.name($0) < Atlas.name($1) }, id: \.self) { c in Text("\(Atlas.flag(c)) \(Atlas.name(c)), \(codes[c] ?? 0)").tag(String?.some(c)) }
                    }
                } label: {
                    Label(code.map(Atlas.name) ?? L("Страна"), systemImage: "globe.europe.africa.fill").font(.footnote.weight(.semibold)).padding(.horizontal, 15).frame(minHeight: 44)
                        .foregroundStyle(code == nil ? DS.ink.opacity(0.85) : DS.onSolid).chipBack(code != nil)
                }
                ForEach(kinds) { k in Chip(title: k.title, icon: k.icon, on: kind == k) { withAnimation(DS.quick) { kind = kind == k ? nil : k } } }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
    }

    @ViewBuilder private func main(_ s: Shelf) -> some View {
        let left = s.unsorted.count
        if left > 0 {
            Button { ui.page = .sorter } label: {
                HStack(spacing: 12) {
                    Plate(icon: "tray.full.fill", hex: 0x6A45C8, size: 38)
                    VStack(alignment: .leading, spacing: 1) { Text(L("Разобрать по спискам")).font(.subheadline.weight(.semibold)); Text(L("Без списка: \(left)")).font(.caption).foregroundStyle(DS.mut) }
                    Spacer(); Image(systemName: "chevron.right").font(.caption.bold())
                }
                .foregroundStyle(DS.ink).padding(12).card(22, glow: 0x6A45C8).contentShape(.rect)
            }
            .buttonStyle(Press())
        }
        HStack {
            Head(L("Списки"))
            Spacer()
            Menu { Picker(L("Порядок"), selection: $sort) { ForEach(Shelf.Sort.allCases) { Text($0.title).tag($0.rawValue) } }; if s.lists.count > 1 { Button { ui.page = .arrange } label: { Label(L("Переставить"), systemImage: "line.3.horizontal") } } } label: { Label(Shelf.Sort(rawValue: sort)?.title ?? "", systemImage: "arrow.up.arrow.down").font(.footnote.weight(.semibold)).frame(minHeight: 44) }
        }
        let lists = s.sorted(Shelf.Sort(rawValue: sort) ?? .recent)
        ForEach(s.folders, id: \.self) { f in
            DisclosureGroup {
                grid(lists.filter { $0.folder == f }, s).padding(.top, 6)
            } label: { Label("\(f), \(lists.filter { $0.folder == f }.count)", systemImage: "folder.fill").font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).frame(minHeight: 40) }
        }
        grid(lists.filter { $0.folder == nil }, s)
        if s.spots.count > 0 { Button { ui.page = .list(nil) } label: { Label(L("Все места: \(s.spots.count)"), systemImage: "square.grid.2x2.fill") }.buttonStyle(Pill(wide: true)) }
        HStack(spacing: 8) {
            Button { naming = true } label: { Label(L("Список"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true))
            Button { ui.page = .find } label: { Label(L("Место"), systemImage: "magnifyingglass") }.buttonStyle(Pill(wide: true)).accessibilityLabel(L("Найти место для коллекции"))
        }
        take
    }

    private func grid(_ l: [SpotList], _ s: Shelf) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) { ForEach(l) { row($0, s) } }
    }
    /// Список обложкой: одно крупное фото и два маленьких.
    private func row(_ l: SpotList, _ s: Shelf) -> some View {
        let p = s.spots(in: l.id), n = Set(p.compactMap(\.code)).count, face = Array(p.suffix(3).reversed())
        return Button { ui.page = .list(l.id) } label: {
            Group {
                if let c = l.cover { StoredImage(file: c, size: 600) } else if face.isEmpty {
                    ZStack { LinearGradient(colors: [Color(hex: 0x8E6FE0), Color(hex: 0x4338B8)], startPoint: .topLeading, endPoint: .bottomTrailing); Image(systemName: "bookmark.fill").font(.largeTitle).foregroundStyle(.white.opacity(0.35)) }
                } else {
                    HStack(spacing: 2) {
                        PlacePicture(place: face[0].place)
                        if face.count > 1 { VStack(spacing: 2) { ForEach(face.dropFirst()) { PlacePicture(place: $0.place) } }.frame(width: 54) }
                    }
                }
            }
            .frame(height: 150).frame(maxWidth: .infinity)
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .init(x: 0.5, y: 0.35), endPoint: .bottom) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(l.title).font(.headline).lineLimit(1)
                    Text(Fmt.plural(p.count, L("место"), L("места"), L("мест")) + (n > 1 ? ", \(Fmt.plural(n, L("страна"), L("страны"), L("стран")))" : "")).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                }
                .foregroundStyle(.white).padding(12)
            }
            .clipShape(.rect(cornerRadius: 24, style: .continuous)).contentShape(.rect)
        }
        .buttonStyle(Press())
    }

    @ViewBuilder private func results(_ s: Shelf) -> some View {
        let r = s.spots.filter { x in (code == nil || x.code == code) && (kind == nil || x.place.kind == kind) && (text.isEmpty || x.place.name.localizedCaseInsensitiveContains(text) || x.place.address.localizedCaseInsensitiveContains(text)) }
        if r.isEmpty { Text(L("Таких мест в коллекции нет.")).foregroundStyle(DS.mut) }
        if !r.isEmpty { LazyVStack(spacing: 0) { ForEach(r) { x in if x.id != r.first?.id { Divider().padding(.leading, 62) }; SpotRow(spot: x) } }.padding(.horizontal, 12).padding(.vertical, 4).card(24) }
    }
}

struct SpotRow: View {
    var spot: Spot
    var hint: String?
    @Environment(UIState.self) private var ui
    var body: some View {
        Button { ui.page = .spot(spot.id) } label: {
            HStack(spacing: 12) {
                PlacePicture(place: spot.place).frame(width: 50, height: 50).clipShape(.rect(cornerRadius: 13.5, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(spot.place.name).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).multilineTextAlignment(.leading)
                    Text(hint ?? [spot.place.address.isEmpty ? spot.place.kind.title : spot.place.address, spot.code.map(Atlas.name) ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: spot.place.kind.icon).font(.caption).foregroundStyle(spot.place.kind.tint).frame(width: 32, height: 32).background(spot.place.kind.soft, in: .circle)
            }
            .padding(.vertical, 8).contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

struct ListPage: View {
    /// nil: вся коллекция.
    var id: UUID?
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var asking: Field?
    @State private var text = ""
    @State private var deleting = false
    private enum Field: String, Identifiable { case name, folder; var id: String { rawValue } }

    var body: some View {
        let s = store.world.shelf, l = s.lists.first { $0.id == id }
        let spots = (id.map { s.spots(in: $0) } ?? s.spots).reversed().map { $0 }
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text(l?.title ?? L("Все места")).title((l?.folder.map { $0 + ", " } ?? "") + Fmt.plural(spots.count, L("место"), L("места"), L("мест")))
                    Spacer()
                    if let l {
                        Menu {
                            Button { text = l.title; asking = .name } label: { Label(L("Переименовать"), systemImage: "pencil") }
                            Menu {
                                ForEach(s.folders, id: \.self) { f in Button(f) { set(l.id) { $0.folder = f } } }
                                Button { text = ""; asking = .folder } label: { Label(L("Новая папка"), systemImage: "folder.badge.plus") }
                                if l.folder != nil { Button(L("Убрать из папки")) { set(l.id) { $0.folder = nil } } }
                            } label: { Label(L("Папка"), systemImage: "folder") }
                            Button { store.changeWorld(L("Копия создана")) { _ = $0.shelf.duplicate(l.id, date: store.today) } } label: { Label(L("Дублировать"), systemImage: "plus.square.on.square") }
                            ShareLink(item: listing(spots)) { Label(L("Поделиться"), systemImage: "square.and.arrow.up") }
                            Button(role: .destructive) { deleting = true } label: { Label(L("Удалить список"), systemImage: "trash") }
                        } label: { RoundFace(icon: "ellipsis").track(.circle) }.accessibilityLabel(L("Действия со списком"))
                    }
                }.headRow()
                if !spots.isEmpty { face(l, spots) }
                if !spots.isEmpty {
                    HStack(spacing: 8) {
                        Button { ui.draft = Draft(title: l?.title ?? "", places: spots.map(\.place)); ui.page = .build } label: { Label(L("План по дням"), systemImage: "wand.and.stars") }.buttonStyle(Pill(look: .dark, wide: true)).disabled(spots.count < 2).opacity(spots.count < 2 ? 0.4 : 1)
                        Round(icon: "map.fill", label: L("На карте"), size: 48) { ui.tab = .places; ui.shown = .shelf; dismiss(); ui.detent = .low; ui.fit(spots.map(\.place)) }
                        Round(icon: "plus", label: L("Найти место"), size: 48) { ui.page = .find }
                    }
                    // Места другой страны в поездку не зовём.
                    if let t = store.trip, spots.contains(where: { Planner.distance($0.place.coord, t.center) < 150 }) {
                        let here = spots.map(\.place).filter { Planner.distance($0.coord, t.center) < 150 }
                        Button { store.savePlaces(here); dismiss() } label: { Label(L("Взять в «\(t.title)»: \(here.count)"), systemImage: "suitcase.rolling.fill") }.buttonStyle(Pill(wide: true))
                    }
                } else {
                    Blank(icons: [("magnifyingglass", 0x1669C0), ("bookmark.fill", 0x6A45C8), ("wand.and.stars", 0xE8501F)], hex: 0x6A45C8, title: L("Список ждёт места"), text: L("Добавь их поиском или из своей коллекции, а потом собери план по дням.")) { Button { ui.page = .find } label: { Label(L("Найти место"), systemImage: "magnifyingglass") }.buttonStyle(Pill(look: .dark, wide: true)) }
                }
                if !spots.isEmpty {
                    LazyVStack(spacing: 0) {
                        ForEach(spots) { x in
                            if x.id != spots.first?.id { Divider().padding(.leading, 62) }
                            SpotRow(spot: x).contextMenu {
                                if let id { Button { store.changeWorld(L("Убрано из списка")) { w in if let i = w.shelf.spots.firstIndex(where: { $0.id == x.id }) { w.shelf.spots[i].lists.remove(id) } } } label: { Label(L("Убрать из списка"), systemImage: "minus.circle") } }
                                Button(role: .destructive) { store.changeWorld(L("Место удалено")) { $0.shelf.spots.removeAll { $0.id == x.id } } } label: { Label(L("Удалить из коллекции"), systemImage: "trash") }
                            }
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 4).card(24)
                }
                // Пока в списке пара мест, подсказываем, что ещё есть вокруг.
                if spots.count < 6, let c = spots.first?.place.coord { more(c, spots) }
                if let l { CoverRow(file: l.cover) { f in set(l.id) { $0.cover = f } }.padding(.top, 6) }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
        }
        .alert(asking == .folder ? L("Новая папка") : L("Название списка"), isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } })) {
            TextField(L("Название"), text: $text)
            Button(L("Сохранить")) {
                let n = text.trimmingCharacters(in: .whitespaces), folder = asking == .folder
                if !n.isEmpty, let id { set(id) { if folder { $0.folder = n } else { $0.title = n } } }
            }
            Button(L("Отмена"), role: .cancel) {}
        }
        .confirmationDialog(L("Удалить список?"), isPresented: $deleting, titleVisibility: .visible) {
            Button(L("Удалить список"), role: .destructive) { if let id { store.changeWorld(L("Список удалён, места остались")) { $0.shelf.remove(list: id) } }; dismiss() }
        }
    }
    /// Обложка списка: своя, коллаж или одно фото во всю ширину.
    private func face(_ l: SpotList?, _ s: [Spot]) -> some View {
        // В коллаж идут места с настоящими снимками.
        let top = (s.filter { PhotoStore.shared.rec($0.place)?.file != nil || $0.place.photo != nil } + s).reduce(into: [Spot]()) { r, x in if r.count < 3, !r.contains(where: { $0.id == x.id }) { r.append(x) } }
        return Group {
            if let c = l?.cover { StoredImage(file: c, size: 1200) } else {
                HStack(spacing: 4) {
                    PlacePicture(place: top[0].place, size: 900)
                    if top.count > 1 { VStack(spacing: 4) { ForEach(top.dropFirst()) { PlacePicture(place: $0.place) } }.frame(width: 118) }
                }
            }
        }
        .frame(height: 190).clipShape(.rect(cornerRadius: 26, style: .continuous))
    }
    /// Известное в этом же городе или стране, чего в списке ещё нет.
    @ViewBuilder private func more(_ c: Coord, _ s: [Spot]) -> some View {
        let known = (CityGuide.all.first { Planner.distance($0.coord, c) < 60 }.map { g in g.days.flatMap { $0 }.map(g.place) } ?? []) + Heritage.near(c, km: 400).prefix(16).map { $0.1.place($0.0) }
        let list = known.filter { p in !s.contains { Planner.distance($0.place.coord, p.coord) < 0.15 } }.prefix(8)
        if !list.isEmpty {
            Head(L("Можно добавить"))
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(list), id: \.name) { p in
                        VStack(alignment: .leading, spacing: 5) {
                            PlacePicture(place: p).frame(width: 156, height: 112).clipShape(.rect(cornerRadius: 20, style: .continuous))
                                .overlay(alignment: .topTrailing) { Button { withAnimation(DS.move) { if let id { store.keep([p], list: id) } else { store.keep([p]) } } } label: { RoundFace(icon: "plus", size: 32) }.buttonStyle(Press()).glass(.circle).padding(8).accessibilityLabel(L("Добавить «\(p.name)»")) }
                            Text(p.name).font(.footnote.weight(.semibold)).lineLimit(2)
                            Text(Fmt.km(Planner.distance(c, p.coord))).font(.caption).foregroundStyle(DS.mut)
                        }
                        .frame(width: 156, alignment: .topLeading)
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
    }
    private func set(_ id: UUID, _ f: (inout SpotList) -> Void) { store.changeWorld(nil) { w in if let i = w.shelf.lists.firstIndex(where: { $0.id == id }) { f(&w.shelf.lists[i]) } } }
    private func listing(_ s: [Spot]) -> String {
        s.map { "\($0.place.name)\nhttps://maps.apple.com/?ll=\($0.place.coord.lat),\($0.place.coord.lon)&q=\($0.place.name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")" }.joined(separator: "\n\n")
    }
}

struct SpotPage: View {
    var id: UUID
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var new = ""
    @State private var about: About.Text?
    @State private var deleting = false

    private func act(_ t: String, _ i: String, main: Bool = false, _ go: @escaping () -> Void) -> some View { Button(action: go) { face(t, i, main) }.buttonStyle(Press()) }
    private func face(_ t: String, _ i: String, _ main: Bool) -> some View {
        VStack(spacing: 5) { Image(systemName: i).font(.body.weight(.semibold)).frame(height: 22); Text(t).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.65) }
            .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 58).foregroundStyle(main ? DS.onSolid : DS.ink)
            .background { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(main ? DS.solid : DS.card) }.contentShape(.rect)
    }
    private func spotMap(_ p: Place) -> some View {
        Map(initialPosition: .region(MKCoordinateRegion(center: p.coord.cl, latitudinalMeters: 1600, longitudinalMeters: 1600)), interactionModes: []) {
            Annotation(p.name, coordinate: p.coord.cl) { Image(systemName: p.kind.icon).font(.footnote.bold()).foregroundStyle(.white).frame(width: 34, height: 34).background(Color(hex: p.kind.hex), in: .circle).overlay { Circle().strokeBorder(.white, lineWidth: 2.5) } }.annotationTitles(.hidden)
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted)).mapControlVisibility(.hidden).frame(height: 150).clipShape(.rect(cornerRadius: 24, style: .continuous)).allowsHitTesting(false).accessibilityHidden(true)
    }

    var body: some View {
        ScrollView {
            if let s = store.world.shelf.spots.first(where: { $0.id == id }) {
                let p = s.place
                VStack(alignment: .leading, spacing: 12) {
                    Hero(height: 330) { PlacePicture(place: p, size: 1200) } over: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(p.name).font(.title.bold()).tracking(-0.7)
                            Label(p.kind.title, systemImage: p.kind.icon).labelStyle(.titleAndIcon).font(.footnote.weight(.semibold)).padding(.horizontal, 13).frame(height: 32).background(.ultraThinMaterial, in: .capsule).environment(\.colorScheme, .dark)
                        }
                    }
                    let line = [p.address, s.code.map(Atlas.name) ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
                    if !line.isEmpty { Label(line, systemImage: "mappin.and.ellipse").font(.footnote).foregroundStyle(DS.mut).textSelection(.enabled) }
                    HStack(spacing: 8) {
                        // В поездку зовём, только если место рядом с ней.
                        let near = store.trip.map { Planner.distance($0.center, p.coord) < 150 } ?? false
                        if near { act(L("В поездку"), "plus", main: true) { store.savePlaces([p]); dismiss() } }
                        act(L("Маршрут"), "location.north.fill", main: !near) { Directions.open(p, walk: false) }
                        Menu { ForEach(MapsApp.allCases) { a in Button(a.title) { Directions.out(p, false, a) } } } label: { face(L("Другие карты"), "arrow.up.forward.app", false) }
                        if let u = p.url.flatMap(URL.init) { act(L("Сайт"), "globe") { openURL(u) } }
                        if let n = p.phone, let u = URL(string: "tel:" + n.filter { "+0123456789".contains($0) }) { act(L("Позвонить"), "phone.fill") { openURL(u) } }
                    }
                    if let about {
                        VStack(alignment: .leading, spacing: 6) { Text(about.text).font(.subheadline).lineSpacing(2); if let u = URL(string: about.page) { Link(L("Википедия, CC BY-SA"), destination: u).font(.caption).foregroundStyle(DS.mut) } }.padding(14).frame(maxWidth: .infinity, alignment: .leading).card().transition(.opacity)
                    }
                    spotMap(p)
                    ClipStrip(place: p)
                    Head(L("В каких списках"))
                    Wrap(gap: 8, line: 8) {
                        ForEach(store.world.shelf.sorted(.name)) { l in
                            let on = s.lists.contains(l.id)
                            Chip(title: l.title, icon: on ? "checkmark" : "plus", on: on) { change { if $0.lists.remove(l.id) == nil { $0.lists.insert(l.id) } } }
                        }
                    }
                    HStack(spacing: 6) {
                        TextField(L("Новый список"), text: $new).submitLabel(.done).onSubmit(create)
                        if !new.isEmpty { Button(action: create) { Image(systemName: "arrow.up.circle.fill").font(.title2).foregroundStyle(DS.ink).frame(width: 40, height: 28) }.accessibilityLabel(L("Создать список")) }
                    }
                    .field("list.bullet")
                    TextField(L("Заметка"), text: Binding(get: { p.note }, set: { v in change { $0.place.note = v } }), axis: .vertical).lineLimit(1...8).field("note.text")
                    Button { deleting = true } label: { Label(L("Удалить из коллекции"), systemImage: "trash").foregroundStyle(DS.bad) }.buttonStyle(Pill(wide: true))
                        .confirmationDialog(L("Удалить место?"), isPresented: $deleting, titleVisibility: .visible) { Button(L("Удалить из коллекции"), role: .destructive) { store.changeWorld(L("Место удалено")) { $0.shelf.spots.removeAll { $0.id == id } }; dismiss() } }
                }
                .task { if let t = await About.of(p) { withAnimation(DS.move) { about = t } } }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
            }
        }
        .scrollDismissesKeyboard(.interactively).sensoryFeedback(.selection, trigger: store.world.shelf.spots.first { $0.id == id }?.lists)
    }
    private func change(_ f: (inout Spot) -> Void) { store.changeWorld(nil) { w in if let i = w.shelf.spots.firstIndex(where: { $0.id == id }) { f(&w.shelf.spots[i]) } } }
    private func create() {
        let n = new.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        let l = store.newList(n); change { $0.lists.insert(l) }; new = ""
    }
}

/// Разбор накопленного: выбираешь список сверху и нажимаешь на места.
struct SorterPage: View {
    @Environment(Store.self) private var store
    @State private var target: UUID?
    @State private var code: String?
    @State private var kind: PlaceKind?
    @State private var name = ""
    @State private var start: Int?

    var body: some View {
        let s = store.world.shelf, all = s.unsorted
        let shown = all.filter { (code == nil || $0.code == code) && (kind == nil || $0.place.kind == kind) }
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Разобрать")).title().padding(.top, 24)
            let total = max(start ?? all.count, 1), done = max(0, total - all.count)
            Bar(part: Double(done) / Double(total), color: Color(hex: 0x6A45C8))
            Text(L("Осталось \(all.count)")).font(.caption).foregroundStyle(DS.mut).contentTransition(.numericText())
            ScrollView(.horizontal) {
                HStack(spacing: 8) { ForEach(s.sorted(.recent)) { l in Chip(title: "\(l.title) \(s.spots(in: l.id).count)", icon: "list.bullet", on: target == l.id) { target = l.id } } }.padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
            HStack {
                TextField(s.lists.isEmpty ? L("Назови первый список") : L("Новый список"), text: $name).submitLabel(.done).onSubmit(create)
                if !name.isEmpty { Button(action: create) { Image(systemName: "arrow.up.circle.fill").font(.title2).foregroundStyle(DS.ink).frame(width: 44, height: 44) }.accessibilityLabel(L("Создать список")) }
            }
            .padding(.leading, 16).frame(minHeight: 46).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous))
            HStack {
                Menu { Picker(L("Страна"), selection: $code) { Text(L("Все страны")).tag(String?.none); ForEach(Set(all.compactMap(\.code)).sorted { Atlas.name($0) < Atlas.name($1) }, id: \.self) { Text(Atlas.name($0)).tag(String?.some($0)) } } } label: { Label(code.map(Atlas.name) ?? L("Страна"), systemImage: "line.3.horizontal.decrease").frame(minHeight: 44) }
                Menu { Picker(L("Тип"), selection: $kind) { Text(L("Все типы")).tag(PlaceKind?.none); ForEach(PlaceKind.allCases) { Text($0.title).tag(PlaceKind?.some($0)) } } } label: { Text(kind?.title ?? L("Тип")).frame(minHeight: 44) }
                Spacer()
                if let target, shown.count > 1 { Button(L("Все \(shown.count) сюда")) { let ids = Set(shown.map(\.id)); withAnimation(DS.move) { put(ids, target) } }.disabled(shown.isEmpty) }
            }
            .font(.footnote.weight(.semibold))
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(shown) { x in
                        Button { if let target { withAnimation(DS.move) { put([x.id], target) } } } label: {
                            HStack(spacing: 12) {
                                PlacePicture(place: x.place).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 2) { Text(x.place.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading); Text(x.code.map(Atlas.name) ?? x.place.address).font(.caption).foregroundStyle(DS.mut).lineLimit(1) }
                                Spacer()
                                Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(target == nil ? DS.mut : DS.ink)
                            }
                            .foregroundStyle(DS.ink).contentShape(.rect)
                        }
                        .buttonStyle(Press()).disabled(target == nil).transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .padding(.bottom, 30)
                if all.isEmpty { Label(L("Всё разложено"), systemImage: "checkmark.seal.fill").font(.subheadline.bold()).foregroundStyle(Color.tint(0x16834F)).frame(maxWidth: .infinity).padding(40) }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 16)
        .onAppear { if start == nil { start = all.count }; target = target ?? s.sorted(.recent).first?.id }
        .sensoryFeedback(.success, trigger: all.count)
    }
    private func put(_ ids: Set<UUID>, _ l: UUID) { store.changeWorld(nil) { w in for i in w.shelf.spots.indices where ids.contains(w.shelf.spots[i].id) { w.shelf.spots[i].lists.insert(l) } } }
    private func create() { let n = name.trimmingCharacters(in: .whitespaces); guard !n.isEmpty else { return }; target = store.newList(n); name = "" }
}

/// Поиск по всему миру для коллекции. Пустым не бывает: виды мест, любимые города и чудеса света.
struct FindPage: View {
    var start = ""
    @Environment(Store.self) private var store
    @State private var text = ""
    @State private var found: [Place] = []
    @State private var state = 0
    @FocusState private var typing: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Найти место")).title().padding(.top, 24)
            HStack(spacing: 6) {
                TextField(L("Название и город"), text: $text).focused($typing).autocorrectionDisabled().submitLabel(.search)
                if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(DS.mut).frame(width: 34, height: 28) }.accessibilityLabel(L("Очистить")) }
            }
            .field("magnifyingglass")
            ScrollView {
                if text.isEmpty { ideas } else {
                    if state == 1, found.isEmpty { ProgressView().frame(maxWidth: .infinity).padding(40) }
                    if state == 2, found.isEmpty { Text(L("Ничего не нашлось. Добавь город или напиши название на местном языке.")).foregroundStyle(DS.mut).padding(.top, 20) }
                    if !found.isEmpty {
                        LazyVStack(spacing: 0) {
                            ForEach(found) { p in
                                if p.id != found.first?.id { Divider().padding(.leading, 62) }
                                PlaceLine(place: p, sub: p.address, fetch: false) { mark(p) }
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 4).card(24).padding(.bottom, 40)
                    }
                }
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
        }
        .foregroundStyle(DS.ink).padding(.horizontal, 16).sensoryFeedback(.success, trigger: store.world.shelf.spots.count)
        .onAppear { if text.isEmpty { text = start } }
        .task(id: text) {
            let q = text.trimmingCharacters(in: .whitespaces)
            guard q.count > 1 else { found = []; state = 0; return }
            state = 1
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            let r = (try? await PlaceSearch.anywhere(q)) ?? []
            guard !Task.isCancelled else { return }
            found = r; state = 2
        }
    }
    private func mark(_ p: Place) -> some View {
        let on = store.world.shelf.has(p)
        return Button { withAnimation(DS.quick) { store.keep([p]) } } label: { Image(systemName: on ? "bookmark.fill" : "bookmark").font(.body.weight(.semibold)).contentTransition(.symbolEffect(.replace)).foregroundStyle(DS.ink).frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(Press()).disabled(on).accessibilityLabel(on ? L("Уже в коллекции") : L("Сохранить в коллекцию"))
    }

    private var ideas: some View {
        let city = store.trip?.title ?? store.world.home?.name ?? L("Рим")
        let kinds: [(String, String, UInt32)] = [(L("Кофейни"), "cup.and.saucer.fill", 0x8A4F1D), (L("Рестораны"), "fork.knife", 0xA34A06), (L("Музеи"), "building.columns.fill", 0x4338B8), (L("Парки"), "tree.fill", 0x187A3B), (L("Виды"), "binoculars.fill", 0x1463B5), (L("Пляжи"), "beach.umbrella.fill", 0x0F6170), (L("Рынки"), "basket.fill", 0x9A2C8F), (L("Отели"), "bed.double.fill", 0x5B35B8)]
        return VStack(alignment: .leading, spacing: 10) {
            Tiles(count: 4) { ForEach(kinds, id: \.0) { t, i, h in Tile(icon: i, title: t, hex: h) { typing = false; text = "\(t) \(city)" } } }.padding(.top, 2)
            Head(L("Куда заглянуть"))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 12) {
                ForEach(CityGuide.all.shuffledByDay(store.today).prefix(12)) { g in
                    let p = g.place(g.days[0][0])
                    VStack(alignment: .leading, spacing: 5) {
                        PlacePicture(place: p).frame(height: 122).clipShape(.rect(cornerRadius: 20, style: .continuous)).overlay(alignment: .topTrailing) { mark(p).glass(.circle).scaleEffect(0.82).padding(4) }
                        Text(p.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text("\(Atlas.flag(g.code)) \(g.title)").font(.caption).foregroundStyle(DS.mut).lineLimit(1)
                    }
                }
            }
        }
        .padding(.bottom, 40)
    }
}
private extension Array where Element == CityGuide {
    /// Каждый день свой порядок, но в течение дня он не прыгает.
    func shuffledByDay(_ d: String) -> [CityGuide] {
        let s = d.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFFFF }
        return enumerated().sorted { ($0.offset * 7 + s) % 17 < ($1.offset * 7 + s) % 17 }.map(\.element)
    }
}
