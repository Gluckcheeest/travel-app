import MapKit
import SwiftUI

/// Одна точка входа для всех кнопок «Маршрут».
@MainActor
enum Directions {
    static weak var store: Store?
    /// Для снимков экрана: сразу показать ведение.
    static var demo = false
    static var manual = false

    static func open(_ p: Place, walk: Bool) {
        if let a = Prefs.shared.maps { return out(p, walk, a) }
        let km = 100.0
        var from = p.coord, name: String?
        let me = Whereabouts.shared
        me.refresh()
        if let c = me.coord, Planner.distance(c, p.coord) < km { from = c } else { (from, name) = start(p) }
        let near = Planner.distance(from, p.coord) * 1.3
        let n = Navigator(p, from: from, name: name, mode: walk || near < 2.2 ? .walk : .car)
        let h = UIHostingController(rootView: RoutePage(nav: n))
        h.modalPresentationStyle = .fullScreen
        h.overrideUserInterfaceStyle = Prefs.shared.dark ? .dark : .light
        top?.present(h, animated: true)
    }

    /// Телефон далеко от места: начинаем от предыдущего места плана, отеля или центра города.
    private static func start(_ p: Place) -> (Coord, String?) {
        guard let t = store?.trip else { return (Coord(lat: p.coord.lat + 0.008, lon: p.coord.lon), L("Центр")) }
        for d in t.days.indices {
            let i = t.items(d)
            if let k = i.firstIndex(where: { $0.place.id == p.id }), k > 0, i[k - 1].place.id != p.id { return (i[k - 1].place.coord, i[k - 1].place.name) }
        }
        if let h = t.hotels.first.flatMap({ t.place($0.placeID) }) ?? t.places.first(where: { $0.kind == .stay }), h.id != p.id, Planner.distance(h.coord, p.coord) < 100 { return (h.coord, h.name) }
        let n = t.cities.min { Planner.distance($0.coord, p.coord) < Planner.distance($1.coord, p.coord) }
        return t.reach(p.coord) < 100 ? (n?.coord ?? t.center, n?.name ?? t.title) : (Coord(lat: p.coord.lat + 0.008, lon: p.coord.lon), L("Рядом с местом"))
    }

    static var top: UIViewController? {
        var t = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        while let next = t?.presentedViewController { t = next }
        return t
    }

    static func out(_ p: Place, _ walk: Bool, _ app: MapsApp) {
        let at = "\(p.coord.lat),\(p.coord.lon)"
        switch app {
        case .apple:
            let item = MKMapItem(placemark: MKPlacemark(coordinate: p.coord.cl))
            item.name = p.name
            item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: walk ? MKLaunchOptionsDirectionsModeWalking : MKLaunchOptionsDirectionsModeTransit])
        // Если приложения нет, те же ссылки откроются в браузере.
        case .google: if let u = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(at)&travelmode=\(walk ? "walking" : "transit")") { UIApplication.shared.open(u) }
        case .waze: if let u = URL(string: "https://waze.com/ul?ll=\(at)&navigate=yes") { UIApplication.shared.open(u) }
        }
    }
}

/// Кнопка рядом с «Маршрутом»: то же место в другом приложении.
struct OtherMaps: View {
    var place: Place
    var walk = false
    var look: Pill.Look = .soft
    var size: CGFloat = 40
    var body: some View {
        Menu {
            MapsList(place: place, walk: walk)
        } label: {
            Image(systemName: "arrow.up.forward.app").font(.footnote.weight(.semibold)).foregroundStyle(look == .clear ? .white : DS.ink)
                .frame(width: size, height: size).background(look == .clear ? AnyShapeStyle(.white.opacity(0.2)) : AnyShapeStyle(DS.fill), in: .circle).contentShape(Rectangle().inset(by: -4))
        }
        .menuOrder(.fixed).accessibilityLabel(L("Открыть в другом приложении"))
    }
}
/// Google, Apple, Waze: один порядок везде, даже когда меню открывается вверх.
struct MapsList: View {
    var place: Place
    var walk = false
    var body: some View { Section(L("Открыть в другом приложении")) { ForEach(MapsApp.allCases) { a in Button(a.title) { Directions.out(place, walk, a) } } } }
}

