import PhotosUI
import SwiftUI

extension Spend {
    var icon: String {
        switch self {
        case .food: "fork.knife"
        case .transport: "tram.fill"
        case .stay: "bed.double.fill"
        case .tickets: "ticket.fill"
        case .shopping: "bag.fill"
        case .health: "cross.fill"
        case .other: "circle.grid.2x2.fill"
        }
    }
    var tint: Color {
        let h: UInt32 = switch self {
        case .food: 0xC25A06
        case .transport: 0x1669C0
        case .stay: 0x6A45C8
        case .tickets: 0xC02860
        case .shopping: 0x9A2C8F
        case .health: 0x16834F
        case .other: 0x5B626D
        }
        return Color.tint(h)
    }
}

struct Bar: View {
    var part: Double
    var color: Color
    var body: some View {
        GeometryReader { g in
            Capsule().fill(DS.fill)
            Capsule().fill(color).frame(width: max(8, g.size.width * min(1, max(0, part))))
        }
        .frame(height: 8).accessibilityHidden(true)
    }
}

struct DayBudgetCard: View {
    var budget: DayBudget
    var currency: String
    @Environment(UIState.self) private var ui
    var body: some View {
        let over = budget.left < 0
        Button { withAnimation(DS.quick) { ui.segment = .money; ui.tab = .plan } } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: "creditcard.fill").foregroundStyle(over ? DS.bad : Color.tint(0x16834F)).frame(width: 36, height: 36)
                        .background(over ? DS.badBG : Color.soft(0x16834F), in: .rect(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(over ? L("Перерасход \(Money.text(-budget.left, currency))") : L("Осталось \(Money.text(budget.left, currency))")).font(.subheadline.bold()).foregroundStyle(DS.ink)
                        Text(L("на сегодня, лимит \(Money.text(budget.limit.rounded(), currency))")).font(.caption).foregroundStyle(DS.mut)
                    }
                    Spacer(minLength: 0)
                }
                Bar(part: budget.limit > 0 ? budget.spent / budget.limit : 1, color: over ? DS.bad : Color(hex: 0x16A35F))
            }
            .padding(14).card().contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

