import MapKit
import SwiftUI

struct MapLayer: View {
    var bottom: CGFloat
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui

    var body: some View {
        @Bindable var ui = ui
        let trip = store.trip
        let items = trip.map { $0.items(ui.day) } ?? []
        let route = ui.tab != .places
        Map(position: $ui.camera) {
            if let trip, ui.tab != .world {
                UserAnnotation()
                if route {
                    if items.count > 1 {
                        MapPolyline(coordinates: items.map(\.place.coord.cl)).stroke(.white, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                        MapPolyline(coordinates: items.map(\.place.coord.cl)).stroke(DS.day(ui.day), style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
                    }
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, e in
                        Annotation(e.place.name, coordinate: e.place.coord.cl) {
                            Pin(place: e.place, number: i + 1, color: DS.day(ui.day), big: ui.focus == e.place.id) {
                                ui.page = .place(e.place.id, day: ui.day, stop: e.id)
                            }
                        }
                    }
                    .annotationTitles(ui.focus == nil ? .hidden : .automatic)
                } else {
                    ForEach(trip.places) { p in
                        Annotation(p.name, coordinate: p.coord.cl) {
                            Pin(place: p, number: nil, color: DS.ink, big: ui.focus == p.id) {
                                ui.page = .place(p.id, day: nil, stop: nil)
                            }
                        }
                    }
                    .annotationTitles(ui.focus == nil ? .hidden : .automatic)
                }
            }
        }
        .mapStyle(.standard(elevation: trip == nil ? .realistic : .flat, emphasis: .automatic, pointsOfInterest: .excludingAll))
        .mapControlVisibility(.hidden)
        .safeAreaPadding(EdgeInsets(top: 132, leading: 14, bottom: bottom + 26, trailing: 14))
        .environment(\.colorScheme, ui.night ? .dark : .light)
        .ignoresSafeArea()
        .onChange(of: isDark, initial: true) { _, d in withAnimation { ui.night = d } }
        .onChange(of: ui.day) { fit() }
        .onChange(of: ui.tab) { fit() }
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
        let day = t.items(ui.day).map(\.place)
        ui.fit(ui.tab == .places || day.isEmpty ? t.places : day)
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
                .frame(width: 48, height: 48).contentShape(.circle)
        }
        .buttonStyle(Press())
        .scaleEffect(big ? 1.25 : 1).animation(.bouncy, value: big)
        .accessibilityLabel(number.map { "\($0). \(place.name)" } ?? place.name)
    }
}
