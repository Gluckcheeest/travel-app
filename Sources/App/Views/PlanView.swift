import SwiftUI

/// Обзор и дни: стоят в шапке панели и не уезжают со списком.
struct DayBar: View {
    var trip: Trip
    @Environment(UIState.self) private var ui
    @Environment(WeatherStore.self) private var weather
    var body: some View {
        HStack(spacing: 8) {
            Button { withAnimation(DS.quick) { ui.whole = true } } label: {
                Image(systemName: "map.fill").font(.footnote.weight(.semibold)).foregroundStyle(ui.whole ? DS.onSolid : DS.ink).frame(width: 44, height: 36).chipBack(ui.whole).contentShape(Rectangle().inset(by: -5))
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
                    .padding(.horizontal, 6).padding(.trailing, 14).padding(.vertical, 16)
                }
                .scrollIndicators(.hidden).padding(.trailing, -16)
                .mask { HStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 10); Rectangle(); LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 26) }.padding(.trailing, -16) }
                .padding(.vertical, -16)
                .onAppear { if ui.day > 1 { r.scrollTo(ui.day, anchor: .center) } }
                .onChange(of: ui.day) { withAnimation(DS.quick) { r.scrollTo(ui.day, anchor: .center) } }
            }
        }
    }
}

struct PlanView: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui

    var body: some View {
        let items = trip.items(ui.day)
        VStack(alignment: .leading, spacing: 11) {
            if ui.whole { Overview(trip: trip) } else {
                if let m = trip.move(ui.day) { MoveCard(from: m.from, to: m.to) }
                WeatherCard(trip: trip, day: ui.day)
                if let h = trip.hotel(ui.day) { HotelRow(hotel: h, trip: trip, day: ui.day) }
                if items.isEmpty { empty } else { timeline(items) }
                MemoList(trip: trip, memos: trip.memos(day: ui.day), day: ui.day)
            }
        }
    }

    private var empty: some View {
        Blank(icons: [("magnifyingglass", 0x1669C0), ("mappin", DS.dayHex(ui.day)), ("fork.knife", 0xA34A06)], hex: DS.dayHex(ui.day), title: L("День пока пустой"), text: L("Добавь место, а свободное время с учётом дороги подберётся само."), art: 84) {
            Button { ui.page = .add } label: { Label(L("Найти место"), systemImage: "magnifyingglass") }.buttonStyle(Pill(look: .dark, wide: true))
            HStack(spacing: 8) {
                let loose = trip.places.filter { trip.dayIndex(of: $0.id) == nil && $0.kind != .stay }.count
                if loose > 0 { Button { withAnimation(DS.quick) { ui.whole = true } } label: { Label(L("Без дня: \(loose)"), systemImage: "tray.fill") }.buttonStyle(Pill(wide: true)) }
                Button { ui.page = .tool(.importer) } label: { Label(L("Импорт"), systemImage: "square.and.arrow.down") }.buttonStyle(Pill(wide: true))
            }
        }
    }

    @ViewBuilder private func timeline(_ items: [Item]) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) { Text(Fmt.plural(items.count, L("место"), L("места"), L("мест"))).font(.headline); Text(L("\(Fmt.km(Planner.totalKm(items))) пути")).font(.caption).foregroundStyle(DS.mut) }.lineLimit(1).fixedSize()
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Image(systemName: "sun.max.fill").symbolRenderingMode(.multicolor).font(.footnote).accessibilityHidden(true)
                MinutePicker(minute: Binding(get: { items[0].stop.start }, set: { store.begin(day: ui.day, at: $0) })).scaleEffect(0.86).frame(height: 32)
            }
            .accessibilityElement(children: .contain).accessibilityLabel(L("Начало дня"))
            Button { ui.page = .tool(.planB) } label: { Label(L("План Б"), systemImage: "umbrella.fill").font(.caption.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 11).frame(minHeight: 32).track(.capsule).contentShape(Rectangle().inset(by: -7)) }.buttonStyle(Press())
        }
        if Planner.hasConflicts(items) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text(L("Время не сходится")).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                Button(L("Исправить")) {
                    let r = Planner.settle(items, from: 0)
                    withAnimation(DS.move) { store.setStops(r, day: ui.day, message: Planner.hasConflicts(r) ? L("Стало лучше, но не всё помещается. Убери место или сними замок") : L("Время исправлено")) }
                }
                .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }
            .foregroundStyle(DS.bad).padding(.horizontal, 16).padding(.vertical, 6).background(DS.badBG, in: .rect(cornerRadius: 18, style: .continuous))
        }
        let now: Int? = if case .during(let d) = trip.phase(at: store.now), d == ui.day { trip.minute(store.now) } else { nil }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, e in
                if i > 0 { LegRow(leg: Planner.leg(items[i - 1].place, e.place, by: e.stop.by), by: e.stop.by, from: items[i - 1].place, to: e.place) { store.travel(e.id, day: ui.day, by: $0) } }
                StopRow(item: e, number: i + 1, day: ui.day, conflict: Planner.conflict(items, i), past: now.map { e.stop.end <= $0 } ?? false,
                        current: now.map { e.stop.start <= $0 && $0 < e.stop.end } ?? false)
            }
        }
        Text(L("Замок держит время: сдвигаются только открытые места.")).font(.caption).foregroundStyle(DS.mut)
    }
}

