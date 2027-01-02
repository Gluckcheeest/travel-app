import SwiftUI

extension Store {
    func stays(_ r: StayRule) -> [Stay] { Limits.stays(r, journeys(), own: world.stays, home: world.home?.code) }
    func left(_ r: StayRule) -> Limits.Result { Limits.check(r, stays(r), today: today) }

    /// Будущие поездки туда, где дни считаются: сколько из них лишние.
    func tight(_ r: StayRule) -> [(Trip, Int)] {
        let s = stays(r)
        return trips.filter { !$0.isSample && !$0.undated }.sorted { $0.start < $1.start }.compactMap { t in
            let l = t.lands.filter { r.covers($0.code) && $0.from > today }
            return l.isEmpty ? nil : (t, l.map { Limits.over(r, s, from: $0.from, to: $0.to) }.max() ?? 0)
        }
    }
    /// О чём напомнить: последний разрешённый день там, где ты сейчас.
    var warnings: [Reminders.Limit] {
        guard world.warn else { return [] }
        return world.limits.compactMap { r in let x = left(r); return x.inside ? x.last.map { .init(id: r.id, title: r.title, last: $0) } : nil }
    }

    /// Телефон в новой точке: записать страну и, если она новая, спросить про штамп.
    @MainActor func crossed(_ c: Coord) {
        guard Prefs.shared.borders, let code = Atlas.country(at: c) else { return }
        let day = today
        if let l = world.crossings.last, l.code == code, l.to >= day { return }
        var ask: Crossing?
        changeWorld(nil) { w in
            // Штамп уже стоит: пока ты в стране, визит растёт вместе с днями.
            if let l = w.crossings.last, l.code == code, l.state == .stamped, let i = w.visits.firstIndex(where: { $0.code == code && $0.from == l.from && $0.to == l.to }) { w.visits[i].to = day }
            ask = Borders.note(&w.crossings, code: code, date: day, home: w.home?.code)
        }
        if let ask { Reminders.arrived(ask) }
    }
    /// Нужен ли визит: поездка из плана уже знает эти дни.
    func planned(_ x: Crossing) -> Trip? { trips.first { !$0.isSample && !$0.undated && $0.lands.contains { $0.code == x.code && $0.from <= x.to && $0.to >= x.from } } }
    @MainActor func stamp(_ x: Crossing) {
        let known = planned(x) != nil || world.visits.contains { $0.code == x.code && $0.from <= x.to && x.from <= $0.to }
        changeWorld(nil) { w in
            if let i = w.crossings.firstIndex(where: { $0.id == x.id }) { w.crossings[i].state = .stamped }
            w.marks[x.code] = .been
            if !known { w.visits.append(Visit(code: x.code, from: x.from, to: x.to)) }
        }
    }
}

// MARK: дни