/// Маршрут здесь и рядом выбор другого приложения.
struct GoPair: View {
    var place: Place
    var walk = false
    var body: some View {
        HStack(spacing: 6) {
            Button { Directions.open(place, walk: walk) } label: { Image(systemName: "location.north.fill").font(.footnote).foregroundStyle(DS.ink).frame(width: 34, height: 34).background(DS.fill, in: .circle).contentShape(Rectangle().inset(by: -3)) }.buttonStyle(Press()).accessibilityLabel(L("Маршрут"))
            OtherMaps(place: place, walk: walk, size: 34)
        }
    }
}

struct RoutePage: View {
    @State var nav: Navigator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var camera: MapCameraPosition = .automatic
    @State private var heading = 0.0
    @State private var follow = true
    @State private var list = false
    @State private var scene: MKLookAroundScene?
    @State private var looking = false
    /// Начало выбрали руками: телефон его больше не меняет.
    @State private var picked = false
    @State private var mine = false
    /// Высота нижней панели: подпись «Карты» держится прямо над ней.
    @State private var low: CGFloat = 300

    var body: some View {
        ZStack {
            map
            VStack(spacing: 10) {
                if nav.stage == .going { banner.transition(.move(edge: .top).combined(with: .opacity)) } else { bar }
                Spacer(minLength: 0)
                if nav.stage == .going, !follow {
                    Button { follow = true; aim() } label: { Label(L("Вернуться к маршруту"), systemImage: "location.fill") }.buttonStyle(Pill(look: .dark)).transition(.scale.combined(with: .opacity))
                }
                panel
            }
            .padding(.horizontal, 12).padding(.bottom, 6)
        }
        .foregroundStyle(DS.ink)
        .animation(calm ? nil : DS.move, value: nav.stage).animation(calm ? nil : DS.quick, value: follow)
        .onChange(of: Whereabouts.shared.coord) {
            // Телефон нашёл себя уже после открытия: строим от него.
            if let c = Whereabouts.shared.coord, !nav.live, !picked, nav.stage != .going, Planner.distance(c, nav.place.coord) < 100 { nav.relocate(c); Task { await nav.load(); fit() } }
        }
        .task { if Whereabouts.shared.coord == nil { Whereabouts.shared.ask() }; await nav.load(); fit(); if Directions.manual { nav.go() } else if Directions.demo { nav.preview() }; scene = try? await MKLookAroundSceneRequest(coordinate: nav.place.coord.cl).scene }
        .onChange(of: nav.mode) { nav.chosen = 0; fit() }
        .onChange(of: nav.done) { if nav.stage == .going, follow { aim() } }
        .onChange(of: nav.spot) { if nav.stage == .going, follow { aim() } }
        .onChange(of: camera.positionedByUser) { if camera.positionedByUser, nav.stage == .going { follow = false } }
        .onDisappear { nav.stop() }
        .lookAroundViewer(isPresented: $looking, initialScene: scene)
        .sensoryFeedback(.success, trigger: nav.stage) { $1 == .arrived }
        .sensoryFeedback(.selection, trigger: nav.mode)
        .sensoryFeedback(.impact, trigger: nav.next?.id)
    }

    // MARK: карта

