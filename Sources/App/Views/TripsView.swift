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
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        #if DEBUG
        .task { if UserDefaults.standard.string(forKey: "shot") == "tripedit" { try? await Task.sleep(for: .seconds(1)); editing = true } }
        #endif
        .sheet(isPresented: $editing) { TripEdit().fitted("tripedit").sheetLook(Lesson(id: "tripedit", icon: "slider.horizontal.3", hex: 0x1669C0, line: store.trip?.title)) }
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
        .overlay(alignment: .topTrailing) { menu(t).padding(10) }
        .accessibilityAddTraits(big ? .isSelected : [])
    }
    private func badge(_ t: String, _ i: String) -> some View { Label(t, systemImage: i).font(.caption.weight(.semibold)).labelStyle(.titleAndIcon).foregroundStyle(.white).padding(.horizontal, 10).frame(height: 28).background(.black.opacity(0.35), in: .capsule).background(.ultraThinMaterial, in: .capsule) }
    private func fact(_ v: String, _ t: String) -> some View { VStack(spacing: 0) { Text(v).font(.headline).monospacedDigit(); Text(t).font(.caption).foregroundStyle(DS.mut) }.frame(maxWidth: .infinity) }

    private func menu(_ t: Trip) -> some View {
        Menu {
            Button { store.select(t.id); editing = true } label: { Label(L("Даты, название и обложка"), systemImage: "slider.horizontal.3") }
            Button { store.select(t.id); ui.page = .tool(.share) } label: { Label(L("Поделиться"), systemImage: "square.and.arrow.up") }
            Button { ui.page = .send(.trip(t.id)) } label: { Label(L("Показать кодом"), systemImage: "qrcode") }
            Button { store.again(t); ui.page = .when } label: { Label(L("Повторить поездку"), systemImage: "arrow.triangle.2.circlepath") }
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
struct TripEdit: View {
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
                    NameField(text: $title, code: t.code)
                    WhenPicker(loose: $loose, count: $count, from: $from, to: $to).environment(\.timeZone, .current)
                    CoverRow(file: t.cover) { f in store.change(nil) { $0.cover = f } }
                    Button(L("Сохранить")) { apply(t); dismiss() }.buttonStyle(Pill(look: .dark, wide: true)).disabled(!loose && from == nil)
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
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
                Text(LocalWord.upper(first.formatted(.dateTime.month(.wide).year().locale(Lang.locale)))).font(.headline).contentTransition(.numericText())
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
