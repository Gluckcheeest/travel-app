import MapKit
import SwiftUI

/// Коллекция: места из всех поездок и планов, списки, папки и источники.
struct ShelfView: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    enum Side: String { case lists, places, sources }
    @AppStorage("shelfSort") private var sort = Shelf.Sort.recent.rawValue
    @AppStorage("spotSort") private var order = SpotSort.recent.rawValue
    @AppStorage("spotGrid") private var tiles = false
    @State private var side = Side.lists
    @State private var text = ""
    @State private var filter = SpotFilter()
    @State private var filtering = false
    @State private var naming = false
    @State private var name = ""
    /// Отмеченные места. nil: не выбираем.
    @State private var picked: Set<UUID>?
    @State private var deleting = false

    var body: some View {
        let s = store.world.shelf, on = !text.isEmpty || filter.count > 0
        VStack(alignment: .leading, spacing: 12) {
            if s.spots.isEmpty && s.lists.isEmpty { empty } else {
                HStack(spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(DS.mut)
                        TextField(L("Искать в коллекции"), text: $text).autocorrectionDisabled()
                        if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(DS.mut).frame(width: 44, height: 44) }.accessibilityLabel(L("Очистить")) }
                    }
                    .padding(.leading, 16).padding(.trailing, 4).frame(minHeight: 46).background(DS.card, in: .rect(cornerRadius: 16, style: .continuous))
                    Button { filtering = true } label: {
                        Image(systemName: "slider.horizontal.3").font(.body.weight(.semibold)).foregroundStyle(filter.count > 0 ? DS.onSolid : DS.ink).frame(width: 46, height: 46)
                            .background(filter.count > 0 ? DS.solid : DS.card, in: .rect(cornerRadius: 16, style: .continuous))
                            .overlay(alignment: .topTrailing) { if filter.count > 0 { Text("\(filter.count)").font(.caption2.bold()).foregroundStyle(.white).frame(width: 18, height: 18).background(DS.accent, in: .circle).offset(x: 5, y: -5).transition(.scale) } }.contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityLabel(L("Фильтры"))
                }
                if filter.count > 0 { active(s) }
                if on { places(s) } else {
                    Text(summary(s)).font(.footnote).foregroundStyle(DS.mut).padding(.leading, 2)
                    Segments([(Side.lists, L("Списки")), (.places, L("Места")), (.sources, L("Источники"))], $side)
                    switch side {
                    case .lists: main(s)
                    case .places: places(s)
                    case .sources: sources(s)
                    }
                }
            }
        }
        .animation(DS.quick, value: filter)
        .sheet(isPresented: $filtering) { FilterSheet(filter: $filter, shelf: s) }
        .onChange(of: side) { picked = nil }
        #if DEBUG
        .onAppear { if let d = UserDefaults.standard.string(forKey: "shelfDemo") { side = d == "shelfsources" ? .sources : .places; filtering = d == "shelffilter"; UserDefaults.standard.removeObject(forKey: "shelfDemo") } }
        #endif
        .alert(L("Новый список"), isPresented: $naming) {
            TextField(L("Кофейни, Рим, На выходные"), text: $name)
            Button(L("Создать")) { let n = name.trimmingCharacters(in: .whitespaces); if !n.isEmpty { let id = store.newList(n); if let p = picked, !p.isEmpty { put(p, id) } else { ui.page = .list(id) } }; name = "" }
            Button(L("Отмена"), role: .cancel) { name = "" }
        }
        .confirmationDialog(L("Удалить выбранные места?"), isPresented: $deleting, titleVisibility: .visible) {
            Button(L("Удалить из коллекции"), role: .destructive) { let p = picked ?? []; store.changeWorld(L("Удалено: \(p.count)")) { $0.shelf.spots.removeAll { p.contains($0.id) } }; picked = nil }
        }
    }

    private func summary(_ s: Shelf) -> String {
        let lands = Set(s.spots.compactMap(\.code)).count, towns = Set(s.spots.compactMap { TownBook.shared.town($0.place.coord)?.id }).count
        return [Fmt.plural(towns, L("город"), L("города"), L("городов")), Fmt.plural(lands, L("страна"), L("страны"), L("стран"))].joined(separator: ", ")
    }
    private var fromTrips: [Place] { store.trips.filter { !$0.isSample || store.trips.count == 1 }.flatMap(\.places).filter { $0.kind != .stay && $0.kind != .move && !store.world.shelf.has($0) } }

    private var empty: some View {
        Blank(icons: [("bookmark.fill", 0x6A45C8), ("list.star", 0x1669C0), ("suitcase.rolling.fill", 0x0E8A66)], hex: 0x6A45C8, title: L("Все места в одной коллекции"), text: L("Сохраняй места впрок, раскладывай по спискам и папкам, а потом бери в поездку.")) {
            Button { ui.page = .tool(.importer) } label: { Label(L("Импорт мест"), systemImage: "square.and.arrow.down") }.buttonStyle(Pill(look: .dark, wide: true))
            Button { ui.page = .find } label: { Label(L("Найти место"), systemImage: "magnifyingglass") }.buttonStyle(Pill(wide: true))
            take
        }
    }
    @ViewBuilder private var take: some View {
        let p = fromTrips
        if !p.isEmpty { Button { store.keep(p) } label: { Label(L("Взять из поездок: \(p.count)"), systemImage: "suitcase.rolling.fill") }.buttonStyle(Pill(wide: true)) }
    }

    /// Выбранные фильтры плашками: видно, что отобрано, и каждый снимается отдельно.
    private func active(_ s: Shelf) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(filter.codes.sorted(), id: \.self) { c in off("\(Atlas.flag(c)) \(Atlas.name(c))") { filter.codes.remove(c) } }
                ForEach(filter.towns.sorted(), id: \.self) { t in off(Cities.shared.byKey(t)?.name ?? t) { filter.towns.remove(t) } }
                ForEach(PlaceKind.allCases.filter(filter.kinds.contains)) { k in off(k.title) { filter.kinds.remove(k) } }
                ForEach(filter.sources.sorted(), id: \.self) { x in off(FilterSheet.source(x)) { filter.sources.remove(x) } }
                Button(L("Сбросить")) { filter = SpotFilter() }.font(.footnote.weight(.semibold)).foregroundStyle(DS.mut).frame(minHeight: 36).padding(.horizontal, 8)
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
    }
    private func off(_ t: String, _ go: @escaping () -> Void) -> some View {
        Button { withAnimation(DS.quick) { go() } } label: { HStack(spacing: 6) { Text(t); Image(systemName: "xmark").font(.caption2.bold()) }.font(.footnote.weight(.semibold)).foregroundStyle(DS.onSolid).padding(.horizontal, 12).frame(height: 34).background(DS.solid, in: .capsule).contentShape(Rectangle().inset(by: -5)) }.buttonStyle(Press()).accessibilityHint(L("Снять фильтр"))
    }

    // MARK: списки

    @ViewBuilder private func main(_ s: Shelf) -> some View {
        let left = s.unsorted
        if !left.isEmpty { tray(left) }
        HStack {
            Head(L("Списки: \(s.lists.count)"))
            Menu { Picker(L("Порядок"), selection: $sort) { ForEach(Shelf.Sort.allCases) { Text($0.title).tag($0.rawValue) } }; if s.lists.count > 1 { Button { ui.page = .arrange } label: { Label(L("Переставить"), systemImage: "line.3.horizontal") } } } label: { Label(Shelf.Sort(rawValue: sort)?.title ?? "", systemImage: "arrow.up.arrow.down").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut).frame(minHeight: 44) }
        }
        let lists = s.sorted(Shelf.Sort(rawValue: sort) ?? .recent)
        ForEach(s.folders, id: \.self) { f in
            DisclosureGroup {
                grid(lists.filter { $0.folder == f }, s).padding(.top, 6)
            } label: { Label("\(f), \(lists.filter { $0.folder == f }.count)", systemImage: "folder.fill").font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).frame(minHeight: 40) }.tint(DS.mut)
        }
        grid(lists.filter { $0.folder == nil }, s)
        HStack(spacing: 8) {
            Button { naming = true } label: { Label(L("Список"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true))
            Button { ui.page = .tool(.importer) } label: { Label(L("Импорт"), systemImage: "square.and.arrow.down") }.buttonStyle(Pill(wide: true))
            Button { ui.page = .find } label: { Label(L("Место"), systemImage: "magnifyingglass") }.buttonStyle(Pill(wide: true)).accessibilityLabel(L("Найти место для коллекции"))
        }
        take
    }
    /// Неразобранное: одним нажатием по городам или руками.
    private func tray(_ l: [Spot]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                HStack(spacing: -16) { ForEach(Array(l.suffix(3).reversed())) { PlacePicture(place: $0.place).frame(width: 40, height: 40).clipShape(.circle).overlay { Circle().strokeBorder(DS.card, lineWidth: 2.5) } } }
                VStack(alignment: .leading, spacing: 1) { Text(L("Разобрать по спискам")).font(.subheadline.weight(.semibold)); Text(L("Без списка: \(l.count)")).font(.caption).foregroundStyle(DS.mut).contentTransition(.numericText()) }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Button { withAnimation(DS.move) { store.changeWorld(L("Разложено по городам: \(l.count)")) { _ = $0.shelf.sortByTown(date: store.today) { TownBook.shared.town($0) } } } } label: { Label(L("По городам"), systemImage: "wand.and.stars") }.buttonStyle(Pill(look: .dark, wide: true))
                Button { ui.page = .sorter } label: { Text(L("Самому")) }.buttonStyle(Pill(wide: true))
            }
        }
        .foregroundStyle(DS.ink).padding(14).card(24)
    }

    private func grid(_ l: [SpotList], _ s: Shelf) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) { ForEach(l) { row($0, s) } }
    }
    /// Список обложкой: одно крупное фото и два маленьких.
    private func row(_ l: SpotList, _ s: Shelf) -> some View {
        let p = s.spots(in: l.id), towns = Set(p.compactMap { TownBook.shared.town($0.place.coord)?.id }).count, lands = Set(p.compactMap(\.code)), face = Array(p.suffix(3).reversed())
        return Button { ui.page = .list(l.id) } label: {
            Group {
                if let c = l.cover { StoredImage(file: c, size: 600) } else if face.isEmpty {
                    ZStack { DS.knob; Image(systemName: "bookmark.fill").font(.largeTitle).foregroundStyle(DS.mut) }
                } else {
                    HStack(spacing: 2) {
                        PlacePicture(place: face[0].place)
                        if face.count > 1 { VStack(spacing: 2) { ForEach(face.dropFirst()) { PlacePicture(place: $0.place) } }.frame(width: 54) }
                    }
                }
            }
            .frame(height: 156).frame(maxWidth: .infinity)
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .init(x: 0.5, y: 0.3), endPoint: .bottom) }
            .overlay(alignment: .topLeading) { Text("\(p.count)").font(.caption.bold()).monospacedDigit().foregroundStyle(.white).padding(.horizontal, 9).frame(height: 24).background(.black.opacity(0.4), in: .capsule).padding(9).accessibilityHidden(true) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(l.title).font(.headline).lineLimit(1)
                    Text(p.isEmpty ? L("Пока пусто") : lands.count == 1 ? "\(Atlas.name(lands.first!)), \(Fmt.plural(towns, L("город"), L("города"), L("городов")))" : "\(Fmt.plural(lands.count, L("страна"), L("страны"), L("стран"))), \(Fmt.plural(towns, L("город"), L("города"), L("городов")))").font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                }
                .foregroundStyle(.white).padding(12)
            }
            .clipShape(.rect(cornerRadius: 24, style: .continuous)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityLabel("\(l.title), \(Fmt.plural(p.count, L("место"), L("места"), L("мест")))")
    }

    // MARK: места

    private func sorted(_ s: Shelf) -> [Spot] {
        let r = s.spots.filter { x in filter.fits(x, source: s.sources(x), town: TownBook.shared.town(x.place.coord)?.id) && (text.isEmpty || x.place.name.localizedCaseInsensitiveContains(text) || x.place.address.localizedCaseInsensitiveContains(text) || TownBook.shared.town(x.place.coord)?.name.localizedCaseInsensitiveContains(text) == true) }
        if order == SpotSort.met.rawValue { return r.enumerated().sorted { ($0.element.origins.count, $0.offset) > ($1.element.origins.count, $1.offset) }.map(\.element) }
        return order == SpotSort.name.rawValue ? r.sorted { $0.place.name.localizedCaseInsensitiveCompare($1.place.name) == .orderedAscending } : r.reversed()
    }
    @ViewBuilder private func places(_ s: Shelf) -> some View {
        let r = sorted(s)
        HStack(spacing: 14) {
            Text(Fmt.plural(r.count, L("место"), L("места"), L("мест"))).font(.headline).contentTransition(.numericText(value: Double(r.count)))
            Spacer(minLength: 0)
            Menu { Picker(L("Порядок"), selection: $order) { ForEach(SpotSort.allCases) { Text($0.title).tag($0.rawValue) } } } label: { Label(SpotSort(rawValue: order)?.title ?? "", systemImage: "arrow.up.arrow.down").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut).frame(minHeight: 44) }
            Button { withAnimation(DS.move) { tiles.toggle() } } label: { Image(systemName: tiles ? "list.bullet" : "square.grid.2x2").font(.subheadline.weight(.semibold)).foregroundStyle(DS.mut).contentTransition(.symbolEffect(.replace)).frame(width: 30, height: 44) }.accessibilityLabel(tiles ? L("Показать строками") : L("Показать сеткой"))
            Button(picked == nil ? L("Выбрать") : L("Готово")) { withAnimation(DS.quick) { picked = picked == nil ? [] : nil } }.font(.footnote.weight(.semibold)).frame(minHeight: 44)
        }
        .foregroundStyle(DS.ink)
        if let picked { acts(picked, r) }
        if r.isEmpty { Text(L("Таких мест в коллекции нет.")).foregroundStyle(DS.mut) }
        if order == SpotSort.town.rawValue {
            ForEach(Cluster.make(r.map(\.place))) { c in
                let ids = Set(c.places.map(\.id))
                HStack(spacing: 8) {
                    Text(c.code.map(Atlas.flag) ?? "📍"); Text(c.name).font(.subheadline.weight(.semibold)); Text("\(c.places.count)").font(.footnote).foregroundStyle(DS.mut); Spacer()
                    if let p = picked { Button { withAnimation(DS.quick) { picked = ids.isSubset(of: p) ? p.subtracting(ids) : p.union(ids) } } label: { Check(on: ids.isSubset(of: p)).frame(width: 44, height: 36) }.accessibilityLabel(L("Выбрать весь город")) }
                }
                .padding(.top, 4)
                block(r.filter { ids.contains($0.id) })
            }
        } else if !r.isEmpty { block(r) }
    }
    @ViewBuilder private func block(_ r: [Spot]) -> some View {
        if tiles {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 3), spacing: 12) { ForEach(r) { x in Button { tap(x) } label: { SpotTile(place: x.place, on: picked?.contains(x.id)) }.buttonStyle(Press()) } }
        } else {
            LazyVStack(spacing: 0) { ForEach(r) { x in
                if x.id != r.first?.id { Divider().padding(.leading, 62) }
                if let p = picked { Button { tap(x) } label: { PlaceLine(place: x.place, sub: x.place.address.isEmpty ? x.place.kind.title : x.place.address) { Check(on: p.contains(x.id)) } }.buttonStyle(Press()).accessibilityAddTraits(p.contains(x.id) ? .isSelected : []) } else { SpotRow(spot: x) }
            } }.padding(.horizontal, 12).padding(.vertical, 4).card(24)
        }
    }
    private func tap(_ x: Spot) { if var p = picked { if p.remove(x.id) == nil { p.insert(x.id) }; withAnimation(DS.quick) { picked = p } } else { ui.page = .spot(x.id) } }
    /// Что сделать с отмеченным.
    private func acts(_ p: Set<UUID>, _ r: [Spot]) -> some View {
        let l = store.world.shelf.spots.filter { p.contains($0.id) }.map(\.place)
        return VStack(spacing: 8) {
            HStack {
                Text(L("Выбрано: \(p.count)")).font(.subheadline.weight(.semibold)).contentTransition(.numericText())
                Spacer()
                Button(p.count == r.count ? L("Снять всё") : L("Выбрать все")) { withAnimation(DS.quick) { picked = p.count == r.count ? [] : Set(r.map(\.id)) } }.font(.footnote.weight(.semibold)).frame(minHeight: 36)
            }
            HStack(spacing: 8) {
                Menu { ForEach(store.world.shelf.sorted(.recent)) { x in Button(x.title) { put(p, x.id) } }; Button { naming = true } label: { Label(L("Новый список"), systemImage: "plus") } } label: { act("bookmark.fill", L("В список")) }
                Menu { if let t = store.trip { Button(L("В «\(t.title)»")) { store.savePlaces(l); picked = nil } }; Button(L("Новая поездка")) { ui.draft = Draft(title: "", places: l); picked = nil; ui.page = .newTrip } } label: { act("suitcase.rolling.fill", L("В поездку")) }
                Button { deleting = true } label: { act("trash", L("Удалить")) }
            }
            .disabled(p.isEmpty).opacity(p.isEmpty ? 0.45 : 1)
        }
        .foregroundStyle(DS.ink).padding(12).card(22).transition(.move(edge: .top).combined(with: .opacity))
    }
    private func act(_ i: String, _ t: String) -> some View { VStack(spacing: 4) { Image(systemName: i).font(.body.weight(.semibold)).frame(height: 20); Text(t).font(.caption2.weight(.semibold)).lineLimit(1) }.foregroundStyle(DS.ink).frame(maxWidth: .infinity, minHeight: 54).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous)).contentShape(.rect) }
    private func put(_ ids: Set<UUID>, _ l: UUID) {
        let t = store.world.shelf.lists.first { $0.id == l }?.title ?? ""
        store.changeWorld(L("В «\(t)»: \(Fmt.plural(ids.count, L("место"), L("места"), L("мест")))")) { w in for i in w.shelf.spots.indices where ids.contains(w.shelf.spots[i].id) { w.shelf.spots[i].lists.insert(l) } }
        picked = nil
    }

    // MARK: источники

    @ViewBuilder private func sources(_ s: Shelf) -> some View {
        if s.origins.isEmpty {
            Blank(icons: [("play.rectangle.fill", 0xC02860), ("doc.richtext.fill", 0x1669C0), ("list.star", 0x16834F)], title: L("Откуда ты берёшь идеи"), text: L("Здесь останутся ролики, статьи и списки, из которых пришли места.")) { Button { ui.page = .tool(.importer) } label: { Label(L("Импорт мест"), systemImage: "square.and.arrow.down") }.buttonStyle(Pill(look: .dark, wide: true)) }
        } else {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 14) { ForEach(s.origins) { o in Button { ui.page = .source(o.id) } label: { OriginCard(origin: o, places: s.spots(from: o.id).map(\.place), width: nil) }.buttonStyle(Press()) } }
            Button { ui.page = .tool(.importer) } label: { Label(L("Ещё импорт"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true))
        }
    }
}

