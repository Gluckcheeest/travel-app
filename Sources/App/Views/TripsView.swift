import MapKit
import SwiftUI

extension Trip {
    /// Чем показать поездку, если своей обложки нет: самое заметное место или сам город.
    var face: Place {
        places.first { [.sight, .view].contains($0.kind) } ?? places.first { [.museum, .nature].contains($0.kind) } ?? Place(name: title, kind: .sight, coord: center)
    }
    /// Сколько осталось или какой сейчас день.
    func status(_ now: Date) -> (String, String) {
        if undated { return (L("Без дат"), "calendar.badge.questionmark") }
        switch phase(at: now) {
        case .before(let d): return (d == 1 ? L("Завтра") : L("Через \(Fmt.plural(d, L("день"), L("дня"), L("дней")))"), "airplane.departure")
        case .during(let d): return (L("Сейчас, день \(d + 1)"), "location.fill")
        case .after: return (L("Завершена"), "checkmark")
        }
    }
}

struct TripPhoto: View {
    var trip: Trip
    var size = 900
    var body: some View { if let c = trip.cover { StoredImage(file: c, size: size) } else { PlacePicture(place: trip.face, size: size) } }
}

struct TripsView: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var asking: Trip?

    var body: some View {
        let mine = store.trips.first { $0.id == store.trip?.id }, rest = store.trips.filter { $0.id != mine?.id }
        let next = rest.filter { if case .after = $0.phase(at: store.now), !$0.undated { false } else { true } }.sorted { $0.start < $1.start }
        let past = rest.filter { t in !next.contains { $0.id == t.id } }.sorted { $0.start > $1.start }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack { Text(L("Поездки")).title(); Spacer(); Round(icon: "gearshape.fill", label: L("Настройки")) { ui.page = .settings } }.headRow()
                if let t = mine { card(t, big: true).rise() } else {
                    Blank(icons: [("magnifyingglass", 0x1669C0), ("mappin", 0xE8501F), ("suitcase.rolling.fill", 0x0E8A66)], title: L("Куда поедем?"), text: L("Создай первую поездку, и здесь появятся её план, карта и дневник."))
                }
                Button { ui.page = .newTrip } label: { Label(L("Новая поездка"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true)).rise(1)
                if !next.isEmpty { Head(L("Дальше")); ForEach(Array(next.enumerated()), id: \.element.id) { i, t in card(t).rise(i + 2) } }
                ideas.rise(3)
                if !past.isEmpty { Head(L("Прошлые")); ForEach(Array(past.enumerated()), id: \.element.id) { i, t in card(t).rise(i + 4) } }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
        }
        .sheet(isPresented: $editing) { TripEdit().presentationDetents([.height(500), .large]).sheetLook(Lesson(id: "tripedit", icon: "slider.horizontal.3", hex: 0x1669C0, line: store.trip?.title)) }
        .confirmationDialog(L("Удалить «\(asking?.title ?? "")»?"), isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible, presenting: asking) { t in
            Button(L("Удалить поездку"), role: .destructive) { withAnimation(DS.move) { store.deleteTrip(t.id) }; if store.trips.isEmpty { dismiss() } }
        } message: { _ in Text(L("План, места, траты и дневник этой поездки исчезнут с телефона. Документы останутся.")) }
        .sensoryFeedback(.selection, trigger: store.trip?.id)
    }

    private func card(_ t: Trip, big: Bool = false) -> some View {
        let s = t.status(store.now), km = t.days.indices.reduce(0) { $0 + Planner.totalKm(t.items($1)) }
        return Button { if big { dismiss() } else { withAnimation(DS.move) { store.select(t.id) } } } label: {
            VStack(alignment: .leading, spacing: 0) {
                TripPhoto(trip: t).frame(height: big ? 196 : 128)
                    .overlay { LinearGradient(colors: [.black.opacity(0.12), .clear, .black.opacity(0.68)], startPoint: .top, endPoint: .bottom) }
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 6) { badge(s.0, s.1); if t.isSample { badge(L("Пример"), "sparkles") } }.padding(12)
                    }
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.title).font(big ? .title.weight(.bold) : .title3.weight(.bold)).tracking(-0.6).lineLimit(1)
                            Text((t.code.map { Atlas.flag($0) + " " } ?? "") + RuDate.range(t)).font(.subheadline)
                        }
                        .foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 4).padding(14)
                    }
                if big {
                    HStack(spacing: 0) {
                        fact("\(t.days.count)", Fmt.word(t.days.count, L("день"), L("дня"), L("дней")))
                        Divider().frame(height: 26)
                        fact("\(t.places.count)", Fmt.word(t.places.count, L("место"), L("места"), L("мест")))
                        Divider().frame(height: 26)
                        fact(Fmt.km(km), L("по плану"))
                    }
                    .padding(.vertical, 11)
                }
            }
            .background(DS.card).clipShape(.rect(cornerRadius: big ? 28 : 24, style: .continuous)).contentShape(.rect)
        }
        .buttonStyle(Press())
        .shadow(color: Color(hex: 0x1E2440).opacity(0.12), radius: 14, y: 6)
        .overlay(alignment: .topTrailing) { menu(t).padding(10) }
        .accessibilityAddTraits(big ? .isSelected : [])
    }
    private func badge(_ t: String, _ i: String) -> some View { Label(t, systemImage: i).font(.caption.weight(.semibold)).labelStyle(.titleAndIcon).foregroundStyle(.white).padding(.horizontal, 10).frame(height: 28).background(.black.opacity(0.35), in: .capsule).background(.ultraThinMaterial, in: .capsule) }
    private func fact(_ v: String, _ t: String) -> some View { VStack(spacing: 0) { Text(v).font(.headline).monospacedDigit(); Text(t).font(.caption).foregroundStyle(DS.mut) }.frame(maxWidth: .infinity) }

    private func menu(_ t: Trip) -> some View {
        Menu {
            Button { store.select(t.id); editing = true } label: { Label(L("Даты, название и обложка"), systemImage: "slider.horizontal.3") }
            Button { store.select(t.id); ui.page = .tool(.share) } label: { Label(L("Поделиться"), systemImage: "square.and.arrow.up") }
            Button(role: .destructive) { asking = t } label: { Label(L("Удалить поездку"), systemImage: "trash") }
        } label: { RoundFace(icon: "ellipsis", size: 34) }
            .glass(.circle).accessibilityLabel(L("Изменить «\(t.title)»"))
    }

    /// Куда ещё: готовые маршруты с фотографиями.
    private var ideas: some View {
        VStack(alignment: .leading, spacing: 10) {
            Head(L("Готовые маршруты"), link: L("Все")) { ui.page = .guides }
            ScrollView(.horizontal) {
                HStack(spacing: 10) { ForEach(CityGuide.all) { g in Button { ui.page = .guide(g.id) } label: { CityCard(guide: g) }.buttonStyle(Press()) } }.padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
    }
}

/// Город картинкой: для подсказок «куда поехать».
struct CityCard: View {
    var guide: CityGuide
    var wide = false
    var body: some View {
        PlacePicture(place: guide.place(guide.days[0][0]), size: 500).frame(maxWidth: wide ? .infinity : 132).frame(width: wide ? nil : 132, height: 158)
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 0) { Text(guide.title).font(.headline).lineLimit(1).minimumScaleFactor(0.7); Text("\(Atlas.flag(guide.code)) \(Fmt.plural(guide.days.count, L("день"), L("дня"), L("дней")))").font(.caption) }.foregroundStyle(.white).padding(11)
            }
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
    }
}

