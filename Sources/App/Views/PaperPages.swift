import EventKit
import MapKit
import SwiftUI

// MARK: чип паспорта

struct ChipPage: View {
    @Environment(Store.self) private var store
    @State private var reader = ChipReader()
    @State private var number = ""
    @State private var birth = Date(timeIntervalSince1970: 631_152_000)
    @State private var expires = Date()
    @State private var scanning = false
    @State private var hint: String?
    private static let utc = TimeZone(secondsFromGMT: 0)!

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Чип паспорта")).title()
                if let c = reader.card { result(c) } else {
                    Text(L("В паспорте с таким значком на обложке есть чип. Телефон прочитает с него имя, гражданство, срок и фото. Интернет не нужен, ничего не отправляется, копия паспорта не хранится.")).foregroundStyle(DS.mut)
                    if !ChipReader.available { Text(L("Этот телефон не умеет читать чипы или чтение недоступно в этой сборке.")).font(.footnote).foregroundStyle(DS.bad) }
                    Text(L("Чип откроется, только если знает три строки со страницы с фото.")).font(.footnote).foregroundStyle(DS.mut)
                    if Scanner.available { Button { scanning = true } label: { Label(L("Считать страницу камерой"), systemImage: "doc.viewfinder") }.buttonStyle(Pill(look: number.isEmpty ? .dark : .soft, wide: true)) }
                    if let hint { Text(hint).font(.footnote).foregroundStyle(DS.bad) }
                    VStack(spacing: 0) {
                        HStack { Text(L("Номер паспорта")); Spacer(); TextField("012345678", text: $number).multilineTextAlignment(.trailing).textInputAutocapitalization(.characters).autocorrectionDisabled().font(.system(.subheadline, design: .monospaced)) }.frame(minHeight: 44); Divider()
                        DatePicker(L("Дата рождения"), selection: $birth, displayedComponents: .date).environment(\.timeZone, Self.utc).frame(minHeight: 44); Divider()
                        DatePicker(L("Действует до"), selection: $expires, displayedComponents: .date).environment(\.timeZone, Self.utc).frame(minHeight: 44)
                    }
                    .padding(.horizontal, 13).card()
                    Button { reader.read(key: MRZ.key(number: number, birth: short(birth), expires: short(expires))) } label: { Label(L("Приложить паспорт"), systemImage: "wave.3.right") }.buttonStyle(Pill(look: .dark, wide: true)).disabled(number.count < 6 || !ChipReader.available)
                    if let m = reader.message { Text(m).foregroundStyle(DS.bad) }
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .scrollDismissesKeyboard(.interactively)
        .fullScreenCover(isPresented: $scanning) { Scanner { p in Task { @MainActor in await take(p) } }.ignoresSafeArea() }
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "shot") == "chipdone" { reader.openDemo() } }
        #endif
    }
    private func short(_ d: Date) -> String { String(DayText.text(d, tz: Self.utc).replacingOccurrences(of: "-", with: "").suffix(6)) }
    private func take(_ pages: [UIImage]) async {
        for p in pages { if let m = MRZ.parse(await TextReader.rows(p)) {
            number = m.number.replacingOccurrences(of: "<", with: "")
            let y = Int(m.birth.prefix(2)) ?? 0, now = Int(store.today.dropFirst(2).prefix(2)) ?? 26
            birth = DayText.date("\(y > now ? 19 : 20)\(m.birth.prefix(2))-\(m.birth.dropFirst(2).prefix(2))-\(m.birth.suffix(2))", tz: Self.utc)
            if let e = m.expiresText { expires = DayText.date(e, tz: Self.utc) }
            hint = nil; return
        } }
        hint = L("Две нижние строки не прочитались. Сними страницу ровно и без бликов или впиши данные сам.")
    }
    @ViewBuilder private func result(_ c: ChipCard) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Group { if let d = c.photo, let i = UIImage(data: d) { Image(uiImage: i).resizable().scaledToFill().allowsHitTesting(false) } else { Image(systemName: "person.fill").font(.system(size: 34)).foregroundStyle(DS.mut).frame(maxWidth: .infinity, maxHeight: .infinity).background(DS.fill) } }.frame(width: 92, height: 118).clipShape(.rect(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 8) {
                Text(c.mrz.name).font(.headline)
                if let n = c.mrz.country { Text("\(Atlas.flag(n)) \(Atlas.name(n))") }
                if let e = c.mrz.expiresText { Text(L("Действует до \(DocDate.text(e))")).font(.footnote).foregroundStyle(DS.mut) }
                Label(L("Прочитано с чипа"), systemImage: "checkmark.seal.fill").font(.caption.weight(.semibold)).foregroundStyle(Color.tint(0x16834F))
            }
            Spacer(minLength: 0)
        }
        .padding(13).card()
        Button { store.changeWorld(L("Срок и гражданство записаны")) { w in w.passportExpires = c.mrz.expiresText ?? w.passportExpires; w.citizenship = c.mrz.country ?? w.citizenship } } label: { Label(L("Записать срок и гражданство"), systemImage: "calendar.badge.checkmark") }.buttonStyle(Pill(look: .dark, wide: true))
        Button {
            Task { @MainActor in
                let f = c.photo.flatMap { UIImage(data: $0)?.jpegData(compressionQuality: 0.95) }.flatMap { Media.save($0) }
                store.changeWorld(L("Паспорт путешественника обновлён")) { w in w.name = c.mrz.name; if let f { w.photo = f } }
            }
        } label: { Label(L("Имя и фото в паспорт путешественника"), systemImage: "book.closed.fill") }.buttonStyle(Pill(wide: true))
        Text(L("Номер паспорта и дата рождения не сохраняются.")).font(.caption).foregroundStyle(DS.mut)
    }
}

