import AVFoundation
import SwiftUI

struct ToolsGrid: View {
    @Environment(UIState.self) private var ui
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Под рукой")).font(.headline).padding(.top, 6)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), alignment: .center, spacing: 12) {
                ForEach(Tool.handy) { t in
                    Button { ui.page = .tool(t) } label: {
                        VStack(spacing: 6) {
                            Image(systemName: t.icon).font(.title3.weight(.semibold)).foregroundStyle(Color(hex: t.color)).frame(width: 54, height: 54).background(Color(hex: t.color).opacity(0.12), in: .rect(cornerRadius: 18))
                            Text(t.title).font(.caption2.weight(.semibold)).foregroundStyle(DS.ink).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity).contentShape(.rect)
                    }
                    .buttonStyle(Press())
                }
            }
        }
    }
}

struct ToolPage: View {
    var tool: Tool
    @Environment(Store.self) private var store
    var body: some View {
        if tool == .guide, let t = store.trip { GuidePage(trip: t) } else {
            ScrollView {
                Group {
                    if let t = store.trip {
                        switch tool {
                        case .guide: EmptyView()
                        case .sos: SOSPage(trip: t)
                        case .entry: EntryRulesPage(trip: t)
                        case .pack: PackingPage(trip: t)
                        case .menu: MenuPage(trip: t)
                        case .planB: PlanBPage(trip: t)
                        case .polls: PollsPage(trip: t)
                        case .blog: BlogPage(trip: t)
                        case .pet: PetPage(trip: t)
                        case .importer: ImportPage(trip: t)
                        case .share: SharePage(trip: t)
                        case .photos: PhotoTripsPage()
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 30).padding(.bottom, 30)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

struct SourceLink: View {
    var title: String
    var url: String
    var body: some View {
        if let u = URL(string: url) {
            Link(destination: u) { HStack(spacing: 6) { Image(systemName: "checkmark.seal.fill"); Text(title).underline().multilineTextAlignment(.leading); Image(systemName: "arrow.up.right").font(.caption2.bold()) }.font(.footnote.weight(.semibold)).foregroundStyle(DS.blue).frame(minHeight: 36) }
        }
    }
}

struct Note: View {
    var text: String
    var icon = "info.circle.fill"
    var bad = false
    var body: some View {
        Label { Text(text).font(.subheadline) } icon: { Image(systemName: icon) }
            .foregroundStyle(bad ? DS.bad : Color(hex: 0x155FB3)).padding(14).frame(maxWidth: .infinity, alignment: .leading).background(bad ? DS.badBG : Color(hex: 0xE6F1FC), in: .rect(cornerRadius: 20))
    }
}

@MainActor
enum Speaker {
    private static let s = AVSpeechSynthesizer()
    static func say(_ t: String, _ lang: String) {
        let u = AVSpeechUtterance(string: t)
        u.voice = AVSpeechSynthesisVoice(language: Phrase.voice[lang] ?? "en-GB")
        u.rate = 0.45
        s.stopSpeaking(at: .immediate); s.speak(u)
    }
}

struct PhraseRow: View {
    var phrase: Phrase
    var lang: String
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) { Text(phrase.text(lang)).font(.title3.weight(.semibold)); Text(phrase.own).font(.footnote).foregroundStyle(DS.mut) }
            Spacer()
            Button { Speaker.say(phrase.text(lang), lang) } label: { Image(systemName: "speaker.wave.2.fill").foregroundStyle(DS.blue).frame(width: 48, height: 48).background(DS.fill, in: .circle) }.buttonStyle(Press()).accessibilityLabel(L("Произнести"))
        }
        .padding(.vertical, 4)
    }
}

// MARK: SOS

struct SOSPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var number = ""
    @State private var address = ""
    @State private var embassy: [Place] = []
    @State private var searching = false
    @State private var asked = false

    var body: some View {
        let info = Emergency.info(trip.code), lang = Phrase.lang(trip.code), main = trip.sos ?? info?.main
        VStack(alignment: .leading, spacing: 16) {
            Text("SOS\(trip.code.map { ", " + Atlas.name($0) } ?? "")").title()
            if let main {
                Button { call(main) } label: {
                    HStack { VStack(alignment: .leading, spacing: 0) { Text(main).font(.system(size: 60, weight: .bold, design: .rounded)); Text(L("Скорая, полиция, пожарные")).font(.callout.weight(.semibold)) }; Spacer(); Image(systemName: "phone.fill").font(.largeTitle) }
                        .foregroundStyle(.white).padding(20).background(Color(hex: 0xC4213A), in: .rect(cornerRadius: 28))
                }
                .buttonStyle(Press()).accessibilityLabel(L("Позвонить \(main)"))
            } else {
                Note(text: L("Номер для этой страны не проверен. Узнай его на официальном сайте страны или в отеле и впиши здесь до поездки."), icon: "exclamationmark.triangle.fill", bad: true)
            }
            if let info, !info.more.isEmpty { HStack(spacing: 8) { ForEach(info.more, id: \.1) { n, p in Button { call(p) } label: { VStack(spacing: 0) { Text(p).font(.title2.bold()); Text(n).font(.caption) }.foregroundStyle(DS.ink).frame(maxWidth: .infinity, minHeight: 64).background(DS.fill, in: .rect(cornerRadius: 20)) }.buttonStyle(Press()) } } }
            if let info, trip.sos == nil { SourceLink(title: L("\(info.source), проверено \(Emergency.checked)"), url: info.url) }
            HStack {
                TextField(main == nil ? L("Номер экстренной службы") : L("Свой номер, если нужен другой"), text: $number).keyboardType(.phonePad)
                Button(L("Сохранить")) { let n = number.filter { "+0123456789".contains($0) }; store.change(L("Номер сохранён")) { $0.sos = n.isEmpty ? nil : n } }.fontWeight(.semibold).frame(minHeight: 44)
            }
            .padding(.horizontal, 16).background(DS.fill, in: .rect(cornerRadius: 18))
            Text(L("Показать таксисту")).font(.headline).padding(.top, 6)
            VStack(alignment: .leading, spacing: 6) {
                Text(Phrase.taxi.text(lang)).font(.title3)
                Text(address.isEmpty ? L("Впиши адрес ниже") : address).font(.title.bold()).textSelection(.enabled)
            }
            .foregroundStyle(DS.ink).padding(20).frame(maxWidth: .infinity, alignment: .leading).background(DS.sun, in: .rect(cornerRadius: 26))
            HStack { Button { Speaker.say(Phrase.taxi.text(lang) + " " + address, lang) } label: { Label(L("Произнести"), systemImage: "speaker.wave.2.fill") }.buttonStyle(Pill(wide: true)) }
            TextField(L("Адрес отеля на местном языке"), text: $address, axis: .vertical).padding(16).background(DS.fill, in: .rect(cornerRadius: 18))
                .onChange(of: address) { saveAddress() }
            ForEach([Phrase.help, .doctor]) { PhraseRow(phrase: $0, lang: lang) }
            Text(L("Посольство")).font(.headline).padding(.top, 6)
            Menu { ForEach(Atlas.un.sorted { Atlas.name($0) < Atlas.name($1) }, id: \.self) { c in Button(Atlas.name(c)) { store.changeWorld(nil) { $0.citizenship = c }; embassy = []; asked = false } } } label: {
                HStack { Text(L("Гражданство")); Spacer(); Text(store.world.citizenship.map(Atlas.name) ?? L("Выбрать")).foregroundStyle(DS.blue) }.foregroundStyle(DS.ink).padding(.horizontal, 16).frame(minHeight: 52).background(DS.fill, in: .rect(cornerRadius: 18))
            }
            if let c = store.world.citizenship {
                Button { find(c) } label: { Label(searching ? L("Ищу") : L("Найти ближайшее"), systemImage: "magnifyingglass") }.buttonStyle(Pill(wide: true)).disabled(searching)
                ForEach(embassy) { p in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(p.name).font(.callout.bold()); Text(p.address).font(.footnote).foregroundStyle(DS.mut)
                        HStack { if let n = p.phone { Button { call(n) } label: { Label(L("Позвонить"), systemImage: "phone.fill") }.buttonStyle(Pill(wide: true)) }; Button { Directions.open(p, walk: false) } label: { Label(L("Маршрут"), systemImage: "location.north.fill") }.buttonStyle(Pill(wide: true)) }
                    }
                    .padding(14).card()
                }
                if asked, embassy.isEmpty, !searching { Text(L("Рядом не нашлось.")).foregroundStyle(DS.mut) }
                if !embassy.isEmpty { Text(L("Это данные Apple Карт. Телефон сверь на сайте министерства.")).font(.footnote).foregroundStyle(DS.mut) }
                if let u = Emergency.ministries[c] { SourceLink(title: L("Министерство иностранных дел"), url: u) }
            }
        }
        .onAppear {
            number = trip.sos ?? ""
            address = UserDefaults.standard.string(forKey: "hotel-\(trip.id)") ?? trip.hotels.first.flatMap { trip.place($0.placeID)?.address } ?? trip.places.first { $0.kind == .stay }?.address ?? ""
        }
    }
    private func saveAddress() { UserDefaults.standard.set(address, forKey: "hotel-\(trip.id)") }
    private func call(_ n: String) { if let u = URL(string: "tel:" + n.filter { "+0123456789".contains($0) }) { openURL(u) } }
    private func find(_ c: String) {
        searching = true
        Task { @MainActor in
            let n = Locale(identifier: "en_US").localizedString(forRegionCode: c) ?? c
            embassy = Array(((try? await PlaceSearch.far("Embassy of \(n)", near: trip.center)) ?? []).sorted { Planner.distance($0.coord, trip.center) < Planner.distance($1.coord, trip.center) }.prefix(3))
            searching = false; asked = true
        }
    }
}

// MARK: въезд

struct DayField: View {
    var title: String
    @Binding var date: String?
    private static let utc = TimeZone(secondsFromGMT: 0)!
    var body: some View {
        HStack {
            Text(title); Spacer()
            if let d = date {
                DatePicker(title, selection: Binding(get: { DayText.date(d, tz: Self.utc) }, set: { date = DayText.text($0, tz: Self.utc) }), displayedComponents: .date).labelsHidden().environment(\.timeZone, Self.utc)
            } else { Button(L("Указать")) { date = DayText.text(Date(), tz: Self.utc) }.fontWeight(.semibold) }
        }
        .frame(minHeight: 52)
    }
}

struct EntryRulesPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @State private var on: String?
    private static var checked: String { L("проверено 25 декабря 2026") }