struct MoneyView: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui

    var body: some View {
        let total = Money.total(trip)
        VStack(alignment: .leading, spacing: 11) {
            Button { ui.page = .budget } label: {
                HStack(spacing: 16) {
                    if let b = trip.budget {
                        Ring(part: total / b)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(b >= total ? L("Осталось") : L("Перерасход")).font(.footnote).foregroundStyle(DS.mut)
                            Text(Money.text(abs(b - total), trip.currency)).font(.title2.bold()).tracking(-0.6).contentTransition(.numericText()).foregroundStyle(b >= total ? DS.ink : DS.bad)
                            Text(L("из \(Money.text(b, trip.currency))\(trip.people.count > 1 ? L(" на всех") : "")")).font(.footnote).foregroundStyle(DS.mut)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(L("Потрачено")).font(.footnote).foregroundStyle(DS.mut)
                            Text(Money.text(total, trip.currency)).font(.title2.bold()).tracking(-0.6)
                            Text(L("Задать бюджет")).font(.footnote.weight(.semibold)).foregroundStyle(DS.blue)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "slider.horizontal.3").foregroundStyle(DS.mut)
                }
                .lineLimit(1).minimumScaleFactor(0.7).padding(13).card().contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityHint(L("Настроить бюджет, валюту и участников"))
            HStack(spacing: 8) {
                Button { ui.page = .expense(nil, scan: false) } label: { Label(L("Трата"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true))
                Button { ui.page = .expense(nil, scan: true) } label: { Label(L("По чеку"), systemImage: "doc.text.viewfinder") }.buttonStyle(Pill(wide: true))
            }
            if case .during(let d) = trip.phase(at: store.now), let b = Money.today(trip, day: d) { DayBudgetCard(budget: b, currency: trip.currency) }
            if trip.expenses.isEmpty {
                Text(L("Записывай траты в любой валюте. Приложение посчитает остаток, лимит на день и кто кому должен.")).foregroundStyle(DS.mut)
            } else {
                kinds
                if trip.people.count > 1 { debts }
                list
            }
        }
    }

    @ViewBuilder private var kinds: some View {
        let k = Money.byKind(trip)
        Text(L("Куда ушло")).font(.subheadline.bold()).padding(.top, 8)
        ForEach(k, id: \.0) { kind, v in
            VStack(spacing: 6) {
                HStack { Label(kind.title, systemImage: kind.icon).labelStyle(Tinted(color: kind.tint)); Spacer(); Text(Money.text(v, trip.currency)).fontWeight(.semibold).monospacedDigit() }.font(.subheadline)
                Bar(part: v / (k.first?.1 ?? 1), color: kind.tint)
            }
        }
    }

    @ViewBuilder private var debts: some View {
        let d = Money.debts(trip)
        Text(L("Кто кому должен")).font(.subheadline.bold()).padding(.top, 8)
        if d.isEmpty {
            Label(L("Все рассчитались"), systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color.tint(0x16834F))
        } else {
            VStack(spacing: 0) {
                ForEach(Array(d.enumerated()), id: \.offset) { i, x in
                    if i > 0 { Divider() }
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(x.from.name) → \(x.to.name)").font(.subheadline.weight(.semibold))
                            Text(Money.text(x.amount, trip.currency)).font(.footnote).foregroundStyle(DS.mut).monospacedDigit()
                        }
                        Spacer()
                        Button(L("Отдано")) { withAnimation(DS.move) { store.settle(from: x.from.id, to: x.to.id, amount: x.amount) } }
                            .font(.footnote.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 34).background(DS.fill, in: .capsule).buttonStyle(Press())
                    }
                    .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 16).card()
        }
    }

    @ViewBuilder private var list: some View {
        let groups = Dictionary(grouping: trip.expenses, by: \.date).sorted { $0.key > $1.key }
        ForEach(groups, id: \.key) { date, items in
            let day = DayText.date(date, tz: trip.timeZone)
            HStack {
                Text(RuDate.long(day, trip.timeZone)).font(.subheadline.bold())
                Spacer()
                Text(Money.text(items.reduce(0) { $0 + $1.value }, trip.currency)).foregroundStyle(DS.mut).monospacedDigit()
            }
            .padding(.top, 8)
            ForEach(items.reversed()) { e in
                Button { ui.page = .expense(e.id, scan: false) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: e.kind.icon).foregroundStyle(e.kind.tint).frame(width: 36, height: 36).background(e.kind.tint.opacity(0.12), in: .rect(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.title.isEmpty ? e.kind.title : e.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                            if trip.people.count > 1 { Text(L("Платит: \(trip.people.first { $0.id == e.payer }?.name ?? "—")")).font(.caption).foregroundStyle(DS.mut) }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(Money.text(e.amount, e.currency)).font(.subheadline.weight(.semibold))
                            if e.currency != trip.currency { Text(Money.text(e.value, trip.currency)).font(.caption).foregroundStyle(DS.mut) }
                        }
                        .monospacedDigit()
                    }
                    .foregroundStyle(DS.ink).contentShape(.rect)
                }
                .buttonStyle(Press())
            }
        }
    }

    private struct Tinted: LabelStyle {
        var color: Color
        func makeBody(configuration: Configuration) -> some View { HStack(spacing: 8) { configuration.icon.foregroundStyle(color).frame(width: 24); configuration.title } }
    }
}

private struct Ring: View {
    var part: Double
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        ZStack {
            Circle().stroke(DS.fill, lineWidth: 11)
            Circle().trim(from: 0, to: min(1, shown)).stroke(part > 1 ? DS.bad : part > 0.8 ? Color(hex: 0xE07A10) : Color(hex: 0x16A35F), style: StrokeStyle(lineWidth: 11, lineCap: .round)).rotationEffect(.degrees(-90))
            Text("\(Int((part * 100).rounded()))%").font(.subheadline.bold()).monospacedDigit().foregroundStyle(DS.ink)
        }
        .frame(width: 88, height: 88).padding(5)
        .onAppear { withAnimation(calm ? nil : .spring(duration: 0.8, bounce: 0.15)) { shown = part } }
        .onChange(of: part) { withAnimation(calm ? nil : .spring(duration: 0.6, bounce: 0.15)) { shown = part } }
        .accessibilityLabel(L("Потрачено \(Int((part * 100).rounded())) процентов"))
    }
}

