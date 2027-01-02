import SwiftUI

/// День как он есть: нажал на место, выбрал замену. Дождь меняет всё сразу.
struct PlanBPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(WeatherStore.self) private var weather
    @Leaving private var dismiss
    @State private var rain = false
    @State private var flight = false
    @State private var open: UUID?
    @State private var options: [Place] = []
    @State private var swaps: [Swap] = []
    @State private var busy = false
    @State private var task: Task<Void, Never>?

    var body: some View {
        let items = trip.items(ui.day), sky = weather.sky(trip, day: ui.day)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("План Б")).title()
                Spacer()
                Menu { ForEach(trip.days.indices, id: \.self) { i in Button { ui.day = i; reset() } label: { Label(day(i), systemImage: i == ui.day ? "checkmark" : "calendar") } } } label: {
                    HStack(spacing: 5) { Text(day(ui.day)); Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)) }.font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 11).frame(height: 32).track(.capsule)
                }
            }.headRow()
            HStack(spacing: 8) {
                big(L("Дождь"), sky.flatMap { $0.rain >= 30 || $0.wet ? $0.drops.map { L("обещают \($0)") } : nil } ?? L("всё под крышу"), "cloud.rain.fill", rain, [0x3E6FA8, 0x274A78]) { wet(items) }
                big(L("Рейс отменён"), L("что тебе положено"), "airplane.departure", flight, [0xB4541E, 0x8A2F2A]) { withAnimation(DS.move) { flight.toggle(); rain = false; swaps = []; open = nil } }
            }
            if flight { FlightHelp { store.resize(start: trip.start, count: min(60, trip.days.count + 1)); dismiss() }.transition(.move(edge: .top).combined(with: .opacity)) } else {
                Head(rain ? L("День под крышей") : L("Место закрыто? Нажми на него"))
                if items.isEmpty { Text(L("В этом дне пока нет мест.")).foregroundStyle(DS.mut) }
                VStack(spacing: 0) { ForEach(items) { e in if e.id != items.first?.id { Divider().padding(.leading, 58) }; row(e, items) } }.padding(.horizontal, 12).padding(.vertical, 4).card()
                if rain, !items.isEmpty {
                    if busy { HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Ищу, куда спрятаться")).font(.footnote).foregroundStyle(DS.mut) }.transition(.opacity) } else if swaps.isEmpty {
                        // Две разные новости: менять не нужно и поменять не на что.
                        let dry = !items.contains { Self.open($0) }
                        HStack(alignment: .top, spacing: 11) {
                            Plate(icon: dry ? "checkmark.circle.fill" : "magnifyingglass", hex: dry ? 0x16834F : 0xC76A00, size: 34)
                            VStack(alignment: .leading, spacing: 1) { Text(dry ? L("Дождь не помешает") : L("Замены под крышей не нашлось")).font(.subheadline.weight(.semibold)); Text(dry ? L("Все места этого дня и так под крышей, менять нечего.") : L("Искал в радиусе 40 км. Нажми на место, чтобы выбрать самому.")).font(.caption).foregroundStyle(DS.mut) }
                            Spacer(minLength: 0)
                        }
                        .padding(12).card(22).transition(.opacity)
                    }
                }
                if !swaps.isEmpty { Button(L("Перестроить день")) { apply(items) }.buttonStyle(Pill(look: .dark, wide: true)).transition(.scale.combined(with: .opacity)) }
            }
        }
        .animation(DS.move, value: swaps).animation(DS.move, value: open)
        .sensoryFeedback(.selection, trigger: open).sensoryFeedback(.impact, trigger: swaps.count)
        .onDisappear { task?.cancel() }
    }

    private func day(_ i: Int) -> String { trip.undated ? L("День \(i + 1)") : L("День \(i + 1), \(RuDate.short(trip.date(ofDay: i), trip.timeZone))") }
    private func reset() { task?.cancel(); rain = false; swaps = []; options = []; open = nil; busy = false }

    private func big(_ t: String, _ sub: String, _ icon: String, _ on: Bool, _ hex: [UInt32], _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.title2).symbolRenderingMode(.hierarchical).symbolEffect(.bounce, value: on)
                VStack(alignment: .leading, spacing: 0) { Text(t).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8); Text(sub).font(.caption2).opacity(0.85).lineLimit(1).minimumScaleFactor(0.8) }
                Spacer(minLength: 0)
            }
            .foregroundStyle(on ? DS.onSolid : DS.ink).padding(12).frame(maxWidth: .infinity, minHeight: 60).background(on ? DS.solid : DS.card, in: .rect(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(Press()).accessibilityLabel(t).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func row(_ e: Item, _ items: [Item]) -> some View {
        let new = swaps.first { $0.out.id == e.id }?.into, on = open == e.id
        return VStack(alignment: .leading, spacing: 8) {
            Button { if !e.stop.locked { if on { open = nil } else { pick(e, items) } } } label: {
                HStack(spacing: 11) {
                    ZStack(alignment: .bottomTrailing) {
                        PlacePicture(place: new ?? e.place).id(new?.id ?? e.place.id).frame(width: 46, height: 46).clipShape(.rect(cornerRadius: 13)).transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
                        if new != nil { PlacePicture(place: e.place).frame(width: 22, height: 22).clipShape(.circle).overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }.saturation(0).offset(x: 5, y: 5) }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(new?.name ?? e.place.name).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).lineLimit(1)
                        Text(new != nil ? L("вместо «\(e.place.name)»") : "\(Fmt.time(e.stop.start)), \(e.place.kind.title.lowercased())").font(.caption).foregroundStyle(new != nil ? Color.tint(0x16834F) : DS.mut).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if e.stop.locked { Image(systemName: "lock.fill").font(.caption).foregroundStyle(DS.mut) } else {
                        Image(systemName: on ? "xmark" : "arrow.triangle.2.circlepath").font(.footnote.weight(.semibold)).contentTransition(.symbolEffect(.replace)).foregroundStyle(on ? DS.onSolid : DS.ink).frame(width: 32, height: 32).background(on ? AnyShapeStyle(DS.solid) : AnyShapeStyle(DS.fill), in: .circle)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityHint(e.stop.locked ? L("Время закреплено") : L("Подобрать замену"))
            if on { choices(e, items).id(e.id).transition(.opacity) }
        }
        .padding(.vertical, 8).clipped()
    }

    private func choices(_ e: Item, _ items: [Item]) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 8) {
                // Пока ищем, места под карточки уже стоят. Потом все замены приходят разом.
                if busy { ForEach(0..<3, id: \.self) { _ in VStack(alignment: .leading, spacing: 7) { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(DS.fill).frame(width: 128, height: 82); Capsule().fill(DS.fill).frame(width: 96, height: 9); Capsule().fill(DS.fill).frame(width: 44, height: 8) } }.phaseAnimator([1, 0.5]) { v, o in v.opacity(o) } animation: { _ in .easeInOut(duration: 0.7) } } else {
                if options.isEmpty { Text(L("Замены рядом не нашлось.")).font(.footnote).foregroundStyle(DS.mut).frame(height: 118) }
                ForEach(options) { p in
                    Button { replace(e, p, items) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            PlacePicture(place: p).frame(width: 128, height: 82).clipShape(.rect(cornerRadius: 12))
                            Text(p.name).font(.caption.weight(.semibold)).foregroundStyle(DS.ink).lineLimit(1)
                            Text("\(Fmt.km(Planner.distance(e.place.coord, p.coord) * 1.3))\(p.closes.map { L(", до \(Fmt.time($0))") } ?? "")").font(.caption2).foregroundStyle(DS.mut)
                        }
                        .frame(width: 128, alignment: .leading)
                    }
                    .buttonStyle(Press()).transition(.opacity)
                }
                }
            }
            .frame(height: 118, alignment: .top).padding(.horizontal, 12)
        }
        .scrollIndicators(.hidden).padding(.horizontal, -12)
    }

    // MARK: действия

    private static let open: (Item) -> Bool = { $0.place.kind == .nature || $0.place.kind == .view }

    /// Музей меняем на музей, кафе на кафе: сначала места поездки, потом поиск рядом.
    private func pick(_ e: Item, _ items: [Item]) {
        task?.cancel(); rain = false; swaps = []; options = []; open = e.id; busy = true
        task = Task { @MainActor in
            let own = trip.places.filter { $0.kind == e.place.kind }
            let word = switch e.place.kind { case .food: "ресторан"; case .cafe: "кафе"; case .nature: "парк"; case .view: "смотровая площадка"; case .shop: "рынок"; default: "музей" }
            let more = (try? await PlaceSearch.broad(word, near: e.place.coord, code: trip.code)) ?? []
            guard !Task.isCancelled, open == e.id else { return }
            var found = PlanB.options(e, in: items, pool: own + more, limit: 8)
            if found.count < 3 { found = PlanB.options(e, in: items, pool: own + more, limit: 8, km: 40) }
            withAnimation(.easeOut(duration: 0.22)) { options = found; busy = false }
        }
    }
    private func replace(_ e: Item, _ p: Place, _ items: [Item]) {
        let r = PlanB.apply([Swap(out: e, into: p)], to: items)
        open = nil
        store.change(L("«\(p.name)» вместо «\(e.place.name)»")) { t in if t.place(p.id) == nil { t.places.append(p) }; t.days[ui.day].stops = r.map(\.stop) }
    }
    private func wet(_ items: [Item]) {
        if rain { reset(); return }
        task?.cancel(); flight = false; open = nil; rain = true; busy = true
        task = Task { @MainActor in
            let out = Self.open
            var pool = trip.places.filter { PlanB.indoor.contains($0.kind) }
            let hits = items.filter { !$0.stop.locked && out($0) }
            // Музей, потом торговый центр, потом кафе: пока каждому месту не найдётся крыша.
            for w in ["музей", "торговый центр", "кафе"] where PlanB.swaps(items, remove: out, pool: pool).count < hits.count {
                for c in hits.map(\.place.coord).reduce(into: [Coord](), { r, c in if r.allSatisfy({ Planner.distance($0, c) > 10 }) { r.append(c) } }).prefix(3) { pool += (try? await PlaceSearch.broad(w, near: c, code: trip.code)) ?? [] }
                if Task.isCancelled { return }
            }
            let near = PlanB.swaps(items, remove: out, pool: pool)
            withAnimation(DS.move) { swaps = near.count < hits.count ? PlanB.swaps(items, remove: out, pool: pool, km: 40) : near; busy = false }
        }
    }
    private func apply(_ items: [Item]) {
        let r = PlanB.apply(swaps, to: items), new = swaps.map(\.into)
        store.change(L("День перестроен")) { t in for p in new where t.place(p.id) == nil { t.places.append(p) }; t.days[ui.day].stops = r.map(\.stop) }
        dismiss()
    }
}