    var body: some View {
        let w = store.world, end = trip.dateText(ofDay: trip.days.count - 1), code = trip.code ?? "", eu = Schengen.zone.contains(code) || Schengen.eu.contains(code)
        VStack(alignment: .leading, spacing: 16) {
            Text(L("Въезд\(trip.code.map { ": " + Atlas.name($0) } ?? "")")).title()
            Toggle(isOn: Binding(get: { w.euStatus }, set: { v in store.changeWorld(nil) { $0.euStatus = v } })) { VStack(alignment: .leading, spacing: 1) { Text(L("Паспорт, ВНЖ или виза D страны ЕС")).font(.callout.weight(.semibold)); Text(L("Тогда правило 90/180 не действует")).font(.footnote).foregroundStyle(DS.mut) } }.tint(Color(hex: 0x16A35F)).padding(16).card()
            if !w.euStatus { counter(w) }
            Text(L("Паспорт")).font(.headline).padding(.top, 6)
            VStack(spacing: 0) {
                DayField(title: L("Выдан"), date: Binding(get: { w.passportIssued }, set: { v in store.changeWorld(nil) { $0.passportIssued = v } }))
                Divider()
                DayField(title: L("Действует до"), date: Binding(get: { w.passportExpires }, set: { v in store.changeWorld(nil) { $0.passportExpires = v } }))
            }
            .padding(.horizontal, 16).card()
            if !trip.undated, w.passportIssued != nil || w.passportExpires != nil {
                let p = Passport.check(issued: w.passportIssued, expires: w.passportExpires, start: trip.start, end: end)
                if p.contains(.expired) { Note(text: L("Паспорт кончается раньше, чем поездка."), icon: "exclamationmark.triangle.fill", bad: true) }
                if eu, !w.euStatus {
                    ForEach(Array(p.enumerated()), id: \.offset) { _, x in
                        if case .expiresEarly(let d) = x { Note(text: L("Для ЕС паспорт должен действовать ещё 3 месяца после выезда: до \(DocDate.text(d))."), icon: "exclamationmark.triangle.fill", bad: true) }
                        if x == .tooOld { Note(text: L("Для ЕС паспорт должен быть выдан не раньше чем за 10 лет до въезда."), icon: "exclamationmark.triangle.fill", bad: true) }
                    }
                    if p.isEmpty { Note(text: L("По срокам паспорт подходит для ЕС."), icon: "checkmark.circle.fill") }
                }
            }
            if eu {
                SourceLink(title: L("Паспорт для въезда в ЕС, \(Self.checked)"), url: "https://europa.eu/youreurope/citizens/travel/entry-exit/non-eu-nationals/index_en.htm")
                Note(text: L("С 10 апреля 2026 вместо штампов въезд и выезд записывает система EES: фото лица и отпечатки. Для безвизовых путешественников ЕС готовит разрешение ETIAS. Перед поездкой проверь, началось ли оно."))
                SourceLink(title: L("EES и ETIAS, сайт ЕС"), url: "https://travel-europe.europa.eu/")
            }
            Text(L("Виза")).font(.headline).padding(.top, 6)
            Text(L("Ответ зависит от гражданства и меняется, поэтому приложение не угадывает. Проверь на сайте посольства и отметь здесь.")).font(.subheadline).foregroundStyle(DS.mut)
            ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(VisaCheck.Answer.allCases, id: \.self) { a in Chip(title: Lang.word(a.rawValue), on: trip.visa?.answer == a) { store.change(nil) { $0.visa = trip.visa?.answer == a ? nil : VisaCheck(answer: a, source: trip.visa?.source ?? "", date: DayText.text(store.now, tz: .current)) } } } }.padding(.horizontal, 18) }.scrollIndicators(.hidden).padding(.horizontal, -18)
            if let v = trip.visa {
                TextField(L("Ссылка на источник"), text: Binding(get: { v.source }, set: { s in store.change(nil) { $0.visa?.source = s } })).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().padding(16).background(DS.fill, in: .rect(cornerRadius: 18))
                let age = DayText.days(from: v.date, to: DayText.text(store.now, tz: .current))
                if v.source.isEmpty { Note(text: L("Добавь ссылку, чтобы потом было на что опереться.")) } else if age > 30 { Note(text: L("Проверено \(DocDate.text(v.date)), больше месяца назад. Проверь ещё раз."), icon: "exclamationmark.triangle.fill", bad: true) } else { Label(L("Проверено \(DocDate.text(v.date))"), systemImage: "checkmark.seal.fill").font(.footnote.weight(.semibold)).foregroundStyle(Color(hex: 0x16834F)) }
            }
            if let c = trip.code, let slug = Locale(identifier: "en_US").localizedString(forRegionCode: c)?.lowercased().replacingOccurrences(of: " ", with: "-") {
                SourceLink(title: L("Правила въезда на GOV.UK (для британцев, но с адресами ведомств)"), url: "https://www.gov.uk/foreign-travel-advice/\(slug)/entry-requirements")
            }
        }
        .onAppear { if on == nil { on = trip.undated ? store.today : max(trip.start, store.today) } }
    }

    @ViewBuilder private func counter(_ w: World) -> some View {
        let date = on ?? (trip.undated ? store.today : trip.start), r = Schengen.check(w.stays, on: date)
        let bad = r.firstOver != nil || r.canStay == 0
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(Color(hex: 0xE9EBEE), lineWidth: 10)
                    Circle().trim(from: 0, to: min(1, Double(r.used) / 90)).stroke(bad ? DS.bad : r.used > 75 ? Color(hex: 0xE07A10) : Color(hex: 0x16A35F), style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90))
                    VStack(spacing: -2) { Text("\(r.used)").font(.title2.bold()); Text(L("из 90")).font(.caption2).foregroundStyle(DS.mut) }
                }
                .frame(width: 84, height: 84).padding(5)
                VStack(alignment: .leading, spacing: 3) {
                    if let o = r.firstOver { Text(L("Лимит превышен")).font(.headline).foregroundStyle(DS.bad); Text(L("Первый лишний день: \(DocDate.text(o))")).font(.subheadline) } else if r.canStay == 0 { Text(L("Въезд недоступен")).font(.headline).foregroundStyle(DS.bad); Text(L("Дни кончились, выбери дату позже")).font(.subheadline) } else {
                        Text(L("Можно пробыть \(Fmt.plural(r.canStay, L("день"), L("дня"), L("дней")))")).font(.headline); if let u = r.until { Text(L("если въехать в эту дату: до \(DocDate.text(u))")).font(.subheadline).foregroundStyle(DS.mut) }
                    }
                }
            }
            DayField(title: L("Въезд"), date: $on)
        }
        .padding(16).card()
        HStack { Text(L("Был в Шенгене")).font(.headline); Spacer(); Button { store.changeWorld(nil) { $0.stays.append(trip.undated ? Stay(from: store.today, to: store.today) : Stay(from: trip.start, to: trip.dateText(ofDay: trip.days.count - 1))) } } label: { Label(L("Добавить"), systemImage: "plus").font(.subheadline.weight(.semibold)).frame(minHeight: 44) } }
        ForEach(w.stays) { s in
            HStack(spacing: 4) {
                picker(s, \.from); Text("–"); picker(s, \.to); Spacer()
                Button { store.changeWorld(L("Период убран")) { $0.stays.removeAll { $0.id == s.id } } } label: { Image(systemName: "minus.circle.fill").foregroundStyle(DS.bad).frame(width: 44, height: 44) }.accessibilityLabel(L("Убрать период"))
            }
            if s.to < s.from { Text(L("Выезд раньше въезда")).font(.footnote).foregroundStyle(DS.bad) }
        }
        let past = w.past.filter { p in Schengen.zone.contains(p.code) && !w.stays.contains { $0.from <= p.to && p.from <= $0.to } }
        if !past.isEmpty { Button(L("Взять из найденных поездок: \(past.count)")) { store.changeWorld(L("Добавлено периодов: \(past.count). Проверь даты")) { $0.stays += past.map { Stay(from: $0.from, to: $0.to) } } }.buttonStyle(Pill(wide: true)) }
        Text(L("День въезда и день выезда считаются оба. Кипр и Ирландия в Шенген не входят. Окончательно решает пограничник.")).font(.footnote).foregroundStyle(DS.mut)
        SourceLink(title: L("Калькулятор Еврокомиссии, \(Self.checked)"), url: "https://home-affairs.ec.europa.eu/policies/schengen/schengen-visas/short-stay-calculator_en")
    }

    private func picker(_ s: Stay, _ k: WritableKeyPath<Stay, String>) -> some View {
        let utc = TimeZone(secondsFromGMT: 0)!
        return DatePicker("", selection: Binding(get: { DayText.date(s[keyPath: k], tz: utc) }, set: { d in store.changeWorld(nil) { w in if let i = w.stays.firstIndex(where: { $0.id == s.id }) { w.stays[i][keyPath: k] = DayText.text(d, tz: utc) } } }), displayedComponents: .date).labelsHidden().environment(\.timeZone, utc)
    }
}

