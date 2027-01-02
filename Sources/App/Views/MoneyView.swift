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
    var tint: Color { .tint(hex) }
    var hex: UInt32 {
        let h: UInt32 = switch self {
        case .food: 0xC25A06
        case .transport: 0x1669C0
        case .stay: 0x6A45C8
        case .tickets: 0xC02860
        case .shopping: 0x9A2C8F
        case .health: 0x16834F
        case .other: 0x5B626D
        }
        return h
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
                Bar(part: budget.limit > 0 ? budget.spent / budget.limit : 1, color: over ? DS.bad : DS.accent)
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

    @State private var day: Int?
    @State private var kind: Spend?

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Кнопки первыми: ниже карточки они попадали под нижнее меню, и нажатие доставалось ему.
            HStack(spacing: 8) {
                Button { ui.page = .expense(nil, scan: false) } label: { Label(L("Трата"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true))
                Button { ui.page = .expense(nil, scan: true) } label: { Label(L("По чеку"), systemImage: "doc.text.viewfinder") }.buttonStyle(Pill(wide: true))
            }
            MoneyCard(trip: trip, day: $day, kind: $kind) { ui.page = .budget }
            if trip.expenses.isEmpty {
                Blank(icons: [("fork.knife", 0xA34A06), ("creditcard.fill", 0x16834F), ("person.2.fill", 0x1669C0)], hex: 0x16834F, title: L("Первая трата?"), text: L("Записывай в любой валюте. Приложение посчитает остаток, лимит на день и кто кому должен."))
            } else {
                if trip.people.count > 1 { debts }
                list
            }
        }
    }

    @ViewBuilder private var debts: some View {
        let d = Money.debts(trip)
        Head(L("Кто кому должен"))
        if d.isEmpty {
            Label(L("Все рассчитались"), systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color.tint(0x16834F))
        } else {
            VStack(spacing: 0) {
                ForEach(Array(d.enumerated()), id: \.offset) { i, x in
                    if i > 0 { Divider() }
                    HStack(spacing: 10) {
                        Face(name: x.from.name)
                        VStack(spacing: 2) {
                            Text(Money.text(x.amount, trip.currency)).font(.footnote.bold()).monospacedDigit()
                            HStack(spacing: 3) { Capsule().fill(DS.grab).frame(height: 2); Image(systemName: "chevron.right").font(.system(size: 9, weight: .heavy)).foregroundStyle(DS.mut) }
                        }
                        Face(name: x.to.name)
                        Button { withAnimation(DS.move) { store.settle(from: x.from.id, to: x.to.id, amount: x.amount) } } label: { Label(L("Отдано"), systemImage: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 11).frame(height: 32).background(DS.fill, in: .capsule).contentShape(Rectangle().inset(by: -6)) }.buttonStyle(Press())
                    }
                    .padding(.vertical, 10).accessibilityElement(children: .combine).accessibilityLabel("\(x.from.name) → \(x.to.name), \(Money.text(x.amount, trip.currency))")
                }
            }
            .padding(.horizontal, 12).card()
        }
    }
    private struct Face: View {
        var name: String
        var body: some View {
            VStack(spacing: 2) { Text(name.prefix(1).uppercased()).font(.footnote.bold()).foregroundStyle(DS.ink).frame(width: 34, height: 34).background(DS.knob, in: .circle); Text(name).font(.caption2).foregroundStyle(DS.mut).lineLimit(1) }.frame(width: 50)
        }
    }

    @ViewBuilder private var list: some View {
        let shown = trip.expenses.filter { e in (day.map { e.date == trip.dateText(ofDay: $0) } ?? true) && (kind == nil || e.kind == kind) }
        if shown.isEmpty { Text(L("Таких трат нет.")).font(.footnote).foregroundStyle(DS.mut) }
        let groups = Dictionary(grouping: shown, by: \.date).sorted { $0.key > $1.key }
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
                        Image(systemName: e.kind.icon).symbolRenderingMode(.hierarchical).foregroundStyle(e.kind.tint).frame(width: 42, height: 42).background(e.kind.tint.opacity(0.15), in: .rect(cornerRadius: 14, style: .continuous))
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
}

