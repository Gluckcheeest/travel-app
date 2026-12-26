import SwiftUI

/// Чемодан: нажал на вещь, она легла внутрь. Когда собрано всё, крышка закрывается.
struct PackingPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(WeatherStore.self) private var weather
    @Environment(\.accessibilityReduceMotion) private var calm
    @Namespace private var fly
    @State private var text = ""
    @State private var home = false
    @State private var open = Set<Thing.Zone>()
    @FocusState private var typing: Bool

    private var context: PackContext {
        let sky = trip.days.indices.compactMap { i in weather.sky(trip, day: i).map { (i, $0) } }
        let mine = store.world.home?.code.flatMap { Facts.all[$0]?.g }, there = trip.code.flatMap { Facts.all[$0]?.g }
        let abroad = trip.code == nil || trip.code != (store.world.home?.code ?? store.world.citizenship)
        func plan(_ w: [String]) -> Bool { trip.places.contains { p in w.contains { p.name.lowercased().contains($0) } } }
        return PackContext(days: trip.days.count, low: sky.map(\.1.low).min(), high: sky.map(\.1.high).max(),
                           rain: sky.first { $0.1.rain >= 40 || $0.1.wet }.map { RuDate.short(trip.date(ofDay: $0.0), trip.timeZone) }, abroad: abroad,
                           plug: mine != nil && there != nil ? (Facts.fits(mine!, there!) ? nil : there!) : abroad ? there ?? "" : nil,
                           temple: plan(["храм", "собор", "базилик", "мечеть", "монастыр", "саграда", "church", "cathedral", "basilica", "mosque", "temple", "monastery", "sagrada"]),
                           beach: (sky.map(\.1.high).max() ?? 20) >= 22 && plan(["пляж", "beach", "playa", "platja", "plage"]))
    }

    var body: some View {
        let c = context, all = trip.pack.things(c)
        let list = home ? all.filter { $0.packs && trip.pack.has($0) } : all
        let on: (Thing) -> Bool = home ? { trip.pack.back.contains($0.id) } : { trip.pack.has($0) }
        let inside = list.filter { $0.packs && on($0) }, need = list.filter(\.packs).count
        VStack(alignment: .leading, spacing: 12) {
            top(all, inside.count, need, on)
            SuitcaseView(things: inside, closed: need > 0 && inside.count == need, city: trip.title, flag: trip.code.map(Atlas.flag), fly: fly).zIndex(2)
            if !home { plans }
            ForEach(Thing.Zone.allCases) { z in
                let x = list.filter { $0.zone == z }
                if !x.isEmpty { section(z, x, on) }
            }
            if home, list.isEmpty { Text(L("Отметь вещи, когда собираешься туда, и здесь появится список для обратной дороги.")).foregroundStyle(DS.mut) }
            if !home { adding }
        }
        .animation(calm ? nil : .spring(duration: 0.5, bounce: 0.18), value: trip.pack)
        .animation(DS.move, value: open)
        .sensoryFeedback(.impact(weight: .light), trigger: inside.count)
        .sensoryFeedback(.success, trigger: need > 0 && inside.count == need) { $1 }
        .onAppear { if case .during(let d) = trip.phase(at: store.now), d == trip.days.count - 1, !trip.pack.done.isEmpty { home = true } }
    }

    // MARK: верх

    private func top(_ all: [Thing], _ done: Int, _ need: Int, _ on: @escaping (Thing) -> Bool) -> some View {
        HStack(spacing: 8) {
            Text(done == need && need > 0 ? L("Всё собрано") : L("Собрано \(done) из \(need)")).contentTransition(.numericText()).title(home ? L("Проверка перед дорогой домой") : about)
            Spacer()
            Menu {
                Button { bell() } label: { Label(trip.pack.remind ? L("Не напоминать") : L("Напомнить накануне"), systemImage: trip.pack.remind ? "bell.slash" : "bell") }
                Button { withAnimation(DS.move) { home.toggle() } } label: { Label(home ? L("Собираюсь туда") : L("Собираюсь домой"), systemImage: home ? "airplane.departure" : "house") }
                ShareLink(item: Packing.text(all, done: on)) { Label(L("Отправить список"), systemImage: "square.and.arrow.up") }
                if !trip.pack.hidden.isEmpty { Button { store.change(nil) { $0.pack.hidden = [] } } label: { Label(L("Вернуть убранное: \(trip.pack.hidden.count)"), systemImage: "arrow.uturn.backward") } }
                Button(role: .destructive) { store.change(L("Чемодан разобран")) { if home { $0.pack.back = [] } else { $0.pack.done = [] } } } label: { Label(L("Снять все отметки"), systemImage: "arrow.counterclockwise") }
            } label: { Image(systemName: "ellipsis").font(.footnote.bold()).foregroundStyle(DS.ink).frame(width: 38, height: 38).track(.circle) }.accessibilityLabel(L("Ещё"))
        }.headRow()
    }

    private var about: String {
        let c = context, d = Fmt.plural(c.days, L("день"), L("дня"), L("дней"))
        guard let l = c.low, let h = c.high else { 
            let today = DayText.text(store.now, tz: trip.timeZone), ready = !trip.undated && trip.days.indices.contains { SkyRange.of(trip.dateText(ofDay: $0), today: today) == .ready }
            return ready ? (weather.failed ? L("\(d), прогноз не загрузился") : L("\(d), загружаю прогноз")) : L("\(d), прогноз появится ближе к поездке")
 }
        return "\(d), \(Sky.deg(l))…\(Sky.deg(h))" + (c.rain.map { L(", дождь \($0)") } ?? "")
    }

    private func bell() {
        if trip.pack.remind { store.change(L("Напоминание снято")) { $0.pack.remind = false }; return }
        Task { @MainActor in
            if await Reminders.ask() { store.change(L("Напомню накануне в 19:00")) { $0.pack.remind = true } } else { store.toast = Toast(text: L("Разреши уведомления в Настройках iPhone"), undo: false) }
        }
    }

    private var plans: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 7) { ForEach(Packing.Plan.allCases) { p in Chip(title: p.title, icon: p.icon, on: trip.pack.plans.contains(p)) { store.change(nil) { if $0.pack.plans.remove(p) == nil { $0.pack.plans.insert(p) } } } } }.padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
    }

    // MARK: вещи

    private func section(_ z: Thing.Zone, _ x: [Thing], _ on: @escaping (Thing) -> Bool) -> some View {
        let n = x.filter(on).count, full = n == x.count, shown = !full || open.contains(z)
        return VStack(alignment: .leading, spacing: 8) {
            Button { if full { if open.remove(z) == nil { open.insert(z) } } } label: {
                HStack(spacing: 7) {
                    Text(z.title).font(.subheadline.bold())
                    Text(full ? L("готово") : "\(n) / \(x.count)").font(.caption.weight(.medium)).foregroundStyle(full ? Color.tint(0x16834F) : DS.mut).monospacedDigit().contentTransition(.numericText())
                    Spacer()
                    if full { Image(systemName: "chevron.down").font(.caption2.bold()).foregroundStyle(DS.mut).rotationEffect(.degrees(shown ? 180 : 0)) }
                }
                .foregroundStyle(DS.ink).frame(minHeight: 28).contentShape(.rect)
            }
            .buttonStyle(.plain)
            if shown { LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) { ForEach(x) { t in cell(t, on(t)) } } }
        }
        .padding(.top, 2)
    }

    private func cell(_ t: Thing, _ on: Bool) -> some View {
        HStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(on ? Color.soft(0x16A35F) : Color.soft(t.zone.hex))
                if on { Image(systemName: "checkmark").font(.footnote.bold()).foregroundStyle(Color.tint(0x16834F)).transition(.scale.combined(with: .opacity)) }
                else { Glyph(name: t.icon, size: 19).foregroundStyle(Color.tint(t.zone.hex)).matchedGeometryEffect(id: t.id, in: fly).transition(.opacity) }
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 0) {
                Text(t.title).font(.footnote.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading).minimumScaleFactor(0.85)
                if let w = t.why ?? (t.cabin && t.zone == .tech ? L("в ручную кладь") : nil) { Text(w).font(.caption2).foregroundStyle(DS.mut).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if let n = t.count { stepper(t, n) }
        }
        .foregroundStyle(DS.ink).opacity(on ? 0.6 : 1).padding(7).frame(maxWidth: .infinity, minHeight: 50).card(14).contentShape(.rect(cornerRadius: 14))
        .onTapGesture { typing = false; store.change(nil) { if home { if $0.pack.back.remove(t.id) == nil { $0.pack.back.insert(t.id) } } else { $0.pack.toggle(t) } } }
        .contextMenu { if !home { Button(role: .destructive) { store.change(L("Убрано: \(t.title)")) { $0.pack.remove(t) } } label: { Label(L("Не беру"), systemImage: "minus.circle") } } }
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func stepper(_ t: Thing, _ n: Int) -> some View {
        Menu { Picker(t.title, selection: Binding(get: { n }, set: { v in store.change(nil) { $0.pack.counts[t.id] = v } })) { ForEach(1...12, id: \.self) { Text("\($0)").tag($0) } } } label: {
            Text("×\(n)").font(.caption.bold()).monospacedDigit().contentTransition(.numericText()).foregroundStyle(DS.ink).padding(.horizontal, 8).frame(minHeight: 28).track(.capsule).contentShape(Rectangle().inset(by: -8))
        }
        .accessibilityLabel(L("Количество: \(n)"))
    }

    private var adding: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField(L("Добавить своё"), text: $text).focused($typing).submitLabel(.done).onSubmit { add(text); text = "" }
                if !text.isEmpty { Button { add(text); text = "" } label: { Image(systemName: "arrow.up.circle.fill").font(.title3).foregroundStyle(DS.ink).frame(width: 40, height: 38) }.accessibilityLabel(L("Добавить вещь")) }
            }
            .padding(.leading, 13).frame(minHeight: 46).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous))
            ScrollView(.horizontal) { HStack(spacing: 7) { ForEach(Packing.ideas.filter { !trip.pack.extra.contains($0) }, id: \.self) { x in Chip(title: x, icon: nil, on: false) { add(x) } } }.padding(.horizontal, 16) }.scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
            Text(L("Пауэрбанк и запасные аккумуляторы только в ручную кладь: в багаж их сдавать нельзя.")).font(.caption).foregroundStyle(DS.mut)
            SourceLink(title: L("Правила EASA"), url: "https://www.easa.europa.eu/en/newsroom-and-events/press-releases/easa-publishes-new-recommendations-managing-risks-lithium-batteries")
        }
        .padding(.top, 4)
    }
    private func add(_ x: String) {
        let s = x.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty, !trip.pack.extra.contains(where: { $0.lowercased() == s.lowercased() }) else { return }
        store.change(nil) { $0.pack.extra.append(s) }
    }
}

