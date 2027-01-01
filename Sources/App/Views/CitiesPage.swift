import MapKit
import SwiftUI

extension Trip {
    /// Список для показа: у поездки без списка это один город на все дни.
    var shownCities: [TripCity] { cities.isEmpty ? [TripCity(id: id, name: title, code: code, coord: center, tz: timeZoneID, days: days.count)] : cities }
    /// «14–15 января» или «Дни 1–2».
    func period(_ i: Int) -> String {
        let s = cities.isEmpty ? days.indices : span(i), a = s.lowerBound, b = max(a, s.upperBound - 1)
        if undated { return a == b ? L("День \(a + 1)") : L("Дни \(a + 1)–\(b + 1)") }
        return a == b ? RuDate.short(date(ofDay: a), timeZone) : "\(RuDate.short(date(ofDay: a), timeZone)) – \(RuDate.short(date(ofDay: b), timeZone))"
    }
}
extension TripCity {
    init(_ c: City, days: Int) { self.init(name: c.name, code: c.code, coord: c.coord, tz: c.tz, days: days) }
    init(_ t: Town) { self.init(name: t.name, code: t.code, coord: t.coord, tz: t.zone) }
    var spot: Place { Place(name: name, kind: .sight, coord: coord) }
}

/// Города поездки одной линией: порядок перетаскиванием, дни кнопками. План, жильё и заметки едут вместе с городом.
struct CitiesPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var adding = false
    @State private var camera: MapCameraPosition = .automatic
    @State private var guess: [TripCity]?
    /// Какой город тащат и на сколько сдвинули.
    @State private var held: Int?
    @State private var shift: CGFloat = 0
    private static let rowHigh: CGFloat = 58
    private static let rideHigh: CGFloat = 46
    private static let pace = rowHigh + rideHigh

    var body: some View {
        if let t = store.trip {
            let l = t.shownCities
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L("Города")).title(Fmt.plural(t.days.count, L("день"), L("дня"), L("дней")) + (t.undated ? "" : ", " + RuDate.range(t))).contentTransition(.numericText())
                    map(l)
                    if let guess { offer(guess) }
                    VStack(alignment: .leading, spacing: 0) {
                        if l.count > 1 { share(l).padding(.bottom, 12) }
                        ForEach(Array(l.enumerated()), id: \.element.id) { i, c in
                            if i > 0 { ride(l[i - 1], c, i) }
                            row(t, l, i, c).offset(y: offset(i, l.count)).zIndex(held == i ? 2 : 1)
                        }
                        more(t, l.count)
                    }
                    .padding(14).card(26)
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
            }
            .scrollDisabled(held != nil)
            .sheet(isPresented: $adding) { CityAdd { c in adding = false; withAnimation(DS.move) { store.change(L("«\(c.name)» добавлен, \(Fmt.plural(c.days, L("день"), L("дня"), L("дней")))")) { $0.addCity(c) } } } }
            .task(id: t.days) { guess = await CityGuess.of(t) }
            .sensoryFeedback(.selection, trigger: t.cities).sensoryFeedback(.impact(weight: .light), trigger: held.map { target($0, l.count) })
        }
    }

    // MARK: порядок

    private func target(_ i: Int, _ n: Int) -> Int { min(n - 1, max(0, i + Int((shift / Self.pace).rounded()))) }
    /// Город под пальцем едет за ним, соседи уступают место.
    private func offset(_ i: Int, _ n: Int) -> CGFloat {
        guard let h = held else { return 0 }
        if i == h { return shift }
        let to = target(h, n)
        return h < i && i <= to ? -Self.pace : to <= i && i < h ? Self.pace : 0
    }
    private func move(_ i: Int, _ to: Int) { withAnimation(DS.move) { store.change(L("Порядок изменён, дни переехали")) { $0.moveCity(IndexSet(integer: i), to > i ? to + 1 : to) } } }
    private func grip(_ i: Int, _ n: Int, _ name: String) -> some View {
        Image(systemName: "line.3.horizontal").font(.subheadline.weight(.semibold)).foregroundStyle(DS.mut).frame(width: 34, height: 48).contentShape(.rect)
            .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { g in
                    if held == nil { withAnimation(DS.quick) { held = i } }
                    guard held == i else { return }
                    withAnimation(.interactiveSpring) { shift = min(CGFloat(n - 1 - i) * Self.pace + 20, max(-CGFloat(i) * Self.pace - 20, g.translation.height)) }
                }
                .onEnded { _ in
                    guard held == i else { return }
                    let to = target(i, n)
                    withAnimation(DS.move) { held = nil; shift = 0 }
                    if to != i { move(i, to) }
                })
            .accessibilityElement().accessibilityLabel(L("Изменить порядок, \(name)")).accessibilityAddTraits(.isButton)
            .accessibilityAction(named: L("Выше")) { if i > 0 { move(i, i - 1) } }.accessibilityAction(named: L("Ниже")) { if i < n - 1 { move(i, i + 1) } }
    }

    // MARK: части

    /// Сколько дней у каждого города: полоса цветами плана.
    private func share(_ l: [TripCity]) -> some View {
        GeometryReader { g in
            let all = CGFloat(max(1, l.reduce(0) { $0 + $1.days })), room = g.size.width - CGFloat(l.count - 1) * 3
            HStack(spacing: 3) { ForEach(Array(l.enumerated()), id: \.element.id) { i, c in Capsule().fill(DS.day(i)).frame(width: max(4, room * CGFloat(c.days) / all)) } }
        }
        .frame(height: 7).accessibilityHidden(true)
    }
    private func line(_ a: Color, _ b: Color) -> some View { Capsule().fill(LinearGradient(colors: [a, b], startPoint: .top, endPoint: .bottom)).frame(width: 3) }
    private func ride(_ a: TripCity, _ b: TripCity, _ i: Int) -> some View {
        HStack(spacing: 12) {
            line(DS.day(i - 1), DS.day(i)).frame(width: 42).padding(.vertical, -4)
            RideRow(from: a, to: b); Spacer(minLength: 0)
        }
        .frame(height: Self.rideHigh).opacity(held == nil ? 1 : 0.25)
    }
    private func more(_ t: Trip, _ n: Int) -> some View {
        Button { adding = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.headline).frame(width: 42, height: 42).overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DS.mut.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])) }
                VStack(alignment: .leading, spacing: 1) { Text(n > 1 ? L("Добавить город") : L("Едешь ещё куда-то?")).font(.subheadline.weight(.semibold)); Text(L("Дни встанут в конец поездки")).font(.caption).foregroundStyle(DS.mut) }
                Spacer(minLength: 0)
            }
            .foregroundStyle(DS.ink).frame(height: Self.rowHigh).contentShape(.rect)
        }
        .buttonStyle(Press()).disabled(t.days.count >= 60).opacity(held == nil ? 1 : 0.25).padding(.top, 8).accessibilityLabel(L("Добавить город"))
    }

    private func map(_ l: [TripCity]) -> some View {
        Map(position: $camera, interactionModes: []) {
            if l.count > 1 { MapPolyline(coordinates: l.map(\.coord.cl), contourStyle: .geodesic).stroke(DS.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 7])) }
            ForEach(Array(l.enumerated()), id: \.element.id) { i, c in
                Annotation(c.name, coordinate: c.coord.cl) { Text("\(i + 1)").font(.face(13, .bold)).foregroundStyle(.white).frame(width: 28, height: 28).background(DS.day(i), in: .circle).overlay { Circle().strokeBorder(.white, lineWidth: 2) } }
            }
        }
        .mapStyle(.mine()).frame(height: 168).clipShape(.rect(cornerRadius: 24, style: .continuous)).allowsHitTesting(false)
        .onAppear { fit(l) }.onChange(of: l.map(\.coord)) { withAnimation(.easeInOut(duration: 0.6)) { fit(l) } }
        .accessibilityLabel(L("Маршрут: \(l.map(\.name).joined(separator: ", "))"))
    }
    private func fit(_ l: [TripCity]) {
        guard l.count > 1 else { camera = .region(MKCoordinateRegion(center: l[0].coord.cl, latitudinalMeters: 60000, longitudinalMeters: 60000)); return }
        var r = MKMapRect.null
        for c in l { r = r.union(MKMapRect(origin: MKMapPoint(c.coord.cl), size: MKMapSize(width: 1, height: 1))) }
        camera = .rect(r.insetBy(dx: -max(r.width * 0.3, 60000), dy: -max(r.height * 0.45, 60000)))
    }

    private func row(_ t: Trip, _ l: [TripCity], _ i: Int, _ c: TripCity) -> some View {
        let n = t.cities.isEmpty ? t.days.count : c.days
        return HStack(spacing: 10) {
            Menu {
                Button { ui.whole = false; ui.day = t.cities.isEmpty ? 0 : t.span(i).lowerBound; ui.tab = .plan; ui.segment = .plan; ui.show(c.coord, meters: 12000); ui.page = nil } label: { Label(L("Открыть план"), systemImage: "calendar") }
                if l.count > 1 {
                    if i > 0 { Button { move(i, i - 1) } label: { Label(L("Выше"), systemImage: "arrow.up") } }
                    if i < l.count - 1 { Button { move(i, i + 1) } label: { Label(L("Ниже"), systemImage: "arrow.down") } }
                    Button(role: .destructive) { withAnimation(DS.move) { store.change(L("«\(c.name)» убран. Места остались в «Местах»")) { $0.removeCity(i) } } } label: { Label(L("Убрать город"), systemImage: "trash") }
                }
            } label: {
                HStack(spacing: 12) {
                    Text(c.code.map(Atlas.flag) ?? "\(i + 1)").font(.title2).frame(width: 42, height: 42).background(DS.day(i).opacity(0.22), in: .rect(cornerRadius: 14, style: .continuous))
                        .overlay(alignment: .topLeading) { if l.count > 1 { Text("\(i + 1)").font(.face(10, .bold)).foregroundStyle(.white).frame(width: 18, height: 18).background(DS.day(i), in: .circle).overlay { Circle().strokeBorder(DS.card, lineWidth: 2).padding(-2) }.offset(x: -5, y: -5) } }
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) { Text(c.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7); Image(systemName: "chevron.down").font(.system(size: 8, weight: .heavy)).foregroundStyle(DS.mut) }
                        Text(t.period(i)).font(.caption).foregroundStyle(DS.mut).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(DS.ink).contentShape(.rect)
            }
            .accessibilityLabel(L("Действия: \(c.name)"))
            Steps(title: L("Дней в городе \(c.name)"), value: Binding(get: { n }, set: { v in withAnimation(DS.move) { store.change(nil) { $0.setDays(i, v) } } }), range: 1...max(1, 60 - t.days.count + n))
            if l.count > 1 { grip(i, l.count, c.name) }
        }
        .frame(height: Self.rowHigh)
        .background { if held == i { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(DS.card).shadow(color: .black.opacity(0.18), radius: 14, y: 6).padding(.horizontal, -8) } }
        .scaleEffect(held == i ? 1.02 : 1)
    }

    private func offer(_ g: [TripCity]) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) { Text(L("В плане несколько городов")).font(.subheadline.weight(.semibold)); Text(g.map(\.name).joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut) }
            Spacer(minLength: 4)
            Button(L("Разделить")) { withAnimation(DS.move) { store.change(L("Дни разложены по городам")) { $0.cities = g }; guess = nil } }.buttonStyle(Pill(look: .dark))
        }
        .padding(12).card(22)
    }
}

