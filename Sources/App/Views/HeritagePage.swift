import MapKit
import PhotosUI
import SwiftUI

/// ЮНЕСКО, чудеса, парки, горы, аэропорты: где был и куда хочется.
struct HeritagePage: View {
    var country: String?
    @Environment(Store.self) private var store
    @State private var kind: Heritage.Kind = .unesco
    @State private var code: String?
    @State private var only = 0
    @State private var text = ""
    @State private var camera: MapCameraPosition = .automatic
    @State private var region: MKCoordinateRegion?
    @State private var open: Landmark?
    @State private var mine = false

    var body: some View {
        let all = Heritage.all(kind), seen = store.world.seen
        let list = all.filter { x in (code == nil || x.c == code) && (only == 0 || seen.contains(x.q) == (only == 1)) && (text.isEmpty || x.n.localizedCaseInsensitiveContains(text) || x.e.localizedCaseInsensitiveContains(text)) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12, pinnedViews: []) {
                let n = Heritage.count(kind, seen)
                HStack(alignment: .firstTextBaseline) { Text(kind.title).title(); Spacer(); Text(L("\(n) из \(all.count)")).font(.subheadline.bold()).monospacedDigit().contentTransition(.numericText()) }.headRow()
                Bar(part: Double(n) / Double(max(1, all.count)), color: DS.accent)
                row { ForEach(Heritage.Kind.allCases) { k in Chip(title: k.title, icon: k.icon, on: kind == k) { withAnimation(DS.quick) { kind = k; focus() } } } }
                map(list, seen).frame(height: 270).clipShape(.rect(cornerRadius: 24, style: .continuous)).overlay(alignment: .topTrailing) { LocateButton(on: mine) { c in mine.toggle(); if mine { withAnimation { camera = .region(MKCoordinateRegion(center: c.cl, latitudinalMeters: 90_000, longitudinalMeters: 90_000)) } } else { focus() } }.environment(\.onMap, true).padding(10) }
                row {
                    Menu { Picker(L("Страна"), selection: $code) { Text(L("Все страны")).tag(String?.none); ForEach(Set(all.map(\.c)).sorted { Atlas.name($0) < Atlas.name($1) }, id: \.self) { Text(Atlas.name($0)).tag(String?.some($0)) } } } label: {
                        Label(code.map(Atlas.name) ?? L("Страна"), systemImage: "globe.europe.africa.fill").font(.footnote.weight(.semibold)).padding(.horizontal, 15).frame(minHeight: 34).foregroundStyle(code == nil ? DS.ink.opacity(0.85) : DS.onSolid).chipBack(code != nil)
                    }
                    Chip(title: L("Был"), icon: "checkmark", on: only == 1) { only = only == 1 ? 0 : 1 }
                    Chip(title: L("Не был"), on: only == 2) { only = only == 2 ? 0 : 2 }
                }
                TextField(L("Найти"), text: $text).autocorrectionDisabled().field("magnifyingglass")
                if list.isEmpty { Text(L("Ничего не нашлось.")).foregroundStyle(DS.mut) }
                ForEach(list) { x in line(x, seen.contains(x.q)) }
                Text(L("Данные Wikidata, декабрь 2026. Часть названий пока только на английском.")).font(.caption).foregroundStyle(DS.mut).padding(.top, 8)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .scrollDismissesKeyboard(.interactively)
        .sensoryFeedback(.success, trigger: seen.count)
        .onAppear { if code == nil { code = country }; focus() }
        .onChange(of: code) { focus() }
        .sheet(item: $open) { x in LandmarkPage(item: x, kind: kind).presentationDetents([.medium, .large]).sheetLook() }
    }

    private func row(@ViewBuilder _ v: () -> some View) -> some View { ScrollView(.horizontal) { HStack(spacing: 8) { v() }.padding(.horizontal, 16) }.scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16) }