/// Раскрытый чемодан: слева мелочи, справа одежда. Левая половина складывается на правую.
struct SuitcaseView: View {
    var things: [Thing]
    var closed: Bool
    var city: String
    var flag: String?
    var fly: Namespace.ID
    @State private var angle = 0.0
    @State private var party = 0
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        GeometryReader { g in
            let w = g.size.width / 2, h = g.size.height - 22
            let left = things.filter { $0.zone != .clothes && $0.zone != .pet }, right = things.filter { $0.zone == .clothes || $0.zone == .pet }
            ZStack(alignment: .topLeading) {
                // Ручка и колёса у той половины, что лежит снизу.
                Capsule().strokeBorder(DS.mut.opacity(0.7), lineWidth: 4).frame(width: 52, height: 26).offset(x: w * 1.5 - 26, y: 0)
                HStack(spacing: w - 74) { ForEach(0..<2, id: \.self) { _ in RoundedRectangle(cornerRadius: 3).fill(DS.mut).frame(width: 16, height: 10) } }.offset(x: w + 21, y: h + 11)
                half(right, w, h, L("Одежда")).offset(x: w, y: 11)
                Fold(angle: angle) { half(left, w, h, L("Мелочи")) } back: { Shell(city: city, flag: flag) }
                    .frame(width: w, height: h).offset(y: 11)
                if party > 0 { Confetti(go: party).frame(width: g.size.width, height: g.size.height).allowsHitTesting(false) }
            }
            .offset(x: closed ? -w / 2 : 0)
        }
        .frame(height: 196)
        .onAppear { angle = closed ? 180 : 0 }
        .onChange(of: closed) {
            withAnimation(calm ? nil : .spring(duration: 0.9, bounce: 0.12).delay(closed ? 0.35 : 0)) { angle = closed ? 180 : 0 }
            if closed, !calm { party += 1 }
        }
        .animation(calm ? nil : .spring(duration: 0.9, bounce: 0.12).delay(closed ? 0.35 : 0), value: closed)
        .accessibilityElement(children: .ignore).accessibilityLabel(closed ? L("Чемодан закрыт") : L("В чемодане: \(things.count)"))
    }

    private func half(_ x: [Thing], _ w: CGFloat, _ h: CGFloat, _ hint: String) -> some View {
        let iw = w - 34, ih = h - 34, s = Self.side(x.count, iw, ih), cols = max(1, Int(iw / s))
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 22).fill(LinearGradient(colors: [Color(0x2C86D8, 0x2A6FB0), Color(0x15559C, 0x173F70)], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: 16).fill(Color(0xEAF2FB, 0x16263C)).padding(7)
            RoundedRectangle(cornerRadius: 16).strokeBorder(Color(0x15559C, 0x5FA5E8, 0.25, 0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 4])).padding(11)
            if x.isEmpty { Text(hint).font(.caption.weight(.semibold)).foregroundStyle(Color(0x15559C, 0x8FC4F5, 0.55, 0.6)).frame(width: w, height: h) }
            ForEach(Array(x.enumerated()), id: \.element.id) { i, t in
                Glyph(name: t.icon, size: s * 0.68).foregroundStyle(Color.tint(t.zone.hex)).matchedGeometryEffect(id: t.id, in: fly)
                    .rotationEffect(.degrees(Double((t.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }) % 25) - 12))
                    .position(x: 17 + (CGFloat(i % cols) + 0.5) * iw / CGFloat(cols), y: 17 + (CGFloat(i / cols) + 0.5) * s).transition(.opacity)
            }
        }
        .frame(width: w, height: h)
    }

    /// Самая крупная клетка, при которой все вещи помещаются.
    static func side(_ n: Int, _ w: CGFloat, _ h: CGFloat) -> CGFloat {
        for c in 4...14 { let s = w / CGFloat(c); if c * Int(h / s) >= n { return s } }
        return w / 14
    }

    private struct Fold<A: View, B: View>: View, Animatable {
        var angle: Double
        @ViewBuilder var front: A
        @ViewBuilder var back: B
        var animatableData: Double { get { angle } set { angle = newValue } }
        var body: some View {
            ZStack { front.opacity(angle < 90 ? 1 : 0); back.scaleEffect(x: -1).opacity(angle < 90 ? 0 : 1) }
                .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), anchor: .trailing, perspective: 0.35)
        }
    }

    private struct Shell: View {
        var city: String
        var flag: String?
        var body: some View {
            ZStack {
                RoundedRectangle(cornerRadius: 22).fill(LinearGradient(colors: [Color(hex: 0x3C97E8), Color(hex: 0x15559C)], startPoint: .topLeading, endPoint: .bottomTrailing))
                HStack(spacing: 15) { ForEach(0..<6, id: \.self) { _ in Capsule().fill(.black.opacity(0.12)).frame(width: 5).overlay(alignment: .trailing) { Capsule().fill(.white.opacity(0.18)).frame(width: 1.5) } } }.padding(.vertical, 14)
                VStack(spacing: 7) {
                    if let flag { Text(flag).font(.system(size: 34)).frame(width: 62, height: 62).background(.white, in: .circle).rotationEffect(.degrees(-8)) }
                    Text(city).font(.footnote.bold()).foregroundStyle(Color(hex: 0x14161B)).lineLimit(1).padding(.horizontal, 10).padding(.vertical, 5).background(DS.sun, in: .rect(cornerRadius: 7)).rotationEffect(.degrees(3))
                }
                .padding(.horizontal, 12)
            }
        }
    }
}

