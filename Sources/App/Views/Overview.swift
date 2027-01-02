import MapKit
import SwiftUI

/// Вся поездка одним взглядом: жильё, дни с расстоянием и местами.
struct Overview: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    /// Места, которым выбираем день.
    @State private var moving: [UUID]?
    @State private var all = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        let km = trip.days.indices.reduce(0) { $0 + Planner.totalKm(trip.items($1)) }
        let loose = trip.places.filter { trip.dayIndex(of: $0.id) == nil && $0.kind != .stay }
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) { Text(Fmt.plural(trip.days.count, L("день"), L("дня"), L("дней"))).font(.headline); Text(L("\(Fmt.km(km)) пути")).font(.caption).foregroundStyle(DS.mut) }
                Spacer(minLength: 4)
                Button { ui.page = .when } label: { Label(L("Даты"), systemImage: "calendar") }.buttonStyle(Pill())
                Button { ui.page = .tool(.share) } label: { Label(L("Позвать"), systemImage: "person.badge.plus") }.buttonStyle(Pill())
            }
            if case .before = trip.phase(at: store.now) { ReadyCard(trip: trip) }
            CityStrip(trip: trip)
            ForEach(trip.hotels.sorted { $0.from < $1.from }) { h in HotelRow(hotel: h, trip: trip, day: nil) }
            if trip.undated { Button { ui.page = .when } label: { Label(L("Выбрать даты"), systemImage: "calendar") }.buttonStyle(Pill(look: .dark, wide: true)) }
            // Отель уже стоит в плане: не спрашиваем заново, а предлагаем его.
            let known = trip.hotels.isEmpty ? trip.places.first { $0.kind == .stay } : nil
            if let known, !trip.undated {
                HStack(spacing: 12) {
                    Plate(icon: "bed.double.fill", hex: 0x5B35B8, size: 40)
                    VStack(alignment: .leading, spacing: 1) { Text(L("Ночуем здесь: \(known.name)?")).font(.subheadline.weight(.semibold)).lineLimit(2); Text(L("Все ночи поездки, дорога дня начнётся отсюда")).font(.caption).foregroundStyle(DS.mut).lineLimit(2) }
                    Spacer(minLength: 4)
                    Button(L("Да")) { withAnimation(DS.move) { store.saveHotel(Hotel(placeID: known.id, from: nights(known).0, to: nights(known).1), place: known) } }.buttonStyle(Pill(look: .dark)).disabled(trip.days.count < 2)
                }
                .foregroundStyle(DS.ink).padding(12).card(22)
            }
            if !trip.hotels.isEmpty { Button { ui.page = .hotel(nil) } label: { Label(L("Ещё жильё"), systemImage: "plus").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut).frame(minHeight: 30).contentShape(Rectangle().inset(by: -7)) }.buttonStyle(Press()).padding(.leading, 4).padding(.vertical, -4) } else { Button { ui.page = .hotel(nil) } label: {
                HStack(spacing: 12) {
                    Plate(icon: "bed.double.fill", hex: 0x5B35B8, size: trip.hotels.isEmpty && known == nil ? 40 : 30)
                    VStack(alignment: .leading, spacing: 1) { Text(known != nil ? L("Другое жильё") : trip.hotels.isEmpty ? L("Где ночуем?") : L("Ещё жильё")).font(.subheadline.weight(.semibold)); if trip.hotels.isEmpty, known == nil { Text(L("Дорога каждого дня начнётся отсюда")).font(.caption).foregroundStyle(DS.mut) } }
                    Spacer(); Image(systemName: "plus").font(.subheadline.bold())
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 13).padding(.vertical, 10).overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(DS.grab, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])) }.contentShape(.rect)
            }
            .buttonStyle(Press()) }
            ForEach(trip.days.indices, id: \.self) { d in
                if trip.many, let i = trip.cityIndex(d), trip.span(i).lowerBound == d { CityHead(trip: trip, index: i) }
                day(d)
            }
            if trip.days.contains(where: { $0.stops.count > 1 }) { Button { ui.page = .why } label: { Label(L("Почему план такой"), systemImage: "questionmark.bubble") }.buttonStyle(Pill(wide: true)) }
            Button { withAnimation(DS.move) { store.addDay() } } label: { Label(L("Добавить день"), systemImage: "plus") }.buttonStyle(Pill(wide: true)).disabled(trip.days.count >= 60)
            MemoList(trip: trip, memos: trip.memos.sorted { ($0.day ?? -1) < ($1.day ?? -1) }, owners: true)
            if !loose.isEmpty { unplanned(loose) }
            if !trip.links.isEmpty { links }
        }
        .sheet(isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } })) { DayPick(trip: trip, ids: moving ?? []) { moving = nil } }
    }

    /// Ночи города, в котором стоит это жильё. Город один: вся поездка.
    private func nights(_ p: Place) -> (String, String) {
        let end = trip.days.count - 1
        guard trip.many, let i = trip.cities.indices.min(by: { Planner.distance(trip.cities[$0].coord, p.coord) < Planner.distance(trip.cities[$1].coord, p.coord) }) else { return (trip.start, trip.dateText(ofDay: end)) }
        let s = trip.span(i); return (trip.dateText(ofDay: s.lowerBound), trip.dateText(ofDay: min(end, s.upperBound)))
    }

    /// Места без дня: каждое в свой день или все сразу туда, где они ближе.
    private func unplanned(_ l: [Place]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { VStack(alignment: .leading, spacing: 1) { Text(L("Ждут своего дня")).font(.headline); Text(Fmt.plural(l.count, L("место"), L("места"), L("мест"))).font(.caption).foregroundStyle(DS.mut).contentTransition(.numericText(value: Double(l.count))) }; Spacer() }
            VStack(spacing: 0) {
                ForEach(all ? l : Array(l.prefix(4))) { p in
                    HStack(spacing: 0) {
                        Button { ui.page = .place(p.id, day: nil, stop: nil) } label: { PlaceLine(place: p, sub: near(p)) { EmptyView() } }.buttonStyle(Press())
                        Button { moving = [p.id] } label: { Image(systemName: "plus").font(.footnote.bold()).frame(width: 34, height: 34).track(.circle).contentShape(Rectangle().inset(by: -5)) }.buttonStyle(Press()).accessibilityLabel(L("Выбрать день для «\(p.name)»"))
                    }
                    .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .trailing).combined(with: .opacity)))
                }
                if l.count > 4 { Button { withAnimation(DS.move) { all.toggle() } } label: { Text(all ? L("Свернуть") : L("Показать все: \(l.count)")).font(.footnote.weight(.semibold)).foregroundStyle(DS.mut).frame(maxWidth: .infinity, minHeight: 40).contentShape(.rect) }.buttonStyle(Press()) }
            }
            HStack(spacing: 8) {
                Button { withAnimation(DS.move) { _ = store.assign(l.map(\.id)) } } label: { Label(L("Разложить всё"), systemImage: "wand.and.stars") }.buttonStyle(Pill(look: .dark, wide: true))
                Button { moving = l.map(\.id) } label: { Text(L("Всё в один день")) }.buttonStyle(Pill(wide: true))
            }
        }
        .foregroundStyle(DS.ink).padding(14).card(24)
    }
    private func near(_ p: Place) -> String { TripBuilder.best(p, in: trip).map { L("\(p.kind.title), ближе к дню \($0 + 1)") } ?? p.kind.title }

    /// Откуда взялись места поездки.
    private var links: some View {
        VStack(alignment: .leading, spacing: 10) {
            Head(L("Откуда идеи"))
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(trip.links) { o in
                        let p = store.world.shelf.spots(from: o.id).map(\.place)
                        Button { if store.world.shelf.origins.contains(where: { $0.id == o.id }) { ui.page = .source(o.id) } else if let u = o.link.flatMap(URL.init) { openURL(u) } } label: { OriginCard(origin: o, places: p) }.buttonStyle(Press())
                            .contextMenu { Button(role: .destructive) { store.change(L("Источник убран")) { $0.links.removeAll { $0.id == o.id } } } label: { Label(L("Убрать"), systemImage: "trash") } }
                    }
                    Button { ui.page = .tool(.importer) } label: { VStack(spacing: 7) { Image(systemName: "plus").font(.headline); Text(L("Добавить")).font(.footnote.weight(.semibold)) }.foregroundStyle(DS.mut).frame(width: 104, height: 104).overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(DS.grab, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])) }.contentShape(.rect) }.buttonStyle(Press())
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
    }

    private func day(_ d: Int) -> some View {
        let items = trip.items(d)
        return Button { withAnimation(DS.quick) { ui.day = d; ui.whole = false } } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("День \(d + 1)")).font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 5).background(DS.day(d), in: .capsule)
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
                    Text(items.map(\.place.name).joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut).lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            .foregroundStyle(DS.ink).padding(12).card(22).contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