/// Дорога между местами. Нажатие показывает все способы с минутами.
private struct LegRow: View {
    var leg: Leg
    var by: Leg.Mode?
    var from: Place
    var to: Place
    var pick: (Leg.Mode?) -> Void
    @State private var open = false
    var body: some View {
        HStack(spacing: 10) {
            Line().stroke(DS.grab, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [1, 6])).frame(width: 2.5, height: 36).frame(width: 40)
            if leg.minutes == 0 { Text(L("рядом")).font(.caption).foregroundStyle(DS.mut) } else {
                Button { open = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: Self.icon(leg.mode)).foregroundStyle(Self.tint(leg.mode)).contentTransition(.symbolEffect(.replace))
                        Text("\(leg.exact ? "" : "≈ ")\(Fmt.span(leg.minutes))").fontWeight(.semibold).foregroundStyle(DS.ink)
                        Text(Fmt.km(leg.km)).foregroundStyle(DS.mut)
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .heavy)).foregroundStyle(DS.mut)
                    }
                    .font(.caption).monospacedDigit().padding(.horizontal, 11).frame(height: 28).track(.capsule).contentShape(Rectangle().inset(by: -6))
                }
                .buttonStyle(Press()).accessibilityLabel(leg.text).accessibilityHint(L("Выбрать, как добираться"))
                .popover(isPresented: $open) { choice.presentationCompactAdaptation(.popover) }
            }
            Spacer(minLength: 0)
        }
    }
    private var choice: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Как доберёмся?")).font(.headline)
            HStack(spacing: 8) {
                ForEach(Leg.Mode.allCases, id: \.self) { m in
                    let l = Planner.leg(from, to, by: m), on = leg.mode == m
                    Button { pick(m); open = false } label: {
                        VStack(spacing: 5) {
                            Image(systemName: Self.icon(m)).font(.title3).foregroundStyle(on ? DS.onSolid : Self.tint(m))
                            Text(Fmt.span(l.minutes)).font(.footnote.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                            Text(m == .walk ? L("Пешком") : m == .transit ? L("Транспорт") : L("Машина")).font(.caption2).opacity(0.7)
                        }
                        .foregroundStyle(on ? DS.onSolid : DS.ink).frame(width: 84, height: 82).background(on ? DS.solid : DS.fill, in: .rect(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if by != nil { Button { pick(nil); open = false } label: { Label(L("Пусть подберёт само"), systemImage: "wand.and.stars").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut).frame(minHeight: 32) }.buttonStyle(Press()) }
        }
        .padding(14).sensoryFeedback(.selection, trigger: open)
    }
    static func icon(_ m: Leg.Mode) -> String { m == .walk ? "figure.walk" : m == .transit ? "tram.fill" : "car.fill" }
    static func tint(_ m: Leg.Mode) -> Color { DS.ink }
    private struct Line: Shape {
        func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } }
    }
}

