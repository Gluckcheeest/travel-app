import SwiftUI

/// Первый запуск: страны из снимков, дом, паспорт и первая поездка. Каждый шаг можно пропустить, аккаунт не нужен.
struct WelcomePage: View {
    enum Step: Int, CaseIterable { case photos, home, passport, trip }
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var look = Globe.Look(lat: 20, lon: -40, zoom: 1)
    @State private var lit: [String: Mark] = [:]
    @State private var step = Step.photos
    /// Шаг со снимками: спросить, читать, показать.
    @State private var stage = 0
    @State private var denied = false
    @State private var text = ""
    @State private var towns: [Town] = []
    private let lib = Library.shared

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(hex: 0x1F2229), Color(hex: 0x0A0A0C)], center: .init(x: 0.5, y: 0.3), startRadius: 0, endRadius: 520).ignoresSafeArea()
            VStack(spacing: 14) {
                HStack(spacing: 6) {
                    ForEach(Step.allCases, id: \.self) { s in Capsule().fill(.white.opacity(s.rawValue <= step.rawValue ? 0.95 : 0.2)).frame(width: s == step ? 30 : 14, height: 5) }
                    Spacer()
                    if stage != 1 { Button(step == .trip ? L("Закрыть") : L("Пропустить")) { skip() }.font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.75)).frame(minHeight: 44).contentShape(.rect) }
                }
                .frame(height: 44).accessibilityElement(children: .contain)
                GeometryReader { g in GlobeCanvas(look: look, marks: lit, center: CGPoint(x: g.size.width / 2, y: g.size.height / 2), radius: min(g.size.width * 0.37, g.size.height * 0.42), pin: step == .photos ? nil : store.world.home?.coord, lights: true) }.padding(.horizontal, -24).frame(minHeight: 60)
                Group {
                    switch step {
                    case .photos: photos
                    case .home: home
                    case .passport: passport
                    case .trip: trip
                    }
                }
                .foregroundStyle(.white)
                .transition(calm ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
            }
            .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 22)
        }
        .environment(\.colorScheme, .dark)
        .interactiveDismissDisabled()
        .task { while !Task.isCancelled, !calm, step == .photos, stage < 2 { try? await Task.sleep(for: .milliseconds(33)); look.lon += 0.35 } }
        .sensoryFeedback(.impact(weight: .light), trigger: lit.count).sensoryFeedback(.selection, trigger: step)
        .onAppear {
            #if DEBUG
            let s = UserDefaults.standard.string(forKey: "shot") ?? ""
            if s.hasPrefix("hello"), let n = Int(s.dropFirst(5)), n > 0 { step = Step(rawValue: n - 1) ?? .photos; fly(); lit = store.world.all(store.trips, today: store.today) } else if lib.demo { finish() }
            #endif
        }
    }

    // MARK: снимки

    @ViewBuilder private var photos: some View {
        let codes = found
        VStack(spacing: 14) {
            switch stage {
            case 0:
                head(L("Твоя карта уже в телефоне"), L("Снимки помнят, где ты был. Daleko соберёт из них страны, города и поездки прямо на телефоне, никуда их не отправляя."))
                if denied { Text(L("Нет доступа к фото. Разреши его в Настройках iPhone: Приложения, Daleko, Фото.")).font(.footnote).foregroundStyle(Color(hex: 0xFFB4BF)).multilineTextAlignment(.center) }
                Button { go() } label: { Label(L("Собрать из фото"), systemImage: "photo.stack.fill") }.buttonStyle(Pill(look: .white, wide: true))
                Button(L("Отмечу страны сам")) { next() }.buttonStyle(Pill(look: .clear, wide: true))
            case 1:
                Text("\(Int((lib.progress ?? 0) * 100))%").font(.face(46, .bold)).monospacedDigit().contentTransition(.numericText())
                Text(L("Читаю даты и места")).font(.subheadline).opacity(0.75).padding(.bottom, 40)
            default:
                Text(codes.isEmpty ? L("Снимков с геометками из других стран не нашлось.") : "\(Fmt.plural(codes.count, L("страна"), L("страны"), L("стран"))), \(Fmt.plural(lib.towns.filter { !$0.passing }.count, L("город"), L("города"), L("городов"))), \(Fmt.plural(lib.outings.count, L("поездка"), L("поездки"), L("поездок")))").font(.title2.bold()).multilineTextAlignment(.center)
                if !codes.isEmpty { Text(codes.map(Atlas.flag).joined(separator: " ")).font(.title3).lineLimit(2) }
                Button(L("Дальше")) { save(); next() }.buttonStyle(Pill(look: .white, wide: true))
            }
        }
    }
    private func head(_ a: String, _ b: String) -> some View { VStack(spacing: 6) { Text(a).font(.title2.bold()).multilineTextAlignment(.center); Text(b).font(.subheadline).opacity(0.75).multilineTextAlignment(.center) }.fixedSize(horizontal: false, vertical: true) }

    // MARK: дом

    private var home: some View {
        VStack(spacing: 12) {
            head(store.world.home.map { L("Дом: \($0.name)?") } ?? L("Где твой дом?"), L("От него считаются километры, а дни дома не попадают в поездки."))
            TextField(L("Другой город"), text: $text).autocorrectionDisabled().field("magnifyingglass")
            if !towns.isEmpty {
                VStack(spacing: 0) { ForEach(towns.prefix(4)) { t in
                    Button { store.changeWorld(nil) { $0.home = Home(name: t.name, code: t.code, coord: t.coord) }; text = ""; towns = []; fly() } label: {
                        HStack(spacing: 12) { Text(Atlas.flag(t.code)).font(.title3); VStack(alignment: .leading, spacing: 0) { Text(t.name).font(.subheadline.weight(.semibold)); Text(Atlas.name(t.code)).font(.caption).opacity(0.65) }; Spacer() }.frame(minHeight: 46).contentShape(.rect)
                    }
                    .buttonStyle(Press())
                } }
                .padding(.horizontal, 14).background(.white.opacity(0.08), in: .rect(cornerRadius: 20, style: .continuous))
            }
            Button(L("Дальше")) { next() }.buttonStyle(Pill(look: .white, wide: true)).disabled(store.world.home == nil).opacity(store.world.home == nil ? 0.4 : 1)
        }
        .task(id: text) {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let q = text, r = await Task.detached(priority: .userInitiated) { Cities.shared.find(q, limit: 4) }.value
            if !Task.isCancelled { withAnimation(DS.quick) { towns = r } }
        }
    }

    // MARK: гражданство

    @State private var landing = false
    private func citizen(_ c: String) { withAnimation(DS.move) { store.changeWorld(nil) { $0.citizenship = c; if Schengen.zone.contains(c) || Schengen.eu.contains(c) { $0.euStatus = true } }; text = "" } }
    private var passport: some View {
        let w = store.world
        return VStack(spacing: 12) {
            head(w.citizenship.map { "\(Atlas.flag($0)) \(Atlas.name($0))" } ?? L("Какой у тебя паспорт?"), L("Нужен, чтобы считать дни и подсказывать про въезд. Номер не спрашиваю."))
            if w.citizenship == nil || !text.isEmpty {
                // Сначала страна, где телефон живёт, а полный список открывается отдельно.
                let here = Locale.current.region?.identifier ?? ""
                LandPicker(text: $text, extra: Atlas.passports.contains(here) ? [here] : [], count: 4, codes: Atlas.passports.filter { $0 != here }) { citizen($0) }
                Button(L("Все страны")) { landing = true }.buttonStyle(Pill(look: .clear)).sheet(isPresented: $landing) { LandSheet(title: L("Гражданство"), on: w.citizenship) { citizen($0) } }
            } else {
                Button(L("Другая страна")) { withAnimation(DS.move) { store.changeWorld(nil) { $0.citizenship = nil } } }.buttonStyle(Pill(look: .clear))
                Toggle(isOn: Binding(get: { w.euStatus }, set: { v in store.changeWorld(nil) { $0.euStatus = v } })) { VStack(alignment: .leading, spacing: 1) { Text(L("Есть паспорт или ВНЖ ЕС")).font(.subheadline.weight(.semibold)); Text(L("Тогда счётчик 90 из 180 не нужен")).font(.caption).opacity(0.65) } }
                    .toggleStyle(Switch()).padding(.horizontal, 16).frame(minHeight: 62).background(.white.opacity(0.08), in: .rect(cornerRadius: 20, style: .continuous))
            }
            Button(L("Дальше")) {
                // Гость в Европе: счётчик Шенгена нужен почти наверняка.
                if w.citizenship != nil, !w.euStatus, w.limits.isEmpty { store.changeWorld(nil) { $0.limits = [StayRule(code: StayRule.schengen, days: 90, window: 180)] } }
                next()
            }
            .buttonStyle(Pill(look: .white, wide: true)).disabled(w.citizenship == nil).opacity(w.citizenship == nil ? 0.4 : 1)
        }
    }

    // MARK: первая поездка

    private var trip: some View {
        VStack(spacing: 14) {
            head(L("Куда летим?"), L("Выбери город и даты, а план, погода и карта соберутся вокруг них."))
            Button { seen(); ui.page = .newTrip } label: { Label(L("Создать поездку"), systemImage: "airplane.departure") }.buttonStyle(Pill(look: .white, wide: true))
            HStack(spacing: 8) {
                Button(L("Готовый маршрут")) { seen(); ui.page = .guides }.buttonStyle(Pill(look: .clear, wide: true))
                Button(L("Мой мир")) { seen(); ui.tab = .world; dismiss() }.buttonStyle(Pill(look: .clear, wide: true))
            }
        }
    }

    // MARK: ход

    private func next() {
        guard let n = Step(rawValue: step.rawValue + 1) else { return }
        text = ""; withAnimation(calm ? nil : DS.move) { step = n }
        if n != .passport { fly() }
    }
    private func skip() { if step == .trip { seen(); dismiss() } else { next() } }
    private func fly() {
        guard let h = store.world.home?.coord else { return }
        withAnimation(calm ? nil : .easeInOut(duration: 1.2)) { look = .init(lat: h.lat * 0.85, lon: h.lon, zoom: step == .trip ? 1 : 1.12) }
    }
    private var found: [String] {
        var n: [String: Int] = [:]
        for t in lib.towns { n[t.code, default: 0] += t.count }
        return n.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
    }
    private func seen() { UserDefaults.standard.set(true, forKey: "welcomed") }
    private func go() {
        Task { @MainActor in
            guard await lib.ask() else { denied = true; return }
            withAnimation(DS.move) { stage = 1 }
            await lib.scan()
            finish()
        }
    }
    /// Страны загораются по одной.
    private func finish() {
        withAnimation(DS.move) { stage = 2 }
        let c = found
        Task { @MainActor in
            if let f = c.first, let p = Atlas.byCode[f]?.coord { withAnimation(calm ? nil : .easeInOut(duration: 1.2)) { look = .init(lat: p.lat * 0.8, lon: p.lon, zoom: 1.12) } }
            for x in c.prefix(40) { try? await Task.sleep(for: .milliseconds(calm ? 0 : 160)); lit[x] = .been }
        }
    }
    private func save() {
        seen()
        let home = lib.homeTown.flatMap { Cities.shared.byKey($0) }
        store.changeWorld(nil) { w in
            for c in found where w.marks[c] == nil { w.marks[c] = .been }
            if w.home == nil, let h = home { w.home = Home(name: h.name, code: h.code, coord: h.coord) }
        }
    }
}
