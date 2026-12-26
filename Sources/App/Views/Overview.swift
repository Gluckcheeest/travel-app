import MapKit
import SwiftUI

/// Вся поездка одним взглядом: жильё, дни с расстоянием и местами.
struct Overview: View {
    var trip: Trip
    @Environment(UIState.self) private var ui

    var body: some View {
        let km = trip.days.indices.reduce(0) { $0 + Planner.totalKm(trip.items($1)) }
        let loose = trip.places.filter { trip.dayIndex(of: $0.id) == nil && $0.kind != .stay }
        VStack(alignment: .leading, spacing: 12) {
            Text(L("\(Fmt.plural(trip.days.count, L("день"), L("дня"), L("дней"))), \(Fmt.km(km)) пути")).font(.headline)
            ForEach(trip.hotels.sorted { $0.from < $1.from }) { h in HotelRow(hotel: h, trip: trip, day: nil) }
            if trip.undated { Button { ui.page = .trips } label: { Label(L("Выбрать даты"), systemImage: "calendar") }.buttonStyle(Pill(look: .dark, wide: true)) }
            Button { ui.page = .hotel(nil) } label: {
                HStack(spacing: 12) {
                    Plate(icon: "bed.double.fill", hex: 0x5B35B8, size: trip.hotels.isEmpty ? 40 : 30)
                    VStack(alignment: .leading, spacing: 1) { Text(trip.hotels.isEmpty ? L("Где ночуем?") : L("Ещё жильё")).font(.subheadline.weight(.semibold)); if trip.hotels.isEmpty { Text(L("Дорога каждого дня начнётся отсюда")).font(.caption).foregroundStyle(DS.mut) } }
                    Spacer(); Image(systemName: "plus").font(.subheadline.bold())
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 13).padding(.vertical, 10).overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(DS.grab, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])) }.contentShape(.rect)
            }
            .buttonStyle(Press())
            ForEach(trip.days.indices, id: \.self) { d in day(d) }
            if !loose.isEmpty {
                Button { ui.shown = .trip; ui.tab = .places } label: {
                    HStack { Image(systemName: "tray.fill").foregroundStyle(DS.mut); Text(L("Без дня: \(loose.count)")).font(.subheadline.weight(.semibold)); Spacer(); Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(DS.mut) }
                        .foregroundStyle(DS.ink).padding(.horizontal, 16).frame(minHeight: 46).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous)).contentShape(.rect)
                }
                .buttonStyle(Press())
            }
        }
    }

    private func day(_ d: Int) -> some View {
        let items = trip.items(d)
        return Button { withAnimation(DS.quick) { ui.day = d; ui.whole = false } } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("День \(d + 1)")).font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 5).background(DS.day(d), in: .rect(cornerRadius: 9))
                    if !trip.undated { Text(RuDate.short(trip.date(ofDay: d), trip.timeZone)).font(.subheadline.weight(.semibold)) }
                    Spacer()
                    Text(items.isEmpty ? L("Пусто") : "\(Fmt.km(Planner.totalKm(items))), \(Fmt.plural(items.count, L("место"), L("места"), L("мест")))").font(.caption).foregroundStyle(DS.mut)
                }
                if !items.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(Array(items.prefix(5).enumerated()), id: \.element.id) { i, e in
                            PlacePicture(place: e.place).frame(maxWidth: .infinity).frame(height: 64).clipShape(.rect(cornerRadius: 14, style: .continuous))
                                .overlay { if i == 4, items.count > 5 { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.black.opacity(0.5)); Text("+\(items.count - 4)").font(.headline).foregroundStyle(.white) } }
                        }
                    }
                    Text(items.map(\.place.name).joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut).lineLimit(1)
                }
            }
            .foregroundStyle(DS.ink).padding(12).card(22).contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

struct HotelRow: View {
    var hotel: Hotel
    var trip: Trip
    /// День плана. nil: строка в обзоре.
    var day: Int?
    @Environment(UIState.self) private var ui

    var body: some View {
        if let p = trip.place(hotel.placeID) {
            Button { ui.page = .hotel(hotel.id) } label: {
                HStack(spacing: 12) {
                    Plate(icon: hotel.kind.icon, hex: 0x5B35B8, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).lineLimit(1)
                        Text(line(p)).font(.caption).foregroundStyle(DS.mut).lineLimit(2).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Tag(text: Fmt.plural(hotel.nights, L("ночь"), L("ночи"), L("ночей")), icon: "moon.fill", bg: PlaceKind.stay.soft, fg: PlaceKind.stay.tint)
                }
                .padding(11).card(22).contentShape(.rect)
            }
            .buttonStyle(Press())
        }
    }

    private func line(_ p: Place) -> String {
        guard let day else { return "\(DocDate.text(hotel.from)) – \(DocDate.text(hotel.to))" }
        let d = trip.dateText(ofDay: day)
        if d == hotel.from { return L("Заезд с \(Fmt.time(hotel.checkIn))") }
        if d == hotel.to { return L("Выезд до \(Fmt.time(hotel.checkOut))") }
        if let f = trip.items(day).first(where: { $0.place.id != p.id }) { let l = Planner.leg(p, f.place); return l.minutes == 0 ? L("Первое место рядом") : L("До первого места \(l.text)") }
        return L("Ночуем здесь")
    }
}

/// Жильё: где, какие ночи, во сколько заезд и выезд.
struct HotelPage: View {
    var id: UUID?
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var place: Place?
    @State private var h = Hotel(placeID: UUID(), from: "", to: "")
    @State private var text = ""
    @State private var found: [Place] = []
    @State private var busy = false
    @State private var asked = false

