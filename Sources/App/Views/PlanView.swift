import SwiftUI

struct PlanView: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(WeatherStore.self) private var weather

    var body: some View {
        let items = trip.items(ui.day)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Button { withAnimation(DS.quick) { ui.whole = true } } label: {
                    Image(systemName: "map.fill").font(.callout.weight(.semibold)).foregroundStyle(ui.whole ? .white : DS.ink).frame(width: 48, height: 44).background(ui.whole ? Color(hex: 0x2B2D31) : DS.fill, in: .capsule)
                }
                .buttonStyle(Press()).accessibilityLabel(L("Обзор")).accessibilityAddTraits(ui.whole ? .isSelected : [])
            ScrollViewReader { r in
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(trip.days.indices, id: \.self) { i in
                            Chip(title: RuDate.short(trip.date(ofDay: i), trip.timeZone), dot: DS.day(i), sky: weather.sky(trip, day: i), on: !ui.whole && ui.day == i) {
                                withAnimation(DS.quick) { ui.whole = false; ui.day = i }
                            }
                            .id(i)
                        }
                    }
                    .padding(.trailing, 18)
                }
                .scrollIndicators(.hidden).padding(.trailing, -18)
                .onAppear { r.scrollTo(ui.day, anchor: .center) }
            }
            }
            if ui.whole { Overview(trip: trip) } else {
                WeatherCard(trip: trip, day: ui.day)
                if let h = trip.hotel(ui.day) { HotelRow(hotel: h, trip: trip, day: ui.day) }
                if items.isEmpty { empty } else { timeline(items) }
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Image(systemName: "map.fill").font(.system(size: 40)).foregroundStyle(DS.day(ui.day)).padding(.top, 18)
            Text(L("День пока пустой")).font(.title3.bold())
            Text(L("Добавь место, а свободное время с учётом дороги подберётся само.")).foregroundStyle(DS.mut).multilineTextAlignment(.center)
            Button { ui.page = .add } label: { Label(L("Найти место"), systemImage: "magnifyingglass") }.buttonStyle(Pill(look: .dark, wide: true)).padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func timeline(_ items: [Item]) -> some View {
        Text(L("\(Fmt.plural(items.count, L("место"), L("места"), L("мест"))), \(Fmt.km(Planner.totalKm(items))) пути")).font(.headline)
        Button { ui.page = .tool(.planB) } label: { Label(L("Что-то пошло не так? План Б"), systemImage: "umbrella.fill").font(.subheadline.weight(.semibold)).foregroundStyle(DS.blue).frame(minHeight: 36) }.buttonStyle(Press())
        if Planner.hasConflicts(items) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text(L("Время не сходится")).font(.callout.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                Button(L("Исправить")) {
                    let r = Planner.settle(items, from: 0)
                    withAnimation(DS.move) { store.setStops(r, day: ui.day, message: Planner.hasConflicts(r) ? L("Стало лучше, но не всё помещается. Убери место или сними замок") : L("Время исправлено")) }
                }
                .font(.callout.bold()).frame(minHeight: 44)
            }
            .foregroundStyle(DS.bad).padding(.horizontal, 16).padding(.vertical, 4).background(DS.badBG, in: .rect(cornerRadius: 20))
        }
        HStack(spacing: 8) {
            Image(systemName: "sun.max.fill").symbolRenderingMode(.multicolor)
            Text(L("Начало дня")).font(.subheadline.weight(.semibold))
            Spacer()
            MinutePicker(minute: Binding(get: { items[0].stop.start }, set: { store.begin(day: ui.day, at: $0) }))
        }
        .padding(.leading, 14).padding(.trailing, 6).frame(minHeight: 48).background(DS.fill, in: .rect(cornerRadius: 18))
        let now: Int? = if case .during(let d) = trip.phase(at: store.now), d == ui.day { DayText.minute(store.now, tz: trip.timeZone) } else { nil }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, e in
                if i > 0 { LegRow(leg: Planner.leg(items[i - 1].place, e.place, by: e.stop.by), by: e.stop.by) { store.travel(e.id, day: ui.day, by: $0) } }
                StopRow(item: e, day: ui.day, conflict: Planner.conflict(items, i), past: now.map { e.stop.end <= $0 } ?? false,
                        current: now.map { e.stop.start <= $0 && $0 < e.stop.end } ?? false)
            }
        }
        Text(L("Замок держит время: сдвигаются только открытые места.")).font(.footnote).foregroundStyle(DS.mut)
    }
}

