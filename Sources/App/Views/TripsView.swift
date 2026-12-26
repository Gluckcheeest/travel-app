import MapKit
import SwiftUI

struct TripsView: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var first = Date()
    @State private var last = Date()
    @State private var asking = false
    @State private var loose = false
    @State private var count = 1

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text(L("Поездки")).title(); Spacer()
                    Button { ui.page = .settings } label: { Image(systemName: "gearshape.fill").font(.body).foregroundStyle(DS.ink).frame(width: 36, height: 36).background(DS.fill, in: .circle) }.buttonStyle(Press()).accessibilityLabel(L("Настройки"))
                }
                ForEach(store.trips) { t in
                    let on = t.id == store.trip?.id
                    Button { store.select(t.id); load() } label: {
                        HStack(spacing: 12) {
                            if let c = t.cover { StoredImage(file: c).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 12)) } else {
                                Image(systemName: "suitcase.rolling.fill").font(.body).foregroundStyle(on ? .white : DS.blue)
                                    .frame(width: 42, height: 42).background(on ? DS.blue : Color.soft(0x1669C0), in: .rect(cornerRadius: 12))
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.title).font(.subheadline.bold())
                                Text("\(RuDate.range(t)), \(Fmt.plural(t.places.count, L("место"), L("места"), L("мест")))").font(.footnote).foregroundStyle(DS.mut).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            Spacer()
                            if t.isSample { Tag(text: L("Пример")) }
                            if on { Image(systemName: "checkmark").font(.subheadline.bold()).foregroundStyle(DS.blue) }
                        }
                        .foregroundStyle(DS.ink).padding(12).card().contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                }
                Button { ui.page = .newTrip } label: { Label(L("Новая поездка"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true))
                Button { ui.page = .guides } label: { Label(L("Готовый маршрут по городу"), systemImage: "signpost.right.fill") }.buttonStyle(Pill(wide: true))
                if let t = store.trip {
                    Text(L("Настройки: \(t.title)")).font(.subheadline.bold()).padding(.top, 10)
                    VStack(spacing: 0) {
                        TextField(L("Название"), text: $title).frame(minHeight: 44).submitLabel(.done).onSubmit { store.rename(title) }
                        Divider()
                        Toggle(L("Даты пока не выбраны"), isOn: $loose.animation(DS.quick)).tint(Color(hex: 0x16A35F)).frame(minHeight: 44)
                        Divider()
                        if loose { Stepper(value: $count, in: 1...60) { Text(Fmt.plural(count, L("день"), L("дня"), L("дней"))) }.frame(minHeight: 44) } else {
                        DatePicker(L("Первый день"), selection: $first, displayedComponents: .date).frame(minHeight: 44)
                        Divider()
                        DatePicker(L("Последний день"), selection: $last, in: first...first.addingTimeInterval(59 * 86400), displayedComponents: .date).frame(minHeight: 44)
                        }
                    }
                    .padding(.horizontal, 16).card().environment(\.timeZone, t.timeZone)
                    CoverRow(file: t.cover) { f in store.change(nil) { $0.cover = f } }
                    if settingsChanged(t) {
                        Button(L("Сохранить")) { apply(t); dismiss() }.buttonStyle(Pill(look: .dark, wide: true))
                    }
                    Button(role: .destructive) { asking = true } label: {
                        Text(L("Удалить поездку")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .confirmationDialog(L("Удалить «\(t.title)»?"), isPresented: $asking, titleVisibility: .visible) {
                        Button(L("Удалить поездку"), role: .destructive) { store.deleteTrip(t.id); dismiss() }
                    } message: { Text(L("План, места, траты и дневник этой поездки исчезнут с телефона. Документы останутся.")) }
                }
            }
            .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { load() }
        .onChange(of: first) { if last < first { last = first } }
    }

    private func load() {
        guard let t = store.trip else { return }
        title = t.title; loose = t.undated; count = t.days.count
        first = t.undated ? DayText.date(DayText.text(store.now, tz: t.timeZone), tz: t.timeZone) : t.date(ofDay: 0)
        last = DayText.date(DayText.text(first, tz: t.timeZone), tz: t.timeZone, plus: t.days.count - 1)
    }
    private func dates(_ t: Trip) -> (String, Int) {
        if loose { return (Trip.someday, count) }
        let a = DayText.text(first, tz: t.timeZone), b = DayText.text(last, tz: t.timeZone)
        return (a, max(1, min(60, DayText.days(from: a, to: b) + 1)))
    }
    private func settingsChanged(_ t: Trip) -> Bool {
        let d = dates(t); return title != t.title || d.0 != t.start || d.1 != t.days.count
    }
    private func apply(_ t: Trip) { let d = dates(t); store.rename(title); store.resize(start: d.0, count: d.1) }
}