/// Название, даты и обложка выбранной поездки.
private struct TripEdit: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var loose = false
    @State private var count = 1
    @State private var from: Date? = Date()
    @State private var to: Date? = Date()

    var body: some View {
        ScrollView {
            if let t = store.trip {
                VStack(alignment: .leading, spacing: 14) {
                    Text(L("Изменить")).title()
                    TextField(L("Название"), text: $title).submitLabel(.done).field("pencil")
                    WhenPicker(loose: $loose, count: $count, from: $from, to: $to).environment(\.timeZone, .current)
                    CoverRow(file: t.cover) { f in store.change(nil) { $0.cover = f } }
                    Button(L("Сохранить")) { apply(t); dismiss() }.buttonStyle(Pill(look: .dark, wide: true)).disabled(!loose && from == nil)
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            guard let t = store.trip else { return }
            title = t.title; loose = t.undated; count = t.days.count
            // Дни считаем числом и месяцем, без пояса поездки.
            let a = t.undated ? DayText.text(store.now, tz: .current) : t.start
            from = DayText.date(a, tz: .current); to = DayText.date(a, tz: .current, plus: t.days.count - 1)
        }
    }
    private func apply(_ t: Trip) {
        store.rename(title)
        if loose { store.resize(start: Trip.someday, count: count); return }
        guard let from else { return }
        let a = DayText.text(from, tz: .current)
        store.resize(start: a, count: max(1, min(60, DayText.days(from: a, to: DayText.text(to ?? from, tz: .current)) + 1)))
    }
}

/// Даты календарём или просто число дней.
struct WhenPicker: View {
    @Binding var loose: Bool
    @Binding var count: Int
    @Binding var from: Date?
    @Binding var to: Date?
    var body: some View {
        VStack(spacing: 12) {
            Segments([(false, L("Знаю даты")), (true, L("Только дни"))], $loose.animation(DS.move))
            if loose {
                VStack(spacing: 12) {
                    Steps(title: L("Дни"), value: $count, range: 1...60) { Fmt.plural($0, L("день"), L("дня"), L("дней")) }
                    HStack(spacing: 6) { ForEach([2, 3, 5, 7, 10, 14], id: \.self) { n in Chip(title: "\(n)", on: count == n) { withAnimation(DS.quick) { count = n } } } }
                }
                .padding(16).frame(maxWidth: .infinity).card()
            } else { RangeCalendar(from: $from, to: $to).padding(12).card() }
        }
    }
}

/// Месяц, в котором первый и последний день выбираются двумя касаниями.
struct RangeCalendar: View {
    @Binding var from: Date?
    @Binding var to: Date?
    @State private var shift = 0
    @State private var base = Date()
    private var cal: Calendar { var c = Calendar.current; c.locale = Lang.locale; return c }

    var body: some View {
        let c = cal, first = c.date(byAdding: .month, value: shift, to: c.dateInterval(of: .month, for: base)?.start ?? base) ?? base
        let n = c.range(of: .day, in: .month, for: first)?.count ?? 30, lead = (c.component(.weekday, from: first) - c.firstWeekday + 7) % 7
        VStack(spacing: 8) {
            HStack {
                Text(first.formatted(.dateTime.month(.wide).year().locale(Lang.locale)).capitalized).font(.headline).contentTransition(.numericText())
                Spacer()
                Round(icon: "chevron.left", label: L("Раньше"), size: 32) { withAnimation(DS.quick) { shift -= 1 } }
                Round(icon: "chevron.right", label: L("Позже"), size: 32) { withAnimation(DS.quick) { shift += 1 } }
            }
            .padding(.horizontal, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 3) {
                ForEach(0..<7, id: \.self) { i in Text(c.veryShortStandaloneWeekdaySymbols[(c.firstWeekday - 1 + i) % 7]).font(.caption2.weight(.semibold)).foregroundStyle(DS.mut).frame(height: 18) }
                ForEach(0..<(lead + n), id: \.self) { i in
                    if i < lead { Color.clear.frame(height: 38) } else { day(c.date(byAdding: .day, value: i - lead, to: first) ?? first, i - lead + 1, c) }
                }
            }
            if let from {
                let k = (c.dateComponents([.day], from: c.startOfDay(for: from), to: c.startOfDay(for: to ?? from)).day ?? 0) + 1
                Text(to == nil ? L("Теперь выбери последний день") : Fmt.plural(k, L("день"), L("дня"), L("дней"))).font(.footnote.weight(.semibold)).foregroundStyle(DS.mut).contentTransition(.numericText())
            } else { Text(L("Выбери первый день")).font(.footnote.weight(.semibold)).foregroundStyle(DS.mut) }
        }
        .onAppear { base = from ?? Date() }
        .sensoryFeedback(.selection, trigger: from).sensoryFeedback(.selection, trigger: to)
    }

    private func day(_ d: Date, _ n: Int, _ c: Calendar) -> some View {
        let a = from.map { c.isDate($0, inSameDayAs: d) } ?? false, z = to.map { c.isDate($0, inSameDayAs: d) } ?? false
        let inside = if let from, let to { d > c.startOfDay(for: from) && d < c.startOfDay(for: to) } else { false }
        let two = from != nil && to != nil && !(a && z)
        return Button { withAnimation(DS.quick) { pick(d, c) } } label: {
            Text("\(n)").font(.subheadline.weight(a || z ? .bold : .medium)).monospacedDigit().foregroundStyle(a || z ? DS.onSolid : DS.ink)
                .frame(maxWidth: .infinity).frame(height: 38)
                .background {
                    if inside { Rectangle().fill(DS.ink.opacity(0.09)) }
                    if two, a { HStack(spacing: 0) { Color.clear; Rectangle().fill(DS.ink.opacity(0.09)) } }
                    if two, z { HStack(spacing: 0) { Rectangle().fill(DS.ink.opacity(0.09)); Color.clear } }
                    if a || z { Circle().fill(DS.solid).frame(width: 38, height: 38) }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(d.formatted(.dateTime.day().month(.wide).locale(Lang.locale))).accessibilityAddTraits(a || z ? .isSelected : [])
    }
    private func pick(_ d: Date, _ c: Calendar) {
        if let f = from, to == nil, d >= c.startOfDay(for: f) { to = min(d, c.date(byAdding: .day, value: 59, to: f) ?? d) } else { from = d; to = nil }
    }
}

struct NewTripPage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) { Text(L("Новая поездка")).title(); NewTripForm(first: false) }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

struct NewTripForm: View {
    var first: Bool
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var text = ""
    @State private var cities: [City] = []
    @State private var city: City?
    @State private var from: Date? = Date()
    @State private var to: Date? = Calendar.current.date(byAdding: .day, value: 3, to: Date())
    @State private var guided = false
    @State private var loose = false
    @State private var count = 7
    @State private var list: UUID?
    @State private var failed = false
    @State private var searched = false
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let city {
                block(0, "mappin", 0xE8501F, L("Куда"), done: city.name + (city.country.isEmpty ? "" : ", " + city.country)) { withAnimation(DS.move) { self.city = nil; text = ""; guided = false } }
                VStack(alignment: .leading, spacing: 12) {
                    block(1, "calendar", 0x1669C0, L("Когда"), done: nil) {}
                    WhenPicker(loose: $loose, count: $count, from: $from, to: $to)
                }
                .rise(1)
                extras(city).rise(2)
                Button { create(city) } label: { Label(L("Создать поездку"), systemImage: "airplane.departure") }.buttonStyle(Pill(look: .dark, wide: true)).disabled(!loose && from == nil).opacity(!loose && from == nil ? 0.4 : 1).rise(3)
            } else {
                HStack(spacing: 4) {
                    TextField(L("Город"), text: $text).focused($typing).autocorrectionDisabled().submitLabel(.done)
                    if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(DS.mut).frame(width: 30, height: 24) }.accessibilityLabel(L("Очистить")) }
                }
                .field("magnifyingglass")
                if text.trimmingCharacters(in: .whitespaces).count < 2 { popular } else { results; if !first, searched, cities.count < 4 { popular } }
                if first, text.isEmpty {
                    Button { withAnimation(DS.move) { store.addSample() } } label: { Label(L("Посмотреть на примере"), systemImage: "sparkles") }.buttonStyle(Pill(wide: true))
                }
            }
        }
        .onAppear { if !first, !ui.searchText.isEmpty { text = ui.searchText; ui.searchText = "" } }
        .onChange(of: typing) { if typing, first { withAnimation(DS.move) { ui.detent = .full } } }
        .onChange(of: text) { if let c = city, text != c.name { city = nil } }
        .task(id: text) { await search() }
        .sensoryFeedback(.success, trigger: city) { $1 != nil }
    }

    /// Шапка шага: пройденный показывает ответ и открывается снова.
    private func block(_ i: Int, _ icon: String, _ hex: UInt32, _ title: String, done: String?, _ again: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Plate(icon: icon, hex: hex, size: 36)
            VStack(alignment: .leading, spacing: 0) { if done != nil { Text(title).font(.caption).foregroundStyle(DS.mut) }; Text(done ?? title).font(.headline).lineLimit(1) }
            Spacer()
            if done != nil { Button(L("Изменить"), action: again).font(.footnote.weight(.semibold)).foregroundStyle(DS.mut).frame(minHeight: 40) }
        }
        .padding(.horizontal, done == nil ? 0 : 12).padding(.vertical, done == nil ? 0 : 9).modifier(CardIf(on: done != nil))
    }
    private struct CardIf: ViewModifier { var on: Bool; func body(content: Content) -> some View { if on { content.card() } else { content.padding(.top, 4) } } }

    private func take(_ g: CityGuide) {
        guided = true
        pick(City(name: g.title, country: g.land, region: "", coord: g.coord, tz: g.tz, currency: g.cur, code: g.code))
        withAnimation { loose = false; to = from.flatMap { Calendar.current.date(byAdding: .day, value: g.days.count - 1, to: $0) } }
    }
    private var popular: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Или начни с готового города")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.mut)
            if first {
                ScrollView(.horizontal) { HStack(spacing: 10) { ForEach(CityGuide.all) { g in Button { take(g) } label: { CityCard(guide: g) }.buttonStyle(Press()) } }.padding(.horizontal, 16) }
                    .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) { ForEach(Array(CityGuide.all.enumerated()), id: \.element.id) { i, g in Button { take(g) } label: { CityCard(guide: g, wide: true) }.buttonStyle(Press()).rise(i) } }
            }
        }
    }

    @ViewBuilder private var results: some View {
        VStack(spacing: 0) {
            ForEach(Array(cities.prefix(6).enumerated()), id: \.element.id) { i, c in
                if i > 0 { Divider().padding(.leading, 60) }
                Button { pick(c) } label: {
                    HStack(spacing: 12) {
                        PlacePicture(place: Place(name: c.name, kind: .sight, coord: c.coord)).frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.name).font(.headline).foregroundStyle(DS.ink)
                            Text((c.code.map { Atlas.flag($0) + " " } ?? "") + (c.region.isEmpty || c.region == c.name ? c.country : "\(c.region), \(c.country)")).font(.footnote).foregroundStyle(DS.mut).lineLimit(1)
                        }
                        Spacer(); Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(DS.mut)
                    }
                    .padding(.vertical, 8).contentShape(.rect)
                }
                .buttonStyle(Press())
            }
        }
        .padding(.horizontal, 12).modifier(CardIf(on: !cities.isEmpty))
        if failed { Text(L("Поиск не ответил. Проверь интернет и попробуй ещё раз.")).foregroundStyle(DS.mut) } else if searched, cities.isEmpty {
            Text(L("Такого города не нашлось. Проверь название.")).foregroundStyle(DS.mut)
        }
    }

    private func guide(_ c: City) -> CityGuide? { CityGuide.all.first { Planner.distance($0.coord, c.coord) < 30 } }

    /// Что положить в поездку сразу: готовый маршрут и свои места рядом.
    @ViewBuilder private func extras(_ c: City) -> some View {
        let g = guide(c), lists = store.world.shelf.lists.map { ($0, near($0, c)) }.filter { !$0.1.isEmpty }
        if g != nil || !lists.isEmpty {
            block(2, "sparkles", 0x6A45C8, L("С чего начать"), done: nil) {}
            VStack(spacing: 0) {
                if let g {
                    let places = g.days.flatMap { $0 }.map(g.place)
                    Button { withAnimation(DS.quick) { guided.toggle() } } label: {
                        VStack(alignment: .leading, spacing: 9) {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) { Text(L("Готовый маршрут")).font(.headline); Text("\(Fmt.plural(g.days.count, L("день"), L("дня"), L("дней"))), \(Fmt.plural(places.count, L("место"), L("места"), L("мест")))").font(.footnote).foregroundStyle(DS.mut) }
                                Spacer(); tick(guided)
                            }
                            HStack(spacing: 6) { ForEach(0..<min(5, places.count), id: \.self) { i in PlacePicture(place: places[i]).frame(maxWidth: .infinity).frame(height: 54).clipShape(.rect(cornerRadius: 12, style: .continuous)) } }
                        }
                        .foregroundStyle(DS.ink).padding(.vertical, 12).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(guided ? .isSelected : [])
                }
                ForEach(lists, id: \.0.id) { l, p in
                    if g != nil || l.id != lists[0].0.id { Divider() }
                    Button { withAnimation(DS.quick) { list = list == l.id ? nil : l.id } } label: {
                        HStack(spacing: 11) { PlacePicture(place: p[0]).frame(width: 40, height: 40).clipShape(.rect(cornerRadius: 12)); VStack(alignment: .leading, spacing: 1) { Text(l.title).font(.subheadline.weight(.semibold)); Text(L("Из коллекции: \(p.count)")).font(.footnote).foregroundStyle(DS.mut) }; Spacer(); tick(list == l.id) }.foregroundStyle(DS.ink).padding(.vertical, 9).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(list == l.id ? .isSelected : [])
                }
            }
            .padding(.horizontal, 14).card()
        }
    }
    private func tick(_ on: Bool) -> some View { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(on ? DS.solid : DS.mut.opacity(0.6)).contentTransition(.symbolEffect(.replace)) }

    /// Места списка возле города: остальные этой поездке не нужны.
    private func near(_ l: SpotList, _ c: City) -> [Place] { store.world.shelf.spots(in: l.id).map(\.place).filter { Planner.distance($0.coord, c.coord) < 150 } }

    private func pick(_ c: City) {
        typing = false
        withAnimation(DS.move) { city = c; text = c.name; if first { ui.detent = .mid } }
        ui.show(c.coord, meters: 20000)
    }

    private func search() async {
        let q = text.trimmingCharacters(in: .whitespaces)
        failed = false; searched = false
        guard city == nil, q.count > 1 else { if q.isEmpty { cities = [] }; return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        do {
            let r = try await PlaceSearch.cities(q)
            guard !Task.isCancelled else { return }
            cities = r; searched = true
        } catch {
            guard !Task.isCancelled else { return }
            cities = []
            if (error as? MKError)?.code == .placemarkNotFound { searched = true } else { failed = true }
        }
    }

    private func create(_ c: City) {
        Task { @MainActor in
            var tz = c.tz
            if tz.isEmpty { tz = (try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: c.coord.lat, longitude: c.coord.lon)))?.first?.timeZone?.identifier ?? TimeZone.current.identifier }
            let a = DayText.text(from ?? Date(), tz: .current), b = DayText.text(to ?? from ?? Date(), tz: .current)
            let n = max(1, min(60, DayText.days(from: a, to: b) + 1))
            withAnimation(DS.move) {
                var t = Trip(title: c.name, country: c.country, center: c.coord, timeZoneID: tz, start: loose ? Trip.someday : a, days: Array(repeating: TripDay(), count: loose ? count : n))
                t.currency = c.currency
                t.code = c.code ?? Atlas.country(at: c.coord)
                if let l = store.world.shelf.lists.first(where: { $0.id == list }) { t.places = near(l, c).map { p in var x = p; x.id = UUID(); return x } }
                if guided, let g = guide(c) {
                    let r = g.trip(start: t.start)
                    t.places += r.places
                    // Дней может быть меньше, чем в маршруте: лишние места останутся без дня.
                    for i in t.days.indices where r.days.indices.contains(i) { t.days[i] = r.days[i] }
                }
                store.add(t)
                ui.segment = .plan; ui.tab = .plan; ui.detent = .mid; ui.page = nil
            }
        }
    }
}