// MARK: чемодан и питомец

struct PackingPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(WeatherStore.self) private var weather
    @State private var text = ""

    var body: some View {
        let sky = trip.days.indices.compactMap { weather.sky(trip, day: $0) }
        let g = trip.pack.groups(days: trip.days.count, low: sky.map(\.low).min(), high: sky.map(\.high).max(), rain: sky.contains { $0.rain >= 40 }, abroad: trip.code != store.world.citizenship || trip.code == nil)
        let all = g.flatMap(\.items), done = all.filter(trip.pack.done.contains).count
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text(done == all.count ? L("Всё собрано") : L("Собрано \(done) из \(all.count)")).font(.title.bold()).tracking(-0.7).contentTransition(.numericText())
                Text(sky.isEmpty ? L("\(Fmt.plural(trip.days.count, L("день"), L("дня"), L("дней"))). Прогноза пока нет, поэтому список на обе погоды") : L("\(Fmt.plural(trip.days.count, L("день"), L("дня"), L("дней"))), от \(Sky.deg(sky.map(\.low).min()!)) до \(Sky.deg(sky.map(\.high).max()!))")).font(.callout)
                GeometryReader { r in Capsule().fill(.white.opacity(0.25)); Capsule().fill(.white).frame(width: max(8, r.size.width * Double(done) / Double(max(1, all.count)))) }.frame(height: 8)
            }
            .foregroundStyle(.white).padding(18).background(LinearGradient(colors: [Color(hex: 0x1669C0), Color(hex: 0x17708C)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 28))
            ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(Packing.Plan.allCases) { p in Chip(title: p.title, on: trip.pack.plans.contains(p)) { store.change(nil) { if $0.pack.plans.remove(p) == nil { $0.pack.plans.insert(p) } } } } }.padding(.horizontal, 18) }.scrollIndicators(.hidden).padding(.horizontal, -18)
            ForEach(g, id: \.title) { s in
                Text(s.title).font(.headline).padding(.top, 6)
                ForEach(s.items, id: \.self) { x in
                    let on = trip.pack.done.contains(x)
                    HStack {
                        Button { withAnimation(DS.quick) { store.change(nil) { if $0.pack.done.remove(x) == nil { $0.pack.done.insert(x) } } } } label: {
                            HStack(spacing: 12) { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(on ? Color(hex: 0x16834F) : DS.mut).contentTransition(.symbolEffect(.replace)); Text(x).strikethrough(on).foregroundStyle(on ? DS.mut : DS.ink); Spacer() }.frame(minHeight: 44).contentShape(.rect)
                        }
                        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                        if trip.pack.extra.contains(x) { Button { store.change(L("Убрано")) { $0.pack.extra.removeAll { $0 == x } } } label: { Image(systemName: "minus.circle.fill").foregroundStyle(DS.bad).frame(width: 44, height: 44) }.accessibilityLabel(L("Убрать \(x)")) }
                    }
                }
            }
            HStack { TextField(L("Добавить своё"), text: $text).submitLabel(.done).onSubmit(add); Button(action: add) { Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(DS.blue).frame(width: 44, height: 44) }.accessibilityLabel(L("Добавить вещь")) }.padding(.leading, 16).frame(minHeight: 52).background(DS.fill, in: .rect(cornerRadius: 18))
        }
        .sensoryFeedback(.selection, trigger: done)
    }
    private func add() { let s = text.trimmingCharacters(in: .whitespaces); guard !s.isEmpty, !trip.pack.extra.contains(s) else { return }; store.change(nil) { $0.pack.extra.append(s) }; text = "" }
}