enum CityGuess {
    /// База городов большая, ищем не на главном потоке.
    static func of(_ t: Trip) async -> [TripCity]? {
        if t.many { return nil }
        return await Task.detached(priority: .utility) { t.guess { Cities.shared.at($0).map { TripCity($0.town) } } }.value
    }
}

/// Дорога между городами: расстояние, чем едем и маршрут в картах.
struct RideRow: View {
    var from: TripCity
    var to: TripCity
    @Environment(Store.self) private var store
    var body: some View {
        let w = to.way(from: from)
        HStack(spacing: 8) {
            Menu {
                Picker(L("Как доберёмся?"), selection: Binding(get: { w }, set: { v in store.change(nil) { t in if let i = t.cities.firstIndex(where: { $0.id == to.id }) { t.cities[i].ride = v } } })) { ForEach(TripCity.Ride.allCases) { Label($0.title, systemImage: $0.icon).tag($0) } }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: w.icon).contentTransition(.symbolEffect(.replace)); Text(w.title).fontWeight(.semibold)
                    Text("≈ " + Fmt.km(Planner.distance(from.coord, to.coord))).foregroundStyle(DS.mut); Image(systemName: "chevron.down").font(.system(size: 8, weight: .heavy)).foregroundStyle(DS.mut)
                }
                .font(.caption).foregroundStyle(DS.ink).padding(.horizontal, 12).frame(height: 32).track(.capsule).contentShape(Rectangle().inset(by: -5))
            }
            .accessibilityLabel(L("Переезд \(from.name) – \(to.name): \(w.title)"))
            Menu { MapsList(place: to.spot) } label: { Label(L("Маршрут"), systemImage: "arrow.up.forward.app").labelStyle(.iconOnly).font(.caption.weight(.semibold)).foregroundStyle(DS.ink).frame(width: 32, height: 32).track(.circle).contentShape(Rectangle().inset(by: -5)) }.menuOrder(.fixed)
        }
    }
}