/// Права при отмене рейса: сумма сразу, шаги отмечаются по одному.
private struct FlightHelp: View {
    var extend: () -> Void
    @State private var far = 0
    @State private var late = true
    @AppStorage("flightSteps") private var steps = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(late ? "\([250, 400, 600][far]) €" : "0 €").font(.face(40, .bold)).contentTransition(.numericText())
                    Text(late ? L("компенсация на человека") : L("но билет вернут или заменят")).font(.footnote).foregroundStyle(DS.mut)
                }
                Picker(L("Расстояние"), selection: $far.animation(DS.quick)) { Text(L("до 1500 км")).tag(0); Text(L("1500–3500")).tag(1); Text(L("дальше")).tag(2) }.pickerStyle(.segmented)
                Toggle(L("Предупредили меньше чем за 14 дней"), isOn: $late.animation(DS.quick)).font(.footnote).tint(Color(hex: 0x16A35F))
                Text(L("Рейс из ЕС или в ЕС авиакомпанией ЕС. Внутри ЕС дальше 1500 км платят 400 €. При чрезвычайной причине, например шторме, компенсации нет.")).font(.caption).foregroundStyle(DS.mut)
            }
            .padding(14).card()
            VStack(spacing: 0) {
                step("a", "camera.fill", L("Сними табло и посадочный"))
                step("b", "ticket.fill", L("Попроси новый рейс или возврат"))
                step("c", "fork.knife", L("Попроси еду, на ночь отель"))
                step("d", "doc.text.fill", L("Подай заявку на компенсацию"))
            }
            .padding(.horizontal, 12).card()
            HStack {
                Button { extend() } label: { Label(L("Добавить день"), systemImage: "calendar.badge.plus") }.buttonStyle(Pill())
                Spacer()
                Sources(list: [(L("Права пассажиров, сайт ЕС"), "https://europa.eu/youreurope/citizens/travel/passenger-rights/air/index_en.htm"), (L("Суммы компенсации, Совет ЕС, проверено 25 декабря 2026"), "https://www.consilium.europa.eu/en/policies/air-passenger-rights/")])
            }
        }
    }
    private func step(_ k: String, _ icon: String, _ t: String) -> some View {
        let on = steps.contains(k)
        return Button { withAnimation(DS.quick) { if on { steps = steps.replacingOccurrences(of: k, with: "") } else { steps += k } } } label: {
            Row(icon: icon, title: t, hex: on ? 0x16834F : 0xB4541E) { Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.tint(0x16834F) : DS.mut).contentTransition(.symbolEffect(.replace)) }
        }
        .buttonStyle(Press()).sensoryFeedback(.selection, trigger: on).accessibilityAddTraits(on ? .isSelected : [])
    }
}