struct ExpenseView: View {
    var id: UUID?
    var scan: Bool
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Expense?
    @State private var amount = ""
    @State private var rate = ""
    @State private var reading = false
    @State private var hint: String?
    @State private var choosing = false
    @State private var scanning = false
    @State private var picking = false
    @State private var photo: PhotosPickerItem?
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView { if let trip = store.trip, draft != nil { form(trip) } }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                Button(id == nil ? L("Записать трату") : L("Сохранить")) { save() }.buttonStyle(Pill(look: .dark, wide: true)).disabled(value == nil).opacity(value == nil ? 0.4 : 1)
                    .padding(.horizontal, 16).padding(.vertical, 8).background(.ultraThinMaterial)
            }
            .onAppear(perform: start)
            .task { await Rates.refresh(); if rate.isEmpty { fillRate() } }
            .confirmationDialog(L("Чек"), isPresented: $choosing) {
                if Scanner.available { Button(L("Снять чек")) { scanning = true } }
                Button(L("Выбрать фото")) { picking = true }
            }
            .fullScreenCover(isPresented: $scanning) { Scanner { if let i = $0.first { read(i) } }.ignoresSafeArea() }
            .photosPicker(isPresented: $picking, selection: $photo, matching: .images)
            .onChange(of: photo) {
                guard let photo else { return }
                Task { @MainActor in
                    if let d = try? await photo.loadTransferable(type: Data.self), let i = Media.shrink(d, to: 2600) { read(i) } else { hint = L("Не удалось открыть фото. Попробуй другое.") }
                    self.photo = nil
                }
            }
    }

    private var value: Double? {
        guard let a = Money.parse(amount), let t = store.trip, let d = draft else { return nil }
        guard d.currency != t.currency else { return a }
        return Money.parse(rate).map { a * $0 }
    }

    private func start() {
        guard draft == nil, let t = store.trip else { return }
        if let e = t.expenses.first(where: { $0.id == id }) {
            draft = e; amount = Money.input(e.amount)
            rate = e.currency == t.currency ? "" : String(format: "%.5g", e.rate).replacingOccurrences(of: ".", with: Lang.decimal)
        } else {
            let today = DayText.text(store.now, tz: t.timeZone)
            draft = Expense(title: "", amount: 0, currency: t.expenses.last?.currency ?? t.currency, kind: .food, date: today, payer: t.expenses.last?.payer ?? t.myID, split: t.people.map(\.id))
            fillRate()
            if scan { choosing = true } else { typing = true }
        }
    }

    private func fillRate() {
        guard let t = store.trip, let d = draft else { return }
        rate = d.currency == t.currency ? "" : Rates.rate(d.currency, t.currency).map { String(format: "%.5g", $0).replacingOccurrences(of: ".", with: Lang.decimal) } ?? ""
    }

    private func read(_ i: UIImage) {
        reading = true; hint = nil
        Task { @MainActor in
            let r = Receipt.parse(await TextReader.rows(i))
            reading = false
            if let c = r.currency { draft?.currency = c == "RON" && store.trip?.currency == "MDL" ? "MDL" : c; fillRate() }
            if let t = r.title, draft?.title.isEmpty == true { draft?.title = t }
            if let v = r.total { withAnimation(DS.move) { amount = Money.input(v) }; hint = L("Сумма с чека. Проверь её перед записью.") } else { hint = L("Сумму на чеке разобрать не вышло. Впиши её сам."); typing = true }
        }
    }

    private func save() {
        guard var e = draft, let a = Money.parse(amount), let t = store.trip, value != nil else { return }
        e.amount = a
        e.rate = e.currency == t.currency ? 1 : Money.parse(rate) ?? 1
        e.title = e.title.trimmingCharacters(in: .whitespaces)
        if e.split.isEmpty { e.split = t.people.map(\.id) }
        store.saveExpense(e); dismiss()
    }

    private func bind<T>(_ k: WritableKeyPath<Expense, T>, _ or: T) -> Binding<T> { Binding(get: { draft?[keyPath: k] ?? or }, set: { draft?[keyPath: k] = $0 }) }

    @ViewBuilder private func form(_ t: Trip) -> some View {
        let d = draft!
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(id == nil ? L("Новая трата") : L("Трата")).title()
                Spacer()
                Button { choosing = true } label: { Label(L("Чек"), systemImage: "doc.text.viewfinder").font(.footnote.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 34).background(DS.fill, in: .capsule) }.buttonStyle(Press()).foregroundStyle(DS.ink)
            }
            VStack(spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField("0", text: $amount).keyboardType(.decimalPad).focused($typing).font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit().multilineTextAlignment(.trailing).minimumScaleFactor(0.5)
                        .accessibilityLabel(L("Сумма"))
                    Menu {
                        ForEach(codes(t), id: \.self) { c in Button(Money.sign(c) == c ? c : "\(c)  \(Money.sign(c))") { draft?.currency = c; fillRate() } }
                    } label: { HStack(spacing: 4) { Text(Money.sign(d.currency)); Image(systemName: "chevron.up.chevron.down").font(.caption.bold()) }.font(.title3.bold()).foregroundStyle(DS.blue).frame(minWidth: 64, minHeight: 44, alignment: .leading) }
                        .accessibilityLabel(L("Валюта \(d.currency)"))
                }
                if reading { ProgressView(L("Читаю чек")) }
                if let hint { Text(hint).font(.caption).foregroundStyle(DS.mut) }
                if d.currency != t.currency {
                    HStack {
                        Text("1 \(d.currency) =")
                        TextField(L("курс"), text: $rate).keyboardType(.decimalPad).multilineTextAlignment(.center).frame(width: 90, height: 40).background(DS.card, in: .rect(cornerRadius: 12))
                        Text(t.currency)
                        Spacer()
                        if let value { Text("≈ \(Money.text(value, t.currency))").fontWeight(.semibold) }
                    }
                    .font(.footnote).monospacedDigit()
                    if rate.isEmpty { Text(L("Курса нет в телефоне. Подключись к интернету или впиши его сам.")).font(.caption).foregroundStyle(DS.bad) } else {
                        Link("Rates By Exchange Rate API", destination: URL(string: "https://www.exchangerate-api.com")!).font(.caption2).foregroundStyle(DS.mut)
                    }
                }
            }
            .padding(13).frame(maxWidth: .infinity).background(DS.fill, in: .rect(cornerRadius: 18))
            ScrollView(.horizontal) {
                HStack(spacing: 8) { ForEach(Spend.allCases) { k in Chip(title: k.title, icon: k.icon, on: d.kind == k) { draft?.kind = k; if id == nil { draft?.oneOff = k == .stay } } } }.padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).padding(.horizontal, -16)
            VStack(spacing: 0) {
                TextField(L("На что"), text: bind(\.title, "")).frame(minHeight: 44)
                Divider()
                DatePicker(L("День"), selection: Binding(get: { DayText.date(d.date, tz: t.timeZone) }, set: { draft?.date = DayText.text($0, tz: t.timeZone) }), displayedComponents: .date).environment(\.timeZone, t.timeZone).frame(minHeight: 44)
                if t.people.count > 1 {
                    Divider()
                    FormRow(title: L("Кто заплатил")) { Picker(L("Кто заплатил"), selection: bind(\.payer, t.people[0].id)) { ForEach(t.people) { Text($0.name).tag($0.id) } }.labelsHidden() }
                }
                Divider()
                Toggle(isOn: bind(\.oneOff, false)) { VStack(alignment: .leading, spacing: 1) { Text(L("Разовая трата")); Text(L("Не съедает лимит на день")).font(.caption).foregroundStyle(DS.mut) } }.tint(Color(hex: 0x16A35F)).frame(minHeight: 60)
            }
            .padding(.horizontal, 16).card()
            if t.people.count > 1 {
                Text(L("За кого")).font(.subheadline.bold())
                HStack(spacing: 8) {
                    ForEach(t.people) { p in
                        let on = d.split.contains(p.id)
                        Chip(title: p.name, icon: on ? "checkmark" : nil, on: on) {
                            if on { if d.split.count > 1 { draft?.split.removeAll { $0 == p.id } } } else { draft?.split.append(p.id) }
                        }
                    }
                }
            }
            if let id { Button { store.deleteExpense(id); dismiss() } label: { Text(L("Удалить трату")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44) } }
        }
        .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 20)
    }

    private func codes(_ t: Trip) -> [String] { ([t.currency] + Set(t.expenses.map(\.currency)).sorted() + Money.popular).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
}

