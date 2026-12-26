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
        LazyVStack(spacing: 10) { ForEach(r) { SpotRow(spot: $0) } }
    }
}

struct SpotRow: View {
    var spot: Spot
    var hint: String?
    @Environment(UIState.self) private var ui
    var body: some View {
        Button { ui.page = .spot(spot.id) } label: {
            HStack(spacing: 12) {
                PlacePicture(place: spot.place).frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(spot.place.name).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).multilineTextAlignment(.leading)
                    Text(hint ?? [spot.place.address, spot.code.map(Atlas.name) ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: spot.place.kind.icon).font(.caption).foregroundStyle(spot.place.kind.tint).frame(width: 32, height: 32).background(spot.place.kind.soft, in: .circle)
            }
            .contentShape(.rect)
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
                        } label: { Image(systemName: "ellipsis").font(.headline).frame(width: 36, height: 36).track(.circle) }.accessibilityLabel(L("Действия со списком"))
                    }
                }.headRow()
                if let c = l?.cover { StoredImage(file: c, size: 1200).frame(height: 140).clipShape(.rect(cornerRadius: 18)) }
                else if spots.count > 2 { HStack(spacing: 4) { PlacePicture(place: spots[0].place, size: 900); VStack(spacing: 4) { PlacePicture(place: spots[1].place); PlacePicture(place: spots[2].place) }.frame(width: 118) }.frame(height: 190).clipShape(.rect(cornerRadius: 26, style: .continuous)) }
                if !spots.isEmpty {
                    Button { ui.draft = Draft(title: l?.title ?? "", places: spots.map(\.place)); ui.page = .build } label: { Label(L("Собрать план по дням"), systemImage: "wand.and.stars") }.buttonStyle(Pill(look: .dark, wide: true))
                    HStack(spacing: 8) {
                        if let t = store.trip { Button { store.savePlaces(spots.map(\.place)); dismiss() } label: { Text(L("В «\(t.title)»")) }.buttonStyle(Pill(wide: true)) }
                        Button { ui.tab = .places; ui.shown = .shelf; dismiss(); ui.detent = .low; ui.fit(spots.map(\.place)) } label: { Label(L("На карте"), systemImage: "map.fill") }.buttonStyle(Pill(wide: true))
                    }
                } else {
                    Blank(icons: [("magnifyingglass", 0x1669C0), ("bookmark.fill", 0x6A45C8), ("wand.and.stars", 0xE8501F)], hex: 0x6A45C8, title: L("Список ждёт места"), text: L("Добавь их поиском или из своей коллекции, а потом собери план по дням.")) { Button { ui.page = .find } label: { Label(L("Найти место"), systemImage: "magnifyingglass") }.buttonStyle(Pill(look: .dark, wide: true)) }
                }
                LazyVStack(spacing: 10) {
                    ForEach(spots) { x in
                        SpotRow(spot: x).contextMenu {
                            if let id { Button { store.changeWorld(L("Убрано из списка")) { w in if let i = w.shelf.spots.firstIndex(where: { $0.id == x.id }) { w.shelf.spots[i].lists.remove(id) } } } label: { Label(L("Убрать из списка"), systemImage: "minus.circle") } }
                            Button(role: .destructive) { store.changeWorld(L("Место удалено")) { $0.shelf.spots.removeAll { $0.id == x.id } } } label: { Label(L("Удалить из коллекции"), systemImage: "trash") }
                        }
                    }
                }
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

    var body: some View {
        ScrollView {
            if let s = store.world.shelf.spots.first(where: { $0.id == id }) {
                let p = s.place
                VStack(alignment: .leading, spacing: 12) {
                    PlacePicture(place: p, size: 1200).frame(height: 230).clipShape(.rect(cornerRadius: 26, style: .continuous))
                    HStack(alignment: .firstTextBaseline) { Text(p.name).font(.title2.bold()).tracking(-0.6); Spacer(); Tag(text: p.kind.title, icon: p.kind.icon, bg: p.kind.soft, fg: p.kind.tint) }
                    Text([p.address, s.code.map(Atlas.name) ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")).foregroundStyle(DS.mut).textSelection(.enabled)
                    HStack(spacing: 8) {
                        if store.trip != nil { Button { store.savePlaces([p]); dismiss() } label: { Label(L("В поездку"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true)) }
                        Button { Directions.open(p, walk: false) } label: { Label(L("Маршрут"), systemImage: "location.north.fill") }.buttonStyle(Pill(wide: true))
                        OtherMaps(place: p)
                    }
                    if let u = p.url.flatMap(URL.init) { Button { openURL(u) } label: { Label(L("Сайт"), systemImage: "globe") }.buttonStyle(Pill(wide: true)) }
                    ClipStrip(place: p)
                    Head(L("Списки"))
                    ForEach(store.world.shelf.sorted(.name)) { l in
                        let on = s.lists.contains(l.id)
                        Button { change { if $0.lists.remove(l.id) == nil { $0.lists.insert(l.id) } } } label: {
                            HStack { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.body).foregroundStyle(on ? DS.blue : DS.mut).contentTransition(.symbolEffect(.replace)); Text(l.title); Spacer() }.foregroundStyle(DS.ink).frame(minHeight: 44).contentShape(.rect)
                        }
                        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                    }
                    HStack {
                        TextField(L("Новый список"), text: $new).submitLabel(.done).onSubmit(create)
                        Button(action: create) { Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(DS.blue).frame(width: 44, height: 44) }.accessibilityLabel(L("Создать список"))
                    }
                    .padding(.leading, 16).frame(minHeight: 46).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous))
                    TextField(L("Заметка"), text: Binding(get: { p.note }, set: { v in change { $0.place.note = v } }), axis: .vertical).lineLimit(3...8).field()
                    Button(role: .destructive) { store.changeWorld(L("Место удалено")) { $0.shelf.spots.removeAll { $0.id == id } }; dismiss() } label: { Text(L("Удалить из коллекции")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44) }
                }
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
                Button(action: create) { Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(DS.blue).frame(width: 44, height: 44) }.accessibilityLabel(L("Создать список"))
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
                                Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(target == nil ? DS.mut : DS.blue)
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

/// Поиск по всему миру для коллекции.
struct FindPage: View {
    @Environment(Store.self) private var store
    @State private var text = ""
    @State private var found: [Place] = []
    @State private var state = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Найти место")).title().padding(.top, 24)
            TextField(L("Название и город"), text: $text).autocorrectionDisabled().submitLabel(.search).padding(.horizontal, 16).frame(minHeight: 46).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous))
            ScrollView {
                if state == 1, found.isEmpty { ProgressView().frame(maxWidth: .infinity).padding(40) }
                if state == 2, found.isEmpty { Text(L("Ничего не нашлось. Добавь город или напиши название на местном языке.")).foregroundStyle(DS.mut).padding(.top, 20) }
                LazyVStack(spacing: 10) {
                    ForEach(found) { p in
                        let on = store.world.shelf.has(p)
                        HStack(spacing: 12) {
                            PlacePicture(place: p, fetch: false).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 2) { Text(p.name).font(.subheadline.weight(.semibold)); Text(p.address).font(.caption).foregroundStyle(DS.mut).lineLimit(2) }
                            Spacer(minLength: 0)
                            Button { store.keep([p]) } label: { Image(systemName: on ? "bookmark.fill" : "bookmark").font(.body).contentTransition(.symbolEffect(.replace)).foregroundStyle(on ? DS.blue : DS.ink).frame(width: 44, height: 44) }.disabled(on).accessibilityLabel(on ? L("Уже в коллекции") : L("Сохранить в коллекцию"))
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .foregroundStyle(DS.ink).padding(.horizontal, 16).sensoryFeedback(.success, trigger: store.world.shelf.spots.count)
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
}
