import MapKit
import SwiftUI

struct MapLayer: View {
    var bottom: CGFloat
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    /// Сколько километров в одной точке экрана: от этого зависит, какие номера не налезут друг на друга.
    @State private var scale = 0.02
    @State private var floor: CGFloat?
    @State private var seen: MKCoordinateRegion?
    /// Булавки «Мест»: близкие собраны в одну со счётчиком. Считаем после движения карты, а не на каждый кадр.
    @State private var hive: [Swarm] = []
    private struct Swarm: Identifiable { var id: UUID; var places: [Place]; var coord: Coord; var name: String? }

    var body: some View {
        @Bindable var ui = ui
        let trip = store.trip
        let items = trip.map { $0.items(ui.day) } ?? []
        let route = ui.tab != .places, whole = ui.whole && ui.tab == .plan
        MapReader { proxy in
        Map(position: $ui.camera) {
            if let trip, ui.tab != .world {
                MeMark()
                ForEach(lines(trip)) { l in
                    MapPolyline(coordinates: l.points).stroke(.white, style: StrokeStyle(lineWidth: l.exact ? 8 : 5, lineCap: .round, lineJoin: .round))
                    MapPolyline(coordinates: l.points).stroke(l.color, style: StrokeStyle(lineWidth: l.exact ? 4.5 : 3.5, lineCap: .round, lineJoin: .round, dash: l.exact ? [] : [2, 8]))
                }
                if whole {
                    let all = dots(trip), looks = Spread.looks(all.map(\.place.coord), kmPerPoint: scale)
                    ForEach(zip(all, looks).filter { $0.1 != .none }.map { (dot: $0.0, big: $0.1 == .number) }, id: \.dot.id) { d, big in
                        Annotation(d.place.name, coordinate: d.place.coord.cl) {
                            Button { ui.page = .place(d.place.id, day: d.day, stop: d.id) } label: {
                                if big {
                                    Text("\(d.number)").font(.face(12, .bold)).foregroundStyle(.white).frame(width: 25, height: 25)
                                        .background(DS.day(d.day), in: .circle).overlay { Circle().strokeBorder(.white, lineWidth: 2) }.shadow(color: .black.opacity(0.25), radius: 3, y: 1).frame(width: 36, height: 36).contentShape(.circle)
                                } else { Circle().fill(DS.day(d.day)).frame(width: 10, height: 10).overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }.frame(width: 24, height: 24).contentShape(.circle) }
                            }
                            .buttonStyle(Press()).accessibilityLabel(L("День \(d.day + 1), \(d.number). \(d.place.name)"))
                        }
                    }
                    .annotationTitles(.hidden)
                } else if route {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, e in
                        Annotation(e.place.name, coordinate: e.place.coord.cl) {
                            Pin(place: e.place, number: i + 1, color: DS.day(ui.day), big: ui.focus == e.place.id) {
                                ui.page = .place(e.place.id, day: ui.day, stop: e.id)
                            }
                        }
                    }
                    .annotationTitles(ui.focus == nil ? .hidden : .automatic)
                } else {
                    ForEach(hive) { s in
                        Annotation(s.places[0].name, coordinate: s.coord.cl) {
                            if s.places.count > 1 { SwarmPin(place: s.places.first { PhotoStore.shared.shown($0) } ?? s.places[0], count: s.places.count, name: s.name) { if spread(s.places) < 0.03 { open(s.places[0]) } else { ui.zoom(s.places) } } } else {
                                Pin(place: s.places[0], number: nil, color: DS.ink, big: ui.focus == s.places[0].id) { open(s.places[0]) }
                            }
                        }
                    }
                    .annotationTitles(ui.focus == nil ? .hidden : .automatic)
                }
            }
        }
        .mapStyle(.mine(globe: trip == nil))
        .mapControlVisibility(.hidden)
        .onMapCameraChange(frequency: .onEnd) { seen = $0.region; measure(proxy, $0.region); group() }
        .onChange(of: pool) { group() }
        // Отступ не зависит от положения панели: если его анимировать, карта на миг сжимается и под ней видна чернота.
        .safeAreaPadding(EdgeInsets(top: 116, leading: 14, bottom: floor ?? bottom, trailing: 14))
        // Логотип карт стоит над панелью. Меняем, когда панель уже приехала, и без анимации.
        .task(id: bottom) { if floor != nil { try? await Task.sleep(for: .milliseconds(420)) }; if !Task.isCancelled { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { floor = bottom } } }
        .environment(\.colorScheme, ui.night ? .dark : .light)
        .ignoresSafeArea()
        .onChange(of: isDark || Prefs.shared.dark, initial: true) { _, d in withAnimation { ui.night = d } }
        .onChange(of: ui.day) { fit() }
        .onChange(of: ui.tab) { fit() }
        .onChange(of: ui.whole) { fit() }
        .onChange(of: ui.shown) { fit() }
        .onChange(of: ui.near) { if ui.tab == .places, ui.shown == .near { ui.fit(ui.near) } }
        }
    }

    private struct Line: Identifiable { var id: String; var points: [CLLocationCoordinate2D]; var color: Color; var exact: Bool }
    private struct Dot: Identifiable { var id: UUID; var place: Place; var day: Int; var number: Int }

    /// Линии дня или всей поездки. Пока дорога не загружена, прямой пунктир.
    private func lines(_ t: Trip) -> [Line] {
        guard ui.tab == .now || ui.tab == .plan else { return [] }
        var r: [Line] = []
        for d in ui.whole && ui.tab == .plan ? Array(t.days.indices) : [ui.day] {
            let items = t.items(d)
            for i in items.indices.dropFirst() {
                let a = items[i - 1].place, b = items[i].place
                let road = Roads.shared.line(a.coord, b.coord, Planner.leg(a, b, by: items[i].stop.by).mode)
                r.append(Line(id: "\(d)-\(items[i].id)-\(road != nil)", points: road.map { [a.coord.cl] + $0 + [b.coord.cl] } ?? [a.coord.cl, b.coord.cl], color: DS.day(d), exact: road != nil))
            }
        }
        return r
    }
    /// Масштаб меряем по самому экрану: размер видимой области врёт, когда низ карты закрыт панелью.
    private func measure(_ p: MapProxy, _ r: MKCoordinateRegion) {
        let a = r.center, b = CLLocationCoordinate2D(latitude: a.latitude + r.span.latitudeDelta / 4, longitude: a.longitude)
        guard let x = p.convert(a, to: .local), let y = p.convert(b, to: .local) else { return }
        let points = hypot(x.x - y.x, x.y - y.y)
        if points > 1 { scale = Planner.distance(Coord(lat: a.latitude, lon: a.longitude), Coord(lat: b.latitude, lon: b.longitude)) / points }
    }
    private func dots(_ t: Trip) -> [Dot] {
        t.days.indices.flatMap { d in t.items(d).enumerated().map { Dot(id: $1.id, place: $1.place, day: d, number: $0 + 1) } }
    }
    /// Всё, что показывает вкладка «Места».
    private func loose(_ t: Trip) -> [Place] {
        switch ui.shown { case .trip: t.places; case .shelf: store.world.shelf.spots.map(\.place); case .near: ui.near }
    }
    private var pool: String { ui.tab == .places ? "\(ui.shown.rawValue)-\(store.trip.map { "\($0.id)" } ?? "")-\(store.trip.map { loose($0).count } ?? 0)-\(ui.near.first?.name ?? "")" : "" }
    private func open(_ p: Place) {
        switch ui.shown {
        case .trip: ui.page = .place(p.id, day: nil, stop: nil)
        case .shelf: ui.page = .spot(p.id)
        case .near: ui.focus = p.id; ui.show(p.coord); ui.look = p
        }
    }
    private func spread(_ p: [Place]) -> Double { p.dropFirst().map { Planner.distance($0.coord, p[0].coord) }.max() ?? 0 }
    private func group() {
        guard ui.tab == .places, let t = store.trip else { return }
        var l = loose(t)
        if let r = seen, r.span.longitudeDelta < 90 {
            let a = r.span.latitudeDelta * 0.8, o = r.span.longitudeDelta * 0.8
            l = l.filter { p in let x = abs(p.coord.lon - r.center.longitude); return abs(p.coord.lat - r.center.latitude) < a && min(x, 360 - x) < o }
        }
        // На мелком масштабе подписываем город, если вся кучка в нём.
        let far = scale > 0.08
        let g = Hive.groups(l.map(\.coord), gap: scale * 46).sorted { $0.items.count > $1.items.count }.prefix(140).map { x -> Swarm in
            let p = x.items.map { l[$0] }, towns = far && p.count > 1 ? Set(p.prefix(60).map { TownBook.shared.town($0.coord)?.name }) : []
            return Swarm(id: p[0].id, places: p, coord: x.coord, name: towns.count == 1 ? towns.first! : nil)
        }
        withAnimation(.snappy(duration: 0.3)) { hive = Array(g) }
    }

    private var isDark: Bool {
        if ui.tab == .world || ui.tab == .feed, store.trip != nil { return true }
        guard ui.tab == .now, let t = store.trip, case .during(let d) = t.phase(at: store.now), d == ui.day,
              let sun = Sun(t.center(d), day: t.date(ofDay: d), tz: t.zone(d)) else { return false }
        return sun.isDark(ui.preview ?? t.minute(store.now))
    }

    private func fit() {
        guard ui.tab != .world, ui.tab != .feed, let t = store.trip else { return }
        ui.focus = nil
        if ui.tab == .places, ui.shown != .trip { ui.fit(loose(t)); return }
        let day = (ui.whole && ui.tab == .plan ? t.days.indices.flatMap { t.items($0) } : t.items(ui.day)).map(\.place)
        ui.fit(ui.tab == .places || day.isEmpty ? t.places : day)
    }
}