    /// Карта рисует до 90 точек: самые известные из видимых.
    private func map(_ list: [Landmark], _ seen: Set<String>) -> some View {
        let r = region
        let shown = list.lazy.filter { x in guard let r else { return true }; return abs(x.a - r.center.latitude) < r.span.latitudeDelta / 2 && abs(x.o - r.center.longitude) < r.span.longitudeDelta / 2 }.prefix(90)
        return Map(position: $camera) {
            MeMark()
            ForEach(Array(shown)) { x in
                Annotation(x.title, coordinate: x.coord.cl) {
                    let on = seen.contains(x.q)
                    Button { open = x } label: { Image(systemName: on ? "checkmark" : kind.icon).font(.system(size: 9, weight: .bold)).foregroundStyle(on ? .white : DS.accent).frame(width: 20, height: 20).background(on ? DS.accent : .white, in: .circle).overlay { Circle().stroke(on ? .white : DS.accent, lineWidth: 1.5) } }.buttonStyle(Press())
                }
            }
            .annotationTitles(.hidden)
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll)).mapControlVisibility(.hidden)
        .onMapCameraChange(frequency: .onEnd) { region = $0.region }
    }

    private func focus() {
        guard let code else { withAnimation { camera = .region(MKCoordinateRegion(center: .init(latitude: 46, longitude: 14), span: .init(latitudeDelta: 34, longitudeDelta: 40))) }; return }
        let own = Heritage.all(kind).filter { $0.c == code }
        guard !own.isEmpty else { return }
        // Острова и объекты нескольких стран не растягивают карту.
        let my = own.map(\.a).sorted()[own.count / 2], mx = own.map(\.o).sorted()[own.count / 2]
        let wide = ["RU", "US", "CA", "CN", "AU", "BR", "IN", "ID"].contains(code)
        let p = own.filter { wide || abs($0.a - my) < 9 && abs($0.o - mx) < 11 }
        guard let a = p.map(\.a).min(), let b = p.map(\.a).max(), let c = p.map(\.o).min(), let d = p.map(\.o).max() else { return }
        withAnimation { camera = .region(MKCoordinateRegion(center: .init(latitude: (a + b) / 2, longitude: (c + d) / 2), span: .init(latitudeDelta: min(120, max(2, (b - a) * 1.4)), longitudeDelta: min(300, max(2, (d - c) * 1.4))))) }
    }

    @ViewBuilder private func line(_ x: Landmark, _ on: Bool) -> some View {
        let p = x.place(kind)
        let _ = PhotoStore.shared.know(p, x.q)
        HStack(spacing: 12) {
            Button { open = x } label: {
                HStack(spacing: 12) {
                    PlacePicture(place: p).frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 13))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(x.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).lineLimit(2)
                        Text("\(Atlas.flag(x.c)) \(Atlas.name(x.c))" + (x.h.map { L(", \($0) м") } ?? "") + (kind == .air ? x.w.map { ", \($0)" } ?? "" : "")).font(.caption).foregroundStyle(DS.mut)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(Press())
            Button { store.changeWorld(nil) { if $0.seen.remove(x.q) == nil { $0.seen.insert(x.q) } } } label: { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? DS.accent : DS.mut).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44) }
                .buttonStyle(Press()).accessibilityLabel(on ? L("\(x.title): был") : L("Отметить \(x.title)"))
        }
    }
}

struct LandmarkPage: View {
    var item: Landmark
    var kind: Heritage.Kind
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let p = item.place(kind), on = store.world.seen.contains(item.q)
        let _ = PhotoStore.shared.know(p, item.q)
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                PlacePicture(place: p, size: 1200).frame(height: 150).clipShape(.rect(cornerRadius: 18))
                if let r = PhotoStore.shared.rec(p), r.file != nil, let u = URL(string: r.page) { Link(L("Фото: \(r.credit)\(r.license.isEmpty ? "" : ", \(r.license), Wikimedia Commons")"), destination: u).font(.caption).foregroundStyle(DS.mut).lineLimit(2) }
                Text(item.title).font(.title2.bold()).tracking(-0.6)
                Text([item.g.map(Lang.word), Atlas.name(item.c), item.h.map { L("\($0) м") }, item.n == item.e || Lang.en ? nil : item.e].compactMap { $0 }.joined(separator: ", ")).foregroundStyle(DS.mut)
                Button { store.changeWorld(nil) { if $0.seen.remove(item.q) == nil { $0.seen.insert(item.q) } } } label: { Label(on ? L("Был здесь") : L("Отметить: был"), systemImage: on ? "checkmark.circle.fill" : "checkmark.circle") }.buttonStyle(Pill(look: on ? .soft : .dark, wide: true))
                HStack(spacing: 8) {
                    Button { store.keep([p]) } label: { Label(store.world.shelf.has(p) ? L("В коллекции") : L("Хочу сюда"), systemImage: store.world.shelf.has(p) ? "bookmark.fill" : "bookmark") }.buttonStyle(Pill(wide: true)).disabled(store.world.shelf.has(p))
                    if let t = store.trip, Planner.distance(t.center, p.coord) < 150 { Button { store.savePlaces([p]); dismiss() } label: { Text(L("В «\(t.title)»")) }.buttonStyle(Pill(wide: true)) }
                }
                PlaceMap(place: p)
                if kind == .unesco, let w = item.w { SourceLink(title: L("Страница ЮНЕСКО"), url: "https://whc.unesco.org/en/list/\(w)") }
                if item.q.hasPrefix("Q") { SourceLink(title: L("Статья в Википедии"), url: "https://www.wikidata.org/wiki/Special:GoToLinkedPage/\(Lang.en ? "enwiki" : "ruwiki,enwiki")/\(item.q)") }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
    }
}