struct LimitsPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var edit: StayRule?
    @State private var need: Permit?

    var body: some View {
        let w = store.world
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L("Дни по странам")).title(w.limits.isEmpty ? nil : L("Сколько ещё можно остаться")); Spacer()
                    if !w.limits.isEmpty { Button { edit = StayRule(code: "", days: 30) } label: { RoundFace(icon: "plus") }.buttonStyle(Press()).background(DS.knob, in: .circle).accessibilityLabel(L("Добавить страну")) }
                }.headRow()
                if w.limits.isEmpty { empty } else {
                    ForEach(Array(w.limits.enumerated()), id: \.element.id) { i, r in LimitCard(rule: r, state: store.left(r), trips: store.tight(r)) { edit = r }.rise(i) }
                    Toggle(isOn: Binding(get: { w.warn }, set: warn)) { Row(icon: "bell.badge.fill", title: L("Предупредить заранее"), sub: L("За 14 и за 3 дня до последнего дня")) }.padding(.horizontal, 13).padding(.vertical, 5).card()
                }
                VStack(spacing: 0) {
                    Button { ui.page = .borders } label: { Row(icon: "flag.fill", title: L("Границы"), sub: L("Телефон сам заметит новую страну"), hex: 0x16834F) { chevron }.padding(.vertical, 5) }.buttonStyle(Press())
                    Divider().padding(.leading, 43)
                    Button { ui.page = .export } label: { Row(icon: "tablecells", title: L("Выгрузить поездки"), sub: L("PDF или таблица для анкеты"), hex: 0x0F6170) { chevron }.padding(.vertical, 5) }.buttonStyle(Press())
                }
                .padding(.horizontal, 13).padding(.vertical, 2).card()
                Text(L("Срок впиши из визы или с сайта посольства. Решает пограничник, а счёт здесь только помогает не ошибиться.")).font(.caption).foregroundStyle(DS.mut).padding(.horizontal, 4)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .asking($need) { store.changeWorld(nil) { $0.warn = true } }
        .sheet(item: $edit) { r in LimitEdit(rule: r, fresh: !store.world.limits.contains { $0.id == r.id }) }
    }
    private var chevron: some View { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }

    @ViewBuilder private var empty: some View {
        Blank(icons: [("hourglass", 0xB4470B), ("calendar", 0x1669C0), ("bell.badge.fill", 0x16834F)], hex: 0xB4470B, title: L("Сколько дней осталось?"), text: L("Добавь страну и разрешённый срок. Прожитые дни я посчитаю по поездкам и снимкам.")) {
            if !store.world.euStatus { Button { add(StayRule(code: StayRule.schengen, days: 90, window: 180)) } label: { Text("\(StayRule(code: StayRule.schengen, days: 90).flag)  \(L("Шенген, 90 из 180"))") }.buttonStyle(Pill(look: .dark, wide: true)) }
            Button { edit = StayRule(code: store.trip?.code ?? "", days: 30) } label: { Label(L("Другая страна"), systemImage: "plus") }.buttonStyle(Pill(look: store.world.euStatus ? .dark : .soft, wide: true))
        }
    }
    private func add(_ r: StayRule) { withAnimation(DS.move) { store.changeWorld(nil) { $0.limits.append(r) } } }
    private func warn(_ on: Bool) {
        guard on else { store.changeWorld(nil) { $0.warn = false }; return }
        Task { @MainActor in
            if await Reminders.ask() { store.changeWorld(nil) { $0.warn = true } } else { need = .notes }
        }
    }
}

/// Остаток дугой: сколько прожито и сколько ещё можно.
struct LimitCard: View {
    var rule: StayRule
    var state: Limits.Result
    var trips: [(Trip, Int)]
    var tap: () -> Void
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        let low = state.left <= min(14, rule.days / 4), tint = state.left == 0 ? DS.bad : low ? Color.tint(0xB45309) : Color.tint(0x16834F)
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().stroke(DS.fill, lineWidth: 9)
                        Circle().trim(from: 0, to: shown).stroke(tint, style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(.degrees(-90))
                        VStack(spacing: -3) { Text("\(state.left)").font(.face(27, .bold)).monospacedDigit().contentTransition(.numericText()); Text(Fmt.word(state.left, L("день"), L("дня"), L("дней"))).font(.caption2).foregroundStyle(DS.mut) }
                    }
                    .frame(width: 84, height: 84)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) { Text(rule.flag).font(.title3); Text(rule.title).font(.headline).lineLimit(1).minimumScaleFactor(0.7) }
                        Text(line).font(.subheadline).foregroundStyle(state.left == 0 ? DS.bad : DS.ink).multilineTextAlignment(.leading)
                        Text(terms).font(.caption).foregroundStyle(DS.mut).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut)
                }
                ForEach(trips.prefix(3), id: \.0.id) { t, extra in
                    HStack(spacing: 8) {
                        Image(systemName: extra == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundStyle(extra == 0 ? Color.tint(0x16834F) : DS.bad)
                        Text(extra == 0 ? L("\(t.title): дней хватит") : L("\(t.title): лишних \(Fmt.plural(extra, L("день"), L("дня"), L("дней")))")).font(.footnote).lineLimit(2).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 11).padding(.vertical, 9).background(extra == 0 ? DS.fill : DS.badBG, in: .rect(cornerRadius: 13, style: .continuous))
                }
            }
            .padding(14).card(26).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine)
        .onAppear { withAnimation(calm ? nil : .spring(duration: 0.9, bounce: 0)) { shown = part } }
        .onChange(of: state) { withAnimation(calm ? nil : DS.move) { shown = part } }
    }
    private var part: Double { min(1, Double(state.left) / Double(max(1, rule.days))) }
    private var line: String {
        guard let l = state.last else { return state.byVisa ? L("Виза кончилась") : L("Въезжать пока нельзя") }
        return state.inside ? L("Последний день \(DocDate.text(l))") : L("Если въехать сегодня, то до \(DocDate.text(l))")
    }
    private var terms: String {
        let t = rule.window.map { L("\(rule.days) из \($0) дней, прожито \(state.used)") } ?? (state.inside ? L("\(rule.days) на въезд, прожито \(state.used)") : L("\(rule.days) на въезд"))
        return t + (rule.until.map { L(", виза до \(DocDate.text($0))") } ?? "")
    }
}

