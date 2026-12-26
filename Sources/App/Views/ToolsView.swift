import AVFoundation
import SwiftUI

struct ToolsGrid: View {
    @Environment(UIState.self) private var ui
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Head(L("Под рукой"), link: L("Все инструменты")) { ui.page = .kits }
            Tiles { ForEach(Tool.handy) { t in Tile(icon: t.icon, title: t.title, hex: t.color) { ui.page = .tool(t) } } }
        }
    }
}

struct ToolPage: View {
    var tool: Tool
    @Environment(Store.self) private var store
    var body: some View {
        if tool == .photos { PhotosPage() } else if tool == .guide, let t = store.trip { GuidePage(trip: t) } else {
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
                        case .photos: PhotosPage()
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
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
            Link(destination: u) { HStack(spacing: 6) { Image(systemName: "checkmark.seal.fill"); Text(title).underline().multilineTextAlignment(.leading); Image(systemName: "arrow.up.right").font(.caption2.bold()) }.font(.caption.weight(.medium)).foregroundStyle(DS.mut).frame(minHeight: 24).contentShape(Rectangle().inset(by: -8)) }
        }
    }
}

/// Источники одной маленькой кнопкой, чтобы ссылки не занимали экран.
struct Sources: View {
    var list: [(String, String)]
    @Environment(\.openURL) private var openURL
    var body: some View {
        Menu { ForEach(list, id: \.1) { t, u in Button { if let x = URL(string: u) { openURL(x) } } label: { Label(t, systemImage: "arrow.up.right") } } } label: {
            Label(L("Источники"), systemImage: "checkmark.seal.fill").font(.caption.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 12).frame(height: 32).track(.capsule).contentShape(Rectangle().inset(by: -7))
        }
    }
}