struct PetPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    var body: some View {
        let on = trip.pack.plans.contains(.pet)
        VStack(alignment: .leading, spacing: 14) {
            Text(L("С питомцем")).title()
            Toggle(L("Беру питомца с собой"), isOn: Binding(get: { on }, set: { v in store.change(v ? L("Вещи питомца добавлены в чемодан") : nil) { if v { $0.pack.plans.insert(.pet) } else { $0.pack.plans.remove(.pet) } } })).font(.callout.weight(.semibold)).tint(Color(hex: 0x16A35F)).padding(16).card()
            Text(L("Собака, кошка или хорёк в ЕС")).font(.headline).padding(.top, 6)
            step(L("Микрочип"), L("Ставят раньше прививки от бешенства или в один день с ней"))
            step(L("Прививка от бешенства"), L("С 12 недель. После первой должно пройти не меньше 21 дня"))
            step(L("Документ"), L("Между странами ЕС европейский паспорт питомца, из страны вне ЕС ветеринарный сертификат ЕС"))
            step(L("Анализ на антитела к бешенству"), L("Нужен при въезде из большинства стран вне ЕС. Начинай заранее и проверь свою страну на сайте"))
            step(L("Обработка от ленточного червя"), L("Для Финляндии, Ирландии, Мальты, Норвегии и Северной Ирландии. Срок до въезда уточни у ветеринара"))
            SourceLink(title: L("Правила ЕС, проверено 25 декабря 2026"), url: "https://europa.eu/youreurope/citizens/travel/carry/pets-and-other-animals/index_en.htm")
            SourceLink(title: L("Въезд с питомцем из страны вне ЕС"), url: "https://food.ec.europa.eu/animals/live-animal-movements/dogs-cats-and-ferrets/bringing-pet-eu-non-eu-country_en")
            Text(L("Спросить на месте")).font(.headline).padding(.top, 6)
            PhraseRow(phrase: .dog, lang: Phrase.lang(trip.code))
            Button { ui.searchText = L("ветеринар"); ui.page = .add } label: { Label(L("Ветеринар рядом"), systemImage: "cross.case.fill") }.buttonStyle(Pill(wide: true))
            Button { ui.searchText = "парк"; ui.page = .add } label: { Label(L("Парки для прогулки"), systemImage: "tree.fill") }.buttonStyle(Pill(wide: true))
        }
    }
    private func step(_ a: String, _ b: String) -> some View {
        HStack(alignment: .top, spacing: 12) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex: 0x187A3B)); VStack(alignment: .leading, spacing: 2) { Text(a).font(.callout.weight(.semibold)); Text(b).font(.subheadline).foregroundStyle(DS.mut) } }
    }
}