/// Место плиткой: фото, имя и отметка выбора.
struct SpotTile: View {
    var place: Place
    /// nil: просто плитка, без отметки.
    var on: Bool?
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            PlacePicture(place: place).aspectRatio(1, contentMode: .fit).clipShape(.rect(cornerRadius: 18, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DS.ink, lineWidth: on == true ? 2.5 : 0) }
                .overlay(alignment: .topTrailing) { if let on { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).symbolRenderingMode(.palette).foregroundStyle(on ? DS.onSolid : .white, on ? DS.solid : .white).background { if !on { Circle().fill(.black.opacity(0.3)) } }.contentTransition(.symbolEffect(.replace)).padding(7) } }
            Text(place.name).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
        }
        .foregroundStyle(DS.ink).contentShape(.rect).accessibilityAddTraits(on == true ? .isSelected : [])
    }
}

/// Все фильтры коллекции на одном листе: сразу видно, сколько мест останется.
struct FilterSheet: View {
    @Binding var filter: SpotFilter
    var shelf: Shelf
    @Environment(\.dismiss) private var dismiss
    static func source(_ x: String) -> String { Origin.Kind(rawValue: x)?.title ?? L("Добавлено руками") }

    var body: some View {
        let rows = shelf.spots.map { s in (s, shelf.sources(s), TownBook.shared.town(s.place.coord)) }
        let left = rows.filter { filter.fits($0.0, source: $0.1, town: $0.2?.id) }.count
        let lands = Dictionary(grouping: rows.filter { $0.0.code != nil }) { $0.0.code! }.sorted { ($1.value.count, $0.key) < ($0.value.count, $1.key) }
        let kinds = Dictionary(grouping: rows) { $0.0.place.kind }.mapValues(\.count), from = Dictionary(grouping: rows.flatMap { Array($0.1) }) { $0 }.mapValues(\.count)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Фильтры")).title(filter.count == 0 ? L("Покажу только нужное") : L("Выбрано: \(filter.count)"))
                if !lands.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(lands, id: \.key) { c, l in
                                let on = filter.codes.contains(c)
                                Button { withAnimation(DS.move) { flip(&filter.codes, c); if on { let t = Set(l.compactMap { $0.2?.id }); filter.towns.subtract(t) } } } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack { Text(Atlas.flag(c)).font(.title2); Spacer(minLength: 0); Text("\(l.count)").font(.footnote.weight(.semibold)).monospacedDigit().opacity(0.65) }
                                        Text(Atlas.name(c)).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                                    }
                                    .foregroundStyle(on ? DS.onSolid : DS.ink).padding(12).frame(width: 118, height: 82).background(on ? DS.solid : DS.card, in: .rect(cornerRadius: 22, style: .continuous)).contentShape(.rect)
                                }
                                .buttonStyle(Press()).accessibilityLabel("\(Atlas.name(c)) \(l.count)").accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
                    // Города появляются только у выбранных стран.
                    let towns = Dictionary(grouping: lands.filter { filter.codes.contains($0.key) }.flatMap { $0.value.compactMap(\.2) }) { $0.id }.values.sorted { ($1.count, $0[0].name) < ($0.count, $1[0].name) }
                    if towns.count > 1 { Wrap(gap: 7, line: 8) { ForEach(towns.prefix(24), id: \.[0].id) { t in Chip(title: "\(t[0].name) \(t.count)", on: filter.towns.contains(t[0].id)) { flip(&filter.towns, t[0].id) } } }.transition(.opacity) }
                }
                Head(L("Что это"))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
                    ForEach(PlaceKind.allCases.filter { kinds[$0] != nil }) { k in
                        let on = filter.kinds.contains(k)
                        Button { withAnimation(DS.quick) { flip(&filter.kinds, k) } } label: {
                            VStack(spacing: 5) { Image(systemName: k.icon).font(.system(size: 17, weight: .semibold)).symbolEffect(.bounce, value: on).frame(height: 21); Text(k.title).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7); Text("\(kinds[k] ?? 0)").font(.caption2).monospacedDigit().opacity(0.6) }
                                .foregroundStyle(on ? DS.onSolid : DS.ink).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 74).background(on ? DS.solid : DS.card, in: .rect(cornerRadius: 20, style: .continuous)).contentShape(.rect)
                        }
                        .buttonStyle(Press()).accessibilityLabel("\(k.title) \(kinds[k] ?? 0)").accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                if from.count > 1 {
                    Head(L("Откуда"))
                    Wrap(gap: 7, line: 8) { ForEach(from.keys.sorted { (from[$0] ?? 0, $1) > (from[$1] ?? 0, $0) }, id: \.self) { x in Chip(title: "\(Self.source(x)) \(from[x] ?? 0)", icon: Origin.Kind(rawValue: x)?.icon ?? "hand.point.up.left.fill", on: filter.sources.contains(x)) { flip(&filter.sources, x) } } }
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 8) {
                if filter.count > 0 { Button(L("Сбросить")) { withAnimation(DS.quick) { filter = SpotFilter() } }.buttonStyle(Pill()) }
                Button { dismiss() } label: { Text(left == 0 ? L("Ничего не подходит") : L("Показать: \(Fmt.plural(left, L("место"), L("места"), L("мест")))")).contentTransition(.numericText(value: Double(left))) }.buttonStyle(Pill(look: .dark, wide: true)).disabled(left == 0)
            }
            .dock()
        }
        .fitted("filter").sheetLook(Lesson(id: "filter", icon: "slider.horizontal.3", hex: 0x1669C0)).sensoryFeedback(.selection, trigger: filter)
    }
    private func flip<T: Hashable>(_ s: inout Set<T>, _ v: T) { if s.remove(v) == nil { s.insert(v) } }
}

