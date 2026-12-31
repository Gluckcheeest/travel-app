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

/// Города поездки: порядок перетаскиванием, дни кнопками. План, жильё и заметки едут вместе с городом.
struct CitiesPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var adding = false
    @State private var camera: MapCameraPosition = .automatic
    @State private var guess: [TripCity]?

    var body: some View {
        if let t = store.trip {
            let l = t.shownCities
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L("Города")).title(Fmt.plural(t.days.count, L("день"), L("дня"), L("дней")) + (t.undated ? "" : ", " + RuDate.range(t))).contentTransition(.numericText())
                    map(l)
                    if let guess { offer(guess) }
                }
                .padding(.horizontal, 16)
                List {
                    ForEach(Array(l.enumerated()), id: \.element.id) { i, c in
                        row(t, l, i, c).listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 4)).listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                    .onMove { a, b in withAnimation(DS.move) { store.change(L("Порядок изменён, дни переехали")) { $0.moveCity(a, b) } } }
                    if l.count > 1 { Text(L("Потяни город за полоски справа. Места, жильё и заметки переедут вместе с ним.")).font(.caption).foregroundStyle(DS.mut).listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 90, trailing: 20)).listRowBackground(Color.clear).listRowSeparator(.hidden) }
                }
                .listStyle(.plain).scrollContentBackground(.hidden).environment(\.editMode, .constant(l.count > 1 ? .active : .inactive)).environment(\.defaultMinListRowHeight, 10)
            }
            .foregroundStyle(DS.ink).padding(.top, 24)
            .safeAreaInset(edge: .bottom, spacing: 0) { Button { adding = true } label: { Label(L("Добавить город"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true)).disabled(t.days.count >= 60).dock() }
            .sheet(isPresented: $adding) { CityAdd { c in adding = false; withAnimation(DS.move) { store.change(L("«\(c.name)» добавлен, \(Fmt.plural(c.days, L("день"), L("дня"), L("дней")))")) { $0.addCity(c) } } } }
            .task(id: t.days) { guess = await CityGuess.of(t) }
            .sensoryFeedback(.selection, trigger: t.cities)
        }
    }

    private func map(_ l: [TripCity]) -> some View {
        Map(position: $camera, interactionModes: []) {
            if l.count > 1 { MapPolyline(coordinates: l.map(\.coord.cl), contourStyle: .geodesic).stroke(DS.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 7])) }
            ForEach(Array(l.enumerated()), id: \.element.id) { i, c in
                Annotation(c.name, coordinate: c.coord.cl) { Text("\(i + 1)").font(.face(13, .bold)).foregroundStyle(.white).frame(width: 28, height: 28).background(DS.day(i), in: .circle).overlay { Circle().strokeBorder(.white, lineWidth: 2) } }
            }
        }
        .mapStyle(.mine()).frame(height: 176).clipShape(.rect(cornerRadius: 24, style: .continuous)).allowsHitTesting(false)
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
        VStack(alignment: .leading, spacing: 8) {
            if i > 0 { RideRow(from: l[i - 1], to: c).padding(.leading, 12) }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 11) {
                    Text("\(i + 1)").font(.headline).foregroundStyle(.white).frame(width: 40, height: 40).background(DS.day(i), in: .rect(cornerRadius: 13, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(c.code.map(Atlas.flag) ?? "") \(c.name)").font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                        Text(t.period(i)).font(.caption).foregroundStyle(DS.mut).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 4)
                    Menu {
                        Button { ui.whole = false; ui.day = t.cities.isEmpty ? 0 : t.span(i).lowerBound; ui.tab = .plan; ui.segment = .plan; ui.show(c.coord, meters: 12000); ui.page = nil } label: { Label(L("Открыть план"), systemImage: "calendar") }
                        if l.count > 1 { Button(role: .destructive) { withAnimation(DS.move) { store.change(L("«\(c.name)» убран. Места остались в «Местах»")) { $0.removeCity(i) } } } label: { Label(L("Убрать город"), systemImage: "trash") } }
                    } label: { Image(systemName: "ellipsis").font(.footnote.bold()).foregroundStyle(DS.mut).frame(width: 36, height: 40).contentShape(.rect) }
                    .accessibilityLabel(L("Действия: \(c.name)"))
                }
                HStack {
                    let n = t.cities.isEmpty ? t.days.count : c.days
                    Text(L("Сколько дней")).font(.subheadline).foregroundStyle(DS.mut); Spacer()
                    Steps(title: L("Дней в городе \(c.name)"), value: Binding(get: { n }, set: { v in withAnimation(DS.move) { store.change(nil) { $0.setDays(i, v) } } }), range: 1...max(1, 60 - t.days.count + n))
                }
            }
            .padding(12).card(24)
        }
        .foregroundStyle(DS.ink)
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
                ScrollView { VStack(alignment: .leading, spacing: 12) { Text(L("Какой город?")).title(); CityPicker { c, _ in withAnimation(DS.move) { city = c } } }.foregroundStyle(DS.ink).padding(.horizontal, 16).page() }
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
