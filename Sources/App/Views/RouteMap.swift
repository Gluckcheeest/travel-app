import MapKit
import SwiftUI

/// Маршрут на весь экран: дни сверху, места лентой снизу. Карта и лента ходят вместе.
struct RouteMap: View {
    var days: [[Place]]
    var trip: Trip?
    @Environment(\.dismiss) private var dismiss
    @State private var camera: MapCameraPosition = .automatic
    /// nil: все дни.
    @State private var day: Int?
    @State private var pick: UUID?
    @State private var look: Place?

    private struct Stop: Identifiable { var day: Int; var n: Int; var place: Place; var id: UUID { place.id } }
    private var stops: [Stop] { days.enumerated().filter { day == nil || $0.offset == day }.flatMap { d, l in l.enumerated().map { Stop(day: d, n: $0 + 1, place: $1) } } }

    var body: some View {
        let l = stops
        Map(position: $camera) {
            ForEach(Array(days.enumerated()), id: \.offset) { d, p in
                if day == nil || day == d {
                    ForEach(Array(zip(p, p.dropFirst()).enumerated()), id: \.offset) { _, x in road(x.0, x.1, d) }
                }
            }
            MeMark()
            ForEach(l) { s in Annotation(s.place.name, coordinate: s.place.coord.cl, anchor: .center) { pin(s, l.count) }.annotationTitles(.hidden) }
        }
        .mapStyle(.mine()).mapControlVisibility(.hidden).safeAreaPadding(.bottom, 96).ignoresSafeArea()
        .overlay(alignment: .top) {
            HStack(spacing: 8) {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        if days.count > 1 {
                            tab(L("Все дни"), nil)
                            ForEach(days.indices, id: \.self) { d in if !days[d].isEmpty { tab(L("День \(d + 1)"), d) } }
                        }
                    }
                    .padding(.leading, 16)
                }
                .scrollIndicators(.hidden)
                Round(icon: "xmark", label: L("Закрыть")) { dismiss() }.padding(.trailing, 14)
            }
            .padding(.top, 6).environment(\.onMap, true)
        }
        .overlay(alignment: .bottom) { deck(l) }
        .foregroundStyle(DS.ink).font(.subheadline).tint(DS.ink).preferredColorScheme(Prefs.shared.dark ? .dark : .light)
        .onAppear { fit() }
        .task { if let trip { await Roads.shared.load(trip, first: 0) } }
        .onChange(of: pick) { if let p = l.first(where: { $0.id == pick }) { withAnimation(.easeInOut(duration: 0.55)) { camera = .region(MKCoordinateRegion(center: p.place.coord.cl, latitudinalMeters: 1400, longitudinalMeters: 1400)) } } }
        .sheet(item: $look) { LookPage(place: $0, day: nil).fitted("look").sheetLook() }
        .sensoryFeedback(.selection, trigger: pick).sensoryFeedback(.selection, trigger: day)
    }

    private func fit() { let p = stops.map(\.place); if !p.isEmpty { withAnimation(.easeInOut(duration: 0.6)) { camera = .rect(RouteMini.rect(p)) } } }
    /// Настоящая дорога, а пока её нет, пунктир напрямую.
    @MapContentBuilder private func road(_ a: Place, _ b: Place, _ d: Int) -> some MapContent {
        if let r = Roads.shared.line(a.coord, b.coord, Planner.leg(a, b, by: nil).mode) {
            MapPolyline(coordinates: r).stroke(DS.day(d), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        } else { MapPolyline(coordinates: [a.coord.cl, b.coord.cl]).stroke(DS.day(d), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 7])) }
    }
    private func tab(_ t: String, _ d: Int?) -> some View {
        let on = day == d
        return Button { withAnimation(DS.quick) { day = d; pick = nil }; fit() } label: {
            HStack(spacing: 6) { if let d { Circle().fill(DS.day(d)).frame(width: 8, height: 8) }; Text(t) }.font(.footnote.weight(.semibold)).foregroundStyle(on ? DS.onSolid : DS.ink).padding(.horizontal, 13).frame(height: 38).background { if on { Capsule().fill(DS.solid) } }.modifier(GlassOff(on: on))
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
    private struct GlassOff: ViewModifier { var on: Bool; func body(content: Content) -> some View { if on { content } else { content.glass(.capsule) } } }

    private func pin(_ s: Stop, _ count: Int) -> some View {
        let on = pick == s.id, size: CGFloat = on ? 54 : count > 24 ? 24 : 38
        return Button { withAnimation(DS.move) { pick = s.id } } label: {
            ZStack(alignment: .topTrailing) {
                if count > 24, !on { Circle().fill(DS.day(s.day)) } else { PlacePicture(place: s.place, size: 160).clipShape(.circle) }
                if count <= 24 || on { Text("\(s.n)").font(.face(10, .bold)).foregroundStyle(.white).frame(width: 18, height: 18).background(DS.day(s.day), in: .circle).offset(x: 5, y: -5) } else { Text("\(s.n)").font(.face(10, .bold)).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .frame(width: size, height: size).overlay { Circle().strokeBorder(on ? DS.day(s.day) : .white, lineWidth: on ? 3 : 2) }.shadow(color: .black.opacity(0.3), radius: 4, y: 2)
        }
        .buttonStyle(Press()).accessibilityLabel(s.place.name).zIndex(on ? 1 : 0)
    }

    private func deck(_ l: [Stop]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                ForEach(l) { s in
                    Button { if pick == s.id { look = s.place } else { withAnimation(DS.move) { pick = s.id } } } label: {
                        HStack(spacing: 11) {
                            PlacePicture(place: s.place, size: 240).frame(width: 62, height: 62).clipShape(.rect(cornerRadius: 16, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) { Text("\(s.n)").font(.face(10, .bold)).foregroundStyle(.white).frame(width: 18, height: 18).background(DS.day(s.day), in: .circle); Text(s.place.kind.title).font(.caption).foregroundStyle(DS.mut).lineLimit(1) }
                                Text(s.place.name).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                            Button { look = s.place } label: { Image(systemName: "info").font(.footnote.bold()).foregroundStyle(DS.ink).frame(width: 34, height: 34).track(.circle).contentShape(Rectangle().inset(by: -5)) }.buttonStyle(Press()).accessibilityLabel(L("О месте \(s.place.name)"))
                        }
                        .foregroundStyle(DS.ink).padding(9).frame(height: 80).background(DS.card, in: .rect(cornerRadius: 24, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(pick == s.id ? DS.solid : .clear, lineWidth: 2) }.contentShape(.rect)
                    }
                    .buttonStyle(Press()).containerRelativeFrame(.horizontal) { w, _ in min(330, w * 0.8) }.id(s.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned).scrollPosition(id: $pick, anchor: .center).contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollIndicators(.hidden).frame(height: 84).shadow(color: .black.opacity(0.14), radius: 14, y: 5).padding(.bottom, 4)
    }
}