struct LimitEdit: View {
    @State var rule: StayRule
    var fresh: Bool
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var find = ""
    var body: some View {
        LowSheet {
            VStack(alignment: .leading, spacing: 14) {
                Text(rule.code.isEmpty ? L("Какая страна?") : rule.title).title()
                if rule.code.isEmpty {
                    LandPicker(text: $find, extra: store.world.euStatus ? [] : [StayRule.schengen]) { c in withAnimation(DS.move) { rule.code = c; if c == StayRule.schengen { rule.days = 90; rule.window = 180 } } }
                } else {
                    VStack(spacing: 0) {
                        HStack {
                            VStack(alignment: .leading, spacing: 0) { Text("\(rule.days)").font(.face(38, .bold)).monospacedDigit().contentTransition(.numericText()); Text(Fmt.word(rule.days, L("день можно"), L("дня можно"), L("дней можно"))).font(.caption).foregroundStyle(DS.mut) }
                            Spacer()
                            Stepper("", value: $rule.days.animation(DS.quick), in: 1...730).labelsHidden().accessibilityLabel(L("Сколько дней разрешено"))
                        }
                        .padding(.vertical, 8)
                        Wrap(gap: 6, line: 6) { ForEach([14, 30, 60, 90, 180, 365], id: \.self) { n in Chip(title: "\(n)", on: rule.days == n) { withAnimation(DS.quick) { rule.days = n } } } }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 12)
                    }
                    .padding(.horizontal, 14).card()
                    Segments([(0, L("На въезд")), (180, L("За 180 дней")), (365, L("За год"))], Binding(get: { rule.window ?? 0 }, set: { v in withAnimation(DS.move) { rule.window = v == 0 ? nil : v } }))
                    DayField(title: L("Виза действует до"), date: $rule.until).padding(.horizontal, 14).padding(.vertical, 4).card()
                    TextField(L("Ссылка, откуда срок"), text: $rule.source).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().field("link")
                    if let u = URL(string: rule.source), u.scheme?.hasPrefix("http") == true { Link(destination: u) { Label(L("Открыть источник"), systemImage: "arrow.up.right") }.buttonStyle(Pill(wide: true)) }
                    Button(L("Готово")) { store.changeWorld(nil) { w in if let i = w.limits.firstIndex(where: { $0.id == rule.id }) { w.limits[i] = rule } else { w.limits.append(rule) } }; dismiss() }.buttonStyle(Pill(look: .dark, wide: true))
                    if !fresh { Button(role: .destructive) { store.changeWorld(L("Срок убран")) { $0.limits.removeAll { $0.id == rule.id } }; dismiss() } label: { Text(L("Убрать")).foregroundStyle(DS.bad) }.buttonStyle(Pill(wide: true)) }
                }
            }
        }
    }
}

