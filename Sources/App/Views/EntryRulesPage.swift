import SwiftUI

/// Въезд: ответ сверху, подробности раскрываются по нажатию.
struct EntryRulesPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var on: String?
    @State private var open: String?
    private static var checked: String { L("проверено 25 декабря 2026") }
    private enum State3 { case ok, bad, ask }

    var body: some View {
        let w = store.world, code = trip.code ?? "", zone = Schengen.zone.contains(code), eu = zone || Schengen.eu.contains(code)
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Въезд\(trip.code.map { ": " + Atlas.name($0) } ?? "")")).title()
            Segments([(false, L("Еду как гость")), (true, L("Паспорт или ВНЖ ЕС"))], Binding(get: { w.euStatus }, set: { v in withAnimation(DS.move) { store.changeWorld(nil) { $0.euStatus = v } } }))
            if w.euStatus { free } else if zone || trip.code == nil { counter(w) }
            VStack(spacing: 0) {
                passport(w, eu)
                Divider().padding(.leading, 43)
                visa
                if !w.euStatus, zone { Divider().padding(.leading, 43); stays(w); Divider().padding(.leading, 43); border }
            }
            .padding(.horizontal, 12).padding(.vertical, 6).card(24)
            HStack { Text(L("Решает пограничник, а правила меняются.")).font(.caption).foregroundStyle(DS.mut); Spacer(); Sources(list: links(eu)) }
            Button { ui.page = .limits } label: { Row(icon: "hourglass", title: L("Дни по странам"), sub: L("Сколько ещё можно остаться"), hex: 0xB4470B) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }.padding(.horizontal, 12).padding(.vertical, 6).card() }.buttonStyle(Press())
            if let c = trip.code { Head(L("Пригодится в стране")); CountryFacts(code: c, brief: true) }
        }
        .onAppear { if on == nil { on = trip.undated ? store.today : max(trip.start, store.today) } }
        .sensoryFeedback(.selection, trigger: open)
    }

    private func links(_ eu: Bool) -> [(String, String)] {
        var r = [(String, String)]()
        if eu {
            r.append((L("Калькулятор Еврокомиссии, \(Self.checked)"), "https://home-affairs.ec.europa.eu/policies/schengen/schengen-visas/short-stay-calculator_en"))
            r.append((L("Паспорт для въезда в ЕС, \(Self.checked)"), "https://europa.eu/youreurope/citizens/travel/entry-exit/non-eu-nationals/index_en.htm"))
            r.append((L("EES и ETIAS, сайт ЕС"), "https://travel-europe.europa.eu/"))
        }
        if let c = trip.code, let slug = Locale(identifier: "en_US").localizedString(forRegionCode: c)?.lowercased().replacingOccurrences(of: " ", with: "-") {
            r.append((L("Правила въезда на GOV.UK (для британцев, но с адресами ведомств)"), "https://www.gov.uk/foreign-travel-advice/\(slug)/entry-requirements"))
        }
        return r
    }

    // MARK: главный ответ

    private var free: some View {
        HStack(spacing: 13) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 34)).symbolRenderingMode(.hierarchical)
            VStack(alignment: .leading, spacing: 1) { Text(L("Счётчик 90 дней не нужен")).font(.headline); Text(L("Так с паспортом страны ЕС, а с ВНЖ или визой D только в стране, которая их выдала. В соседних странах с ними снова 90 дней.")).font(.caption).opacity(0.9) }
        }
        .foregroundStyle(.white).padding(14).frame(maxWidth: .infinity, alignment: .leading).background(DS.night, in: .rect(cornerRadius: 20))
    }

    private func counter(_ w: World) -> some View {
        let date = on ?? store.today, r = Schengen.check(w.stays, on: date), bad = r.firstOver != nil || r.canStay == 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(max(0, r.canStay))").font(.face(46, .bold)).monospacedDigit().contentTransition(.numericText())
                        Text(r.canStay == 0 ? L("дней не осталось") : L("дней можно пробыть")).font(.subheadline.weight(.medium))
                    }
                    Text(r.firstOver.map { L("Первый лишний день: \(DocDate.text($0))") } ?? r.until.map { L("если въехать \(DocDate.text(date)), то до \(DocDate.text($0))") } ?? L("Выбери дату въезда позже")).font(.caption).opacity(0.9)
                }
                Spacer(minLength: 0)
            }
            Strip(stays: w.stays, on: date)
            HStack {
                Text(L("Въезд")).font(.footnote.weight(.semibold))
                Spacer()
                DatePicker(L("Въезд"), selection: Binding(get: { DayText.date(date, tz: utc) }, set: { d in withAnimation(DS.quick) { on = DayText.text(d, tz: utc) } }), displayedComponents: .date).labelsHidden().environment(\.timeZone, utc).colorScheme(.dark)
            }
        }
        .foregroundStyle(.white).padding(14).background(bad ? Color(hex: 0xB3213A) : DS.night, in: .rect(cornerRadius: 20))
    }
    private let utc = TimeZone(secondsFromGMT: 0)!

    /// Последние 180 дней: каждый столбик это три дня, светлые прожиты в Шенгене.
    private struct Strip: View {
        var stays: [Stay]
        var on: String
        var body: some View {
            let utc = TimeZone(secondsFromGMT: 0)!, start = DayText.date(on, tz: utc)
            let days = (0..<180).map { DayText.text(DayText.calendar(utc).date(byAdding: .day, value: $0 - 179, to: start) ?? start, tz: utc) }
            let bars = (0..<60).map { b in days[(b * 3)..<(b * 3 + 3)].contains { d in stays.contains { $0.from <= d && d <= $0.to } } }
            VStack(spacing: 4) {
                HStack(spacing: 2) { ForEach(bars.indices, id: \.self) { i in Capsule().fill(.white.opacity(bars[i] ? 0.95 : 0.22)).frame(height: bars[i] ? 20 : 12) } }.frame(height: 20)
                HStack { Text(L("180 дней назад")); Spacer(); Text(L("въезд")) }.font(.caption2).opacity(0.8)
            }
            .accessibilityHidden(true)
        }
    }

    // MARK: строки

    private func line<V: View>(_ k: String, _ icon: String, _ title: String, _ sub: String, _ s: State3, @ViewBuilder _ more: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(DS.move) { open = open == k ? nil : k } } label: {
                Row(icon: icon, title: title, sub: sub, hex: s == .bad ? 0xC4213A : ["pass": 0x14614A, "visa": 0x4338B8, "stays": 0xB4470B][k] ?? 0x0F6170) {
                    HStack(spacing: 8) {
                        if s != .ask { Image(systemName: s == .ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill").foregroundStyle(s == .ok ? Color.tint(0x16834F) : DS.bad) }
                        Image(systemName: "chevron.down").font(.caption2.bold()).foregroundStyle(DS.mut).rotationEffect(.degrees(open == k ? 180 : 0))
                    }
                }
            }
            .buttonStyle(Press()).padding(.vertical, 5)
            if open == k { VStack(alignment: .leading, spacing: 8) { more() }.padding(.bottom, 10).transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .clipped()
    }

    private func passport(_ w: World, _ eu: Bool) -> some View {
        let end = trip.dateText(ofDay: trip.days.count - 1), known = w.passportIssued != nil || w.passportExpires != nil
        let p = known && !trip.undated ? Passport.check(issued: w.passportIssued, expires: w.passportExpires, start: trip.start, end: end) : []
        var bad: [String] = []
        if p.contains(.expired) { bad.append(L("Паспорт кончается раньше, чем поездка.")) }
        if eu, !w.euStatus { for x in p { if case .expiresEarly(let d) = x { bad.append(L("Для ЕС паспорт должен действовать ещё 3 месяца после выезда: до \(DocDate.text(d)).")) }; if x == .tooOld { bad.append(L("Для ЕС паспорт должен быть выдан не раньше чем за 10 лет до въезда.")) } } }
        return line("pass", "person.text.rectangle.fill", L("Паспорт"), bad.first ?? (known ? w.passportExpires.map { L("действует до \(DocDate.text($0))") } ?? L("укажи срок действия") : L("укажи срок, проверю сам")), known ? (bad.isEmpty ? .ok : .bad) : .ask) {
            DayField(title: L("Выдан"), date: Binding(get: { w.passportIssued }, set: { v in store.changeWorld(nil) { $0.passportIssued = v } }))
            DayField(title: L("Действует до"), date: Binding(get: { w.passportExpires }, set: { v in store.changeWorld(nil) { $0.passportExpires = v } }))
            ForEach(bad.dropFirst(), id: \.self) { Text($0).font(.caption).foregroundStyle(DS.bad) }
        }
    }

    private var visa: some View {
        let v = trip.visa, age = v.map { DayText.days(from: $0.date, to: DayText.text(store.now, tz: .current)) } ?? 0
        return line("visa", "doc.text.fill", L("Виза"), v.map { L("\(Lang.word($0.answer.rawValue).lowercased()), проверено \(DocDate.text($0.date))") } ?? L("проверь на сайте посольства"), v == nil ? .ask : age > 30 ? .bad : .ok) {
            Wrap(gap: 7, line: 7) { ForEach(VisaCheck.Answer.allCases, id: \.self) { a in Chip(title: Lang.word(a.rawValue), on: v?.answer == a) { store.change(nil) { $0.visa = v?.answer == a ? nil : VisaCheck(answer: a, source: v?.source ?? "", date: DayText.text(store.now, tz: .current)) } } } }
            if let v { TextField(L("Ссылка на источник"), text: Binding(get: { v.source }, set: { s in store.change(nil) { $0.visa?.source = s } })).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().padding(11).background(DS.fill, in: .rect(cornerRadius: 12)) }
            Text(age > 30 ? L("Проверено больше месяца назад. Проверь ещё раз.") : L("Ответ зависит от гражданства, поэтому приложение не угадывает.")).font(.caption).foregroundStyle(age > 30 ? DS.bad : DS.mut)
        }
    }

    private func stays(_ w: World) -> some View {
        let past = w.past.filter { p in Schengen.zone.contains(p.code) && !w.stays.contains { $0.from <= p.to && p.from <= $0.to } }
        return line("stays", "calendar", L("Был в Шенгене"), w.stays.isEmpty ? (past.isEmpty ? L("добавь прошлые поездки") : L("нашёл в фото: \(past.count)")) : Fmt.plural(w.stays.count, L("период"), L("периода"), L("периодов")), w.stays.isEmpty ? .ask : .ok) {
            ForEach(w.stays) { s in
                HStack(spacing: 4) {
                    picker(s, \.from); Text("–"); picker(s, \.to); Spacer()
                    Button { store.changeWorld(L("Период убран")) { $0.stays.removeAll { $0.id == s.id } } } label: { Image(systemName: "xmark").font(.caption.bold()).foregroundStyle(DS.mut).frame(width: 34, height: 40) }.accessibilityLabel(L("Убрать период"))
                }
                if s.to < s.from { Text(L("Выезд раньше въезда")).font(.caption).foregroundStyle(DS.bad) }
            }
            HStack(spacing: 8) {
                Button { store.changeWorld(nil) { $0.stays.append(trip.undated ? Stay(from: store.today, to: store.today) : Stay(from: trip.start, to: trip.dateText(ofDay: trip.days.count - 1))) } } label: { Label(L("Добавить"), systemImage: "plus") }.buttonStyle(Pill(wide: true))
                if !past.isEmpty { Button { store.changeWorld(L("Добавлено периодов: \(past.count). Проверь даты")) { $0.stays += past.map { Stay(from: $0.from, to: $0.to) } } } label: { Label(L("Из фото: \(past.count)"), systemImage: "photo") }.buttonStyle(Pill(wide: true)) }
            }
            Text(L("День въезда и день выезда считаются оба. Кипр и Ирландия в Шенген не входят.")).font(.caption).foregroundStyle(DS.mut)
        }
    }
    private func picker(_ s: Stay, _ k: WritableKeyPath<Stay, String>) -> some View {
        DatePicker("", selection: Binding(get: { DayText.date(s[keyPath: k], tz: utc) }, set: { d in store.changeWorld(nil) { w in if let i = w.stays.firstIndex(where: { $0.id == s.id }) { w.stays[i][keyPath: k] = DayText.text(d, tz: utc) } } }), displayedComponents: .date).labelsHidden().environment(\.timeZone, utc)
    }

    private var border: some View {
        line("ees", "touchid", L("На границе"), L("фото лица и отпечатки вместо штампа"), .ask) {
            Text(L("С 10 апреля 2026 въезд и выезд записывает система EES. Для безвизовых путешественников ЕС готовит разрешение ETIAS. Перед поездкой проверь, началось ли оно.")).font(.footnote).foregroundStyle(DS.mut)
        }
    }
}