// MARK: визиты и регионы

struct VisitPage: View {
    var id: UUID?
    var code: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var v = Visit(code: "", from: "", to: "")
    @State private var picks: [PhotosPickerItem] = []
    @State private var images: [String: UIImage] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                Text("\(Atlas.flag(code)) \(Atlas.name(code))").title()
                TextField(L("Название, например «Выходные в горах»"), text: $v.title).field()
                VStack(spacing: 0) {
                    DayField(title: L("Приехал"), date: Binding(get: { v.from.isEmpty ? nil : v.from }, set: { if let d = $0 { v.from = d; if v.to < d { v.to = d } } }))
                    Divider()
                    DayField(title: L("Уехал"), date: Binding(get: { v.to.isEmpty ? nil : v.to }, set: { if let d = $0 { v.to = max(d, v.from) } }))
                }
                .padding(.horizontal, 16).card()
                TextField(L("Заметка"), text: $v.note, axis: .vertical).lineLimit(3...8).field()
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $picks, maxSelectionCount: 12, matching: .images) { VStack(spacing: 6) { Image(systemName: "photo.badge.plus").font(.title3); Text(L("Фото")).font(.caption.weight(.semibold)) }.foregroundStyle(DS.ink).frame(width: 72, height: 72).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous)) }.buttonStyle(Press())
                        ForEach(v.photos, id: \.self) { f in
                            Color.clear.overlay { if let i = images[f] { Image(uiImage: i).resizable().scaledToFill().allowsHitTesting(false) } else { DS.fill } }.frame(width: 72, height: 72).clipShape(.rect(cornerRadius: 14)).contentShape(.rect)
                                .overlay(alignment: .topTrailing) { Button { v.photos.removeAll { $0 == f } } label: { Image(systemName: "xmark").font(.caption.bold()).foregroundStyle(.white).frame(width: 26, height: 26).background(.black.opacity(0.6), in: .circle).padding(5) }.accessibilityLabel(L("Убрать фото")) }
                                .task { if images[f] == nil { images[f] = await Media.image(f, size: 300) } }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                let r = Regions.of(code)
                if !r.isEmpty {
                    DisclosureGroup {
                        ForEach(r) { x in
                            let on = v.regions.contains(x.i)
                            Button { if on { v.regions.remove(x.i) } else { v.regions.insert(x.i) } } label: { HStack { Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? DS.ink : DS.mut); Text(x.title); Spacer() }.frame(minHeight: 40).contentShape(.rect) }.buttonStyle(Press())
                        }
                    } label: { Text(v.regions.isEmpty ? L("Где был внутри страны") : L("Регионы: \(v.regions.count)")).font(.subheadline.weight(.semibold)).frame(minHeight: 44) }
                }
                Button(L("Сохранить")) { save() }.buttonStyle(Pill(look: .dark, wide: true)).disabled(v.from.isEmpty)
                if id != nil { Button(role: .destructive) { store.changeWorld(L("Визит удалён")) { $0.visits.removeAll { $0.id == v.id } }; dismiss() } label: { Text(L("Удалить визит")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44) } }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            guard v.code.isEmpty else { return }
            v = store.world.visits.first { $0.id == id } ?? Visit(code: code, from: store.today, to: store.today)
        }
        .onChange(of: picks) {
            let p = picks
            guard !p.isEmpty else { return }
            picks = []
            Task { @MainActor in for x in p { if let d = try? await x.loadTransferable(type: Data.self), let n = await Task.detached(operation: { Media.save(d) }).value { v.photos.append(n) } } }
        }
    }
    private func save() {
        store.changeWorld(L("Визит сохранён")) { w in if let i = w.visits.firstIndex(where: { $0.id == v.id }) { w.visits[i] = v } else { w.visits.append(v) } }
        dismiss()
    }
}

/// Карта страны по регионам: нажал и отметил.
struct RegionsPage: View {
    var code: String
    @Environment(Store.self) private var store
    @State private var hint: String?