/// Поиск города и сколько в нём дней.
struct CityAdd: View {
    var done: (TripCity) -> Void
    @State private var city: City?
    @State private var days = 2
    var body: some View {
        Group {
            if let city {
                LowSheet {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("\(city.code.map(Atlas.flag) ?? "") \(city.name)").title(L("Сколько дней?"))
                        VStack(spacing: 12) {
                            Steps(title: L("Дни"), value: $days, range: 1...30) { Fmt.plural($0, L("день"), L("дня"), L("дней")) }
                            HStack(spacing: 6) { ForEach([1, 2, 3, 4, 5, 7], id: \.self) { n in Chip(title: "\(n)", on: days == n) { withAnimation(DS.quick) { days = n } } } }
                        }
                        .padding(16).frame(maxWidth: .infinity).card()
                        Button(L("Добавить")) { add(city) }.buttonStyle(Pill(look: .dark, wide: true))
                    }
                }
            } else {
                ScrollView { VStack(alignment: .leading, spacing: 12) { Text(L("Какой город?")).title(); CityPicker { c, _ in withAnimation(DS.move) { city = c } } }.foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30) }
                    .scrollDismissesKeyboard(.interactively).sheetLook(Page.cities.lesson)
            }
        }
    }
    private func add(_ c: City) {
        Task { @MainActor in
            var x = TripCity(c, days: days)
            // Пояс из поиска иногда пустой, а от него зависят погода и время.
            if x.tz.isEmpty { x.tz = Cities.shared.at(x.coord)?.town.zone ?? "" }
            done(x)
        }
    }
}

