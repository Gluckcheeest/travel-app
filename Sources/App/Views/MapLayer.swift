import MapKit
import SwiftUI

struct MapLayer: View {
    var bottom: CGFloat
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    /// Сколько километров в одной точке экрана: от этого зависит, какие номера не налезут друг на друга.
    @State private var scale = 0.02

    var body: some View {
        @Bindable var ui = ui
        let trip = store.trip
        let items = trip.map { $0.items(ui.day) } ?? []
        let route = ui.tab != .places, whole = ui.whole && ui.tab == .plan
        MapReader { proxy in
        Map(position: $ui.camera) {
            if let trip, ui.tab != .world {
                UserAnnotation()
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
                                    Text("\(d.number)").font(.system(size: 12, weight: .bold)).foregroundStyle(.white).frame(width: 25, height: 25)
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
                    ForEach(loose(trip)) { p in
                        Annotation(p.name, coordinate: p.coord.cl) {
                            Pin(place: p, number: nil, color: DS.ink, big: ui.focus == p.id) {
                                switch ui.shown {
                                case .trip: ui.page = .place(p.id, day: nil, stop: nil)
                                case .shelf: ui.page = .spot(p.id)
                                case .near: ui.focus = p.id; ui.show(p.coord)
                                }
                            }
                        }
                    }
                    .annotationTitles(ui.focus == nil ? .hidden : .automatic)
                }
            }
        }
        .mapStyle(.standard(elevation: trip == nil ? .realistic : .flat, emphasis: ui.night ? .muted : .automatic, pointsOfInterest: .excludingAll))
        .mapControlVisibility(.hidden)
        .onMapCameraChange(frequency: .onEnd) { measure(proxy, $0.region) }
        .modifier(Try(bottom: bottom))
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
    /// Больше сотни булавок карта рисует рывками, поэтому показываем последние.
    private func loose(_ t: Trip) -> [Place] {
        switch ui.shown { case .trip: t.places; case .shelf: store.world.shelf.spots.suffix(100).map(\.place); case .near: ui.near }
    }

    private var isDark: Bool {
        if ui.tab == .world || ui.tab == .feed, store.trip != nil { return true }
        guard ui.tab == .now, let t = store.trip, case .during(let d) = t.phase(at: store.now), d == ui.day,
              let sun = Sun(t.center, day: t.date(ofDay: d), tz: t.timeZone) else { return false }
        return sun.isDark(ui.preview ?? DayText.minute(store.now, tz: t.timeZone))
    }

    private func fit() {
        guard ui.tab != .world, ui.tab != .feed, let t = store.trip else { return }
        ui.focus = nil
        if ui.tab == .places, ui.shown != .trip { ui.fit(loose(t)); return }
        let day = (ui.whole && ui.tab == .plan ? t.days.indices.flatMap { t.items($0) } : t.items(ui.day)).map(\.place)
        ui.fit(ui.tab == .places || day.isEmpty ? t.places : day)
    }
}

private struct Try: ViewModifier {
    var bottom: CGFloat
    private var v: String { UserDefaults.standard.string(forKey: "shot") ?? "" }
    func body(content: Content) -> some View {
        switch v {
        case "panel1": content.safeAreaPadding(EdgeInsets(top: 116, leading: 14, bottom: bottom + 26, trailing: 14)).transaction(value: bottom) { $0.animation = nil }
        case "panel2": content.safeAreaPadding(EdgeInsets(top: 116, leading: 14, bottom: 500, trailing: 14))
        case "panel3": content.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: bottom + 26) }.safeAreaPadding(EdgeInsets(top: 116, leading: 14, bottom: 0, trailing: 14))
        default: content.safeAreaPadding(EdgeInsets(top: 116, leading: 14, bottom: bottom + 26, trailing: 14))
        }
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
                        Text("\(number)").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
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