    var body: some View {
        let list = Regions.of(code), on = store.world.regions(of: code)
        let n = list.filter { on.contains($0.i) }.count
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) { Text(Atlas.name(code)).title(); Spacer(); Text(L("\(n) из \(list.count)")).font(.subheadline.bold()).contentTransition(.numericText()) }.headRow()
                RegionMap(regions: list, on: on) { r in hint = r.title; toggle(r) }.frame(height: 330).background(DS.card, in: .rect(cornerRadius: 18))
                Text(hint ?? L("Нажми на регион, где был")).font(.footnote.weight(.semibold)).foregroundStyle(hint == nil ? DS.mut : DS.ink)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 0) {
                ForEach(list) { r in
                    let x = on.contains(r.i)
                    Button { toggle(r) } label: { HStack { Image(systemName: x ? "checkmark.circle.fill" : "circle").font(.body).foregroundStyle(x ? DS.accent : DS.mut).contentTransition(.symbolEffect(.replace)); Text(r.title).font(.footnote).lineLimit(2).multilineTextAlignment(.leading); Spacer(minLength: 0) }.frame(minHeight: 38).contentShape(.rect) }.buttonStyle(Press()).accessibilityAddTraits(x ? .isSelected : [])
                }
                }
                .padding(.horizontal, 12).card()
                Text(L("Контуры Natural Earth, упрощены. После недавних реформ границы могут отличаться.")).font(.caption).foregroundStyle(DS.mut)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .sensoryFeedback(.selection, trigger: n)
    }
    private func toggle(_ r: Region) {
        store.changeWorld(nil) { w in
            if w.regions(of: code).contains(r.i) {
                w.regions.remove(r.i)
                for i in w.visits.indices { w.visits[i].regions.remove(r.i) }
            } else { w.regions.insert(r.i); if w.marks[code] != .been { w.marks[code] = .been } }
        }
    }
}

struct RegionMap: View {
    var regions: [Region]
    var on: Set<String>
    var tap: (Region) -> Void
    var body: some View {
        GeometryReader { g in
            let shapes = Self.paths(regions, g.size)
            Canvas { c, _ in
                for (r, p) in shapes {
                    c.fill(p, with: .color(on.contains(r.i) ? DS.accent : DS.knob))
                    c.stroke(p, with: .color(DS.grab), lineWidth: 0.7)
                }
            }
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { v in if let r = shapes.last(where: { $0.1.contains(v.location) }) { tap(r.0) } })
        }
        .accessibilityHidden(true)
    }

    /// Основная часть страны во всю рамку. Далёкие заморские регионы остаются в списке ниже.
    static func paths(_ regions: [Region], _ size: CGSize) -> [(Region, Path)] {
        var all = regions.map { ($0, $0.p) }
        let lons = regions.flatMap { $0.p }.flatMap { p in stride(from: 0, to: p.count, by: 2).map { p[$0] } }
        // Страна по обе стороны 180-го меридиана.
        if let a = lons.min(), let b = lons.max(), b - a > 300 { all = all.map { ($0.0, $0.1.map { p in p.enumerated().map { $0.offset % 2 == 0 && $0.element < 0 ? $0.element + 360 : $0.element } }) } }
        func mid(_ p: [[Double]]) -> (Double, Double) { let q = p.first ?? []; let n = Double(max(1, q.count / 2)); return (stride(from: 0, to: q.count, by: 2).reduce(0) { $0 + q[$1] } / n, stride(from: 1, to: q.count, by: 2).reduce(0) { $0 + q[$1] } / n) }
        let m = all.map { mid($0.1) }
        guard !m.isEmpty else { return [] }
        let cx = m.map(\.0).sorted()[m.count / 2], cy = m.map(\.1).sorted()[m.count / 2]
        let wide = ["RU", "US", "CA", "AU", "BR", "CN", "ID", "KZ", "CL"].contains { k in regions.first?.i.hasPrefix(k) == true }
        let main = zip(all, m).filter { wide || (abs($0.1.0 - cx) < 16 && abs($0.1.1 - cy) < 14) }.map(\.0)
        var x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9
        for (_, ps) in main { for p in ps { for i in stride(from: 0, to: p.count - 1, by: 2) { x0 = min(x0, p[i]); x1 = max(x1, p[i]); y0 = min(y0, p[i + 1]); y1 = max(y1, p[i + 1]) } } }
        let k = cos((y0 + y1) / 2 * .pi / 180), w = max(0.001, (x1 - x0) * k), h = max(0.001, y1 - y0)
        let s = min((size.width - 24) / w, (size.height - 24) / h), dx = (size.width - w * s) / 2, dy = (size.height - h * s) / 2
        return main.map { r, ps in
            (r, Path { path in
                for p in ps {
                    for i in stride(from: 0, to: p.count - 1, by: 2) {
                        let q = CGPoint(x: dx + (p[i] - x0) * k * s, y: dy + (y1 - p[i + 1]) * s)
                        if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
                    }
                    path.closeSubpath()
                }
            })
        }
    }
}