struct Note: View {
    var text: String
    var icon = "info.circle.fill"
    var bad = false
    var body: some View {
        Label { Text(text).font(.footnote) } icon: { Image(systemName: icon) }
            .foregroundStyle(bad ? DS.bad : DS.mut).padding(14).frame(maxWidth: .infinity, alignment: .leading).background(bad ? DS.badBG : DS.fill, in: .rect(cornerRadius: 18, style: .continuous))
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
            VStack(alignment: .leading, spacing: 2) { Text(phrase.text(lang)).font(.subheadline.weight(.semibold)); Text(phrase.own).font(.caption).foregroundStyle(DS.mut) }
            Spacer()
            Button { Speaker.say(phrase.text(lang), lang) } label: { Image(systemName: "speaker.wave.2.fill").font(.footnote).foregroundStyle(DS.ink).frame(width: 32, height: 32).background(DS.fill, in: .circle).contentShape(Rectangle().inset(by: -6)) }.buttonStyle(Press()).accessibilityLabel(L("Произнести"))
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
    @State private var big = false

    private func taxi(_ t: String, _ i: String) -> some View { Label(t, systemImage: i).font(.footnote.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 40).background(.black.opacity(0.09), in: .capsule).contentShape(Rectangle().inset(by: -4)) }

    var body: some View {
        let info = Emergency.info(trip.code), lang = Phrase.lang(trip.code), main = trip.sos ?? info?.main
        VStack(alignment: .leading, spacing: 12) {
            Text("SOS\(trip.code.map { ", " + Atlas.name($0) } ?? "")").title()
            if let main {
                Button { call(main) } label: {
                    HStack { VStack(alignment: .leading, spacing: 0) { Text(main).font(.system(size: 60, weight: .bold, design: .rounded)); Text(L("Скорая, полиция, пожарные")).font(.subheadline.weight(.semibold)) }; Spacer(); Image(systemName: "phone.fill").font(.title) }
                        .foregroundStyle(.white).padding(16).background(LinearGradient(colors: [Color(hex: 0xE0405A), Color(hex: 0xB3172F)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 28, style: .continuous))
                }
                .buttonStyle(Press()).accessibilityLabel(L("Позвонить \(main)"))
            } else {
                Note(text: L("Номер для этой страны не проверен. Узнай его на официальном сайте страны или в отеле и впиши здесь до поездки."), icon: "exclamationmark.triangle.fill", bad: true)
            }
            if let info, !info.more.isEmpty { HStack(spacing: 8) { ForEach(info.more, id: \.1) { n, p in Button { call(p) } label: { VStack(spacing: 0) { Text(p).font(.title3.bold()); Text(n).font(.caption) }.foregroundStyle(DS.ink).frame(maxWidth: .infinity, minHeight: 64).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous)) }.buttonStyle(Press()) } } }
            if let info, trip.sos == nil { SourceLink(title: L("\(info.source), проверено \(Emergency.checked)"), url: info.url) }
            HStack {
                TextField(main == nil ? L("Номер экстренной службы") : L("Свой номер, если нужен другой"), text: $number).keyboardType(.phonePad)
                if number != (trip.sos ?? "") { Button(L("Сохранить")) { let n = number.filter { "+0123456789".contains($0) }; store.change(L("Номер сохранён")) { $0.sos = n.isEmpty ? nil : n } }.fontWeight(.semibold).transition(.opacity) }
            }
            .field("phone.badge.plus").animation(DS.quick, value: number)
            Head(L("Показать таксисту"))
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Phrase.taxi.text(lang)).font(.subheadline.weight(.medium)).opacity(0.75)
                    Text(address.isEmpty ? L("Впиши адрес ниже") : address).font(.title2.bold()).tracking(-0.4).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    Button { Speaker.say(Phrase.taxi.text(lang) + " " + address, lang) } label: { taxi(L("Произнести"), "speaker.wave.2.fill") }
                    Button { big = true } label: { taxi(L("Крупно"), "arrow.up.left.and.arrow.down.right") }
                }
                .buttonStyle(Press()).disabled(address.isEmpty).opacity(address.isEmpty ? 0.45 : 1)
            }
            .foregroundStyle(Color(hex: 0x14161B)).padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Color(hex: 0xFFDB72), Color(hex: 0xF6B93B)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 26, style: .continuous))
            .fullScreenCover(isPresented: $big) {
                ZStack(alignment: .topTrailing) {
                    DS.sun.ignoresSafeArea()
                    VStack(spacing: 16) { Text(Phrase.taxi.text(lang)).font(.title2.weight(.semibold)).opacity(0.7); Text(address).font(.system(size: 52, weight: .bold)).minimumScaleFactor(0.4) }.multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                    Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44).background(.black.opacity(0.1), in: .circle).padding(16)
                }
                .foregroundStyle(Color(hex: 0x14161B)).contentShape(.rect).onTapGesture { big = false }.accessibilityAddTraits(.isButton).accessibilityHint(L("Закрыть"))
            }
            TextField(L("Адрес отеля на местном языке"), text: $address, axis: .vertical).field("bed.double.fill")
                .onChange(of: address) { saveAddress() }
            Head(L("Сказать на месте"))
            VStack(spacing: 0) { PhraseRow(phrase: .help, lang: lang); Divider(); PhraseRow(phrase: .doctor, lang: lang) }.padding(.horizontal, 13).padding(.vertical, 4).card()
            Head(L("Посольство"))
            Menu { ForEach(Atlas.un.sorted { Atlas.name($0) < Atlas.name($1) }, id: \.self) { c in Button(Atlas.name(c)) { store.changeWorld(nil) { $0.citizenship = c }; embassy = []; asked = false } } } label: {
                HStack { Text(L("Гражданство")); Spacer(); Text(store.world.citizenship.map { "\(Atlas.flag($0)) \(Atlas.name($0))" } ?? L("Выбрать")).fontWeight(.semibold); Image(systemName: "chevron.up.chevron.down").font(.caption2).foregroundStyle(DS.mut) }.foregroundStyle(DS.ink).field("person.text.rectangle.fill")
            }
            if let c = store.world.citizenship {
                Button { find(c) } label: { Label(searching ? L("Ищу") : L("Найти ближайшее"), systemImage: "magnifyingglass") }.buttonStyle(Pill(wide: true)).disabled(searching)
                ForEach(embassy) { p in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(p.name).font(.subheadline.weight(.semibold)); Text(p.address).font(.caption).foregroundStyle(DS.mut)
                        HStack { if let n = p.phone { Button { call(n) } label: { Label(L("Позвонить"), systemImage: "phone.fill") }.buttonStyle(Pill(wide: true)) }; Button { Directions.open(p, walk: false) } label: { Label(L("Маршрут"), systemImage: "location.north.fill") }.buttonStyle(Pill(wide: true)); OtherMaps(place: p) }
                    }
                    .padding(14).card()
                }
                if asked, embassy.isEmpty, !searching { Text(L("Рядом не нашлось.")).foregroundStyle(DS.mut) }
                if !embassy.isEmpty { Text(L("Это данные Apple Карт. Телефон сверь на сайте министерства.")).font(.caption).foregroundStyle(DS.mut) }
                if let u = Emergency.ministries[c] { SourceLink(title: L("Министерство иностранных дел"), url: u) }
            }
        }
        .onAppear {
            number = trip.sos ?? ""
            address = UserDefaults.standard.string(forKey: "hotel-\(trip.id)") ?? trip.hotels.first.flatMap { trip.place($0.placeID)?.address } ?? trip.places.first { $0.kind == .stay }?.address ?? ""
        }
        .task {
            // Адреса у отеля нет: узнаём его по точке на карте.
            guard address.isEmpty, let p = trip.hotels.first.flatMap({ trip.place($0.placeID) }) ?? trip.places.first(where: { $0.kind == .stay }) else { return }
            let a = await PlaceSearch.full(p.coord)
            if address.isEmpty, !a.isEmpty { withAnimation(DS.quick) { address = a } }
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
        .frame(minHeight: 44)
    }
}