/// Разовая вспышка бумажек. Гаснет сама за полторы секунды.
struct Confetti: View {
    var go: Int
    @State private var start = Date()
    private let colors: [UInt32] = [0xFFCF4D, 0x3C97E8, 0xE8501F, 0x16A35F, 0xD0326A]
    var body: some View {
        TimelineView(.animation(paused: Date().timeIntervalSince(start) > 3)) { t in
            Canvas { c, s in
                let k = t.date.timeIntervalSince(start) - 0.9
                guard k > 0, k < 1.5 else { return }
                for i in 0..<44 {
                    let a = Double(i) * 2.399, v = 90 + Double(i * 37 % 90)
                    let x = s.width / 2 + cos(a) * v * k * 1.5, y = s.height / 2 + sin(a) * v * k - 60 * k + 170 * k * k
                    var d = c
                    d.opacity = 1 - k / 1.5
                    d.translateBy(x: x, y: y); d.rotate(by: .radians(a + k * 6))
                    d.fill(Path(roundedRect: CGRect(x: -4, y: -2.5, width: 8, height: 5), cornerRadius: 1.5), with: .color(Color(hex: colors[i % colors.count])))
                }
            }
        }
        .onChange(of: go, initial: true) { start = Date() }
        .accessibilityHidden(true)
    }
}