/// Поиск страны по первым буквам на любом из двух языков.
struct LandPicker: View {
    @Binding var text: String
    var extra: [String] = []
    /// nil: все страны. Число: короткая подсказка, пока не начали писать.
    var count: Int?
    var codes = Atlas.all
    var on: String?
    var pick: (String) -> Void
    var body: some View {
        let list = list
        VStack(alignment: .leading, spacing: 8) {
            TextField(L("Страна"), text: $text).autocorrectionDisabled().submitLabel(.search).field("magnifyingglass")
            if list.isEmpty { Text(L("Такой страны нет. Проверь, как написано.")).font(.footnote).foregroundStyle(DS.mut).padding(.horizontal, 4).frame(minHeight: 44) } else {
                LazyVStack(spacing: 0) {
                    ForEach(list, id: \.self) { c in
                        Button { pick(c) } label: {
                            HStack(spacing: 12) {
                                Text(StayRule(code: c, days: 1).flag).font(.title2).frame(width: 34); Text(StayRule(code: c, days: 1).title).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading); Spacer()
                                if on == c { Image(systemName: "checkmark").font(.footnote.weight(.bold)) }
                            }
                            .frame(minHeight: 46).contentShape(.rect).overlay(alignment: .bottom) { if c != list.last { Divider().padding(.leading, 46) } }
                        }
                        .buttonStyle(Press()).accessibilityAddTraits(on == c ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 14).card()
            }
        }
        .frame(minHeight: count == nil ? UIScreen.main.bounds.height * 0.8 : nil, alignment: .top)
    }
    private var list: [String] {
        let q = text.trimmingCharacters(in: .whitespaces).lowercased(), all = extra + codes
        guard !q.isEmpty else { return count.map { Array(all.prefix($0)) } ?? all }
        let r = all.filter { c in [StayRule(code: c, days: 1).title, Ledger.land(c, true)].contains { $0.lowercased().split(separator: " ").contains { $0.hasPrefix(q) } || $0.lowercased().hasPrefix(q) } }
        return count.map { Array(r.prefix($0)) } ?? r
    }
}

/// Страна паспорта: все с флагами, с поиском, выбранная первой.
struct LandSheet: View {
    var title: String
    var on: String?
    var pick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    var body: some View {
        LowSheet {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).title()
                LandPicker(text: $text, extra: on.map { [$0] } ?? [], codes: Atlas.passports.filter { $0 != on }, on: on) { pick($0); dismiss() }
            }
        }
    }
}

// MARK: границы