// MARK: План Б

struct PlanBPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var kind = 0
    @State private var closed: UUID?
    @State private var swaps: [Swap] = []
    @State private var state = 0

    var body: some View {
        let items = trip.items(ui.day)
        VStack(alignment: .leading, spacing: 14) {
            Text(L("План Б")).title()
            Text(L("День \(ui.day + 1). Сначала покажу замену, потом ты решишь.")).foregroundStyle(DS.mut)
            ScrollView(.horizontal) { HStack(spacing: 8) {
                Chip(title: L("Дождь"), icon: "cloud.rain.fill", on: kind == 1) { kind = 1; go(items) { $0.place.kind == .nature || $0.place.kind == .view } }
                Chip(title: L("Место закрыто"), icon: "door.left.hand.closed", on: kind == 2) { kind = 2; swaps = []; state = 0; closed = nil }
                Chip(title: L("Рейс отменён"), icon: "airplane.departure", on: kind == 3) { kind = 3 }
            }.padding(.horizontal, 18) }.scrollIndicators(.hidden).padding(.horizontal, -18)
            if kind == 2 {
                Text(L("Что закрыто?")).font(.headline)
                ForEach(items.filter { !$0.stop.locked }) { e in
                    Button { closed = e.id; go(items) { $0.id == e.id } } label: {
                        HStack { PlacePicture(place: e.place).frame(width: 46, height: 46).clipShape(.rect(cornerRadius: 15)); Text(e.place.name).font(.callout.weight(.semibold)).foregroundStyle(DS.ink); Spacer(); if closed == e.id { Image(systemName: "checkmark").foregroundStyle(DS.blue) } }.contentShape(.rect)
                    }
                    .buttonStyle(Press())
                }
            }
            if kind == 1 || (kind == 2 && closed != nil) {
                if state == 1 { ProgressView(L("Подбираю замену")).frame(maxWidth: .infinity).padding(20) }
                if state == 2, swaps.isEmpty { Note(text: kind == 1 ? L("Менять нечего: открытых мест без замка в этом дне нет или рядом не нашлось места под крышей.") : L("Замены рядом не нашлось.")) }
                ForEach(swaps, id: \.out.id) { s in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(Fmt.time(s.out.stop.start)) \(s.out.place.name)").strikethrough().foregroundStyle(DS.mut)
                        HStack { PlacePicture(place: s.into).frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 16)); VStack(alignment: .leading) { Text(s.into.name).font(.headline); Text(L("\(s.into.kind.title), \(Fmt.km(Planner.distance(s.out.place.coord, s.into.coord) * 1.3)) отсюда")).font(.footnote).foregroundStyle(DS.mut) } }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).card()
                }
                if !swaps.isEmpty {
                    if swaps.contains(where: { $0.into.opens == nil }) { Text(L("Часы работы новых мест неизвестны, проверь их перед выходом.")).font(.footnote).foregroundStyle(DS.mut) }
                    Button(L("Перестроить день")) {
                        let r = PlanB.apply(swaps, to: items), new = swaps.map(\.into)
                        store.change(L("День перестроен")) { t in for p in new where t.place(p.id) == nil { t.places.append(p) }; t.days[ui.day].stops = r.map(\.stop) }
                        dismiss()
                    }
                    .buttonStyle(Pill(look: .dark, wide: true))
                }
            }
            if kind == 3 { flight }
        }
    }

    private func go(_ items: [Item], _ remove: @escaping (Item) -> Bool) {
        state = 1; swaps = []
        Task { @MainActor in
            var pool = trip.places.filter { PlanB.indoor.contains($0.kind) }
            if kind == 2 { pool = trip.places.filter { $0.kind != .move && $0.kind != .stay } }
            let hits = items.filter { !$0.stop.locked && remove($0) }
            if PlanB.swaps(items, remove: remove, pool: pool).count < hits.count, let c = hits.first?.place.coord { pool += (try? await PlaceSearch.places("музей", near: c)) ?? [] }
            withAnimation(DS.move) { swaps = PlanB.swaps(items, remove: remove, pool: pool); state = 2 }
        }
    }

    private var flight: some View {
        VStack(alignment: .leading, spacing: 14) {
            Note(text: L("По правилам ЕС, если рейс вылетает из ЕС или летит в ЕС авиакомпанией ЕС."))
            ForEach(Array([(L("Сохрани доказательства"), L("Письмо авиакомпании, фото табло, посадочный")), (L("Выбери: другой рейс или возврат денег"), L("Авиакомпания обязана предложить выбор")), (L("Попроси еду, а если ждать до завтра, отель"), L("Пока ждёшь новый рейс. Сохрани чеки, если платишь сам")), (L("Проверь компенсацию"), L("250, 400 или 600 € по расстоянию, если предупредили меньше чем за 14 дней и причина не чрезвычайная")), (L("Перенеси бронь и план"), L("Напиши отелю и сдвинь день в приложении"))].enumerated()), id: \.offset) { i, x in
                HStack(alignment: .top, spacing: 12) { Text("\(i + 1)").font(.headline).foregroundStyle(DS.blue).frame(width: 38, height: 38).background(Color(hex: 0xDCEDFF), in: .circle); VStack(alignment: .leading, spacing: 2) { Text(x.0).font(.callout.weight(.semibold)); Text(x.1).font(.subheadline).foregroundStyle(DS.mut) } }
            }
            SourceLink(title: L("Права пассажиров, сайт ЕС"), url: "https://europa.eu/youreurope/citizens/travel/passenger-rights/air/index_en.htm")
            SourceLink(title: L("Суммы компенсации, Совет ЕС, проверено 25 декабря 2026"), url: "https://www.consilium.europa.eu/en/policies/air-passenger-rights/")
            Button(L("Добавить день к поездке")) { store.resize(start: trip.start, count: min(60, trip.days.count + 1)); dismiss() }.buttonStyle(Pill(wide: true))
        }
    }
}