struct NewTripPage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) { Text(L("Куда едем?")).title(); NewTripForm(first: false) }
                .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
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
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(3 * 86400)
    @State private var loose = false
    @State private var count = 7
    @State private var list: UUID?
    @State private var failed = false
    @State private var searched = false
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(DS.mut)
                TextField(L("Город"), text: $text).focused($typing).autocorrectionDisabled().submitLabel(.done)
                if !text.isEmpty {
                    Button { text = ""; city = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(DS.mut).frame(width: 44, height: 44) }.accessibilityLabel(L("Очистить"))
                }
            }
            .padding(.leading, 16).padding(.trailing, 4).frame(minHeight: 34).background(DS.fill, in: .rect(cornerRadius: 13))
            if let city {
                HStack(spacing: 8) { Chip(title: L("Знаю даты"), icon: "calendar", on: !loose) { withAnimation(DS.quick) { loose = false } }; Chip(title: L("Только дни"), icon: "number", on: loose) { withAnimation(DS.quick) { loose = true } } }
                if loose { Stepper(value: $count, in: 1...60) { Text(Fmt.plural(count, L("день"), L("дня"), L("дней"))).font(.subheadline.bold()).contentTransition(.numericText()) }.padding(.horizontal, 16).frame(minHeight: 44).card() } else { VStack(spacing: 0) {
                    DatePicker(L("Приезд"), selection: $start, displayedComponents: .date).frame(minHeight: 44)
                    Divider()
                    DatePicker(L("Отъезд"), selection: $end, in: start...start.addingTimeInterval(59 * 86400), displayedComponents: .date).frame(minHeight: 44)
                }
                .padding(.horizontal, 16).card() }
                let lists = store.world.shelf.lists.map { ($0, near($0, city)) }.filter { !$0.1.isEmpty }
                if !lists.isEmpty {
                    Menu {
                        Picker(L("Места из коллекции"), selection: $list) { Text(L("Не добавлять")).tag(UUID?.none); ForEach(lists, id: \.0.id) { l, p in Text("\(l.title), \(p.count)").tag(UUID?.some(l.id)) } }
                    } label: {
                        HStack { Label(L("Места из коллекции"), systemImage: "books.vertical.fill"); Spacer(); Text(lists.first { $0.0.id == list }?.0.title ?? L("Не добавлять")).foregroundStyle(DS.blue).lineLimit(1) }.foregroundStyle(DS.ink).padding(.horizontal, 16).frame(minHeight: 34).background(DS.fill, in: .rect(cornerRadius: 13))
                    }
                }
                Button(L("Создать поездку")) { create(city) }.buttonStyle(Pill(look: .dark, wide: true))
            } else {
                ForEach(cities.prefix(6)) { c in
                    Button { pick(c) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "mappin").font(.body).foregroundStyle(DS.blue).frame(width: 36, height: 36).background(Color.soft(0x1669C0), in: .rect(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).font(.subheadline.bold()).foregroundStyle(DS.ink)
                                Text(c.region.isEmpty || c.region == c.name ? c.country : "\(c.region), \(c.country)").font(.footnote).foregroundStyle(DS.mut)
                            }
                            Spacer()
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(Press())
                }
                if failed { Text(L("Поиск не ответил. Проверь интернет и попробуй ещё раз.")).foregroundStyle(DS.mut) } else if searched, cities.isEmpty {
                    Text(L("Такого города не нашлось. Проверь название.")).foregroundStyle(DS.mut)
                }
                if first, text.isEmpty {
                    Button { withAnimation(DS.move) { store.addSample() } } label: { Label(L("Посмотреть на примере"), systemImage: "sparkles") }.buttonStyle(Pill(wide: true))
                }
            }
        }
        .onAppear { if !first, !ui.searchText.isEmpty { text = ui.searchText; ui.searchText = "" } }
        .onChange(of: typing) { if typing, first { withAnimation(DS.move) { ui.detent = .full } } }
        .onChange(of: text) { if let c = city, text != c.name { city = nil } }
        .onChange(of: start) { if end < start { end = start } else if end > start.addingTimeInterval(59 * 86400) { end = start.addingTimeInterval(59 * 86400) } }
        .task(id: text) { await search() }
    }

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
            let a = DayText.text(start, tz: .current), b = DayText.text(end, tz: .current)
            let n = max(1, min(60, DayText.days(from: a, to: b) + 1))
            withAnimation(DS.move) {
                var t = Trip(title: c.name, country: c.country, center: c.coord, timeZoneID: tz, start: loose ? Trip.someday : a, days: Array(repeating: TripDay(), count: loose ? count : n))
                t.currency = c.currency
                t.code = c.code ?? Atlas.country(at: c.coord)
                if let l = store.world.shelf.lists.first(where: { $0.id == list }) { t.places = near(l, c).map { p in var x = p; x.id = UUID(); return x } }
                store.add(t)
                ui.segment = .plan; ui.tab = .plan; ui.detent = .mid; ui.page = nil
            }
        }
    }
}