/// Несколько мест рядом: фото последнего, стопка под ним и сколько всего.
private struct SwarmPin: View {
    var place: Place
    var count: Int
    var name: String?
    var tap: () -> Void
    var body: some View {
        Button(action: tap) {
            VStack(spacing: 3) {
                PlacePicture(place: place).frame(width: 46, height: 46).clipShape(.rect(cornerRadius: 15, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(.white, lineWidth: 3) }
                    .background { RoundedRectangle(cornerRadius: 15, style: .continuous).fill(.white).rotationEffect(.degrees(9)).shadow(color: .black.opacity(0.2), radius: 5, y: 3) }
                    .overlay(alignment: .topTrailing) { Text(count > 999 ? "999+" : "\(count)").font(.face(11, .bold)).monospacedDigit().foregroundStyle(.white).padding(.horizontal, 6).frame(minWidth: 21, minHeight: 21).background(DS.accent, in: .capsule).overlay { Capsule().strokeBorder(.white, lineWidth: 1.5) }.offset(x: 9, y: -7) }
                if let name { Text(name).font(.face(11, .semibold)).foregroundStyle(Color(hex: 0x161618)).lineLimit(1).fixedSize().padding(.horizontal, 7).frame(height: 19).background(.white.opacity(0.92), in: .capsule) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityLabel(L("\(name ?? place.name): \(Fmt.plural(count, L("место"), L("места"), L("мест")))")).accessibilityHint(L("Приблизить"))
    }
}

struct Pin: View {
    var place: Place
    var number: Int?
    var color: Color
    var big: Bool
    var tap: () -> Void

    var body: some View {
        Button(action: tap) {
            PlacePicture(place: place)
                .frame(width: 44, height: 44).clipShape(.circle)
                .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
                .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
                .overlay(alignment: .bottomTrailing) {
                    if let number {
                        Text("\(number)").font(.face(12, .bold)).foregroundStyle(.white)
                            .frame(width: 21, height: 21).background(color, in: .circle)
                            .overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }.offset(x: 6, y: 4)
                    }
                }
                .frame(width: 40, height: 40).contentShape(.circle)
        }
        .buttonStyle(Press())
        .scaleEffect(big ? 1.25 : 1).animation(.bouncy, value: big)
        .accessibilityLabel(number.map { "\($0). \(place.name)" } ?? place.name)
    }
}