// MARK: голосование

struct PollsPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var who: UUID?
    @State private var question = ""
    @State private var picked = Set<UUID>()
    @State private var custom = ""
    @State private var adding = false

    var body: some View {
        let me = who ?? trip.myID
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Голосование")).title()
            if trip.people.count > 1 {
                Text(L("Кто голосует")).font(.subheadline).foregroundStyle(DS.mut)
                ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(trip.people) { p in Chip(title: p.name, on: me == p.id) { who = p.id } } }.padding(.horizontal, 18) }.scrollIndicators(.hidden).padding(.horizontal, -18)
            } else { Note(text: L("Добавь попутчиков в настройках бюджета или отправь им поездку: голоса соберутся из их файлов.")) }
            ForEach(trip.polls) { p in
                VStack(alignment: .leading, spacing: 10) {
                    HStack { Text(p.question).font(.headline); Spacer(); Button { store.change(L("Опрос удалён")) { $0.polls.removeAll { $0.id == p.id } } } label: { Image(systemName: "trash").foregroundStyle(DS.mut).frame(width: 44, height: 36) }.accessibilityLabel(L("Удалить опрос")) }
                    ForEach(p.options) { o in
                        let mine = o.votes.contains(me)
                        Button { withAnimation(DS.move) { store.change(nil) { t in if let i = t.polls.firstIndex(where: { $0.id == p.id }) { t.polls[i].vote(me, for: o.id) } } } } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack { Text(o.title).font(.callout.weight(.semibold)); if p.winner?.id == o.id { Tag(text: L("Лидирует"), icon: "crown.fill", bg: Color(hex: 0xFFF0D3), fg: Color(hex: 0x8F5200)) }; Spacer(); Text(trip.people.filter { o.votes.contains($0.id) }.map(\.name).joined(separator: ", ")).font(.footnote).foregroundStyle(DS.mut).lineLimit(1) }
                                Bar(part: Double(o.votes.count) / Double(max(1, trip.people.count)), color: DS.blue)
                            }
                            .foregroundStyle(DS.ink).padding(12).overlay { RoundedRectangle(cornerRadius: 18).stroke(mine ? DS.blue : DS.line, lineWidth: mine ? 2 : 1) }.contentShape(.rect)
                        }
                        .buttonStyle(Press()).accessibilityAddTraits(mine ? .isSelected : [])
                    }
                    if let w = p.winner, let id = w.placeID, let place = trip.place(id), trip.dayIndex(of: id) == nil { Button(L("Поставить «\(w.title)» в план")) { store.plan(place, day: ui.day) }.buttonStyle(Pill(wide: true)) }
                }
                .padding(14).card()
            }
            if adding { form } else { Button { withAnimation(DS.move) { adding = true } } label: { Label(L("Новый опрос"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true)) }
        }
        .sensoryFeedback(.selection, trigger: trip.polls)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(L("Вопрос: куда идём вечером?"), text: $question).padding(16).background(DS.fill, in: .rect(cornerRadius: 18))
            Text(L("Варианты")).font(.headline)
            ForEach(trip.places.filter { $0.kind != .move && $0.kind != .stay }) { p in
                let on = picked.contains(p.id)
                Button { if on { picked.remove(p.id) } else { picked.insert(p.id) } } label: { HStack { Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? DS.blue : DS.mut); Text(p.name).foregroundStyle(DS.ink); Spacer() }.frame(minHeight: 40).contentShape(.rect) }.buttonStyle(Press())
            }
            TextField(L("Свои варианты через запятую"), text: $custom).padding(16).background(DS.fill, in: .rect(cornerRadius: 18))
            let own = custom.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            Button(L("Создать")) {
                let o = trip.places.filter { picked.contains($0.id) }.map { PollOption(title: $0.name, placeID: $0.id) } + own.map { PollOption(title: $0) }
                store.change(nil) { $0.polls.insert(Poll(question: question.isEmpty ? L("Что выбираем?") : question, options: o), at: 0) }
                question = ""; custom = ""; picked = []; adding = false
            }
            .buttonStyle(Pill(look: .dark, wide: true)).disabled(picked.count + own.count < 2).opacity(picked.count + own.count < 2 ? 0.4 : 1)
        }
    }
}