private struct LegRow: View {
    var leg: Leg
    var by: Leg.Mode?
    var pick: (Leg.Mode?) -> Void
    var body: some View {
        Menu {
            Picker(L("Как добраться"), selection: Binding(get: { by }, set: pick)) {
                Label(L("Само подберёт"), systemImage: "wand.and.stars").tag(Leg.Mode?.none)
                Label(L("Пешком"), systemImage: "figure.walk").tag(Leg.Mode?.some(.walk))
                Label(L("Транспорт"), systemImage: "tram.fill").tag(Leg.Mode?.some(.transit))
                Label(L("Машина"), systemImage: "car.fill").tag(Leg.Mode?.some(.ride))
            }
        } label: { row }
        .buttonStyle(.plain).accessibilityHint(L("Выбрать, как добираться"))
    }
    private var row: some View {
        HStack(spacing: 8) {
            Line().stroke(Color(hex: 0xC4C9D0), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 5])).frame(width: 2, height: 34)
            Image(systemName: leg.mode == .walk ? "figure.walk" : leg.mode == .transit ? "tram.fill" : "car.fill")
            Text(leg.minutes == 0 ? L("рядом") : leg.exact ? "\(leg.text), \(Fmt.km(leg.km))" : leg.text)
            if leg.minutes > 0 { Image(systemName: "chevron.up.chevron.down").font(.caption2) }
        }
        .font(.footnote).foregroundStyle(DS.mut).padding(.leading, 96).contentShape(.rect)
    }
    private struct Line: Shape {
        func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } }
    }
}

struct StopRow: View {
    var item: Item
    var day: Int
    var conflict: Conflict?
    var past: Bool
    var current: Bool
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui

    var body: some View {
        HStack(spacing: 8) {
            Text(Fmt.time(item.stop.start)).font(.subheadline.bold()).monospacedDigit().contentTransition(.numericText())
                .lineLimit(1).minimumScaleFactor(0.7).frame(width: 48, alignment: .leading)
            HStack(spacing: 0) {
                Button { ui.page = .place(item.place.id, day: day, stop: item.id) } label: {
                    HStack(spacing: 12) {
                        PlacePicture(place: item.place).frame(width: 62, height: 62).clipShape(.rect(cornerRadius: 17))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.place.name).font(.callout.bold()).foregroundStyle(DS.ink).multilineTextAlignment(.leading)
                            if let conflict {
                                Tag(text: conflict.text, icon: "exclamationmark.triangle.fill", bg: DS.badBG, fg: DS.bad)
                            } else {
                                Tag(text: Fmt.span(item.stop.duration), icon: "clock.fill")
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(Press())
                Button { store.toggleLock(item.id, day: day) } label: {
                    Image(systemName: item.stop.locked ? "lock.fill" : "lock.open").contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(item.stop.locked ? DS.blue : Color(hex: 0x737882)).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(Press())
                .sensoryFeedback(.selection, trigger: item.stop.locked)
                .accessibilityLabel(item.stop.locked ? L("Открепить время") : L("Закрепить время"))
            }
            .padding(9).card(22)
            .overlay { if current { RoundedRectangle(cornerRadius: 22).stroke(DS.day(day), lineWidth: 2) } }
            .contextMenu {
                Button { ui.focus = item.place.id; ui.detent = .low; ui.show(item.place.coord) } label: { Label(L("На карте"), systemImage: "map") }
                Button { Directions.open(item.place, walk: false) } label: { Label(L("Маршрут"), systemImage: "location.north") }
                Button(role: .destructive) { withAnimation(DS.move) { store.removeStop(item.id, day: day) } } label: { Label(L("Убрать из плана"), systemImage: "minus.circle") }
            }
        }
        .opacity(past ? 0.55 : 1)
    }
}
