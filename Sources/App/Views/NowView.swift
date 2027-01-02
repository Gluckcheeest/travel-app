import ActivityKit
import MapKit
import SwiftUI

struct NowView: View {
    var trip: Trip
    @State private var need: Permit?
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            switch trip.phase(at: store.now) {
            case .during(let d): today(d)
            case .before: before
            case .after: after
            }
        }
        .sensoryFeedback(.success, trigger: trip.days)
    }

    @ViewBuilder private func today(_ d: Int) -> some View {
        let items = trip.items(d)
        let real = trip.minute(store.now)
        let minute = ui.preview ?? real
        let sun = Sun(trip.center(d), day: trip.date(ofDay: d), tz: trip.zone(d))
        if let sun { SunRibbon(sun: sun, stops: items.map(\.stop.start), real: real) }
        NowCard(day: d, items: items, minute: minute, sun: sun)
        ToolsGrid()
        let rest = items.filter { $0.stop.start > minute }.dropFirst()
        if !rest.isEmpty {
            Head(L("Потом"))
            VStack(spacing: 0) {
            ForEach(Array(rest.enumerated()), id: \.element.id) { i, e in
                if i > 0 { Divider().padding(.leading, 60) }
                Button { ui.page = .place(e.place.id, day: d, stop: e.id) } label: {
                    HStack(spacing: 12) {
                        PlacePicture(place: e.place).frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) { Text(e.place.name).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).multilineTextAlignment(.leading); Text("\(e.place.kind.title), \(Fmt.span(e.stop.duration))").font(.caption).foregroundStyle(DS.mut) }
                        Spacer()
                        if e.stop.locked { Image(systemName: "lock.fill").font(.caption).foregroundStyle(DS.ink).accessibilityLabel(L("закреплено")) }
                        Text(Fmt.time(e.stop.start)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(DS.mut)
                    }
                    .padding(.vertical, 8).contentShape(.rect)
                }
                .buttonStyle(Press())
            }
            }
            .padding(.horizontal, 12).card()
        }
        WeatherCard(trip: trip, day: d, after: minute)
        if let b = Money.today(trip, day: d) { DayBudgetCard(budget: b, currency: trip.currency) }
        VStack(spacing: 0) { remindersToggle; Divider(); LiveToggle(trip: trip) }.padding(.horizontal, 13).card()
    }

    private var before: some View {
        Group {
            let first = trip.days.indices.first { !trip.days[$0].stops.isEmpty }
            VStack(alignment: .leading, spacing: 6) {
                Text(first == nil ? L("План пока пустой") : L("Начнём с")).font(.footnote)
                Text(first.flatMap { trip.items($0).first?.place.name } ?? L("Добавь первое место")).font(.title2.bold()).tracking(-0.7)
                if let f = first, let e = trip.items(f).first {
                    Text("\(RuDate.long(trip.date(ofDay: f), trip.timeZone)), \(Fmt.time(e.stop.start))")
                }
                Button(first == nil ? L("Найти место") : L("Открыть план")) {
                    if let first { ui.day = first; ui.whole = false; withAnimation(DS.quick) { ui.segment = .plan; ui.tab = .plan } } else { ui.page = .add }
                }
                .buttonStyle(Pill(look: .white, wide: true)).padding(.top, 10)
            }
            .foregroundStyle(.white).padding(16).padding(.top, 60).frame(maxWidth: .infinity, alignment: .leading)
            .background { Backdrop(trip: trip, colors: [Color(hex: 0x14508F), Color(hex: 0x1D7F9E)]) }
            .clipShape(.rect(cornerRadius: 28, style: .continuous))
            ReadyCard(trip: trip)
            WeatherCard(trip: trip, day: 0)
            if trip.undated { Button { ui.page = .trips } label: { Label(L("Выбрать даты"), systemImage: "calendar") }.buttonStyle(Pill(look: .dark, wide: true)) }
            ToolsGrid()
            if !trip.undated, let sun = Sun(trip.center, day: trip.date(ofDay: 0), tz: trip.timeZone) {
                HStack(spacing: 10) {
                    fact("sunrise.fill", Fmt.time(sun.rise), L("восход"))
                    fact("sunset.fill", Fmt.time(sun.set), L("закат"))
                }
            }
            if !trip.undated { remindersToggle.padding(.horizontal, 13).card() }
        }
    }

    private func fact(_ icon: String, _ v: String, _ t: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon).symbolRenderingMode(.hierarchical).foregroundStyle(Color.tint(0xD9620A)).font(.body)
            Text(v).font(.subheadline.bold()).monospacedDigit()
            Text(t).font(.caption).foregroundStyle(DS.mut)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private var after: some View {
        let done = trip.days.indices.flatMap { trip.items($0) }
        return VStack(alignment: .leading, spacing: 12) {
            TripTicket(trip: trip)
            Text(L("В плане было \(Fmt.plural(Set(done.map(\.place.id)).count, L("место"), L("места"), L("мест"))) и \(Fmt.km(trip.days.indices.reduce(0) { $0 + Planner.totalKm(trip.items($1)) })) пути."))
            HStack(spacing: 8) {
                Button { ui.page = .film("trip/\(trip.id)") } label: { Label(L("Фильм"), systemImage: "film.stack") }.buttonStyle(Pill(wide: true))
                Button { ui.page = .card("trip/\(trip.id)") } label: { Label(L("Открытка"), systemImage: "envelope.fill") }.buttonStyle(Pill(wide: true))
            }
            ToolsGrid()
            Button(L("Новая поездка")) { ui.page = .newTrip }.buttonStyle(Pill(look: .dark, wide: true))
        }
    }

    private var remindersToggle: some View {
        Toggle(isOn: Binding(get: { trip.reminders }, set: { on in
            guard on else { store.setReminders(false); return }
            Task { @MainActor in
                if await Reminders.ask() { store.setReminders(true) } else { need = .notes }
            }
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Напоминать, когда выходить")).font(.subheadline.weight(.semibold))
                Text(L("За 10 минут, дорога считается примерно")).font(.caption).foregroundStyle(DS.mut)
            }
        }
        .padding(.vertical, 9).contentShape(.rect)
        .asking($need) { store.setReminders(true) }
    }
}