/// Выбор дня: видно, сколько в нём уже мест и далеко ли до них.
struct DayPick: View {
    var trip: Trip
    var ids: [UUID]
    var done: () -> Void
    @Environment(Store.self) private var store
    var body: some View {
        let l = ids.compactMap(trip.place), c = TripBuilder.center(l), best = l.count == 1 ? TripBuilder.best(l[0], in: trip) : nil
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(l.count == 1 ? l[0].name : L("В какой день?")).title(l.count == 1 ? L("В какой день?") : Fmt.plural(l.count, L("место"), L("места"), L("мест"))).lineLimit(2)
                VStack(spacing: 0) {
                    ForEach(trip.days.indices, id: \.self) { d in
                        let items = trip.items(d), km = items.map { Planner.distance($0.place.coord, c) }.min()
                        if d > 0 { Divider().padding(.leading, 56) }
                        Button { withAnimation(DS.move) { _ = store.assign(ids, day: d) }; done() } label: {
                            HStack(spacing: 12) {
                                Text("\(d + 1)").font(.headline).foregroundStyle(.white).frame(width: 42, height: 42).background(DS.day(d), in: .rect(cornerRadius: 13, style: .continuous))
                                VStack(alignment: .leading, spacing: 1) {
                                    HStack(spacing: 6) { Text(trip.undated ? L("День \(d + 1)") : RuDate.short(trip.date(ofDay: d), trip.timeZone)).font(.subheadline.weight(.semibold)); if best == d { Tag(text: L("ближе всего"), bg: DS.solid, fg: DS.onSolid) } }
                                    Text(items.isEmpty ? L("Пусто") : Fmt.plural(items.count, L("место"), L("места"), L("мест")) + (km.map { L(", \(Fmt.km($0)) рядом") } ?? "")).font(.caption).foregroundStyle(DS.mut)
                                }
                                Spacer(minLength: 4)
                                HStack(spacing: -10) { ForEach(items.prefix(3)) { PlacePicture(place: $0.place).frame(width: 30, height: 30).clipShape(.circle).overlay { Circle().strokeBorder(DS.card, lineWidth: 2) } } }
                            }
                            .foregroundStyle(DS.ink).padding(.vertical, 9).contentShape(.rect)
                        }
                        .buttonStyle(Press())
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 4).card(24)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .presentationDetents([.medium, .large]).sheetLook(Lesson(id: "daypick", icon: "calendar", hex: 0x1669C0))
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
                    Tag(text: Fmt.plural(hotel.nights, L("ночь"), L("ночи"), L("ночей")), icon: "moon.fill", hue: PlaceKind.stay.tint)
                }
                .padding(11).card(22).contentShape(.rect)
            }
            .buttonStyle(Press())
        }
    }

    private func line(_ p: Place) -> String {
        guard let day else { return span(hotel.from, hotel.to) }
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
    @Leaving private var dismiss
    @State private var place: Place?
    @State private var h = Hotel(placeID: UUID(), from: "", to: "")
    @State private var text = ""
    @State private var found: [Place] = []
    @State private var busy = false
    @State private var asked = false
    @State private var near: [Place] = []
    /// Поиск рядом уже ответил.
    @State private var looked = false

    var body: some View {
        ScrollView {
            if let t = store.trip {
                VStack(alignment: .leading, spacing: 11) {
                    Text(id == nil ? L("Где ночуем?") : L("Жильё")).title()
                    if back { DraftNote { Drafts.drop(key); withAnimation(DS.move) { back = false; fresh(); was = Left(h: h, place: place) } } }
                    ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(Hotel.Kind.allCases) { k in Chip(title: k.title, icon: k.icon, on: h.kind == k) { h.kind = k } } }.padding(.horizontal, 16) }.scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
                    if let p = place { chosen(p, t) } else { search(t) }
                }
                .padding(.horizontal, 16).page()
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear(perform: load)
        .keeping(key, left)
        .task { if let t = store.trip { await around(t) } }
    }

    private struct Left: Codable, Equatable { var h: Hotel; var place: Place? }
    @State private var was: Left?
    @State private var back = false
    private var key: String { "hotel-\(id?.uuidString ?? "new-\(store.trip?.id.uuidString ?? "")")" }
    /// Что ещё не сохранено: место выбрано или поправлено, даты, заметка.
    private var left: Left? { let x = Left(h: h, place: place); return was == nil || x == was ? nil : x }
    private func load() {
        guard h.from.isEmpty, store.trip != nil else { return }
        fresh(); was = Left(h: h, place: place)
        if let x = Drafts.take(key, as: Left.self) { h = x.h; place = x.place; back = PageFit.shared.returning == nil }
    }
    private func fresh() {
        guard let t = store.trip else { return }
        if let x = t.hotels.first(where: { $0.id == id }) { h = x; place = t.place(x.placeID); return }
        h = Hotel(placeID: UUID(), from: "", to: ""); place = nil
        // Продолжаем с того дня, где кончилось прошлое жильё.
        let end = t.dateText(ofDay: t.days.count - 1)
        h.from = min(t.hotels.map(\.to).max() ?? t.start, end)
        h.to = end
        // Городов несколько: жильё до конца этого города.
        if t.many, let d = t.dayIndex(ofDate: h.from), let i = t.cityIndex(d) { h.to = t.dateText(ofDay: min(t.days.count - 1, t.span(i).upperBound)) }
    }

    @ViewBuilder private func search(_ t: Trip) -> some View {
        TextField(h.kind == .hotel ? L("Название отеля или адрес") : L("Адрес"), text: $text).autocorrectionDisabled().submitLabel(.search).field("magnifyingglass")
            .task(id: text) { await find(t) }
        if busy { ProgressView().frame(maxWidth: .infinity) }
        let own = t.places.filter { $0.kind == .stay }
        if text.isEmpty {
            if own.isEmpty, near.isEmpty, looked { Blank(icons: [("magnifyingglass", 0x1669C0), ("bed.double.fill", 0x5B35B8), ("sunrise.fill", 0xE8501F)], hex: 0x5B35B8, title: L("Где твоя база?"), text: L("Найди отель или впиши адрес квартиры. В плане появятся заезд, выезд и дорога от двери."), art: 104) }
            if !own.isEmpty {
                Head(L("Из мест поездки")); list(own, t)
            }
            if !near.isEmpty { Head(L("Отели ближе к местам плана")); list(near, t).transition(.opacity) } else if !looked {
                // Место под отели занято сразу: лист не прыгает, когда они приходят.
                Head(L("Отели ближе к местам плана"))
                VStack(spacing: 0) { ForEach(0..<4, id: \.self) { _ in HStack(spacing: 12) { RoundedRectangle(cornerRadius: 15, style: .continuous).fill(DS.fill).frame(width: 50, height: 50); VStack(alignment: .leading, spacing: 7) { Capsule().fill(DS.fill).frame(width: 150, height: 10); Capsule().fill(DS.fill).frame(width: 96, height: 8) }; Spacer() }.padding(.vertical, 6) } }
                    .padding(.horizontal, 12).padding(.vertical, 4).card().phaseAnimator([1, 0.55]) { v, o in v.opacity(o) } animation: { _ in .easeInOut(duration: 0.8) }.accessibilityHidden(true)
            }
        } else { if !found.isEmpty { list(found, t) } }
        if asked, found.isEmpty, !busy, !text.isEmpty { Text(L("Ничего не нашлось. Попробуй точный адрес.")).foregroundStyle(DS.mut) }
    }
    private func list(_ l: [Place], _ t: Trip) -> some View {
        let c = t.many ? t.center(base(t)) : TripBuilder.center(t.places.filter { $0.kind != .stay && $0.kind != .move })
        return VStack(spacing: 0) {
            ForEach(Array(l.enumerated()), id: \.element.id) { i, p in
                if i > 0 { Divider().padding(.leading, 62) }
                Button { var x = p; x.kind = .stay; withAnimation(DS.move) { place = x } } label: {
                    PlaceLine(place: p, sub: [t.places.count > 1 ? L("\(Fmt.km(Planner.distance(c, p.coord))) до центра плана") : nil, p.address.isEmpty ? nil : p.address].compactMap { $0 }.joined(separator: ", ")) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }
                }
                .buttonStyle(Press())
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 4).card()
    }
    /// Ближайшие к середине маршрута отели: чтобы экран сразу предлагал, а не ждал ввода.
    private func around(_ t: Trip) async {
        guard near.isEmpty, id == nil else { return }
        let pool = t.places.filter { $0.kind != .stay && $0.kind != .move }, c = t.many ? t.center(base(t)) : pool.isEmpty ? t.center : TripBuilder.center(pool)
        let r = ((try? await PlaceSearch.places("отель", near: c)) ?? []).sorted { Planner.distance($0.coord, c) < Planner.distance($1.coord, c) }
        withAnimation(DS.move) { near = Array(r.prefix(4)); looked = true }
    }

    /// День заезда: по нему понятно, в каком городе искать.
    private func base(_ t: Trip) -> Int { t.dayIndex(ofDate: h.from) ?? 0 }

    private func find(_ t: Trip) async {
        let q = text.trimmingCharacters(in: .whitespaces)
        asked = false
        guard q.count > 1 else { found = []; return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        busy = true
        let r = (try? await PlaceSearch.broad(q, near: t.center(base(t)), code: t.code)) ?? []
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
        Button(L("Сохранить")) { h.placeID = p.id; store.saveHotel(h, place: p); Drafts.finish(key); dismiss() }.buttonStyle(Pill(look: .dark, wide: true)).disabled(n == 0)
        if id != nil {
            HStack(spacing: 8) {
                Button { Directions.open(p, walk: false) } label: { Label(L("Маршрут"), systemImage: "location.north.fill") }.buttonStyle(Pill(wide: true))
                OtherMaps(place: p)
                Button { ui.page = .place(p.id, day: nil, stop: nil) } label: { Label(L("О месте"), systemImage: "info.circle") }.buttonStyle(Pill(wide: true))
            }
            Button(role: .destructive) { if let id { store.deleteHotel(id) }; Drafts.finish(key); dismiss() } label: { Text(L("Убрать жильё")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44) }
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