    var body: some View {
        ScrollView {
            if let t = store.trip {
                VStack(alignment: .leading, spacing: 11) {
                    Text(id == nil ? L("Где ночуем?") : L("Жильё")).title()
                    ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(Hotel.Kind.allCases) { k in Chip(title: k.title, icon: k.icon, on: h.kind == k) { h.kind = k } } }.padding(.horizontal, 16) }.scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
                    if let p = place { chosen(p, t) } else { search(t) }
                }
                .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear(perform: load)
    }

    private func load() {
        guard h.from.isEmpty, let t = store.trip else { return }
        if let x = t.hotels.first(where: { $0.id == id }) { h = x; place = t.place(x.placeID); return }
        // Продолжаем с того дня, где кончилось прошлое жильё.
        let end = t.dateText(ofDay: t.days.count - 1)
        h.from = min(t.hotels.map(\.to).max() ?? t.start, end)
        h.to = end
    }

    @ViewBuilder private func search(_ t: Trip) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(DS.mut)
            TextField(h.kind == .hotel ? L("Название отеля или адрес") : L("Адрес"), text: $text).autocorrectionDisabled().submitLabel(.search)
        }
        .padding(.horizontal, 16).frame(minHeight: 46).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous))
        .task(id: text) { await find(t) }
        if busy { ProgressView().frame(maxWidth: .infinity) }
        let own = t.places.filter { $0.kind == .stay }
        if text.isEmpty, own.isEmpty { Blank(icons: [("magnifyingglass", 0x1669C0), ("bed.double.fill", 0x5B35B8), ("sunrise.fill", 0xE8501F)], hex: 0x5B35B8, title: L("Где твоя база?"), text: L("Найди отель или впиши адрес квартиры. В плане появятся заезд, выезд и дорога от двери.")) }
        if text.isEmpty, !own.isEmpty { Text(L("Из мест поездки")).font(.subheadline.bold()) }
        ForEach(text.isEmpty ? own : found) { p in
            Button { var x = p; x.kind = .stay; withAnimation(DS.move) { place = x } } label: {
                HStack(spacing: 12) {
                    PlacePicture(place: p, fetch: false).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 2) { Text(p.name).font(.subheadline.weight(.semibold)); Text(p.address).font(.caption).foregroundStyle(DS.mut).lineLimit(1) }
                    Spacer()
                }
                .foregroundStyle(DS.ink).contentShape(.rect)
            }
            .buttonStyle(Press())
        }
        if asked, found.isEmpty, !busy, !text.isEmpty { Text(L("Ничего не нашлось. Попробуй точный адрес.")).foregroundStyle(DS.mut) }
    }

    private func find(_ t: Trip) async {
        let q = text.trimmingCharacters(in: .whitespaces)
        asked = false
        guard q.count > 1 else { found = []; return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        busy = true
        let r = (try? await PlaceSearch.places(q, near: t.center)) ?? []
        guard !Task.isCancelled else { return }
        found = r; busy = false; asked = true
    }

    @ViewBuilder private func chosen(_ p: Place, _ t: Trip) -> some View {
        let n = h.nights
        PlacePicture(place: p, size: 1000).frame(height: 190)
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom) }
            .overlay(alignment: .topLeading) { Label(n == 0 ? L("Выбери даты") : Fmt.plural(n, L("ночь"), L("ночи"), L("ночей")), systemImage: "moon.fill").font(.footnote.weight(.semibold)).labelStyle(.titleAndIcon).foregroundStyle(.white).contentTransition(.numericText()).padding(.horizontal, 12).frame(height: 32).background(Color(hex: 0x5B35B8), in: .capsule).padding(12).animation(DS.quick, value: n) }
            .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 1) { Text(p.name).font(.title3.bold()); if !p.address.isEmpty { Text(p.address).font(.footnote).lineLimit(1) } }.foregroundStyle(.white).padding(14) }
            .overlay(alignment: .topTrailing) { Button { withAnimation(DS.move) { place = nil } } label: { Text(L("Другое")).font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 13).frame(height: 34) }.buttonStyle(Press()).glass(.capsule).padding(12) }
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
        VStack(spacing: 0) {
            pick(L("Заезд"), $h.from, t) ; Divider()
            pick(L("Выезд"), $h.to, t); Divider()
            HStack { Text(L("Заезд с")); Spacer(); MinutePicker(minute: $h.checkIn) }.frame(minHeight: 44); Divider()
            HStack { Text(L("Выезд до")); Spacer(); MinutePicker(minute: $h.checkOut) }.frame(minHeight: 44)
        }
        .padding(.horizontal, 16).card()
        TextField(L("Заметка: код двери, номер брони"), text: $h.note, axis: .vertical).lineLimit(2...6).field()
        Button(L("Сохранить")) { h.placeID = p.id; store.saveHotel(h, place: p); dismiss() }.buttonStyle(Pill(look: .dark, wide: true)).disabled(n == 0).opacity(n == 0 ? 0.4 : 1)
        if id != nil {
            HStack(spacing: 8) {
                Button { Directions.open(p, walk: false) } label: { Label(L("Маршрут"), systemImage: "location.north.fill") }.buttonStyle(Pill(wide: true))
                OtherMaps(place: p)
                Button { ui.page = .place(p.id, day: nil, stop: nil) } label: { Label(L("О месте"), systemImage: "info.circle") }.buttonStyle(Pill(wide: true))
            }
            Button(role: .destructive) { if let id { store.deleteHotel(id) }; dismiss() } label: { Text(L("Убрать жильё")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44) }
        }
    }

    private func pick(_ title: String, _ d: Binding<String>, _ t: Trip) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: d) {
                ForEach(t.days.indices, id: \.self) { i in Text(RuDate.short(t.date(ofDay: i), t.timeZone)).tag(t.dateText(ofDay: i)) }
            }
            .labelsHidden()
        }
        .frame(minHeight: 44)
    }
}