/// Весь бюджет одной карточкой: остаток, куда ушло и дни столбиками. Нажатие на день или вид фильтрует список.
struct MoneyCard: View {
    var trip: Trip
    @Binding var day: Int?
    @Binding var kind: Spend?
    var setup: () -> Void
    @Environment(Store.self) private var store
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let total = Money.total(trip), kinds = Money.byKind(trip), left = (trip.budget ?? 0) - total
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(trip.budget == nil ? L("Потрачено") : left >= 0 ? L("Осталось") : L("Перерасход")).font(.caption).foregroundStyle(DS.mut)
                    Text(Money.text(trip.budget == nil ? total : abs(left), trip.currency)).font(.face(34, .bold)).tracking(-0.8).monospacedDigit().contentTransition(.numericText()).foregroundStyle(trip.budget != nil && left < 0 ? DS.bad : DS.ink).lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer()
                Button(action: setup) { Label(trip.budget.map { L("из \(Money.text($0, trip.currency))") } ?? L("Задать бюджет"), systemImage: "slider.horizontal.3").font(.caption.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 11).frame(height: 32).track(.capsule).contentShape(Rectangle().inset(by: -6)) }.buttonStyle(Press()).accessibilityHint(L("Настроить бюджет, валюту и участников"))
            }
            if total > 0 {
                GeometryReader { g in
                    let all = max(trip.budget ?? total, total)
                    HStack(spacing: 2) {
                        ForEach(kinds, id: \.0) { k, v in RoundedRectangle(cornerRadius: 5).fill(k.tint).opacity(kind == nil || kind == k ? 1 : 0.25).frame(width: grown ? max(6, (g.size.width - CGFloat(kinds.count) * 2) * v / all) : 6) }
                        RoundedRectangle(cornerRadius: 5).fill(DS.fill)
                    }
                }
                .frame(height: 20).accessibilityHidden(true)
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(kinds, id: \.0) { k, v in
                            Button { withAnimation(DS.quick) { kind = kind == k ? nil : k } } label: {
                                HStack(spacing: 5) { Image(systemName: k.icon).font(.caption2).foregroundStyle(kind == k ? DS.onSolid : k.tint); Text(k.title).font(.caption.weight(.medium)); Text(Money.text(v.rounded(), trip.currency)).font(.caption.weight(.bold)).monospacedDigit() }
                                    .foregroundStyle(kind == k ? DS.onSolid : DS.ink).padding(.horizontal, 10).frame(height: 30).background(kind == k ? DS.solid : DS.fill, in: .capsule).contentShape(Rectangle().inset(by: -5))
                            }
                            .buttonStyle(Press()).accessibilityAddTraits(kind == k ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 14)
                }
                .scrollIndicators(.hidden).padding(.horizontal, -14)
            }
            if !trip.expenses.isEmpty || trip.budget != nil { days }
        }
        .padding(16).card(28)
        .onAppear { withAnimation(calm ? nil : .spring(duration: 0.8, bounce: 0.12)) { grown = true } }
        .sensoryFeedback(.selection, trigger: day).sensoryFeedback(.selection, trigger: kind)
    }

    /// Траты по дням без разовых. Пунктир это лимит на сегодня.
    private var days: some View {
        let now: Int? = if case .during(let d) = trip.phase(at: store.now) { d } else { nil }
        let sums = trip.days.indices.map { i in trip.expenses.filter { !$0.oneOff && $0.date == trip.dateText(ofDay: i) }.reduce(0) { $0 + $1.value } }
        let today = now.flatMap { Money.today(trip, day: $0) }, top = max(sums.max() ?? 0, today?.limit ?? 0, 1)
        let h: CGFloat = 54
        return VStack(alignment: .leading, spacing: 7) {
            if let today {
                HStack(spacing: 4) {
                    Text(today.left >= 0 ? L("Сегодня ещё \(Money.text(today.left.rounded(), trip.currency))") : L("Сегодня перерасход \(Money.text(-today.left.rounded(), trip.currency))")).font(.footnote.weight(.semibold)).foregroundStyle(today.left >= 0 ? DS.ink : DS.bad)
                    Text(L("из \(Money.text(today.limit.rounded(), trip.currency))")).font(.footnote).foregroundStyle(DS.mut)
                }
            }
            ScrollView(.horizontal) {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(sums.indices, id: \.self) { i in
                        let on = day == i, over = today.map { sums[i] > $0.limit } ?? false
                        Button { withAnimation(DS.quick) { day = on ? nil : i } } label: {
                            VStack(spacing: 4) {
                                ZStack(alignment: .bottom) {
                                    RoundedRectangle(cornerRadius: 7).fill(DS.fill).frame(height: h)
                                    RoundedRectangle(cornerRadius: 7).fill(over ? DS.bad : i == now ? DS.accent : DS.ink.opacity(0.8)).frame(height: grown ? max(sums[i] > 0 ? 6 : 0, h * sums[i] / top) : 0)
                                    if i == now, let l = today?.limit { Rectangle().fill(DS.ink.opacity(0.5)).frame(height: 1.5).offset(y: -h * l / top + 1) }
                                }
                                Text(trip.undated ? "\(i + 1)" : RuDate.short(trip.date(ofDay: i), trip.timeZone)).font(.caption2.weight(i == now || on ? .bold : .regular)).foregroundStyle(i == now || on ? DS.ink : DS.mut).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .frame(width: trip.days.count > 7 ? 40 : nil).frame(maxWidth: trip.days.count > 7 ? nil : .infinity).padding(3).overlay { if on { RoundedRectangle(cornerRadius: 10).strokeBorder(DS.ink, lineWidth: 1.5) } }
                        }
                        .buttonStyle(Press()).accessibilityLabel(L("День \(i + 1), \(Money.text(sums[i], trip.currency))"))
                    }
                }
                .containerRelativeFrame(.horizontal, alignment: .leading) { w, _ in trip.days.count > 7 ? CGFloat(trip.days.count) * 52 : w }
            }
            .scrollIndicators(.hidden).scrollDisabled(trip.days.count <= 7)
        }
    }
}