    private var map: some View {
        let color = Color(hex: 0x1B7FE6), way = nav.way
        return Map(position: $camera) {
            if nav.stage != .going, nav.mode != .transit {
                ForEach((nav.ways[nav.mode] ?? []).filter { $0.id != way?.id }) { w in MapPolyline(coordinates: w.line).stroke(color.opacity(0.35), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)) }
            }
            if let way, nav.mode != .transit {
                let s = way.track.split(nav.done)
                if nav.done > 1 { MapPolyline(coordinates: s.done.map(\.cl)).stroke(DS.mut.opacity(0.55), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)) }
                MapPolyline(coordinates: s.left.map(\.cl)).stroke(.white, style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
                MapPolyline(coordinates: s.left.map(\.cl)).stroke(color, style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                // Дорога кончается у края здания: дальше до места пунктир, чтобы линия не обрывалась в стороне.
                if let end = way.track.points.last, Planner.distance(end, nav.place.coord) > 0.012 { MapPolyline(coordinates: [end.cl, nav.place.coord.cl]).stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [1, 9])) }
            } else if nav.mode == .transit {
                MapPolyline(coordinates: [nav.origin.cl, nav.place.coord.cl]).stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [2, 9]))
            }
            if nav.stage != .going, !nav.live { MeMark() }
            if nav.stage != .going { Annotation(nav.originName ?? L("Ты здесь"), coordinate: nav.origin.cl) { Circle().fill(color).frame(width: 16, height: 16).overlay { Circle().strokeBorder(.white, lineWidth: 3) }.shadow(radius: 3) } }
            Annotation(nav.place.name, coordinate: nav.place.coord.cl, anchor: .bottom) {
                VStack(spacing: -4) {
                    PlacePicture(place: nav.place).frame(width: 50, height: 50).clipShape(.circle).overlay { Circle().strokeBorder(.white, lineWidth: 3) }
                    Image(systemName: "arrowtriangle.down.fill").font(.caption).foregroundStyle(.white)
                }
                .shadow(color: .black.opacity(0.25), radius: 5, y: 3)
            }
            if nav.stage == .going, let c = nav.spot {
                Annotation("", coordinate: c.cl) {
                    Image(systemName: "location.north.fill").font(.system(size: 19)).foregroundStyle(.white).frame(width: 40, height: 40).background(color, in: .circle)
                        .overlay { Circle().strokeBorder(.white, lineWidth: 3.5) }.shadow(color: .black.opacity(0.3), radius: 6, y: 3).rotationEffect(.degrees(nav.course - heading))
                }
            }
        }
        .mapStyle(.mine())
        .mapControls {}
        .safeAreaPadding(EdgeInsets(top: nav.stage == .going ? 120 : 176, leading: 44, bottom: max(120, low + 6), trailing: 44))
        .onMapCameraChange(frequency: .continuous) { heading = $0.camera.heading }
        .ignoresSafeArea()
    }

    private func fit() {
        guard nav.stage != .going else { return }
        var r = MKMapRect.null
        for c in (nav.mode == .transit ? [] : nav.way?.line ?? []) + [nav.origin.cl, nav.place.coord.cl] { let p = MKMapPoint(c); r = r.union(MKMapRect(x: p.x, y: p.y, width: 1, height: 1)) }
        withAnimation(.easeInOut(duration: 0.8)) { camera = .rect(r.insetBy(dx: -r.width * 0.08 - 400, dy: -r.height * 0.08 - 400)) }
    }

    private func aim() {
        guard let c = nav.spot else { return }
        let far: Double = nav.mode == .car ? 900 : 480
        withAnimation(.linear(duration: nav.flying ? 0.42 : 0.8)) { camera = .camera(MapCamera(centerCoordinate: c.cl, distance: nav.flying ? far * 1.5 : far, heading: calm ? 0 : nav.course, pitch: calm ? 0 : 58)) }
    }

    // MARK: верх

    private var bar: some View {
        HStack(alignment: .top) {
            circle("xmark", L("Закрыть")) { dismiss() }
            Spacer()
            VStack(alignment: .trailing, spacing: 8) {
            if scene != nil { Button { looking = true } label: { Label(L("Осмотреться"), systemImage: "binoculars.fill").font(.footnote.weight(.semibold)).padding(.horizontal, 14).frame(height: 40).glass(.capsule) }.buttonStyle(Press()) }
                LocateButton(on: mine) { c in
                    mine.toggle()
                    guard mine else { fit(); return }
                    withAnimation(.easeInOut(duration: 0.8)) { camera = .region(MKCoordinateRegion(center: c.cl, latitudinalMeters: 1200, longitudinalMeters: 1200)) }
                }
            }
        }
        .padding(.top, 4).environment(\.onMap, true)
    }
    private func circle(_ i: String, _ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Image(systemName: i).font(.footnote.bold()).frame(width: 40, height: 40).glass(.circle) }.buttonStyle(Press()).accessibilityLabel(t)
    }

    private var banner: some View {
        HStack(spacing: 14) {
            Image(systemName: nav.off ? "arrow.triangle.2.circlepath" : nav.next?.turn.icon ?? "arrow.up").font(.system(size: 30, weight: .bold)).contentTransition(.symbolEffect(.replace)).frame(width: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(nav.off ? L("Перестраиваю") : nav.toNext < 5 ? L("Рядом") : Fmt.km(nav.toNext / 1000)).font(.title2.bold()).monospacedDigit().contentTransition(.numericText())
                Text(nav.off ? L("Ты свернул с пути") : nav.next?.text ?? L("Ты почти на месте")).font(.footnote.weight(.medium)).opacity(0.9).lineLimit(2)
            }
            Spacer(minLength: 0)
            if !nav.flying { Button { nav.voice.toggle() } label: { Image(systemName: nav.voice ? "speaker.wave.2.fill" : "speaker.slash.fill").font(.footnote).contentTransition(.symbolEffect(.replace)).frame(width: 38, height: 38).background(.white.opacity(0.16), in: .circle) }.accessibilityLabel(nav.voice ? L("Выключить голос") : L("Включить голос")) }
        }
        .foregroundStyle(.white).padding(14).background(DS.night, in: .rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.2), radius: 14, y: 6).padding(.top, 4)
    }

    // MARK: низ

    @ViewBuilder private var panel: some View {
        Group {
            switch nav.stage {
            case .going: moving
            case .arrived: arrived
            default: choose
            }
        }
        .padding(14).frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { low = $0 }
        .modifier(PanelLook())
    }

    private func arrival(_ minutes: Int) -> String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        return f.string(from: Date().addingTimeInterval(Double(minutes) * 60))
    }

    private var choose: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(nav.place.name).font(.title3.bold()).tracking(-0.3).lineLimit(1)
                origin
            }
            HStack(spacing: 6) {
                ForEach(Travel.all) { x in
                    let on = nav.mode == x
                    Button { withAnimation(DS.quick) { nav.mode = x } } label: {
                        VStack(spacing: 3) { Image(systemName: x.icon).font(.subheadline.weight(.semibold)); Text(nav.times[x].map(Fmt.span) ?? "…").font(.caption2.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7) }
                            .frame(maxWidth: .infinity, minHeight: 48).foregroundStyle(on ? DS.onSolid : DS.ink).background(on ? DS.solid : DS.fill, in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(Press()).accessibilityLabel(x.title).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if nav.stage == .loading { ProgressView().frame(maxWidth: .infinity, minHeight: 40) } else if nav.mode == .transit { transit } else if let w = nav.way { ready(w) } else {
                Text(L("Дорогу построить не вышло. Выбери другой способ или другое приложение.")).font(.footnote).foregroundStyle(DS.mut)
                HStack { Button(L("Ещё раз")) { Task { await nav.load(); fit() } }.buttonStyle(Pill(look: .dark, wide: true)); OtherMaps(place: nav.place, walk: nav.mode == .walk) }
            }
        }
    }

    /// Откуда идём: от себя, от отеля или от любого места поездки.
    private var origin: some View {
        Menu {
            if let c = Whereabouts.shared.coord { Button { start(c, nil) } label: { Label(L("От меня"), systemImage: "location.fill") } } else { Button { picked = false; Whereabouts.shared.ask() } label: { Label(L("От меня"), systemImage: "location") } }
            if let t = Directions.store?.trip, t.reach(nav.place.coord) < 150 {
                Section(L("От места поездки")) {
                    ForEach(t.places.filter { $0.id != nav.place.id }.sorted { ($0.kind == .stay ? 0 : 1, Planner.distance($0.coord, nav.place.coord)) < ($1.kind == .stay ? 0 : 1, Planner.distance($1.coord, nav.place.coord)) }.prefix(14)) { p in Button { start(p.coord, p.name) } label: { Label(p.name, systemImage: p.kind.icon) } }
                    Button { start(t.center, t.title) } label: { Label(L("Центр: \(t.title)"), systemImage: "building.2") }
                }
            }
        } label: {
            HStack(spacing: 5) { Image(systemName: nav.live ? "location.fill" : "circle.circle"); Text(nav.originName.map { L("Отсюда: \($0)") } ?? L("От тебя")).lineLimit(1); Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .bold)) }
                .font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 12).frame(height: 32).track(.capsule).contentShape(Rectangle().inset(by: -6))
        }
        .menuOrder(.fixed).padding(.top, 5).accessibilityHint(L("Сменить начало пути"))
    }
    private func start(_ c: Coord, _ name: String?) { picked = true; mine = false; nav.relocate(c, name); Task { await nav.load(); fit() } }

    @ViewBuilder private func ready(_ w: Navigator.Way) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Fmt.span(w.minutes)).font(.title2.bold()).contentTransition(.numericText())
            Text("\(Fmt.km(w.track.length / 1000)), \(L("на месте в \(arrival(w.minutes))"))").font(.footnote).foregroundStyle(DS.mut)
            Spacer(minLength: 0)
            if (nav.ways[nav.mode] ?? []).count > 1 { Button { withAnimation(DS.move) { nav.chosen = (nav.chosen + 1) % (nav.ways[nav.mode] ?? []).count }; fit() } label: { Label(L("Другой путь"), systemImage: "arrow.triangle.branch").font(.caption.weight(.semibold)).foregroundStyle(DS.ink) } }
        }
        if list { steps(w) }
        HStack(spacing: 8) {
            Button { follow = true; list = false; nav.go() } label: { Label(nav.live ? L("Поехали") : L("Начать маршрут"), systemImage: "location.north.fill") }.buttonStyle(Pill(look: .dark, wide: true))
            Button { follow = true; list = false; nav.preview() } label: { Image(systemName: "play.fill").font(.footnote.bold()).frame(width: 40, height: 40).background(DS.fill, in: .circle) }.buttonStyle(Press()).accessibilityLabel(L("Показать путь"))
            Button { withAnimation(DS.move) { list.toggle() } } label: { Image(systemName: "list.bullet").font(.footnote.bold()).frame(width: 40, height: 40).background(list ? DS.fill : DS.fill, in: .circle) }.buttonStyle(Press()).accessibilityLabel(L("Повороты"))
            OtherMaps(place: nav.place, walk: nav.mode == .walk)
        }
    }

    private func steps(_ w: Navigator.Way) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(w.steps) { s in
                    HStack(spacing: 12) {
                        Image(systemName: s.turn.icon).font(.footnote.bold()).foregroundStyle(DS.ink).frame(width: 30, height: 30).background(DS.fill, in: .rect(cornerRadius: 9))
                        Text(s.text).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                        if s.length > 0 { Text(Fmt.km(s.length / 1000)).font(.caption).foregroundStyle(DS.mut).monospacedDigit() }
                    }
                    .padding(.vertical, 5)
                }
            }
        }
        .frame(maxHeight: 210).scrollIndicators(.hidden)
    }

    private var transit: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(nav.times[.transit].map { L("Около \(Fmt.span($0)). Линии и остановки покажут Google Карты.") } ?? L("Транспорт сейчас не найден.")).font(.footnote).foregroundStyle(DS.mut)
            HStack(spacing: 8) { Button { Directions.out(nav.place, false, .google) } label: { Label(L("Линии в Google Картах"), systemImage: "tram.fill") }.buttonStyle(Pill(look: .dark, wide: true)); OtherMaps(place: nav.place) }
        }
    }

    private var moving: some View {
        VStack(spacing: 12) {
            if nav.manual {
                HStack(spacing: 8) {
                    Button { nav.step(false) } label: { Image(systemName: "chevron.left").font(.subheadline.bold()).frame(width: 48, height: 48).background(DS.fill, in: .circle) }.buttonStyle(Press()).disabled(nav.done < 5).opacity(nav.done < 5 ? 0.4 : 1).accessibilityLabel(L("Прошлый поворот"))
                    Button { nav.step(true) } label: { Label(L("Следующий поворот"), systemImage: "chevron.right") }.buttonStyle(Pill(look: .dark, wide: true))
                }
                Label(nav.away.map { L("До маршрута \(Fmt.km($0)). Подойдёшь ближе, поведу по GPS") } ?? L("Рядом с маршрутом дальше поведу по GPS"), systemImage: "location").font(.caption).foregroundStyle(DS.mut).frame(maxWidth: .infinity, alignment: .leading)
            }
            Bar(part: (nav.way?.track.length ?? 0) > 0 ? nav.done / (nav.way?.track.length ?? 1) : 0, color: Color(hex: 0x1B7FE6))
            HStack {
                number(Fmt.span(nav.minutesLeft), L("осталось")); number(Fmt.km(nav.left / 1000), L("путь")); number(arrival(nav.minutesLeft), L("на месте"))
                OtherMaps(place: nav.place, walk: nav.mode == .walk)
                Button { nav.stop(); fit() } label: { Image(systemName: "xmark").font(.footnote.bold()).foregroundStyle(.white).frame(width: 40, height: 40).background(Color(hex: 0xC4213A), in: .circle) }.buttonStyle(Press()).accessibilityLabel(L("Закончить"))
            }
        }
    }
    private func number(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 0) { Text(a).font(.headline).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.7); Text(b).font(.caption2).foregroundStyle(DS.mut) }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var arrived: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                PlacePicture(place: nav.place).frame(width: 72, height: 72).clipShape(.rect(cornerRadius: 20, style: .continuous)).keyframeAnimator(initialValue: 1.0, trigger: nav.stage) { v, s in v.scaleEffect(s) } keyframes: { _ in SpringKeyframe(1.12, duration: 0.25); SpringKeyframe(1, duration: 0.35) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(nav.live ? L("Ты на месте") : L("Вот и весь путь")).font(.title3.bold())
                    Text(nav.place.name).font(.subheadline).lineLimit(1)
                    if let w = nav.way { Text("\(Fmt.span(w.minutes)), \(Fmt.km(w.track.length / 1000))").font(.caption).foregroundStyle(DS.mut) }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Button(L("Готово")) { dismiss() }.buttonStyle(Pill(look: .dark, wide: true))
                if scene != nil { Round(icon: "binoculars.fill", label: L("Осмотреться"), size: 48) { looking = true } }
                Round(icon: "arrow.counterclockwise", label: L("Ещё раз"), size: 48) { nav.stop(); fit() }
                OtherMaps(place: nav.place, walk: nav.mode == .walk, size: 48)
            }
        }
    }
}

/// Панель поверх карты: стекло с подложкой, чтобы текст читался над любым районом.
private struct PanelLook: ViewModifier {
    func body(content: Content) -> some View {
        let r = RoundedRectangle(cornerRadius: 32, style: .continuous)
        if true { content.background(DS.page, in: r).shadow(color: .black.opacity(0.16), radius: 22, y: -4) } else {
            content.background { r.fill(.regularMaterial).overlay { r.fill(DS.page.opacity(0.6)) }.overlay { r.strokeBorder(DS.rim, lineWidth: 1) }.shadow(color: .black.opacity(0.16), radius: 18, y: 6) }
        }
    }
}