// MARK: обмен поездкой

struct SharePage: View {
    var trip: Trip
    @State private var name = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Поездка на всех")).title()
            Text(L("Отправь файл друзьям в любой мессенджер. У кого есть приложение, откроет его одним касанием. Когда друзья пришлют файл обратно, их места, траты и голоса добавятся к твоим.")).foregroundStyle(DS.mut)
            TextField(L("Как тебя подписать"), text: $name).padding(16).background(DS.fill, in: .rect(cornerRadius: 18))
            if let u = file { ShareLink(item: u) { Label(L("Отправить поездку"), systemImage: "square.and.arrow.up") }.buttonStyle(Pill(look: .dark, wide: true)) }
            Note(text: L("В файле план, места, траты и опросы. Дневник, фото, документы и чемодан остаются только у тебя."), icon: "lock.fill")
            ShareLink(item: Story.places(trip)) { Label(L("Список мест текстом"), systemImage: "list.bullet") }.buttonStyle(Pill(wide: true))
        }
        .onAppear { let n = trip.people.first { $0.id == trip.myID }?.name ?? ""; name = ["Я", "Me"].contains(n) ? "" : n }
    }
    private var file: URL? {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, let d = try? JSONEncoder().encode(Merger.outgoing(trip, name: n)) else { return nil }
        let u = URL.temporaryDirectory.appending(path: trip.title.replacingOccurrences(of: "/", with: "-") + ".poezdka")
        return (try? d.write(to: u)).map { u }
    }
}