struct ExpenseView: View {
    var id: UUID?
    var scan: Bool
    @Environment(Store.self) private var store
    @Leaving private var dismiss
    @State private var draft: Expense?
    @State private var amount = ""
    @State private var rate = ""
    @State private var reading = false
    @State private var hint: String?
    @State private var dating = false
    @State private var scanning = false
    @State private var picking = false
    @State private var photo: PhotosPickerItem?
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView { if let trip = store.trip, draft != nil { form(trip) } }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                Button(id == nil ? L("Записать трату") : L("Сохранить")) { save() }.buttonStyle(Pill(look: .dark, wide: true)).disabled(value == nil)
                    .dock()
            }
            .onAppear(perform: start)
            .keeping(key, left)
            .task { await Rates.refresh(); if rate.isEmpty { fillRate() } }
            // Пришли за чеком: камера сразу, как лист встал.
            .task { if scan { try? await Task.sleep(for: .milliseconds(450)); if Scanner.available { scanning = true } else { picking = true } } }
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

    private struct Left: Codable, Equatable { var e: Expense; var amount: String; var rate: String }
    @State private var was: Left?
    @State private var back = false
    private var key: String { "expense-" + (id?.uuidString ?? "new-\(store.trip?.id.uuidString ?? "")") }
    private var left: Left? {
        guard let draft, let was else { return nil }
        // Курс приходит сам: он не правка.
        var x = Left(e: draft, amount: amount, rate: rate); if x.e.currency == was.e.currency, id == nil { x.rate = was.rate }
        return x == was || id == nil && amount.isEmpty && draft.title.isEmpty ? nil : Left(e: draft, amount: amount, rate: rate)
    }
    private func start() {
        guard draft == nil else { return }
        fresh()
        if let draft { was = Left(e: draft, amount: amount, rate: rate) }
        if !scan, let x = Drafts.take(key, as: Left.self) { draft = x.e; amount = x.amount; rate = x.rate; back = PageFit.shared.returning == nil }
    }
    private func fresh() {
        guard let t = store.trip else { return }
        if let e = t.expenses.first(where: { $0.id == id }) {
            draft = e; amount = Money.input(e.amount)
            rate = e.currency == t.currency ? "" : String(format: "%.5g", e.rate).replacingOccurrences(of: ".", with: Lang.decimal)
        } else {
            let today = DayText.text(store.now, tz: t.timeZone)
            draft = Expense(title: "", amount: 0, currency: t.expenses.last?.currency ?? t.currency, kind: .food, date: today, payer: t.expenses.last?.payer ?? t.myID, split: t.people.map(\.id))
            fillRate()
            if !scan { typing = true }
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
        store.saveExpense(e); Drafts.finish(key); dismiss()
    }

    private func bind<T>(_ k: WritableKeyPath<Expense, T>, _ or: T) -> Binding<T> { Binding(get: { draft?[keyPath: k] ?? or }, set: { draft?[keyPath: k] = $0 }) }

    @ViewBuilder private func form(_ t: Trip) -> some View {
        let d = draft!
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(id == nil ? L("Новая трата") : L("Трата")).title()
                Spacer()
                // Меню растёт из самой кнопки, а не снизу экрана.
                Menu {
                    if Scanner.available { Button { scanning = true } label: { Label(L("Снять чек"), systemImage: "camera.fill") } }
                    Button { picking = true } label: { Label(L("Выбрать фото"), systemImage: "photo") }
                } label: { Label(L("Чек"), systemImage: "doc.text.viewfinder").font(.footnote.weight(.semibold)).padding(.horizontal, 14).frame(height: 38).track(.capsule).contentShape(.capsule) }.foregroundStyle(DS.ink)
            }.headRow()
            if back { DraftNote { Drafts.drop(key); withAnimation(DS.move) { back = false; amount = ""; fresh(); if let draft { was = Left(e: draft, amount: amount, rate: rate) } } } }
            VStack(spacing: 0) {
                sum(t, d).padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 14)
                Divider().padding(.horizontal, 14)
                HStack(spacing: 10) { Image(systemName: "pencil").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut); TextField(L("На что"), text: bind(\.title, "")).submitLabel(.done) }.padding(.horizontal, 16).frame(minHeight: 50)
                let names = usual(t, d)
                if d.title.isEmpty, !names.isEmpty {
                    ScrollView(.horizontal) { HStack(spacing: 7) { ForEach(names, id: \.self) { n in Chip(title: n, on: false) { withAnimation(DS.quick) { draft?.title = n } } } }.padding(.horizontal, 14) }.scrollIndicators(.hidden).padding(.bottom, 12)
                }
            }
            .frame(maxWidth: .infinity).card(28)
            HStack(spacing: 0) {
                ForEach(Spend.allCases) { k in
                    let on = d.kind == k
                    Button { withAnimation(DS.quick) { draft?.kind = k; if id == nil { draft?.oneOff = k == .stay } } } label: {
                        VStack(spacing: 5) {
                            Image(systemName: k.icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(on ? DS.onSolid : DS.ink).symbolEffect(.bounce, value: on)
                                .frame(width: 42, height: 42).background { Circle().fill(DS.fill); if on { Circle().fill(DS.solid).matchedGeometryEffect(id: "k", in: ns) } }
                            Text(k.title).font(.face(10, on ? .bold : .medium)).foregroundStyle(on ? DS.ink : DS.mut).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityLabel(k.title).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 6).padding(.vertical, 12).card(24).sensoryFeedback(.selection, trigger: d.kind)
            Wrap(gap: 7, line: 7) {
                Chip(title: day(t, d), icon: "calendar", on: dating) { typing = false; withAnimation(DS.move) { dating.toggle() } }
                Chip(title: L("Разовая"), icon: d.oneOff ? "checkmark" : "1.circle", on: d.oneOff) { withAnimation(DS.quick) { draft?.oneOff.toggle() } }
                if t.people.count > 1 {
                    Menu { Picker(L("Кто заплатил"), selection: bind(\.payer, t.people[0].id)) { ForEach(t.people) { Text($0.name).tag($0.id) } } } label: {
                        let who = t.people.first { $0.id == d.payer }?.name ?? ""
                        HStack(spacing: 6) { Image(systemName: "creditcard.fill").font(.caption); Text(L("Платит \(who)")).lineLimit(1); Image(systemName: "chevron.down").font(.system(size: 8, weight: .heavy)).foregroundStyle(DS.mut) }.font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 13).frame(height: 36).track(.capsule)
                    }
                }
            }
            if dating {
                DatePicker(L("День"), selection: Binding(get: { DayText.date(d.date, tz: t.timeZone) }, set: { draft?.date = DayText.text($0, tz: t.timeZone); withAnimation(DS.move) { dating = false } }), displayedComponents: .date).datePickerStyle(.graphical).environment(\.timeZone, t.timeZone).padding(.horizontal, 10).card(24).transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity))
            }
            if d.oneOff { Text(L("Разовая не съедает лимит на день: билет, отель, страховка.")).font(.caption).foregroundStyle(DS.mut).padding(.horizontal, 4).transition(.opacity) }
            if t.people.count > 1 {
                Head(L("За кого"))
                Wrap(gap: 7, line: 7) {
                    ForEach(t.people) { p in
                        let on = d.split.contains(p.id)
                        Chip(title: p.name, icon: on ? "checkmark" : nil, on: on) {
                            if on { if d.split.count > 1 { draft?.split.removeAll { $0 == p.id } } } else { draft?.split.append(p.id) }
                        }
                    }
                }
            }
            if let id { Button { store.deleteExpense(id); Drafts.finish(key); dismiss() } label: { Text(L("Удалить трату")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44) } }
        }
        .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
    }
    @Namespace private var ns
    private func day(_ t: Trip, _ d: Expense) -> String {
        let today = DayText.text(store.now, tz: t.timeZone)
        return d.date == today ? L("Сегодня") : RuDate.short(DayText.date(d.date, tz: t.timeZone), t.timeZone)
    }

    /// Крупная сумма и валюта, под ними курс и остаток на день.
    @ViewBuilder private func sum(_ t: Trip, _ d: Expense) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                TextField("0", text: $amount).keyboardType(.decimalPad).focused($typing).font(.face(54, .bold)).tracking(-1.5).monospacedDigit().fixedSize().frame(minWidth: 40).accessibilityLabel(L("Сумма"))
                Menu {
                    ForEach(codes(t), id: \.self) { c in Button(Money.sign(c) == c ? c : "\(c)  \(Money.sign(c))") { withAnimation(DS.move) { draft?.currency = c; fillRate() } } }
                } label: { HStack(spacing: 4) { Text(Money.sign(d.currency)).contentTransition(.numericText()); Image(systemName: "chevron.down").font(.system(size: 9, weight: .heavy)).foregroundStyle(DS.mut) }.font(.headline).foregroundStyle(DS.ink).padding(.horizontal, 12).frame(height: 36).track(.capsule).contentShape(Rectangle().inset(by: -6)) }
                    .accessibilityLabel(L("Валюта \(d.currency)"))
            }
            .minimumScaleFactor(0.4).frame(maxWidth: .infinity).contentShape(.rect).onTapGesture { typing = true }
            if reading { ProgressView(L("Читаю чек")).controlSize(.small).font(.caption) }
            if let hint { Text(hint).font(.caption).foregroundStyle(DS.mut).multilineTextAlignment(.center) }
            if d.currency != t.currency {
                HStack(spacing: 7) {
                    Text("1 \(d.currency) =").foregroundStyle(DS.mut)
                    TextField(L("курс"), text: $rate).keyboardType(.decimalPad).multilineTextAlignment(.center).frame(width: 82, height: 34).track(.capsule)
                    Text(t.currency).foregroundStyle(DS.mut)
                    if let value { Text("≈ \(Money.text(value, t.currency))").fontWeight(.semibold) }
                }
                .font(.footnote).monospacedDigit()
                if rate.isEmpty { Text(L("Курса нет в телефоне. Подключись к интернету или впиши его сам.")).font(.caption).foregroundStyle(DS.bad).multilineTextAlignment(.center) } else {
                    Link("Rates By Exchange Rate API", destination: URL(string: "https://www.exchangerate-api.com")!).font(.caption2).foregroundStyle(DS.mut)
                }
            }
            if let line = effect(t, d) { Text(line).font(.footnote).foregroundStyle(DS.mut).contentTransition(.numericText()) }
        }
    }

    /// Что останется на сегодня после этой траты.
    private func effect(_ t: Trip, _ d: Expense) -> String? {
        guard id == nil, let v = value, v > 0, !d.oneOff, let i = t.days.indices.first(where: { t.dateText(ofDay: $0) == d.date }), let b = Money.today(t, day: i) else { return nil }
        let left = b.left - v
        return left >= 0 ? L("На день останется \(Money.text(left.rounded(), t.currency))") : L("Перерасход за день \(Money.text(-left.rounded(), t.currency))")
    }
    /// Подсказки названия: прошлые траты этого вида и места сегодняшнего плана.
    private func usual(_ t: Trip, _ d: Expense) -> [String] {
        let kinds: [PlaceKind] = switch d.kind { case .food: [.food, .cafe]; case .tickets: [.museum, .sight, .view]; case .stay: [.stay]; case .shopping: [.shop]; default: [] }
        let day = t.days.indices.first { t.dateText(ofDay: $0) == d.date }.map { t.items($0).map(\.place).filter { kinds.contains($0.kind) }.map(\.name) } ?? []
        var seen = Set<String>()
        return Array((day + t.expenses.reversed().filter { $0.kind == d.kind }.map(\.title)).filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(6))
    }
    private func codes(_ t: Trip) -> [String] { ([t.currency] + Set(t.expenses.map(\.currency)).sorted() + Money.popular).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
}

struct BudgetSettings: View {
    @Environment(Store.self) private var store
    @Leaving private var dismiss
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
                    Head(L("Кто едет"))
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
                            Button { addPerson(t) } label: { Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(DS.ink).frame(width: 44, height: 44) }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityLabel(L("Добавить человека"))
                        }
                        .frame(minHeight: 44)
                    }
                    .padding(.horizontal, 16).card()
                    Text(L("Траты делятся поровну. Кто участвует в каждой, выбирается в самой трате.")).font(.caption).foregroundStyle(DS.mut)
                    Link(L("Курсы: Rates By Exchange Rate API"), destination: URL(string: "https://www.exchangerate-api.com")!).font(.caption).foregroundStyle(DS.mut)
                }
                .padding(.horizontal, 16).page()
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