struct BordersPage: View {
    @Environment(Store.self) private var store
    @State private var prefs = Prefs.shared
    @State private var where_ = Whereabouts.shared
    @State private var down: UUID?
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let all = store.world.crossings, ask = all.last { $0.state == .asked } ?? all.first { $0.id == down }
        let past = all.filter { $0.id != ask?.id }.reversed()
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(ask.map { L("Ты в стране: \(Atlas.name($0.code))") } ?? L("Границы")).title(ask == nil ? L("Новая страна запишется сама") : nil)
                if let ask { card(ask) } else if past.isEmpty { Voyage(icons: [("flag.fill", 0x16834F), ("location.fill", 0x1669C0), ("seal.fill", 0x9A2340)], hex: 0x16834F) }
                VStack(spacing: 0) {
                    Toggle(isOn: Binding(get: { prefs.borders }, set: { on in prefs.borders = on; where_.watch(); if on { where_.ask() } })) { Row(icon: "location.fill", title: L("Замечать новую страну"), sub: L("Когда открываешь приложение")) }.padding(.vertical, 5)
                    if prefs.borders {
                        Divider().padding(.leading, 43)
                        Toggle(isOn: Binding(get: { prefs.patrol }, set: patrol)) { Row(icon: "iphone.radiowaves.left.and.right", title: L("И в кармане"), sub: L("Нужен доступ к месту «Всегда», батарею почти не тратит")) }.padding(.vertical, 5)
                    }
                }
                .padding(.horizontal, 13).padding(.vertical, 2).card()
                if where_.denied { Note(text: L("Нет доступа к месту. Разреши его в Настройках iPhone: Приложения, Daleko, Геопозиция."), icon: "location.slash.fill", bad: true) }
                if !past.isEmpty {
                    Head(L("Где телефон был"))
                    VStack(spacing: 0) {
                        ForEach(Array(past.prefix(30))) { x in
                            HStack(spacing: 12) {
                                Text(Atlas.flag(x.code)).font(.title3)
                                VStack(alignment: .leading, spacing: 0) { Text(Atlas.name(x.code)).font(.subheadline.weight(.semibold)); Text(x.from == x.to ? DocDate.text(x.from) : "\(DocDate.text(x.from)) – \(DocDate.text(x.to))").font(.caption).foregroundStyle(DS.mut) }
                                Spacer()
                                if x.state == .stamped { Image(systemName: "seal.fill").foregroundStyle(Color.tint(0x9A2340)).accessibilityLabel(L("Штамп стоит")) } else if x.code != store.world.home?.code { Button(L("Штамп")) { store.stamp(x) }.font(.footnote.weight(.semibold)).padding(.horizontal, 12).frame(height: 32).track(.capsule).buttonStyle(Press()) }
                            }
                            .frame(minHeight: 50)
                            .contextMenu { Button(role: .destructive) { store.changeWorld(L("Запись убрана")) { $0.crossings.removeAll { $0.id == x.id } } } label: { Label(L("Убрать"), systemImage: "trash") } }
                        }
                    }
                    .padding(.horizontal, 14).card()
                }
                Text(L("Хранятся только страна и день, и только на этом телефоне.")).font(.caption).foregroundStyle(DS.mut).padding(.horizontal, 4)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: down)
    }

    /// Чистая страница паспорта: штамп падает на неё по нажатию.
    private func card(_ x: Crossing) -> some View {
        let done = down == x.id
        return VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous).fill(LinearGradient(colors: [Color(hex: 0xF7F3E6), Color(hex: 0xE4EFE4)], startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: 0x14342A).opacity(0.2), style: StrokeStyle(lineWidth: 1.5, dash: [6, 6])).frame(width: 168, height: 132).opacity(done ? 0 : 1)
                Stamp(code: x.code, date: x.from).environment(\.colorScheme, .light).scaleEffect(done ? 1.35 : 2.6).opacity(done ? 1 : 0).rotationEffect(.degrees(done ? 0 : 14))
                if !done { VStack(spacing: 2) { Text(Atlas.flag(x.code)).font(.system(size: 40)); Text(DocDate.text(x.from)).font(.footnote.weight(.semibold)).foregroundStyle(Color(hex: 0x14342A)) } }
            }
            .frame(height: 188)
            if !done {
                HStack(spacing: 8) {
                    Button(L("Не нужно")) { withAnimation(DS.move) { store.changeWorld(nil) { w in if let i = w.crossings.firstIndex(where: { $0.id == x.id }) { w.crossings[i].state = .skipped } } } }.buttonStyle(Pill(wide: true))
                    Button { withAnimation(calm ? nil : .spring(duration: 0.32, bounce: 0.28)) { down = x.id }; store.stamp(x) } label: { Label(L("Поставить штамп"), systemImage: "seal.fill") }.buttonStyle(Pill(look: .dark, wide: true))
                }
                if let t = store.planned(x) { Text(L("Эти дни уже в поездке «\(t.title)», второй раз не посчитаю.")).font(.caption).foregroundStyle(DS.mut) }
            } else { Label(L("Визит записан, дни считаются"), systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold)) }
        }
        .padding(12).card(30)
    }
    private func patrol(_ on: Bool) {
        prefs.patrol = on
        guard on else { where_.watch(); return }
        Task { @MainActor in _ = await Reminders.ask(); where_.always() }
    }
}
