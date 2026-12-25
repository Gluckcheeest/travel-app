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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(L("Поездки")).title(); Spacer()
                    Button { ui.page = .settings } label: { Image(systemName: "gearshape.fill").font(.title3).foregroundStyle(DS.ink).frame(width: 46, height: 46).background(DS.fill, in: .circle) }.buttonStyle(Press()).accessibilityLabel(L("Настройки"))
                }
                ForEach(store.trips) { t in
                    let on = t.id == store.trip?.id
                    Button { store.select(t.id); load() } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "suitcase.rolling.fill").font(.title3).foregroundStyle(on ? .white : DS.blue)
                                .frame(width: 50, height: 50).background(on ? DS.blue : Color(hex: 0xDCEDFF), in: .rect(cornerRadius: 17))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.title).font(.headline)
                                Text("\(RuDate.range(t)), \(Fmt.plural(t.places.count, L("место"), L("места"), L("мест")))").font(.subheadline).foregroundStyle(DS.mut).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            Spacer()
                            if t.isSample { Tag(text: L("Пример")) }
                            if on { Image(systemName: "checkmark").font(.body.bold()).foregroundStyle(DS.blue) }
                        }
                        .foregroundStyle(DS.ink).padding(12).card().contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                }
                Button { ui.page = .newTrip } label: { Label(L("Новая поездка"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true))
                Button { ui.page = .guides } label: { Label(L("Готовый маршрут по городу"), systemImage: "signpost.right.fill") }.buttonStyle(Pill(wide: true))
                if let t = store.trip {
                    Text(L("Настройки: \(t.title)")).font(.headline).padding(.top, 10)
                    VStack(spacing: 0) {
                        TextField(L("Название"), text: $title).frame(minHeight: 52).submitLabel(.done).onSubmit { store.rename(title) }
                        Divider()
                        DatePicker(L("Первый день"), selection: $first, displayedComponents: .date).frame(minHeight: 52)
                        Divider()
                        DatePicker(L("Последний день"), selection: $last, in: first...first.addingTimeInterval(59 * 86400), displayedComponents: .date).frame(minHeight: 52)
                    }
                    .padding(.horizontal, 16).card().environment(\.timeZone, t.timeZone)
                    if settingsChanged(t) {
                        Button(L("Сохранить")) { apply(t); dismiss() }.buttonStyle(Pill(look: .dark, wide: true))
                    }
                    Button(role: .destructive) { asking = true } label: {
                        Text(L("Удалить поездку")).font(.callout.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .confirmationDialog(L("Удалить «\(t.title)»?"), isPresented: $asking, titleVisibility: .visible) {
                        Button(L("Удалить поездку"), role: .destructive) { store.deleteTrip(t.id); dismiss() }
                    } message: { Text(L("План, места, траты и дневник этой поездки исчезнут с телефона. Документы останутся.")) }
                }
            }
            .padding(.horizontal, 18).padding(.top, 30).padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { load() }
        .onChange(of: first) { if last < first { last = first } }
    }

    private func load() {
        guard let t = store.trip else { return }
        title = t.title; first = t.date(ofDay: 0); last = t.date(ofDay: t.days.count - 1)
    }
    private func dates(_ t: Trip) -> (String, Int) {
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
            VStack(alignment: .leading, spacing: 14) { Text(L("Куда едем?")).title(); NewTripForm(first: false) }
                .padding(.horizontal, 18).padding(.top, 30).padding(.bottom, 30)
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
            .padding(.leading, 16).padding(.trailing, 4).frame(minHeight: 54).background(DS.fill, in: .rect(cornerRadius: 18))
            if let city {
                VStack(spacing: 0) {
                    DatePicker(L("Приезд"), selection: $start, displayedComponents: .date).frame(minHeight: 54)
                    Divider()
                    DatePicker(L("Отъезд"), selection: $end, in: start...start.addingTimeInterval(59 * 86400), displayedComponents: .date).frame(minHeight: 54)
                }
                .padding(.horizontal, 16).card()
                Button(L("Создать поездку")) { create(city) }.buttonStyle(Pill(look: .dark, wide: true))
            } else {
                ForEach(cities.prefix(6)) { c in
                    Button { pick(c) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "mappin").font(.title3).foregroundStyle(DS.blue).frame(width: 46, height: 46).background(Color(hex: 0xDCEDFF), in: .rect(cornerRadius: 16))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).font(.headline).foregroundStyle(DS.ink)
                                Text(c.region.isEmpty || c.region == c.name ? c.country : "\(c.region), \(c.country)").font(.subheadline).foregroundStyle(DS.mut)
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
                var t = Trip(title: c.name, country: c.country, center: c.coord, timeZoneID: tz, start: a, days: Array(repeating: TripDay(), count: n))
                t.currency = c.currency
                t.code = c.code ?? Atlas.country(at: c.coord)
                store.add(t)
                ui.segment = .plan; ui.tab = .plan; ui.detent = .mid; ui.page = nil
            }
        }
    }
}
