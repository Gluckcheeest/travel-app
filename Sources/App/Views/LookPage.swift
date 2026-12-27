import MapKit
import SwiftUI

/// Найденное место до того, как его сохранили: фото, что это, где и как дойти.
struct LookPage: View {
    var place: Place
    /// День, выбранный в поиске. nil: без дня.
    var day: Int?
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @State private var about: About.Text?
    @State private var asked = false
    @State private var copied = 0
    @State private var scene: MKLookAroundScene?
    @State private var looking = false

    var body: some View {
        let p = place, trip = store.trip, saved = trip?.places.contains { $0.id == p.id || ($0.name == p.name && Planner.distance($0.coord, p.coord) < 0.05) } ?? false
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Hero(height: 300) { PlacePicture(place: p, size: 1200) } over: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(p.name).font(.title.bold()).tracking(-0.7).shadow(color: .black.opacity(0.35), radius: 6)
                        HStack(spacing: 8) {
                            if p.kind != .other { chip(p.kind.title, p.kind.icon) }
                            if let t = trip { chip(Fmt.km(Planner.distance(t.center, p.coord)), "arrow.left.and.right") }
                            if scene != nil { Button { looking = true } label: { chip(L("Осмотреться"), "binoculars.fill") }.buttonStyle(Press()) }
                        }
                    }
                }
                HStack(spacing: 8) {
                    if let t = trip {
                        if saved { face(L("В поездке"), "checkmark", true) } else {
                            Menu {
                                Section(L("Добавить в план")) {
                                    if let day { Button { add(day) } label: { Label(name(t, day), systemImage: "checkmark") } }
                                    ForEach(t.days.indices.filter { $0 != day }, id: \.self) { i in Button { add(i) } label: { Label(name(t, i), systemImage: "calendar") } }
                                    Button { add(nil) } label: { Label(L("Без дня"), systemImage: "bookmark") }
                                }
                            } label: { face(L("Добавить"), "plus", true) }.menuOrder(.fixed)
                        }
                    }
                    Button { Directions.open(p, walk: false) } label: { face(L("Маршрут"), "location.north.fill", trip == nil) }.buttonStyle(Press())
                    Menu { MapsList(place: p) } label: { face(L("Другие карты"), "arrow.up.forward.app", false) }.menuOrder(.fixed)
                    let kept = store.world.shelf.has(p)
                    Button { store.keep([p]) } label: { face(kept ? L("В коллекции") : L("В коллекцию"), kept ? "bookmark.fill" : "bookmark", false) }.buttonStyle(Press()).disabled(kept)
                }
                if let about {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(about.text).font(.subheadline).lineSpacing(2)
                        if let u = URL(string: about.page) { Link(destination: u) { Label(L("Википедия, CC BY-SA"), systemImage: "arrow.up.right").font(.caption).foregroundStyle(DS.mut) } }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).card().transition(.opacity)
                } else if !asked { RoundedRectangle(cornerRadius: 22, style: .continuous).fill(DS.card).frame(height: 96).phaseAnimator([1, 0.5]) { v, o in v.opacity(o) } animation: { _ in .easeInOut(duration: 0.7) }.accessibilityLabel(L("Ищу")) }
                facts(p)
                PlaceMap(place: p)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .task { let t = await About.of(p); withAnimation(DS.move) { about = t; asked = true } }
        .task { if p.kind != .view, p.kind != .nature { scene = try? await MKLookAroundSceneRequest(coordinate: p.coord.cl).scene } }
        .lookAroundViewer(isPresented: $looking, initialScene: scene)
        .sensoryFeedback(.success, trigger: saved)
    }

    @ViewBuilder private func facts(_ p: Place) -> some View {
        let tel = p.phone.flatMap { s in URL(string: "tel:" + s.filter { "+0123456789".contains($0) }).map { (s, $0) } }
        let web = p.url.flatMap { s in URL(string: s).map { ($0.host()?.replacingOccurrences(of: "www.", with: "") ?? s, $0) } }
        if !p.address.isEmpty || tel != nil || web != nil {
            VStack(spacing: 0) {
                if !p.address.isEmpty {
                    Button { UIPasteboard.general.string = p.address; copied += 1 } label: { Row(icon: "mappin.and.ellipse", title: p.address, sub: copied > 0 ? L("Адрес скопирован") : L("Скопировать адрес"), hex: 0x1669C0) { Image(systemName: copied > 0 ? "checkmark" : "doc.on.doc").font(.caption.bold()).contentTransition(.symbolEffect(.replace)).foregroundStyle(DS.mut) }.padding(.vertical, 3) }.buttonStyle(Press()).sensoryFeedback(.success, trigger: copied)
                }
                if let tel { if !p.address.isEmpty { Divider().padding(.leading, 45) }; Button { openURL(tel.1) } label: { Row(icon: "phone.fill", title: tel.0, sub: L("Позвонить"), hex: 0x16834F) { Image(systemName: "arrow.up.right").font(.caption.bold()).foregroundStyle(DS.mut) }.padding(.vertical, 3) }.buttonStyle(Press()) }
                if let web { if !p.address.isEmpty || tel != nil { Divider().padding(.leading, 45) }; Button { openURL(web.1) } label: { Row(icon: "globe", title: web.0, sub: L("Сайт"), hex: 0x1669C0) { Image(systemName: "arrow.up.right").font(.caption.bold()).foregroundStyle(DS.mut) }.padding(.vertical, 3) }.buttonStyle(Press()) }
            }
            .padding(.horizontal, 13).padding(.vertical, 2).card()
        }
    }
    private func add(_ d: Int?) { withAnimation(DS.move) { _ = store.plan(place, day: d) } }
    private func name(_ t: Trip, _ i: Int) -> String { t.undated ? L("День \(i + 1)") : L("День \(i + 1), \(RuDate.short(t.date(ofDay: i), t.timeZone))") }
    private func chip(_ t: String, _ i: String) -> some View { Label(t, systemImage: i).labelStyle(.titleAndIcon).font(.footnote.weight(.semibold)).foregroundStyle(.white).lineLimit(1).padding(.horizontal, 12).frame(height: 32).background(.ultraThinMaterial, in: .capsule).environment(\.colorScheme, .dark) }
    private func face(_ t: String, _ i: String, _ main: Bool) -> some View {
        VStack(spacing: 5) { Image(systemName: i).font(.body.weight(.semibold)).contentTransition(.symbolEffect(.replace)).frame(height: 22); Text(t).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.65) }
            .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 58).foregroundStyle(main ? DS.onSolid : DS.ink)
            .background { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(main ? DS.solid : DS.card) }.contentShape(.rect)
    }
}