// MARK: штампы

struct StampsPage: View {
    @Environment(Store.self) private var store
    @State private var scanning = false
    @State private var busy = false
    @State private var found: [Item] = []
    private struct Item: Identifiable { let id = UUID(); var image: UIImage; var code: String?; var date: String?; var place: String? }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Штампы в паспорте")).title()
                if found.isEmpty, !busy {
                    let mine = store.world.marks.filter { $0.value == .been }.keys.sorted().prefix(3)
                    HStack(spacing: -12) { ForEach(Array((mine.count == 3 ? Array(mine) : ["IT", "JP", "TR"]).enumerated()), id: \.offset) { i, c in Stamp(code: c, date: ["2023-06-12", "2024-10-03", "2025-04-21"][i]).rotationEffect(.degrees([-9, 4, 11][i])).offset(y: [6, -8, 8][i]).rise(i * 2) } }
                        .frame(maxWidth: .infinity).frame(height: 148).background(Color(0xF3EFE4, 0x221F18), in: .rect(cornerRadius: 24, style: .continuous)).accessibilityHidden(true)
                }
                HStack(spacing: 8) {
                    if Scanner.available { Button { scanning = true } label: { Label(L("Снять"), systemImage: "camera.viewfinder") }.buttonStyle(Pill(look: .dark, wide: true)) }
                    ScreenshotPicker(title: L("Из фото")) { read($0) }
                }
                if busy { ProgressView().frame(maxWidth: .infinity) }
                ForEach($found) { $x in
                    HStack(alignment: .top, spacing: 12) {
                        Image(uiImage: x.image).resizable().scaledToFill().allowsHitTesting(false).frame(width: 84, height: 104).clipShape(.rect(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 6) {
                            Menu { Picker("", selection: $x.code) { ForEach(Atlas.countries.map(\.i).sorted { Atlas.name($0) < Atlas.name($1) }, id: \.self) { Text("\(Atlas.flag($0)) \(Atlas.name($0))").tag(String?.some($0)) } } } label: { HStack(spacing: 4) { Text(x.code.map { "\(Atlas.flag($0)) \(Atlas.name($0))" } ?? L("Выбери страну")).font(.subheadline.weight(.semibold)); Image(systemName: "chevron.up.chevron.down").font(.caption2) }.foregroundStyle(x.code == nil ? DS.ink : DS.ink) }
                            DatePicker(L("Дата"), selection: Binding(get: { DayText.date(x.date ?? store.today, tz: .gmt) }, set: { x.date = DayText.text($0, tz: .gmt) }), displayedComponents: .date).environment(\.timeZone, .gmt).labelsHidden()
                            if x.date == nil { Text(L("Дата не прочиталась, проверь")).font(.caption).foregroundStyle(DS.bad) }
                            HStack(spacing: 8) {
                                Button(L("Добавить")) { add(x) }.font(.footnote.weight(.semibold)).foregroundStyle(DS.onSolid).padding(.horizontal, 13).frame(minHeight: 32).background(DS.solid, in: .capsule).disabled(x.code == nil).opacity(x.code == nil ? 0.4 : 1)
                                Button(L("Пропустить")) { withAnimation(DS.move) { found.removeAll { $0.id == x.id } } }.font(.footnote).foregroundStyle(DS.mut)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10).card()
                }
                let list = store.world.visits.filter { $0.title == Self.mark }.sorted { $0.from > $1.from }
                if !list.isEmpty {
                    Head(L("Добавлено из штампов"))
                    ScrollView(.horizontal) { HStack(spacing: 14) { ForEach(list) { Stamp(code: $0.code, date: $0.from) } }.padding(12) }.scrollIndicators(.hidden).background(Color(0xF3EFE4, 0x221F18), in: .rect(cornerRadius: 18))
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .fullScreenCover(isPresented: $scanning) { Scanner { read($0) }.ignoresSafeArea() }
    }
    private static var mark: String { L("Штамп в паспорте") }
    private func read(_ pages: [UIImage]) {
        busy = true
        Task { @MainActor in
            let air = Heritage.all(.air).map { (code: $0.w ?? "", name: $0.e, country: $0.c) }
            for p in pages { let f = StampReader.read(await TextReader.rows(p), airports: air); withAnimation(DS.move) { found.append(Item(image: p, code: f.code, date: f.date, place: f.place)) } }
            busy = false
        }
    }
    private func add(_ x: Item) {
        guard let c = x.code else { return }
        let d = x.date ?? store.today
        store.changeWorld(L("Штамп добавлен: \(Atlas.name(c))")) { w in
            // Если поездка в эти дни уже есть, новую не заводим.
            guard !w.visits.contains(where: { $0.code == c && $0.from <= d && d <= $0.to }), !w.past.contains(where: { $0.code == c && $0.from <= d && d <= $0.to }) else { w.marks[c] = .been; return }
            w.visits.append(Visit(code: c, title: Self.mark, from: d, to: d, note: x.place ?? ""))
        }
        withAnimation(DS.move) { found.removeAll { $0.id == x.id } }
    }
}

// MARK: календарь iPhone

struct AgendaPage: View {
    @Environment(Store.self) private var store
    @State private var events: [Event]?
    @State private var denied = false
    @State private var busy: String?
    @State private var added = Set<String>()
    struct Event: Identifiable { var id: String; var title: String; var place: String; var date: String; var minute: Int; var coord: Coord? }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text(L("Места из календаря")).title()
                if denied {
                    Text(L("Нет доступа к календарю. Разреши его в Настройках iPhone: Приложения, Daleko, Календари.")).foregroundStyle(DS.mut)
                    Button(L("Открыть Настройки")) { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.buttonStyle(Pill(wide: true))
                } else if let events {
                    if events.isEmpty { Blank(icons: [("calendar", 0xE8501F), ("mappin.slash", 0x50555E), ("fork.knife", 0xA34A06)], hex: 0xE8501F, title: L("Событий с адресом нет"), text: L("Добавь адрес ужину или концерту в календаре, и событие появится здесь.")) }
                    ForEach(events) { e in
                        HStack(spacing: 11) {
                            VStack(spacing: 0) { Text("\(DayText.parts(e.date).2)").font(.headline); Text(MonthText.title(String(e.date.prefix(7))).prefix(3).lowercased()).font(.caption2).foregroundStyle(DS.mut) }.frame(width: 38)
                            VStack(alignment: .leading, spacing: 1) { Text(e.title).font(.subheadline.weight(.medium)).lineLimit(1); Text("\(Fmt.time(e.minute)), \(e.place)").font(.caption).foregroundStyle(DS.mut).lineLimit(2) }
                            Spacer(minLength: 4)
                            if busy == e.id { ProgressView() } else if added.contains(e.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.tint(0x16834F)) } else { Button { add(e) } label: { Image(systemName: "plus").font(.footnote.bold()).foregroundStyle(DS.onSolid).frame(width: 32, height: 32).background(DS.solid, in: .circle).contentShape(Rectangle().inset(by: -6)) }.accessibilityLabel(L("Добавить")) }
                        }
                        .padding(11).card(20)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        sample(L("В календаре"), "calendar", L("Ужин у моря"), L("20:00, Passeig de Joan de Borbó 35"))
                        Image(systemName: "arrow.down").font(.footnote.bold()).foregroundStyle(DS.accent).frame(width: 40, height: 26).padding(.leading, 13)
                        sample(L("В плане дня"), "fork.knife", L("Ужин у моря"), L("20:00, на карте и с маршрутом"))
                    }
                    .padding(.vertical, 6).card(24).accessibilityElement(children: .combine)
                    Button { load() } label: { Label(L("Показать события"), systemImage: "calendar") }.buttonStyle(Pill(look: .dark, wide: true))
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .onAppear { if EKEventStore.authorizationStatus(for: .event) == .fullAccess { load() } }
    }
    /// Пример: событие и то, чем оно станет.
    private func sample(_ tag: String, _ icon: String, _ a: String, _ b: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.body.weight(.semibold)).frame(width: 40, height: 40).background(DS.fill, in: .rect(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 1) { Text(a).font(.subheadline.weight(.semibold)); Text(b).font(.caption).foregroundStyle(DS.mut).lineLimit(1) }
            Spacer(minLength: 4)
            Text(tag).font(.caption2.weight(.semibold)).foregroundStyle(DS.mut)
        }
        .padding(.horizontal, 13).padding(.vertical, 6)
    }
    private func load() {
        Task { @MainActor in
            let s = EKEventStore()
            guard (try? await s.requestFullAccessToEvents()) == true else { denied = true; return }
            let now = Date(), end = now.addingTimeInterval(365 * 86400)
            events = s.events(matching: s.predicateForEvents(withStart: now.addingTimeInterval(-86400), end: end, calendars: nil)).compactMap { e in
                // Ссылка на звонок тоже лежит в поле «Место», её пропускаем.
                guard let p = e.location?.trimmingCharacters(in: .whitespacesAndNewlines), p.count > 3, !p.contains("://") else { return nil }
                let tz = e.timeZone ?? .current, g = e.structuredLocation?.geoLocation?.coordinate
                return Event(id: (e.eventIdentifier ?? "") + "\(e.startDate.timeIntervalSince1970)", title: e.title ?? "", place: p.replacingOccurrences(of: "\n", with: ", "), date: DayText.text(e.startDate, tz: tz), minute: DayText.minute(e.startDate, tz: tz), coord: g.map { Coord(lat: $0.latitude, lon: $0.longitude) })
            }
        }
    }
    private func add(_ e: Event) {
        guard let t = store.trip else { return }
        busy = e.id
        Task { @MainActor in
            defer { busy = nil }
            var p: Place?
            if let c = e.coord { p = Place(name: e.title, kind: ((try? await PlaceSearch.places(e.place, near: c)) ?? []).first?.kind ?? .other, coord: c, address: e.place) } else if var x = ((try? await PlaceSearch.anywhere(e.place)) ?? []).first { x.name = e.title; x.address = e.place; p = x }
            guard let p else { store.toast = Toast(text: L("Адрес не нашёлся на карте"), undo: false); return }
            store.savePlaces([p])
            if let d = t.dayIndex(ofDate: e.date) { _ = store.plan(p, day: d) }
            added.insert(e.id)
        }
    }
}

// MARK: знакомство

/// Первый запуск: карта собирается из фото, пока глобус поворачивается.
struct WelcomePage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var look = Globe.Look(lat: 20, lon: -40, zoom: 1)
    @State private var lit: [String: Mark] = [:]
    @State private var stage = 0
    @State private var denied = false
    private let lib = Library.shared
    var body: some View {
        let codes = found
        ZStack {
            RadialGradient(colors: [Color(hex: 0x1F2229), Color(hex: 0x0A0A0C)], center: .init(x: 0.5, y: 0.3), startRadius: 0, endRadius: 520).ignoresSafeArea()
            VStack(spacing: 16) {
                GeometryReader { g in GlobeCanvas(look: look, marks: lit, center: CGPoint(x: g.size.width / 2, y: g.size.height / 2), radius: min(g.size.width * 0.37, g.size.height * 0.42), pin: nil, lights: true) }.padding(.horizontal, -24)
                Group {
                    switch stage {
                    case 0:
                        VStack(spacing: 8) { Text(L("Твоя карта уже в телефоне")).font(.title2.bold()).multilineTextAlignment(.center); Text(L("Снимки помнят, где ты был. Daleko соберёт из них страны, города и поездки прямо на телефоне. Ничего не отправляется.")).font(.subheadline).opacity(0.75).multilineTextAlignment(.center) }
                        if denied { Text(L("Нет доступа к фото. Разреши его в Настройках iPhone: Приложения, Daleko, Фото.")).font(.footnote).foregroundStyle(Color(hex: 0xFFB4BF)).multilineTextAlignment(.center) }
                        Button { go() } label: { Label(L("Собрать из фото"), systemImage: "photo.stack.fill") }.buttonStyle(Pill(look: .white, wide: true))
                        HStack(spacing: 8) {
                            Button(L("Отметить самому")) { seen(); ui.page = .countries }.buttonStyle(Pill(look: .clear, wide: true))
                            Button(L("Осмотреться")) { seen(); dismiss() }.buttonStyle(Pill(look: .clear, wide: true))
                        }
                    case 1:
                        Text("\(Int((lib.progress ?? 0) * 100))%").font(.face(46, .bold)).monospacedDigit().contentTransition(.numericText())
                        Text(L("Читаю даты и места")).font(.subheadline).opacity(0.75)
                    default:
                        Text(codes.isEmpty ? L("Снимков с геометками из других стран не нашлось.") : "\(Fmt.plural(codes.count, L("страна"), L("страны"), L("стран"))), \(Fmt.plural(lib.towns.filter { !$0.passing }.count, L("город"), L("города"), L("городов")))").font(.title2.bold()).multilineTextAlignment(.center)
                        if !codes.isEmpty { Text(codes.map(Atlas.flag).joined(separator: " ")).font(.title3).lineLimit(2) }
                        if let h = lib.homeTown.flatMap({ Cities.shared.byKey($0) }) { Text(L("Дом: \(h.name). Поменять можно в настройках.")).font(.footnote).opacity(0.75) }
                        Button(L("Открыть мою карту")) { save() }.buttonStyle(Pill(look: .white, wide: true))
                    }
                }
                .foregroundStyle(.white)
            }
            .padding(.horizontal, 22).padding(.top, 30).padding(.bottom, 22)
        }
        .environment(\.colorScheme, .dark)
        .interactiveDismissDisabled(stage == 1)
        .task { while !Task.isCancelled, !calm, stage < 2 { try? await Task.sleep(for: .milliseconds(33)); look.lon += 0.35 } }
        .sensoryFeedback(.impact(weight: .light), trigger: lit.count)
        #if DEBUG
        .onAppear { if lib.demo { finish() } }
        #endif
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
            if let f = c.first, let p = Atlas.byCode[f]?.coord { withAnimation(calm ? nil : .easeInOut(duration: 1.2)) { look = .init(lat: p.lat * 0.8, lon: p.lon, zoom: 1.5) } }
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
        ui.tab = .world
        dismiss()
    }
}