// MARK: чемодан и питомец

struct PetPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    var body: some View {
        let on = trip.pack.plans.contains(.pet)
        let steps: [(String, String, String, String)] = [
            ("chip", "sensor.tag.radiowaves.forward.fill", L("Микрочип"), L("Ставят раньше прививки от бешенства или в один день с ней")),
            ("rabies", "syringe.fill", L("Прививка от бешенства"), L("С 12 недель. После первой должно пройти не меньше 21 дня")),
            ("paper", "doc.text.fill", L("Документ"), L("Между странами ЕС европейский паспорт питомца, из страны вне ЕС ветеринарный сертификат ЕС")),
            ("titer", "testtube.2", L("Анализ на антитела к бешенству"), L("Нужен при въезде из большинства стран вне ЕС. Начинай заранее и проверь свою страну на сайте")),
            ("worm", "pills.fill", L("Обработка от ленточного червя"), L("Для Финляндии, Ирландии, Мальты, Норвегии и Северной Ирландии. Срок до въезда уточни у ветеринара"))]
        VStack(alignment: .leading, spacing: 11) {
            Text(L("С питомцем")).title(done.isEmpty ? nil : L("Готово \(done.count) из \(steps.count)"))
            Toggle(isOn: Binding(get: { on }, set: { v in store.change(v ? L("Вещи питомца добавлены в чемодан") : nil) { if v { $0.pack.plans.insert(.pet) } else { $0.pack.plans.remove(.pet) } } })) { Row(icon: "pawprint.fill", title: L("Беру питомца с собой"), sub: L("Миска, поводок и корм появятся в чемодане"), hex: 0x187A3B) }.padding(.horizontal, 13).padding(.vertical, 5).card()
            Head(L("Собака, кошка или хорёк в ЕС"))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.element.0) { i, s in
                    if i > 0 { Divider().padding(.leading, 46) }
                    let ok = done.contains(s.0)
                    Button { withAnimation(DS.quick) { if done.remove(s.0) == nil { done.insert(s.0) } }; UserDefaults.standard.set(Array(done), forKey: key) } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Plate(icon: s.1, hex: 0x187A3B, size: 34).opacity(ok ? 0.45 : 1)
                            VStack(alignment: .leading, spacing: 2) { Text(s.2).font(.subheadline.weight(.semibold)).strikethrough(ok, color: DS.mut); Text(s.3).font(.footnote).foregroundStyle(DS.mut) }.multilineTextAlignment(.leading).opacity(ok ? 0.6 : 1)
                            Spacer(minLength: 4)
                            Check(on: ok).padding(.top, 5)
                        }
                        .foregroundStyle(DS.ink).padding(.vertical, 10).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(ok ? .isSelected : [])
                }
            }
            .padding(.horizontal, 13).padding(.vertical, 3).card().sensoryFeedback(.selection, trigger: done)
            SourceLink(title: L("Правила ЕС, проверено 25 декабря 2026"), url: "https://europa.eu/youreurope/citizens/travel/carry/pets-and-other-animals/index_en.htm")
            SourceLink(title: L("Въезд с питомцем из страны вне ЕС"), url: "https://food.ec.europa.eu/animals/live-animal-movements/dogs-cats-and-ferrets/bringing-pet-eu-non-eu-country_en")
            Head(L("Спросить на месте"))
            PhraseRow(phrase: .dog, lang: Phrase.lang(trip.code)).padding(.horizontal, 13).padding(.vertical, 4).card()
            HStack(spacing: 8) {
                Button { ui.searchText = L("ветеринар"); ui.page = .add } label: { Label(L("Ветеринар"), systemImage: "cross.case.fill") }.buttonStyle(Pill(wide: true))
                Button { ui.searchText = "парк"; ui.page = .add } label: { Label(L("Парки"), systemImage: "tree.fill") }.buttonStyle(Pill(wide: true))
            }
        }
        .onAppear { done = Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    }
    @State private var done = Set<String>()
    private var key: String { "pet-\(trip.id)" }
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
        VStack(alignment: .leading, spacing: 11) {
            Text(L("Голосование")).title()
            if trip.people.count > 1 {
                Text(L("Кто голосует")).font(.footnote).foregroundStyle(DS.mut)
                ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(trip.people) { p in Chip(title: p.name, on: me == p.id) { who = p.id } } }.padding(.horizontal, 16) }.scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
            } else {
                Button { ui.page = .tool(.share) } label: { HStack(spacing: 11) { Plate(icon: "person.2.fill", hex: 0x0F6170, size: 36); VStack(alignment: .leading, spacing: 1) { Text(L("Позови друзей")).font(.subheadline.weight(.semibold)); Text(L("Отправь поездку, голоса соберутся из их файлов")).font(.caption).foregroundStyle(DS.mut) }; Spacer(minLength: 0); Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }.foregroundStyle(DS.ink).padding(12).card(22).contentShape(.rect) }.buttonStyle(Press())
            }
            if trip.polls.isEmpty, !adding {
                Blank(icons: [("questionmark", 0x1669C0), ("hand.thumbsup.fill", 0x16834F), ("crown.fill", 0xC76A00)], hex: 0x16834F, title: L("Куда идём вечером?"), text: L("Предложи пару мест, соберите голоса, и победитель встанет в план."))
            }
            ForEach(trip.polls) { p in
                VStack(alignment: .leading, spacing: 10) {
                    HStack { Text(p.question).font(.subheadline.bold()); Spacer(); Button { store.change(L("Опрос удалён")) { $0.polls.removeAll { $0.id == p.id } } } label: { Image(systemName: "trash").foregroundStyle(DS.mut).frame(width: 44, height: 36) }.accessibilityLabel(L("Удалить опрос")) }
                    ForEach(p.options) { o in
                        let mine = o.votes.contains(me)
                        Button { withAnimation(DS.move) { store.change(nil) { t in if let i = t.polls.firstIndex(where: { $0.id == p.id }) { t.polls[i].vote(me, for: o.id) } } } } label: { option(o, p, mine) }
                            .buttonStyle(Press()).accessibilityAddTraits(mine ? .isSelected : [])
                    }
                    if let w = p.winner, let id = w.placeID, let place = trip.place(id), trip.dayIndex(of: id) == nil { Button(L("Поставить «\(w.title)» в план")) { store.plan(place, day: ui.day) }.buttonStyle(Pill(wide: true)) }
                }
                .padding(14).card()
            }
            if !adding { starters }
            if adding { form } else { Button { withAnimation(DS.move) { adding = true } } label: { Label(L("Новый опрос"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true)) }
        }
        .sensoryFeedback(.selection, trigger: trip.polls)
    }

    /// Вариант: фото места, полоса голосов под текстом и кто за него.
    private func option(_ o: PollOption, _ p: Poll, _ mine: Bool) -> some View {
        let part = Double(o.votes.count) / Double(max(1, trip.people.count)), win = p.winner?.id == o.id
        return HStack(spacing: 12) {
            if let x = o.placeID.flatMap(trip.place) { PlacePicture(place: x).frame(width: 54, height: 54).clipShape(.rect(cornerRadius: 15, style: .continuous)) } else { Plate(icon: "text.bubble.fill", hex: 0x16834F, size: 54) }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) { Text(o.title).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading); if win { Image(systemName: "crown.fill").font(.caption).foregroundStyle(Color.tint(0xC76A00)).accessibilityLabel(L("Лидирует")) } }
                HStack(spacing: -6) {
                    ForEach(trip.people.filter { o.votes.contains($0.id) }) { x in Text(x.name.prefix(1)).font(.caption2.bold()).foregroundStyle(DS.onSolid).frame(width: 22, height: 22).background(DS.solid, in: .circle).overlay { Circle().strokeBorder(DS.page, lineWidth: 1.5) } }
                    if o.votes.isEmpty { Text(L("пока никто")).font(.caption).foregroundStyle(DS.mut) }
                }
            }
            Spacer(minLength: 4)
            Check(on: mine)
        }
        .foregroundStyle(DS.ink).padding(9)
        .background(alignment: .leading) { GeometryReader { g in RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.soft(0x16834F)).frame(width: part > 0 ? max(40, g.size.width * part) : 0) } }
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(mine ? DS.ink.opacity(0.7) : DS.line, lineWidth: mine ? 1.5 : 1) }.contentShape(.rect)
    }
    /// Готовые вопросы с местами поездки: опрос в одно касание.
    @ViewBuilder private var starters: some View {
        let sets: [(String, String, UInt32, [PlaceKind])] = [(L("Где ужинаем?"), "fork.knife", 0xA34A06, [.food]), (L("Что смотрим?"), "camera.fill", 0xB91C47, [.sight, .museum]), (L("Где гуляем?"), "tree.fill", 0x187A3B, [.nature, .view])]
        let ready = sets.map { s in (s, trip.places.filter { s.3.contains($0.kind) }) }.filter { $0.1.count > 1 }
        if !ready.isEmpty {
            Head(L("Спросить сразу"))
            HStack(spacing: 8) {
                ForEach(ready, id: \.0.0) { s, l in
                    Button { withAnimation(DS.move) { store.change(L("Опрос создан")) { $0.polls.insert(Poll(question: s.0, options: l.prefix(4).map { PollOption(title: $0.name, placeID: $0.id) }), at: 0) } } } label: {
                        VStack(alignment: .leading, spacing: 8) { Plate(icon: s.1, hex: s.2, size: 34); Text(s.0).font(.footnote.weight(.semibold)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading) }
                            .foregroundStyle(DS.ink).padding(11).frame(maxWidth: .infinity, alignment: .leading).card(20).contentShape(.rect)
                    }
                    .buttonStyle(Press())
                }
            }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(L("Вопрос: куда идём вечером?"), text: $question).field()
            Head(L("Варианты"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 3), spacing: 10) {
                ForEach(trip.places.filter { $0.kind != .move && $0.kind != .stay }) { p in
                    let on = picked.contains(p.id)
                    Button { withAnimation(DS.quick) { if on { picked.remove(p.id) } else { picked.insert(p.id) } } } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            PlacePicture(place: p).frame(height: 78).clipShape(.rect(cornerRadius: 16, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DS.ink, lineWidth: on ? 2.5 : 0) }.overlay(alignment: .topTrailing) { if on { Check(on: true).padding(5) } }
                            Text(p.name).font(.caption2.weight(.medium)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                        }
                        .foregroundStyle(DS.ink).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            TextField(L("Свои варианты через запятую"), text: $custom).field()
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
    @FocusState private var typing: Bool
    private func pack(_ t: String, _ goes: Bool, _ l: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(t, systemImage: goes ? "paperplane.fill" : "lock.fill").font(.footnote.weight(.semibold))
            ForEach(l, id: \.1) { i, n in HStack(spacing: 8) { Image(systemName: i).font(.caption).foregroundStyle(DS.mut).frame(width: 18); Text(n).font(.footnote) } }
        }
        .padding(13).frame(maxWidth: .infinity, alignment: .leading).card(22, glow: goes ? 0x0F6170 : nil).accessibilityElement(children: .combine)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(L("Поездка на всех")).title()
            TripTicket(trip: trip).rise()
            TextField(L("Как тебя подписать"), text: $name).focused($typing).submitLabel(.done).field("person.fill")
            if let u = file { ShareLink(item: u) { Label(L("Отправить поездку"), systemImage: "square.and.arrow.up") }.buttonStyle(Pill(look: .dark, wide: true)) } else { Button { typing = true } label: { Label(L("Подписаться и отправить"), systemImage: "square.and.arrow.up") }.buttonStyle(Pill(look: .dark, wide: true)) }
            HStack(alignment: .top, spacing: 8) {
                pack(L("Друзья получат"), true, [("calendar", L("План по дням")), ("mappin", L("Места")), ("creditcard.fill", L("Траты")), ("hand.thumbsup.fill", L("Опросы"))])
                pack(L("Останется у тебя"), false, [("book.fill", L("Дневник")), ("photo.fill", L("Фото")), ("lock.doc.fill", L("Документы")), ("suitcase.fill", L("Чемодан"))])
            }
            ShareLink(item: Story.places(trip)) { Row(icon: "list.bullet", title: L("Список мест текстом"), sub: L("Для тех, у кого нет приложения"), hex: 0x4338B8) { Image(systemName: "square.and.arrow.up").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut) }.padding(.horizontal, 12).padding(.vertical, 5).card() }.buttonStyle(Press())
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

/// Поездка билетом с вырезами: то, что получат друзья.
struct TripTicket: View {
    var trip: Trip
    var body: some View {
        VStack(spacing: 0) {
            TripPhoto(trip: trip).frame(height: 150).overlay { LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 0) { Text(trip.title).font(.title.bold()).tracking(-0.7); Text(trip.country) }.foregroundStyle(.white).padding(16) }
            HStack {
                part(L("Когда"), RuDate.range(trip)); Spacer(); part(L("Места"), "\(trip.places.count)"); Spacer(); part(L("Едут"), "\(trip.people.count)")
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
        }
        .background(DS.card).clipShape(Cut())
        .overlay { Line().stroke(DS.grab, style: StrokeStyle(lineWidth: 1.5, dash: [4, 5])).frame(height: 1).padding(.horizontal, 20).offset(y: 150).frame(maxHeight: .infinity, alignment: .top) }
        .shadow(color: Color(hex: 0x1E2440).opacity(0.13), radius: 16, y: 7).accessibilityElement(children: .combine)
    }
    private func part(_ t: String, _ v: String) -> some View { VStack(alignment: .leading, spacing: 1) { Text(t).font(.caption).foregroundStyle(DS.mut); Text(v).font(.headline).lineLimit(1).minimumScaleFactor(0.7) } }
    private struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: r.origin); $0.addLine(to: CGPoint(x: r.maxX, y: r.minY)) } } }
    private struct Cut: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path(roundedRect: r, cornerRadius: 26, style: .continuous)
            for x in [r.minX, r.maxX] { p = p.subtracting(Path(ellipseIn: CGRect(x: x - 11, y: 139, width: 22, height: 22))) }
            return p
        }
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
                VStack(alignment: .leading, spacing: 11) {
                    Text(t.title).title()
                    TripTicket(trip: t)
                    if same {
                        Button(L("Обновить мою поездку")) { store.accept(t, merge: true, me: t.myID); done() }.buttonStyle(Pill(look: .dark, wide: true))
                        Text(L("Новое добавится, изменения из файла заменят старое. Дневник и чемодан не изменятся.")).font(.caption).foregroundStyle(DS.mut)
                    } else {
                        Head(L("Кто из них ты?"))
                        ForEach(t.people) { p in Chip(title: p.name, on: me == p.id) { me = p.id; name = "" } }
                        TextField(L("Меня тут нет, моё имя"), text: $name).field().onChange(of: name) { if !name.isEmpty { me = nil } }
                        Button(L("Добавить поездку")) {
                            var x = t, id = me
                            if id == nil { let p = Person(name: name.trimmingCharacters(in: .whitespaces)); x.people.append(p); id = p.id }
                            store.accept(x, merge: false, me: id!); done()
                        }
                        .buttonStyle(Pill(look: .dark, wide: true)).disabled(me == nil && name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 24)
            }
        }
    }
    private func done() { store.incoming = nil; ui.page = nil; ui.segment = .plan; ui.tab = .plan }
}