struct LiveToggle: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @State private var need: Permit?
    @State private var on = Outside.liveOn && ActivityAuthorizationInfo().areActivitiesEnabled
    var body: some View {
        Toggle(isOn: $on) {
            VStack(alignment: .leading, spacing: 2) { Text(L("План на экране блокировки")).font(.subheadline.weight(.semibold)); Text(L("Следующее место и сколько до выхода")).font(.caption).foregroundStyle(DS.mut) }
        }
        .padding(.vertical, 9)
        .onChange(of: on) {
            if on, !ActivityAuthorizationInfo().areActivitiesEnabled { need = .live; withAnimation(DS.quick) { on = false }; return }
            guard on != Outside.liveOn else { return }
            Outside.liveOn = on; Outside.shared.push(trip, now: store.now)
            // План появляется за восемь часов до места: говорим об этом, чтобы пустой экран не казался поломкой.
            if on, !Outside.shared.soon(trip, now: store.now) { store.toast = Toast(text: L("План появится за 8 часов до следующего места"), undo: false) }
        }
        .asking($need) { withAnimation(DS.quick) { on = true } }
    }
}

struct SunRibbon: View {
    var sun: Sun
    var stops: [Int]
    var real: Int
    @Environment(UIState.self) private var ui

    private var low: Int { min(360, sun.rise - 60) }
    private var high: Int { max(1439, sun.set + 60) }
    private func k(_ m: Int) -> Double { min(1, max(0, Double(m - low) / Double(high - low))) }