/// Маленькая карта места: видно его и тебя, нажатие строит путь.
struct PlaceMap: View {
    var place: Place
    var height: CGFloat = 170
    @State private var camera: MapCameraPosition = .automatic
    @State private var mine = false
    var body: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            Annotation(place.name, coordinate: place.coord.cl) { Image(systemName: place.kind.icon).font(.footnote.bold()).foregroundStyle(.white).frame(width: 34, height: 34).background(Color(hex: place.kind.hex), in: .circle).overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }.shadow(color: .black.opacity(0.25), radius: 4, y: 2) }.annotationTitles(.hidden)
            MeMark()
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted)).mapControlVisibility(.hidden)
        .overlay(alignment: .topTrailing) { LocateButton(size: 36, on: mine) { c in mine.toggle(); withAnimation(.easeInOut(duration: 0.6)) { camera = mine ? .rect(both(c)) : home } }.environment(\.onMap, true).padding(10) }
        .overlay(alignment: .bottomTrailing) { Button { Directions.open(place, walk: false) } label: { Label(L("Путь сюда"), systemImage: "location.north.fill").font(.footnote.weight(.semibold)).foregroundStyle(DS.onSolid).padding(.horizontal, 14).frame(height: 36).background(DS.solid, in: .capsule).contentShape(Rectangle().inset(by: -5)) }.buttonStyle(Press()).padding(10) }
        .frame(height: height).clipShape(.rect(cornerRadius: 24, style: .continuous))
        .onAppear { camera = home; Whereabouts.shared.refresh() }
    }
    private var home: MapCameraPosition { .region(MKCoordinateRegion(center: place.coord.cl, latitudinalMeters: 1600, longitudinalMeters: 1600)) }
    private func both(_ c: Coord) -> MKMapRect {
        let a = MKMapPoint(c.cl), b = MKMapPoint(place.coord.cl)
        let r = MKMapRect(x: a.x, y: a.y, width: 1, height: 1).union(MKMapRect(x: b.x, y: b.y, width: 1, height: 1)), pad = max(r.width, r.height) * 0.25 + 3000
        return r.insetBy(dx: -pad, dy: -pad)
    }
}