// MARK: импорт

struct ImportPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var picking = false
    @State private var busy = false
    @State private var found: [Place] = []
    @State private var chosen = Set<UUID>()
    @State private var missing: [String] = []
    /// Сохранять в коллекцию, а не в поездку. Тогда ищем по всему миру.
    @State private var shelf = false

    @State private var writing = false
    @State private var step = 0
    @State private var total = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Импорт мест")).title()
            Segments([(false, L("В «\(trip.title)»")), (true, L("В коллекцию"))], $shelf)
            if busy { reading } else if found.isEmpty {
                VStack(spacing: 14) {
                    PhoneDemo()
                    PasteButton(payloadType: String.self) { s in Task { @MainActor in text = s.joined(separator: "\n"); search() } }.buttonBorderShape(.capsule).tint(DS.solid).controlSize(.large)
                }
                .padding(16).frame(maxWidth: .infinity).card(28, glow: 0x4338B8).rise()
                if writing || !text.isEmpty {
                    VStack(spacing: 10) {
                        TextField(L("Каждое место с новой строки"), text: $text, axis: .vertical).lineLimit(4...10).autocorrectionDisabled().field()
                        Button { search() } label: { Label(L("Найти места"), systemImage: "sparkle.magnifyingglass") }.buttonStyle(Pill(look: .dark, wide: true)).disabled(text.isEmpty).opacity(text.isEmpty ? 0.4 : 1)
                    }
                    .transition(.opacity)
                }
                Head(L("Другие способы"))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                    ScreenshotPicker(tile: true) { i in busy = true; Task { @MainActor in for x in i { text += (text.isEmpty ? "" : "\n") + (await TextReader.rows(x)).filter { $0.filter(\.isLetter).count >= 4 }.joined(separator: "\n") }; search() } }.rise(1)
                    Button { withAnimation(DS.move) { writing.toggle() } } label: { WayTile(icon: "note.text", hex: 0xC76A00, title: L("Заметка"), sub: L("Напиши или вставь список")) }.buttonStyle(Press()).rise(2)
                    Button { ui.page = nil; ui.tab = .feed } label: { WayTile(icon: "play.rectangle.fill", hex: 0xC02860, title: L("Видео"), sub: L("Места из ролика YouTube или TikTok")) }.buttonStyle(Press()).rise(3)
                    Button { ui.page = shelf ? .find : .add } label: { WayTile(icon: "magnifyingglass", hex: 0x1669C0, title: L("Найти самому"), sub: L("По названию или на карте рядом")) }.buttonStyle(Press()).rise(4)
                }
                Label(L("Ещё быстрее: в любом приложении нажми «Поделиться» и выбери Daleko."), systemImage: "square.and.arrow.up").font(.footnote).foregroundStyle(DS.mut).padding(.top, 2)
            }
            ForEach(found) { p in
                let on = chosen.contains(p.id)
                Button { if on { chosen.remove(p.id) } else { chosen.insert(p.id) } } label: {
                    HStack(spacing: 12) { PlacePicture(place: p, fetch: false).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 12)); VStack(alignment: .leading, spacing: 2) { Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink); Text(p.address).font(.caption).foregroundStyle(DS.mut).lineLimit(1) }; Spacer(); Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? DS.ink : DS.mut) }.contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
            }
            if !found.isEmpty, !busy { Button { withAnimation(DS.move) { found = []; chosen = []; text = "" } } label: { Label(L("Начать заново"), systemImage: "arrow.counterclockwise") }.buttonStyle(Pill(wide: true)) }
            if !missing.isEmpty { Text(L("Не нашлось: \(missing.joined(separator: ", "))")).font(.caption).foregroundStyle(DS.mut) }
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

    /// Идёт поиск: дорога рисуется, найденные места выстраиваются под ней.
    private var reading: some View {
        VStack(spacing: 12) {
            Voyage(icons: [("doc.text.magnifyingglass", 0x4338B8), ("mappin", 0xE8501F), ("photo.fill", 0x9A2C8F)], hex: 0x4338B8)
            Text(total > 0 ? L("Ищу место \(min(step + 1, total)) из \(total)") : L("Читаю текст")).font(.headline).contentTransition(.numericText())
            Bar(part: total > 0 ? Double(step) / Double(total) : 0.05, color: DS.solid)
        }
        .padding(12).padding(.bottom, 4).card(28)
    }

    private func search() {
        store.inbox = nil
        withAnimation(DS.move) { busy = true }; found = []; missing = []; chosen = []; step = 0; total = 0
        Task { @MainActor in
            let list = Array(Importer.parse(text).prefix(40))
            total = list.count
            for x in list {
                defer { withAnimation(DS.quick) { step += 1 } }
                var item = x
                if case .short(let u) = x, let (_, r) = try? await URLSession.shared.data(from: u), let real = r.url { item = Importer.isList(real) ? x : Importer.link(real) ?? x }
                // Список мест или страница, которую не прочитать запросом: открываем её саму.
                if case .short(let u) = item, u.host()?.contains("goo.gl") == true || u.host()?.contains("google.") == true { busy = false; ui.page = .glist(u); return }
                switch item {
                case .place(let n, let c): add(Place(name: n, kind: ((try? await PlaceSearch.places(n, near: c)) ?? []).first { Planner.distance($0.coord, c) < 0.2 }?.kind ?? .other, coord: c))
                case .name(let n): if let p = (shelf ? (try? await PlaceSearch.anywhere(n))?.first : (try? await PlaceSearch.places(n, near: trip.center))?.first) { add(p) } else { missing.append(n) }
                case .short(let u): missing.append(u.absoluteString)
                }
            }
            withAnimation(DS.move) { busy = false }
        }
    }
    private func add(_ p: Place) { guard !found.contains(where: { $0.name == p.name }) else { return }; withAnimation(DS.quick) { found.append(p) }; chosen.insert(p.id) }
}