    var body: some View {
        let shown = ui.preview ?? real
        VStack(spacing: 2) {
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(sky).frame(height: 18)
                    ForEach(Array(stops.enumerated()), id: \.offset) { _, m in
                        Circle().fill(.white).frame(width: 7, height: 7).overlay { Circle().stroke(DS.ink.opacity(0.5), lineWidth: 1.5) }
                            .offset(x: k(m) * w - 3.5)
                    }
                    Circle().fill(sun.isDark(shown) ? Color(hex: 0xE4E9FF) : DS.sun)
                        .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
                        .frame(width: 28, height: 28).shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                        .offset(x: min(w - 28, max(0, k(shown) * w - 14)))
                }
                .frame(height: 32).contentShape(Rectangle().inset(by: -6))
                .highPriorityGesture(DragGesture(minimumDistance: 4).onChanged { v in
                    let m = low + Int(Double(high - low) * min(1, max(0, v.location.x / w)))
                    ui.preview = min(1435, m / 5 * 5)
                })
            }
            .frame(height: 32)
            HStack {
                Text(L("\(Fmt.time(sun.rise)) восход"))
                Spacer()
                if ui.preview != nil {
                    Button(L("Вернуть \(Fmt.time(real))")) { withAnimation(DS.move) { ui.preview = nil } }
                        .font(.caption.bold()).foregroundStyle(DS.ink).frame(minHeight: 20)
                }
                Spacer()
                Text(L("закат \(Fmt.time(sun.set))"))
            }
            .font(.caption).foregroundStyle(DS.mut).monospacedDigit()
        }
        .sensoryFeedback(.selection, trigger: (ui.preview ?? 0) / 30)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L("Время дня"))
        .accessibilityValue(Fmt.time(shown))
        .accessibilityAdjustableAction { d in ui.preview = min(1435, max(low, shown + (d == .increment ? 15 : -15))) }
    }

    private var sky: LinearGradient {
        let s: [(Int, UInt32)] = [(low, 0x1A2757), (sun.rise - 45, 0x3A3F86), (sun.rise, 0xF0906A), (sun.rise + 60, 0x8FD0F7), ((sun.rise + sun.set) / 2, 0x5EB4F2),
                                  (sun.golden, 0xFFCF6B), (sun.set, 0xEE6A45), (sun.set + 40, 0x4A3F86), (sun.set + 90, 0x1A2757)]
        var last = 0.0
        return LinearGradient(stops: s.map { m, c in last = max(last, k(m)); return .init(color: Color(hex: c), location: last) }, startPoint: .leading, endPoint: .trailing)
    }
}

/// Фото места во всю карточку, поверх него цвет неба этого часа.
struct Backdrop: View {
    var place: Place?
    var trip: Trip?
    var colors: [Color]
    @State private var ready = false
    var body: some View {
        ZStack {
            // Пока снимка нет, карточка цвета неба в этот час. Чёрной она не бывает.
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            if place != nil || trip != nil {
                Group { if let trip { TripPhoto(trip: trip) } else if let place { PlacePicture(place: place, size: 900) } }
                    .onPreferenceChange(HasPicture.self) { v in withAnimation(.easeOut(duration: 0.25)) { ready = v || trip?.cover != nil } }
                    .onAppear { if trip?.cover != nil { ready = true } }
                    .opacity(ready ? 1 : 0)
                // Снимок остаётся своего цвета, темнеет только под текстом.
                LinearGradient(stops: [.init(color: .black.opacity(0.12), location: 0), .init(color: .black.opacity(0.42), location: 0.4), .init(color: .black.opacity(0.78), location: 1)], startPoint: .top, endPoint: .bottom).opacity(ready ? 1 : 0)
            }
        }
    }
}

struct NowCard: View {
    var day: Int
    var items: [Item]
    var minute: Int
    var sun: Sun?
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    /// Растёт только вместе с размером шрифта.
    @ScaledMetric(relativeTo: .title) private var high: CGFloat = 196