/// Источник: ролик или ссылка и всё, что из неё взято.
struct SourcePage: View {
    var id: UUID
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let s = store.world.shelf
        ScrollView {
            if let o = s.origins.first(where: { $0.id == id }) {
                let l = s.spots(from: id), clip = store.clips.first { $0.page?.absoluteString == o.link }
                VStack(alignment: .leading, spacing: 14) {
                    Text(o.name).title("\(o.kind.title), \(Cluster.line(Cluster.make(l.map(\.place))))").lineLimit(3)
                    if let clip { ClipHead(clip: clip, count: l.count) } else { OriginFace(origin: o, places: l.map(\.place)).frame(height: 180).clipShape(.rect(cornerRadius: 26, style: .continuous)) }
                    HStack(spacing: 8) {
                        Button { ui.draft = Draft(title: "", places: l.map(\.place)); ui.page = .build } label: { Label(L("План по дням"), systemImage: "wand.and.stars") }.buttonStyle(Pill(look: .dark, wide: true)).disabled(l.count < 2)
                        if let u = o.link.flatMap(URL.init) { Link(destination: u) { Label(L("Открыть"), systemImage: "arrow.up.forward") }.buttonStyle(Pill(wide: true)) }
                    }
                    if !l.isEmpty { LazyVStack(spacing: 0) { ForEach(l) { x in if x.id != l.first?.id { Divider().padding(.leading, 62) }; SpotRow(spot: x) } }.padding(.horizontal, 12).padding(.vertical, 4).card(24) }
                    Button { store.changeWorld(L("Источник убран, места остались")) { $0.shelf.remove(origin: id) }; dismiss() } label: { Text(L("Убрать источник")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44) }
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
            }
        }
    }
}