struct BudgetSettings: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var budget = ""
    @State private var currency = "EUR"
    @State private var name = ""
    @State private var problem: String?

    var body: some View {
        ScrollView {
            if let t = store.trip {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L("Бюджет")).title()
                    VStack(spacing: 0) {
                        FormRow(title: t.people.count > 1 ? L("На всех") : L("На поездку")) { TextField(L("не задан"), text: $budget).keyboardType(.decimalPad).multilineTextAlignment(.trailing).font(.headline).monospacedDigit() }
                        Divider()
                        FormRow(title: L("Валюта")) { Picker(L("Валюта"), selection: $currency) { ForEach(([t.currency] + Money.popular).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }, id: \.self) { Text($0).tag($0) } }.labelsHidden() }
                    }
                    .padding(.horizontal, 16).card()
                    if currency != t.currency, !t.expenses.isEmpty { Text(L("Записанные траты пересчитаются в \(currency) по сегодняшнему курсу.")).font(.caption).foregroundStyle(DS.mut) }
                    if let problem { Text(problem).font(.caption).foregroundStyle(DS.bad) }
                    Button(L("Сохранить")) { save(t) }.buttonStyle(Pill(look: .dark, wide: true))
                    Text(L("Кто едет")).font(.subheadline.bold()).padding(.top, 8)
                    VStack(spacing: 0) {
                        ForEach(t.people) { p in
                            HStack {
                                TextField(L("Имя"), text: Binding(get: { p.name }, set: { n in store.setPeople(t.people.map { $0.id == p.id ? Person(id: p.id, name: n) : $0 }) }))
                                let busy = t.expenses.contains { $0.payer == p.id || $0.split.contains(p.id) } || t.transfers.contains { $0.from == p.id || $0.to == p.id }
                                if t.people.count > 1, !busy {
                                    Button { store.setPeople(t.people.filter { $0.id != p.id }) } label: { Image(systemName: "minus.circle.fill").foregroundStyle(DS.bad).frame(width: 44, height: 44) }.accessibilityLabel(L("Убрать: \(p.name)"))
                                }
                            }
                            .frame(minHeight: 44)
                            Divider()
                        }
                        HStack {
                            TextField(L("Добавить человека"), text: $name).submitLabel(.done).onSubmit { addPerson(t) }
                            Button { addPerson(t) } label: { Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(DS.blue).frame(width: 44, height: 44) }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityLabel(L("Добавить человека"))
                        }
                        .frame(minHeight: 44)
                    }
                    .padding(.horizontal, 16).card()
                    Text(L("Траты делятся поровну. Кто участвует в каждой, выбирается в самой трате.")).font(.caption).foregroundStyle(DS.mut)
                    Link(L("Курсы: Rates By Exchange Rate API"), destination: URL(string: "https://www.exchangerate-api.com")!).font(.caption).foregroundStyle(DS.mut)
                }
                .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { if let t = store.trip { budget = t.budget.map(Money.input) ?? ""; currency = t.currency } }
        .task { await Rates.refresh() }
    }

    private func addPerson(_ t: Trip) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        store.setPeople(t.people + [Person(name: n)]); name = ""
    }

    private func save(_ t: Trip) {
        let b = Money.parse(budget)
        if !budget.trimmingCharacters(in: .whitespaces).isEmpty, b == nil { problem = L("Впиши сумму цифрами, например 1200."); return }
        guard let f = currency == t.currency || (t.expenses.isEmpty && t.transfers.isEmpty) ? 1 : Rates.rate(t.currency, currency) else {
            problem = L("Нет курса, чтобы пересчитать траты. Подключись к интернету и попробуй ещё раз."); return
        }
        store.setBudget(b, currency: currency, factor: f); dismiss()
    }
}