    var body: some View {
        let m = Moment(items, minute: minute)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(ui.preview == nil ? L("Сейчас") : L("Будет")) \(Fmt.time(minute))").font(.caption.weight(.medium)).opacity(0.8).monospacedDigit()
                    Text(headline(m)).font(.title.weight(.semibold)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text(detail(m)).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Место под дорогу занято всегда: карточка не меняет размер, пока ведёшь по шкале.
            Group {
                if let l = m.leg, l.minutes > 0 {
                    Label(l.exact ? l.text : L("\(l.text), примерно"), systemImage: l.mode == .walk ? "figure.walk" : l.mode == .transit ? "tram.fill" : "car.fill").lineLimit(1)
                }
            }
            .font(.caption.weight(.medium)).frame(height: 18).padding(.top, 4)
            Spacer(minLength: 8)
            if let n = m.next {
                HStack(spacing: 8) {
                    Button { Directions.open(n.place, walk: m.leg?.mode == .walk) } label: { Label(L("Маршрут"), systemImage: "location.north.fill") }
                        .buttonStyle(Pill(look: .white, wide: true))
                    OtherMaps(place: n.place, walk: m.leg?.mode == .walk, look: .clear)
                    Menu {
                        ForEach([15, 30, 45, 60], id: \.self) { x in Button(L("На \(Fmt.span(x))")) { late(x) } }
                    } label: { Label(L("Опаздываю"), systemImage: "clock.arrow.circlepath") }
                        .menuStyle(.button).buttonStyle(Pill(look: .clear, wide: true))
                }
            } else {
                Button(items.isEmpty ? L("Добавить место") : L("Посмотреть завтра")) {
                    if items.isEmpty { ui.page = .add } else {
                        ui.whole = false; ui.day = min(day + 1, (store.trip?.days.count ?? 1) - 1)
                        withAnimation(DS.quick) { ui.segment = .plan; ui.tab = .plan }
                    }
                }
                .buttonStyle(Pill(look: .white, wide: true))
            }
        }
        .foregroundStyle(.white).padding(15).frame(height: high)
        .background { Backdrop(place: m.next?.place ?? m.current?.place, colors: colors) }
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
        
        .animation(.easeInOut(duration: 0.35), value: colors)
    }

    private func headline(_ m: Moment) -> String {
        guard m.next != nil, let left = m.leaveIn else {
            if let c = m.current { return L("Ты здесь до \(Fmt.time(c.stop.end))") }
            return items.isEmpty ? L("День свободен") : L("На сегодня всё")
        }
        if left > 75 { return m.current.map { L("Ты здесь до \(Fmt.time($0.stop.end))") } ?? L("Свободно \(Fmt.span(left))") }
        return left > 0 ? L("Выходи через \(Fmt.span(left))") : L("Пора выходить")
    }

    private func detail(_ m: Moment) -> String {
        guard let n = m.next else { return m.current?.place.name ?? (items.isEmpty ? L("Найди место, а время подберём") : L("Хороший был день")) }
        var s = "\(n.place.name), \(Fmt.time(n.stop.start))"
        if n.place.kind == .view, let sun, n.stop.start < sun.set, n.stop.end >= sun.set - 20 { s += L(". Закат в\u{00A0}\(Fmt.time(sun.set))") }
        return s
    }

    private var colors: [Color] {
        guard let s = sun else { return [Color(hex: 0x1669C0), Color(hex: 0x1D7F9E)] }
        let c: (UInt32, UInt32) = s.isDark(minute) ? (0x1A2757, 0x4A3F86) : minute < s.rise + 45 ? (0xB8523E, 0x7A4D92) : minute > s.set - 60 ? (0xC4502C, 0x7D2F5E) : (0x1669C0, 0x17708C)
        return [Color(hex: c.0), Color(hex: c.1)]
    }

    private func late(_ by: Int) {
        switch Planner.late(items, now: minute, by: by) {
        case .moved(let r):
            withAnimation(DS.move) { store.setStops(r, day: day, message: Planner.hasConflicts(r) ? L("Сдвинуто, но не всё успеть. Проверь план") : L("Сдвинуто на \(Fmt.span(by))")) }
        case .lockedNext(let n): store.toast = Toast(text: L("«\(n)» закреплено, время не меняю"), undo: false)
        case .nothing: store.toast = Toast(text: L("Сегодня больше ничего не запланировано"), undo: false)
        }
    }
}