struct StopRow: View {
    var item: Item
    var number: Int
    var day: Int
    var conflict: Conflict?
    var past: Bool
    var current: Bool
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 1) {
                Text(Fmt.time(item.stop.start)).font(.footnote.bold()).contentTransition(.numericText())
                Text(Fmt.time(item.stop.end)).font(.caption2).foregroundStyle(DS.mut).contentTransition(.numericText())
            }
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(width: 40)
            HStack(spacing: 0) {
                Button { ui.page = .place(item.place.id, day: day, stop: item.id) } label: {
                    HStack(spacing: 12) {
                        PlacePicture(place: item.place).frame(width: 66, height: 66).clipShape(.rect(cornerRadius: 16, style: .continuous))
                            .overlay(alignment: .topLeading) { Text("\(number)").font(.face(11, .bold)).foregroundStyle(.white).frame(width: 21, height: 21).background(DS.day(day), in: .circle).overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }.offset(x: -5, y: -5) }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.place.name).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).multilineTextAlignment(.leading).lineLimit(2)
                            if let conflict {
                                Tag(text: conflict.text, icon: "exclamationmark.triangle.fill", bg: DS.badBG, fg: DS.bad)
                            } else if let by = store.trip?.buyBy(item.place) {
                                Tag(text: by <= store.today ? L("Пора купить билет") : L("Билет до \(Ready.day(by))"), icon: "ticket.fill", bg: DS.fill, fg: DS.ink, hue: DS.accent)
                            } else {
                                HStack(spacing: 5) { Image(systemName: item.place.kind.icon).font(.caption2).foregroundStyle(item.place.kind.tint); Text("\(item.place.kind.title), \(Fmt.span(item.stop.duration))").font(.caption).foregroundStyle(DS.mut).lineLimit(1).minimumScaleFactor(0.8) }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(Press())
                Button { store.toggleLock(item.id, day: day) } label: {
                    Image(systemName: item.stop.locked ? "lock.fill" : "lock.open").font(.footnote.weight(.semibold)).contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(item.stop.locked ? DS.ink : DS.mut.opacity(0.45)).frame(width: 40, height: 44).contentShape(.rect)
                }
                .buttonStyle(Press())
                .sensoryFeedback(.selection, trigger: item.stop.locked)
                .accessibilityLabel(item.stop.locked ? L("Открепить время") : L("Закрепить время"))
            }
            .padding(8).padding(.leading, 2).card(22)
            .overlay { if current { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(DS.day(day), lineWidth: 2) } }
            .overlay(alignment: .topTrailing) { if current { Text(L("сейчас")).font(.caption2.bold()).foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 3).background(DS.day(day), in: .capsule).offset(x: -12, y: -8) } }
            .contextMenu {
                Button { ui.focus = item.place.id; ui.detent = .low; ui.show(item.place.coord) } label: { Label(L("На карте"), systemImage: "map") }
                Button { Directions.open(item.place, walk: false) } label: { Label(L("Маршрут"), systemImage: "location.north") }
                Menu { ForEach(MapsApp.allCases) { a in Button(a.title) { Directions.out(item.place, false, a) } } } label: { Label(L("Маршрут в другом приложении"), systemImage: "arrow.up.forward.app") }
                Button(role: .destructive) { withAnimation(DS.move) { store.removeStop(item.id, day: day) } } label: { Label(L("Убрать из плана"), systemImage: "minus.circle") }
            }
        }
        .compositingGroup().opacity(past ? 0.72 : 1)
    }
}