struct IncomingPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var me: UUID?
    @State private var name = ""
    var body: some View {
        ScrollView {
            if let t = store.incoming {
                let same = store.trips.contains { $0.id == t.id }
                VStack(alignment: .leading, spacing: 14) {
                    Text(t.title).title()
                    Text("\(RuDate.range(t)), \(Fmt.plural(t.places.count, L("место"), L("места"), L("мест")))").foregroundStyle(DS.mut)
                    if same {
                        Button(L("Обновить мою поездку")) { store.accept(t, merge: true, me: t.myID); done() }.buttonStyle(Pill(look: .dark, wide: true))
                        Text(L("Новое добавится, изменения из файла заменят старое. Дневник и чемодан не изменятся.")).font(.footnote).foregroundStyle(DS.mut)
                    } else {
                        Text(L("Кто из них ты?")).font(.headline)
                        ForEach(t.people) { p in Chip(title: p.name, on: me == p.id) { me = p.id; name = "" } }
                        TextField(L("Меня тут нет, моё имя"), text: $name).padding(16).background(DS.fill, in: .rect(cornerRadius: 18)).onChange(of: name) { if !name.isEmpty { me = nil } }
                        Button(L("Добавить поездку")) {
                            var x = t, id = me
                            if id == nil { let p = Person(name: name.trimmingCharacters(in: .whitespaces)); x.people.append(p); id = p.id }
                            store.accept(x, merge: false, me: id!); done()
                        }
                        .buttonStyle(Pill(look: .dark, wide: true)).disabled(me == nil && name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .padding(.horizontal, 18).padding(.top, 30)
            }
        }
    }
    private func done() { store.incoming = nil; ui.page = nil; ui.segment = .plan; ui.tab = .plan }
}

// MARK: импорт

struct ImportPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var picking = false
    @State private var busy = false
    @State private var found: [Place] = []
    @State private var chosen = Set<UUID>()
    @State private var missing: [String] = []
    /// Сохранять в коллекцию, а не в поездку. Тогда ищем по всему миру.
    @State private var shelf = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Импорт мест")).title()
            Text(L("Вставь заметку, список или ссылки Google и Apple Карт. Или выбери скриншоты, текст с них прочитает телефон.")).foregroundStyle(DS.mut)
            HStack(spacing: 8) { Chip(title: L("В «\(trip.title)»"), icon: "suitcase.rolling.fill", on: !shelf) { shelf = false }; Chip(title: L("В коллекцию"), icon: "books.vertical.fill", on: shelf) { shelf = true } }
            TextField("Casa Vicens\nEl Xampanyet\nhttps://maps.app.goo.gl/…", text: $text, axis: .vertical).lineLimit(5...14).autocorrectionDisabled().padding(16).background(DS.fill, in: .rect(cornerRadius: 20))
            HStack(spacing: 8) {
                PasteButton(payloadType: String.self) { s in Task { @MainActor in text += (text.isEmpty ? "" : "\n") + s.joined(separator: "\n") } }.buttonBorderShape(.capsule).tint(DS.blue)
                ScreenshotPicker { i in busy = true; Task { @MainActor in for x in i { text += (text.isEmpty ? "" : "\n") + (await TextReader.rows(x)).filter { $0.filter(\.isLetter).count >= 4 }.joined(separator: "\n") }; busy = false } }
            }
            Button(L("Найти места")) { search() }.buttonStyle(Pill(look: .dark, wide: true)).disabled(busy || text.isEmpty).opacity(busy || text.isEmpty ? 0.4 : 1)
            if busy { ProgressView().frame(maxWidth: .infinity) }
            Text(L("Ещё проще: в любом приложении нажми «Поделиться» и выбери «В поездку».")).font(.footnote).foregroundStyle(DS.mut)
            ForEach(found) { p in
                let on = chosen.contains(p.id)
                Button { if on { chosen.remove(p.id) } else { chosen.insert(p.id) } } label: {
                    HStack(spacing: 12) { PlacePicture(place: p, fetch: false).frame(width: 50, height: 50).clipShape(.rect(cornerRadius: 16)); VStack(alignment: .leading, spacing: 2) { Text(p.name).font(.callout.weight(.semibold)).foregroundStyle(DS.ink); Text(p.address).font(.footnote).foregroundStyle(DS.mut).lineLimit(1) }; Spacer(); Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(on ? DS.blue : DS.mut) }.contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
            }
            if !missing.isEmpty { Text(L("Не нашлось: \(missing.joined(separator: ", "))")).font(.footnote).foregroundStyle(DS.mut) }
            if !chosen.isEmpty {
                Button(L("Сохранить: \(chosen.count)")) {
                    let new = found.filter { chosen.contains($0.id) }
                    if shelf { store.keep(new); dismiss(); return }
                    store.change(L("Добавлено: \(Fmt.plural(new.count, L("место"), L("места"), L("мест")))")) { t in t.places += new.filter { n in !t.places.contains { $0.name == n.name && Planner.distance($0.coord, n.coord) < 0.05 } } }
                    dismiss()
                }
                .buttonStyle(Pill(look: .dark, wide: true))
            }
        }
        .onAppear { if let t = store.inbox, text.isEmpty { text = t; search() } }
    }

    private func search() {
        store.inbox = nil
        busy = true; found = []; missing = []; chosen = []
        Task { @MainActor in
            for x in Importer.parse(text).prefix(40) {
                var item = x
                if case .short(let u) = x, let (_, r) = try? await URLSession.shared.data(from: u), let real = r.url { item = Importer.link(real) ?? x }
                switch item {
                case .place(let n, let c): add(Place(name: n, kind: ((try? await PlaceSearch.places(n, near: c)) ?? []).first { Planner.distance($0.coord, c) < 0.2 }?.kind ?? .other, coord: c))
                case .name(let n): if let p = (shelf ? (try? await PlaceSearch.anywhere(n))?.first : (try? await PlaceSearch.places(n, near: trip.center))?.first) { add(p) } else { missing.append(n) }
                case .short(let u): missing.append(u.absoluteString)
                }
            }
            busy = false
        }
    }
    private func add(_ p: Place) { guard !found.contains(where: { $0.name == p.name }) else { return }; withAnimation(DS.quick) { found.append(p) }; chosen.insert(p.id) }
}