struct SpotRow: View {
    var spot: Spot
    var hint: String?
    @Environment(UIState.self) private var ui
    var body: some View {
        Button { ui.page = .spot(spot.id) } label: {
            HStack(spacing: 12) {
                PlacePicture(place: spot.place).frame(width: 58, height: 58).clipShape(.rect(cornerRadius: 16, style: .continuous)).kindBadge(spot.place)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(spot.place.name).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).multilineTextAlignment(.leading)
                        if spot.origins.count > 1 { Text("×\(spot.origins.count)").font(.caption2.bold()).monospacedDigit().foregroundStyle(.white).padding(.horizontal, 6).frame(height: 18).background(DS.accent, in: .capsule).accessibilityLabel(L("Встретилось раз: \(spot.origins.count)")) }
                    }
                    Text(hint ?? [spot.place.address.isEmpty ? spot.place.kind.title : spot.place.address, spot.code.map(Atlas.name) ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut)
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
                            Button { ui.page = .send(.list(l.id)) } label: { Label(L("Отдать другу с Daleko"), systemImage: "qrcode") }
                            ShareLink(item: listing(spots)) { Label(L("Отправить текстом"), systemImage: "square.and.arrow.up") }
                            Button(role: .destructive) { deleting = true } label: { Label(L("Удалить список"), systemImage: "trash") }
                        } label: { RoundFace(icon: "ellipsis").track(.circle) }.accessibilityLabel(L("Действия со списком"))
                    }
                }.headRow()
                if !spots.isEmpty { face(l, spots) }
                if !spots.isEmpty {
                    HStack(spacing: 8) {
                        Button { ui.draft = Draft(title: l?.title ?? "", places: spots.map(\.place)); ui.page = .build } label: { Label(L("План по дням"), systemImage: "wand.and.stars") }.buttonStyle(Pill(look: .dark, wide: true)).disabled(spots.count < 2)
                        Round(icon: "map.fill", label: L("На карте"), size: 48) { ui.tab = .places; ui.shown = .shelf; dismiss(); ui.detent = .low; ui.fit(spots.map(\.place)) }
                        Round(icon: "plus", label: L("Найти место"), size: 48) { ui.page = .find }
                    }
                    // Места другой страны в поездку не зовём.
                    if let t = store.trip, spots.contains(where: { t.reach($0.place.coord) < 150 }) {
                        let here = spots.map(\.place).filter { t.reach($0.coord) < 150 }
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
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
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
    @State private var street = ""
    @State private var about: About.Text?
    @State private var deleting = false
    @State private var copied = 0

    private func act(_ t: String, _ i: String, main: Bool = false, _ go: @escaping () -> Void) -> some View { Button(action: go) { face(t, i, main) }.buttonStyle(Press()) }
    private func face(_ t: String, _ i: String, _ main: Bool) -> some View {
        VStack(spacing: 5) { Image(systemName: i).font(.body.weight(.semibold)).frame(height: 22); Text(t).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.65) }
            .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 58).foregroundStyle(main ? DS.onSolid : DS.ink)
            .background { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(main ? DS.solid : DS.card) }.contentShape(.rect)
    }
    var body: some View {
        ScrollView {
            if let s = store.world.shelf.spots.first(where: { $0.id == id }) {
                let p = s.place
                VStack(alignment: .leading, spacing: 12) {
                    Hero(height: 262) { PlacePicture(place: p, size: 1200) } over: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(p.name).font(.title.bold()).tracking(-0.7)
                            Label(p.kind.title, systemImage: p.kind.icon).labelStyle(.titleAndIcon).font(.footnote.weight(.semibold)).padding(.horizontal, 13).frame(height: 32).background(.ultraThinMaterial, in: .capsule).environment(\.colorScheme, .dark)
                        }
                    }
                    let line = [street.isEmpty ? Streets.known(p) : street, s.code.map(Atlas.name) ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
                    if !line.isEmpty { Button { UIPasteboard.general.string = line; copied += 1 } label: { HStack(alignment: .firstTextBaseline, spacing: 6) { Image(systemName: "mappin.and.ellipse"); Text(line).multilineTextAlignment(.leading); Image(systemName: copied > 0 ? "checkmark" : "doc.on.doc").contentTransition(.symbolEffect(.replace)) }.font(.footnote).foregroundStyle(DS.mut).frame(minHeight: 36).contentShape(.rect) }.buttonStyle(Press()).sensoryFeedback(.success, trigger: copied).accessibilityHint(L("Скопировать адрес")) }
                    HStack(spacing: 8) {
                        // В поездку зовём, только если место рядом с ней.
                        let near = store.trip.map { $0.reach(p.coord) < 150 } ?? false
                        if near { act(L("В поездку"), "plus", main: true) { store.savePlaces([p]); dismiss() } }
                        act(L("Маршрут"), "location.north.fill", main: !near) { Directions.open(p, walk: false) }
                        Menu { MapsList(place: p) } label: { face(L("Другие карты"), "arrow.up.forward.app", false) }.menuOrder(.fixed)
                        if let u = p.url.flatMap(URL.init) { act(L("Сайт"), "globe") { openURL(u) } }
                        if let n = p.phone, let u = URL(string: "tel:" + n.filter { "+0123456789".contains($0) }) { act(L("Позвонить"), "phone.fill") { openURL(u) } }
                    }
                    if let about {
                        VStack(alignment: .leading, spacing: 6) { Text(about.text).font(.subheadline).lineSpacing(2); if let u = URL(string: about.page) { Link(L("Википедия, CC BY-SA"), destination: u).font(.caption).foregroundStyle(DS.mut) } }.padding(14).frame(maxWidth: .infinity, alignment: .leading).card().transition(.opacity)
                    }
                    PlaceMap(place: p)
                    PrepCard(place: p, prep: Binding(get: { p.prep ?? Prep() }, set: { v in change { $0.place.prep = v.empty ? nil : v } }))
                    MetIn(place: p)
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
                    TextField(L("Заметка"), text: Binding(get: { p.note }, set: { v in change { $0.place.note = v } }), axis: .vertical).lineLimit(1...8).field("note.text", tall: true)
                    Button { deleting = true } label: { Label(L("Удалить из коллекции"), systemImage: "trash").foregroundStyle(DS.bad) }.buttonStyle(Pill(wide: true))
                        .confirmationDialog(L("Удалить место?"), isPresented: $deleting, titleVisibility: .visible) { Button(L("Удалить из коллекции"), role: .destructive) { store.changeWorld(L("Место удалено")) { $0.shelf.spots.removeAll { $0.id == id } }; dismiss() } }
                }
                .task { if let t = await About.of(p) { withAnimation(DS.move) { about = t } } }
                .task { if let a = await Streets.of(p) { street = a } }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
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

/// Разбор накопленного: сверху списки, ниже места. Выбрал список, и каждое нажатие отправляет место туда.
struct SorterPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var target: UUID?
    @State private var filter = SpotFilter()
    @State private var filtering = false
    @State private var name = ""
    @State private var naming = false
    @State private var start: Int?
    @State private var later = Set<UUID>()

    var body: some View {
        let s = store.world.shelf, all = s.unsorted.filter { !later.contains($0.id) }
        let shown = all.filter { filter.fits($0, source: s.sources($0), town: TownBook.shared.town($0.place.coord)?.id) }
        let total = max(start ?? s.unsorted.count, 1), done = max(0, total - s.unsorted.count)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14, pinnedViews: []) {
                HStack(alignment: .firstTextBaseline) {
                    Text(L("Разобрать")).title(L("Осталось: \(all.count)"))
                    Spacer()
                }
                Bar(part: Double(done) / Double(total), color: DS.accent)
                if all.isEmpty { finish(done) } else {
                    ScrollView(.horizontal) {
                        LazyHGrid(rows: s.lists.count > 5 ? [GridItem(.fixed(58), spacing: 8), GridItem(.fixed(58))] : [GridItem(.fixed(58))], spacing: 8) {
                            Button { naming = true } label: { Label(L("Новый"), systemImage: "plus").font(.footnote.weight(.semibold)).padding(.horizontal, 16).frame(height: 58).overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DS.grab, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])) }.contentShape(.rect) }.buttonStyle(Press())
                            ForEach(s.sorted(.recent)) { l in goal(l, s.spots(in: l.id)) }
                        }
                        .padding(.horizontal, 16)
                    }
                    .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16).frame(height: s.lists.count > 5 ? 124 : 58)
                    HStack(spacing: 8) {
                        Button { filtering = true } label: { Label(filter.count > 0 ? L("Фильтры: \(filter.count)") : L("Фильтры"), systemImage: "slider.horizontal.3") }.buttonStyle(Pill())
                        Spacer(minLength: 0)
                        if let target, shown.count > 1 { Button(L("Все \(shown.count) сюда")) { let ids = Set(shown.map(\.id)); withAnimation(DS.move) { put(ids, target) } }.buttonStyle(Pill()) } else { Button { withAnimation(DS.move) { store.changeWorld(L("Разложено по городам: \(all.count)")) { _ = $0.shelf.sortByTown(date: store.today) { TownBook.shared.town($0) } } } } label: { Label(L("Всё по городам"), systemImage: "wand.and.stars") }.buttonStyle(Pill()) }
                    }
                    if target == nil { Note(text: L("Сначала выбери список сверху, потом нажимай на места."), icon: "hand.tap.fill") }
                    LazyVStack(spacing: 0) {
                        ForEach(shown) { x in
                            HStack(spacing: 0) {
                                Button { if let target { withAnimation(DS.move) { put([x.id], target) } } } label: {
                                    PlaceLine(place: x.place, sub: TownBook.shared.town(x.place.coord)?.name ?? x.code.map(Atlas.name) ?? x.place.address) {
                                        Image(systemName: "plus").font(.footnote.bold()).foregroundStyle(target == nil ? DS.mut : DS.onSolid).frame(width: 34, height: 34).background(target == nil ? DS.fill : DS.solid, in: .circle)
                                    }
                                }
                                .buttonStyle(Press()).disabled(target == nil)
                                Button { withAnimation(DS.move) { _ = later.insert(x.id) } } label: { Text(L("Позже")).font(.caption.weight(.semibold)).foregroundStyle(DS.mut).frame(width: 58, height: 44).contentShape(.rect) }.buttonStyle(Press())
                            }
                            .transition(.asymmetric(insertion: .opacity, removal: .scale(scale: 0.6, anchor: .top).combined(with: .offset(y: -60)).combined(with: .opacity)))
                        }
                    }
                    .padding(.leading, 12).padding(.trailing, 2).padding(.vertical, 4).card(24)
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .onAppear { if start == nil { start = s.unsorted.count } }
        .sheet(isPresented: $filtering) { FilterSheet(filter: $filter, shelf: Shelf(spots: s.unsorted, lists: s.lists, origins: s.origins)) }
        .alert(L("Новый список"), isPresented: $naming) { TextField(L("Кофейни, Рим, На выходные"), text: $name); Button(L("Создать"), action: create); Button(L("Отмена"), role: .cancel) { name = "" } }
        .sensoryFeedback(.success, trigger: store.world.shelf.unsorted.count) { $1 < $0 }.sensoryFeedback(.selection, trigger: target)
    }
    /// Список-цель: фото, имя и счётчик, который растёт на глазах.
    private func goal(_ l: SpotList, _ p: [Spot]) -> some View {
        let on = target == l.id
        return Button { withAnimation(DS.quick) { target = on ? nil : l.id } } label: {
            HStack(spacing: 9) {
                Group { if let x = p.last { PlacePicture(place: x.place) } else { ZStack { DS.knob; Image(systemName: "bookmark.fill").font(.footnote).foregroundStyle(DS.mut) } } }.frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 0) { Text(l.title).font(.footnote.weight(.semibold)).lineLimit(1); Text(Fmt.plural(p.count, L("место"), L("места"), L("мест"))).font(.caption).opacity(0.7).contentTransition(.numericText(value: Double(p.count))) }.frame(maxWidth: 130, alignment: .leading)
            }
            .foregroundStyle(on ? DS.onSolid : DS.ink).padding(.leading, 8).padding(.trailing, 13).frame(height: 58).background(on ? DS.solid : DS.card, in: .rect(cornerRadius: 18, style: .continuous)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func finish(_ n: Int) -> some View {
        Blank(icons: [("tray", 0x6A45C8), ("checkmark", 0x16834F), ("bookmark.fill", 0x1669C0)], title: later.isEmpty ? L("Всё разобрано") : L("На сегодня хватит"), text: later.isEmpty ? L("Новые места без списка появятся здесь.") : L("Отложено: \(later.count). Вернёшься, когда будет время.")) {
            Button { ui.page = nil } label: { Text(L("Готово")) }.buttonStyle(Pill(look: .dark, wide: true))
            if !later.isEmpty { Button { withAnimation(DS.move) { later = [] } } label: { Text(L("Вернуть отложенные")) }.buttonStyle(Pill(wide: true)) }
        }
    }
    private func put(_ ids: Set<UUID>, _ l: UUID) { store.changeWorld(nil) { w in for i in w.shelf.spots.indices where ids.contains(w.shelf.spots[i].id) { w.shelf.spots[i].lists.insert(l) } } }
    private func create() { let n = name.trimmingCharacters(in: .whitespaces); name = ""; guard !n.isEmpty else { return }; let id = store.newList(n); withAnimation(DS.quick) { target = id } }
}


/// Поиск по всему миру для коллекции. Пустым не бывает: виды мест, любимые города и чудеса света.
struct FindPage: View {
    var start = ""
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var text = ""
    @State private var found: [Place] = []
    @State private var state = 0
    @FocusState private var typing: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Найти место")).title().padding(.top, 16)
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
        return Button { withAnimation(DS.quick) { store.bookmark(p) } } label: { Image(systemName: on ? "bookmark.fill" : "bookmark").font(.body.weight(.semibold)).contentTransition(.symbolEffect(.replace)).foregroundStyle(DS.ink).frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel(on ? L("Уже в коллекции") : L("Сохранить в коллекцию"))
    }

    private var ideas: some View {
        let city = store.trip?.title ?? store.world.home?.name ?? L("Рим")
        let kinds: [(String, String, UInt32)] = [(L("Кофейни"), "cup.and.saucer.fill", 0x8A4F1D), (L("Рестораны"), "fork.knife", 0xA34A06), (L("Музеи"), "building.columns.fill", 0x4338B8), (L("Парки"), "tree.fill", 0x187A3B), (L("Виды"), "binoculars.fill", 0x1463B5), (L("Пляжи"), "beach.umbrella.fill", 0x0F6170), (L("Рынки"), "basket.fill", 0x9A2C8F), (L("Отели"), "bed.double.fill", 0x5B35B8)]
        return VStack(alignment: .leading, spacing: 10) {
            Tiles(count: 4) { ForEach(kinds, id: \.0) { t, i, h in PhotoTile(icon: i, title: t, place: nil) { typing = false; text = "\(t) \(city)" } } }.padding(.top, 2)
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