/// Маршрут одной строкой в обзоре.
struct CityStrip: View {
    var trip: Trip
    @Environment(UIState.self) private var ui
    @State private var guess: [TripCity]?
    var body: some View {
        Button { ui.page = .cities } label: {
            if trip.many {
                HStack(spacing: 10) {
                    ScrollView(.horizontal) {
                        HStack(spacing: 7) {
                            ForEach(Array(trip.cities.enumerated()), id: \.element.id) { i, c in
                                if i > 0 { Image(systemName: c.way(from: trip.cities[i - 1]).icon).font(.caption).foregroundStyle(DS.mut) }
                                HStack(spacing: 6) { Circle().fill(DS.day(i)).frame(width: 9, height: 9); Text(c.name).font(.subheadline.weight(.semibold)); Text("\(c.days)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(DS.mut) }
                            }
                        }
                    }
                    .scrollIndicators(.hidden).allowsHitTesting(false)
                    Image(systemName: "slider.horizontal.3").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut)
                }
                .padding(.horizontal, 14).frame(minHeight: 48).card(20)
            } else {
                Row(icon: "point.topleft.down.to.point.bottomright.curvepath", title: guess == nil ? L("Едешь ещё куда-то?") : L("В плане несколько городов"), sub: guess.map { $0.map(\.name).joined(separator: ", ") } ?? L("Добавь города, у каждого будут свои дни"), hex: 0x1669C0) { Image(systemName: "plus").font(.footnote.bold()).foregroundStyle(DS.mut) }.padding(.horizontal, 13).padding(.vertical, 5).card(20)
            }
        }
        .foregroundStyle(DS.ink).buttonStyle(Press()).accessibilityLabel(trip.many ? L("Города: \(trip.cities.map(\.name).joined(separator: ", "))") : L("Добавить город"))
        .task(id: trip.days) { guess = await CityGuess.of(trip) }
    }
}

/// Заголовок города над его днями и переезд в первый из них.
struct CityHead: View {
    var trip: Trip
    var index: Int
    var body: some View {
        let c = trip.cities[index]
        VStack(alignment: .leading, spacing: 8) {
            if index > 0 { RideRow(from: trip.cities[index - 1], to: c) }
            HStack(alignment: .firstTextBaseline) { Text("\(c.code.map(Atlas.flag) ?? "") \(c.name)").font(.title3.bold()).tracking(-0.4); Spacer(); Text(trip.period(index)).font(.caption).foregroundStyle(DS.mut) }
        }
        .foregroundStyle(DS.ink).padding(.top, index > 0 ? 8 : 2)
    }
}
struct MoveCard: View {
    var from: TripCity
    var to: TripCity
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 12) {
                Plate(icon: to.way(from: from).icon, hex: 0x1669C0, size: 38)
                VStack(alignment: .leading, spacing: 1) { Text(L("Переезд")).font(.caption).foregroundStyle(DS.mut); Text("\(from.name) – \(to.name)").font(.subheadline.weight(.semibold)).lineLimit(2) }
                Spacer(minLength: 0)
            }
            RideRow(from: from, to: to)
        }
        .foregroundStyle(DS.ink).padding(12).card(22)
    }
}

/// Правила въезда по каждой стране поездки.
struct EntryRoute: View {
    var trip: Trip
    @State private var pick = 0
    var body: some View {
        let l = trip.lands.reduce(into: [Land]()) { r, x in if !r.contains(where: { $0.code == x.code }) { r.append(x) } }
        VStack(alignment: .leading, spacing: 12) {
            let x = l[min(pick, l.count - 1)]
            EntryRulesPage(trip: l.count > 1 ? trip.here(trip.dayIndex(ofDate: x.from) ?? 0) : trip).id(x.code)
            if l.count > 1 { Head(L("Другие страны поездки")); Wrap(gap: 7, line: 7) { ForEach(l.indices, id: \.self) { i in Chip(title: l[i].code.map { "\(Atlas.flag($0)) \(Atlas.name($0))" } ?? trip.title, on: i == pick) { withAnimation(DS.move) { pick = i } } } } }
        }
    }
}
