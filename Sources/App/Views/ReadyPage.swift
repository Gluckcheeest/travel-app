import SwiftUI

extension ReadyItem.Kind {
    var title: String { switch self { case .dates: L("Даты"); case .days: L("План по дням"); case .stay: L("Жильё"); case .tickets: L("Билеты"); case .entry: L("Въезд"); case .docs: L("Документы"); case .pack: L("Чемодан"); case .money: L("Бюджет") } }
    var icon: String { switch self { case .dates: "calendar"; case .days: "point.topleft.down.to.point.bottomright.curvepath.fill"; case .stay: "bed.double.fill"; case .tickets: "ticket.fill"; case .entry: "person.text.rectangle.fill"; case .docs: "lock.doc.fill"; case .pack: "suitcase.fill"; case .money: "creditcard.fill" } }
    /// Что сделать, словами кнопки.
    var act: String { switch self { case .dates: L("Выбрать даты"); case .days: L("Открыть план"); case .stay: L("Найти жильё"); case .tickets: L("К билетам"); case .entry: L("Проверить въезд"); case .docs: L("Открыть документы"); case .pack: L("Собрать чемодан"); case .money: L("Задать бюджет") } }
}

/// Кольцо готовности с числом внутри.
struct ReadyRing: View {
    var part: Double
    var size: CGFloat = 52
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        ZStack {
            Circle().stroke(DS.fill, lineWidth: size * 0.11)
            Circle().trim(from: 0, to: shown).stroke(DS.accent, style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round)).rotationEffect(.degrees(-90))
            if part >= 1 { Image(systemName: "checkmark").font(.system(size: size * 0.32, weight: .bold)).transition(.scale) } else { Text("\(Int(part * 100))%").font(.face(size * 0.27, .bold)).monospacedDigit().contentTransition(.numericText(value: part)) }
        }
        .foregroundStyle(DS.ink).padding(size * 0.055).frame(width: size, height: size)
        .onAppear { if calm { shown = part } else { withAnimation(.spring(duration: 0.9, bounce: 0.12).delay(0.1)) { shown = part } } }
        .onChange(of: part) { withAnimation(calm ? nil : .spring(duration: 0.6, bounce: 0.15)) { shown = part } }
        .accessibilityElement().accessibilityLabel(L("Готово на \(Int(part * 100)) %"))
    }
}

@MainActor
private func readiness(_ t: Trip, _ store: Store) -> (items: [ReadyItem], next: ReadyItem?) {
    let i = Ready.items(t, home: store.world.home?.code ?? store.world.citizenship, today: store.today)
    return (i, Ready.next(i, trip: t, today: store.today))
}

extension UIState {
    func open(_ k: ReadyItem.Kind, _ t: Trip) {
        switch k {
        case .dates: page = .when
        case .days: page = nil; segment = .plan; tab = .plan; whole = true; detent = .full
        case .stay: page = .hotel(nil)
        case .tickets: if let p = t.places.filter({ $0.prep?.ticket == .ahead && $0.prep?.bought != true }).min(by: { (t.buyBy($0) ?? "9") < (t.buyBy($1) ?? "9") }) { let d = t.dayIndex(of: p.id); page = .place(p.id, day: d, stop: d.flatMap { x in t.days[x].stops.first { $0.placeID == p.id }?.id }) }
        case .entry: page = .tool(.entry)
        case .docs: page = .docs
        case .pack: page = .tool(.pack)
        case .money: page = .budget
        }
    }
}

/// Карточка на «Сейчас» и в обзоре: кольцо и одно следующее дело.
struct ReadyCard: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    var body: some View {
        let r = readiness(trip, store)
        Button { ui.page = .ready } label: {
            HStack(spacing: 13) {
                ReadyRing(part: Ready.total(r.items))
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.next == nil ? L("Всё готово к поездке") : L("Готовность поездки")).font(.subheadline.weight(.semibold))
                    if let n = r.next { Text("\(n.kind.title): \(n.sub)").font(.caption).foregroundStyle(DS.mut).lineLimit(2).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(DS.mut)
            }
            .foregroundStyle(DS.ink).padding(12).card(22).contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

struct ReadyPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    var body: some View {
        ScrollView {
            if let t = store.trip {
                let r = readiness(t, store), part = Ready.total(r.items)
                VStack(alignment: .leading, spacing: 14) {
                    Text(L("Готовность поездки")).title(t.undated ? RuDate.range(t) : left(t))
                    VStack(spacing: 14) {
                        ReadyRing(part: part, size: 136)
                        if let n = r.next {
                            VStack(spacing: 2) { Text(L("Дальше: \(n.kind.title.lowercased())")).font(.headline); Text(n.sub).font(.subheadline).foregroundStyle(DS.mut).multilineTextAlignment(.center) }
                            Button { ui.open(n.kind, t) } label: { Label(n.kind.act, systemImage: n.kind.icon) }.buttonStyle(Pill(look: .dark, wide: true))
                        } else { Text(L("Осталось только поехать")).font(.headline) }
                    }
                    .padding(18).frame(maxWidth: .infinity).card(28)
                    VStack(spacing: 0) {
                        ForEach(r.items) { i in
                            if i.id != r.items.first?.id { Divider().padding(.leading, 52) }
                            row(i, t)
                        }
                    }
                    .padding(.horizontal, 13).padding(.vertical, 4).card(24)
                    Text(L("Кружок закрывает пункт руками: если он не нужен или уже сделан вне приложения.")).font(.footnote).foregroundStyle(DS.mut)
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
            }
        }
        .sensoryFeedback(.success, trigger: store.trip?.checked)
    }
    private func left(_ t: Trip) -> String {
        switch t.phase(at: store.now) {
        case .before(let d): L("До отъезда \(Fmt.plural(d, L("день"), L("дня"), L("дней")))")
        case .during: L("Ты уже в пути")
        case .after: L("Поездка позади")
        }
    }
    private func row(_ i: ReadyItem, _ t: Trip) -> some View {
        HStack(spacing: 4) {
            Button { ui.open(i.kind, t) } label: {
                HStack(spacing: 12) {
                    Image(systemName: i.kind.icon).font(.subheadline.weight(.semibold)).foregroundStyle(i.done ? DS.mut : DS.ink).frame(width: 40, height: 40).background(DS.fill, in: .rect(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(i.kind.title).font(.subheadline.weight(.semibold)).foregroundStyle(i.done ? DS.mut : DS.ink)
                        Text(i.skipped && i.part < 1 ? L("Отмечено тобой") : i.sub).font(.caption).foregroundStyle(DS.mut).lineLimit(2).multilineTextAlignment(.leading)
                        if !i.done, i.part > 0 { Bar(part: i.part, color: DS.accent).frame(maxWidth: 130) }
                    }
                    Spacer(minLength: 4)
                }
                .padding(.vertical, 9).contentShape(.rect)
            }
            .buttonStyle(Press())
            Button { withAnimation(DS.move) { store.change(nil) { if $0.checked.remove(i.id) == nil { $0.checked.insert(i.id) } } } } label: { Check(on: i.done).frame(width: 44, height: 48).contentShape(.rect) }
                .buttonStyle(Press()).disabled(i.part >= 1 && !i.skipped).accessibilityLabel(L("Закрыть пункт «\(i.kind.title)»")).accessibilityAddTraits(i.done ? .isSelected : [])
        }
    }
}

// MARK: почему план такой

struct WhyPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    var body: some View {
        ScrollView {
            if let t = store.trip {
                let loose = t.places.filter { p in p.kind != .stay && p.kind != .move && t.dayIndex(of: p.id) == nil }
                LazyVStack(alignment: .leading, spacing: 14) {
                    Text(L("Почему план такой")).title(L("\(Fmt.plural(t.days.count, L("день"), L("дня"), L("дней"))), \(Fmt.km(t.days.indices.reduce(0) { $0 + Planner.totalKm(t.items($1)) })) пути"))
                    if !t.wishes.isEmpty { Wrap(gap: 6, line: 6) { ForEach(Wish.allCases.filter(t.wishes.contains)) { w in Label(w.title, systemImage: w.icon).font(.footnote.weight(.semibold)).padding(.horizontal, 12).frame(height: 34).background(DS.card, in: .capsule) } } }
                    let days = t.days.indices.map { t.items($0).map(\.place) }, empty = t.days.indices.filter { days[$0].isEmpty }, free = t.wishes.contains(.free) ? 1 : 0
                    if empty.count > free { few(t, empty) }
                    if days.flatMap({ $0 }).count > 1 { RouteMini(days: days, height: 168, trip: t) }
                    ForEach(t.days.indices.filter { !days[$0].isEmpty }, id: \.self) { d in day(t, d) }
                    if !empty.isEmpty { blank(t, empty) }
                    if !loose.isEmpty {
                        Head(L("Остались без дня: \(loose.count)"))
                        VStack(spacing: 0) {
                            ForEach(loose) { p in
                                let w = Why.left(p, t), best = TripBuilder.best(p, in: t)
                                if p.id != loose.first?.id { Divider().padding(.leading, 62) }
                                PlaceLine(place: p) { if best != nil { Button { withAnimation(DS.move) { _ = store.assign([p.id]) } } label: { Text(L("Поставить")).font(.caption.weight(.semibold)).padding(.horizontal, 11).frame(height: 32).track(.capsule).contentShape(Rectangle().inset(by: -6)) }.buttonStyle(Press()) } }
                                line(w).padding(.leading, 62).padding(.bottom, 9).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 4).card(24)
                    }
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { Button { ui.landed() } label: { Text(L("К плану")) }.buttonStyle(Pill(look: .dark, wide: true)).dock() }
    }
    private func line(_ l: Why.Line) -> some View { Label { Text(l.text).multilineTextAlignment(.leading) } icon: { Image(systemName: l.icon).frame(width: 20) }.font(.footnote).foregroundStyle(l.bad ? DS.bad : DS.mut) }
    /// Мест не хватило: говорим прямо и даём, чем заполнить.
    private func few(_ t: Trip, _ empty: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Plate(icon: "magnifyingglass", hex: 0xC76A00, size: 40)
                VStack(alignment: .leading, spacing: 2) { Text(L("Мест хватило не на все дни")).font(.headline); Text(L("Пустых дней: \(empty.count). Найди ещё места или добавь город, дни заполнятся.")).font(.footnote).foregroundStyle(DS.mut).fixedSize(horizontal: false, vertical: true) }
            }
            HStack(spacing: 8) {
                Button { ui.day = empty[0]; ui.page = .add } label: { Label(L("Найти места"), systemImage: "magnifyingglass") }.buttonStyle(Pill(look: .dark, wide: true))
                Button { ui.page = .cities } label: { Label(L("Города"), systemImage: "building.2.fill") }.buttonStyle(Pill(wide: true))
            }
        }
        .padding(14).card(26)
    }
    /// Пустые дни строками одной карточки, а не отдельными пустыми карточками.
    private func blank(_ t: Trip, _ l: [Int]) -> some View {
        VStack(spacing: 0) {
            ForEach(l, id: \.self) { d in
                if d != l.first { Divider().padding(.leading, 13) }
                Button { ui.day = d; ui.page = .add } label: {
                    HStack(spacing: 10) {
                        Text(L("День \(d + 1)")).font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 11).padding(.vertical, 5).background(DS.day(d), in: .capsule)
                        Text(t.undated ? L("Свободный день") : RuDate.short(t.date(ofDay: d), t.timeZone) + ", " + L("свободный день")).font(.subheadline).foregroundStyle(DS.mut).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        Label(L("Место"), systemImage: "plus").font(.footnote.weight(.semibold)).padding(.horizontal, 12).frame(height: 32).track(.capsule)
                    }
                    .foregroundStyle(DS.ink).frame(minHeight: 52).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityLabel(L("Добавить место в день \(d + 1)"))
            }
        }
        .padding(.horizontal, 13).card(24)
    }
    /// Шапка открывает день в плане, каждая карточка открывает своё место.
    private func day(_ t: Trip, _ d: Int) -> some View {
        let items = t.items(d), sun = t.undated ? nil : Sun(t.center(d), day: t.date(ofDay: d), tz: t.zone(d)), l = Why.day(t, d, sunset: sun?.set)
        return VStack(alignment: .leading, spacing: 11) {
            Button { ui.landed(); ui.whole = false; ui.day = d } label: {
                HStack(spacing: 8) {
                    Text(L("День \(d + 1)")).font(.caption.bold()).foregroundStyle(.white).fixedSize().padding(.horizontal, 11).padding(.vertical, 5).background(DS.day(d), in: .capsule)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Cluster.make(items.map(\.place)).map(\.name).prefix(2).joined(separator: ", ")).font(.subheadline.weight(.semibold)).lineLimit(1)
                        if !t.undated { Text(RuDate.short(t.date(ofDay: d), t.timeZone)).font(.caption).foregroundStyle(DS.mut) }
                    }
                    Spacer(minLength: 4)
                    if items.count > 1 { Text(Fmt.km(Planner.totalKm(items))).font(.caption).monospacedDigit().foregroundStyle(DS.mut) }
                    Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut)
                }
                .frame(minHeight: 36).contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityHint(L("Открыть день в плане"))
            if !items.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 9) {
                        ForEach(Array(items.enumerated()), id: \.element.stop.id) { i, e in
                            Button { ui.page = .place(e.place.id, day: d, stop: e.stop.id) } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    PlacePicture(place: e.place).frame(width: 128, height: 88).clipShape(.rect(cornerRadius: 17, style: .continuous))
                                        .overlay(alignment: .topLeading) { Text("\(i + 1)").font(.caption2.bold()).foregroundStyle(.white).frame(width: 22, height: 22).background(DS.day(d), in: .circle).overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }.padding(6) }
                                    Text(e.place.name).font(.caption.weight(.semibold)).lineLimit(1)
                                    Text(Fmt.time(e.stop.start)).font(.caption2).monospacedDigit().foregroundStyle(DS.mut)
                                }
                                .frame(width: 128, alignment: .leading).contentShape(.rect)
                            }
                            .buttonStyle(Press())
                        }
                    }
                    .padding(.horizontal, 13)
                }
                .scrollIndicators(.hidden).padding(.horizontal, -13)
            }
            VStack(alignment: .leading, spacing: 6) { ForEach(l) { line($0) } }
            if l.contains(where: { $0.icon == "arrow.triangle.swap" }) { Button { withAnimation(DS.move) { store.straighten(d) } } label: { Label(L("Выпрямить маршрут"), systemImage: "arrow.triangle.swap") }.buttonStyle(Pill(wide: true)) }
        }
        .padding(13).frame(maxWidth: .infinity, alignment: .leading).card(24)
    }
}

// MARK: подготовка места

/// Когда идти, билет и что взять: у места в поездке и в коллекции одна и та же карточка.
struct PrepCard<Extra: View>: View {
    var place: Place
    @Binding var prep: Prep
    /// Минуты заката в день визита.
    var sunset: Int?
    /// До какого дня купить билет.
    var by: String?
    /// Ещё строки той же карточки.
    @ViewBuilder var extra: Extra
    @State private var text = ""
    var body: some View {
        let h = Prep.hints(place)
        VStack(alignment: .leading, spacing: 0) {
            Menu {
                ForEach(Prep.Moment.allCases) { m in Button { withAnimation(DS.quick) { prep.moment = prep.moment == m ? nil : m } } label: { Label(name(m), systemImage: prep.moment == m ? "checkmark" : m.icon) } }
            } label: { line("sun.horizon.fill", L("Когда идти"), prep.moment.map(name), h.moment.map(name)) }
            divider
            Menu {
                ForEach(Prep.Ticket.allCases) { k in Button { withAnimation(DS.move) { prep.ticket = prep.ticket == k ? nil : k }; if prep.ticket == .ahead { Task { _ = await Reminders.ask() } } } label: { if prep.ticket == k { Label(k.title, systemImage: "checkmark") } else { Text(k.title) } } }
            } label: { line("ticket.fill", L("Билет"), prep.ticket?.title, nil) }
            if prep.ticket == .ahead {
                VStack(spacing: 0) {
                    if !prep.bought { HStack { VStack(alignment: .leading, spacing: 1) { Text(L("Купить до визита за")).font(.subheadline); if let by { Text(L("Напомню \(Ready.day(by))")).font(.caption).foregroundStyle(DS.mut) } }; Spacer(minLength: 4); Steps(title: L("За сколько дней"), value: $prep.lead, range: 1...120) { Fmt.plural($0, L("день"), L("дня"), L("дней")) } }.frame(minHeight: 50) }
                    Toggle(L("Билет куплен"), isOn: $prep.bought.animation(DS.move)).font(.subheadline).toggleStyle(Switch()).frame(minHeight: 46)
                }
                .padding(.leading, 45).transition(.opacity)
            }
            divider
            extra
            if Extra.self != EmptyView.self { divider }
            line("bag.fill", L("Взять с собой"), nil, nil, plain: true)
            let more = h.bring.filter { !prep.bring.contains($0) }
            if !prep.bring.isEmpty || !more.isEmpty {
                Wrap(gap: 7, line: 8) {
                    ForEach(prep.bring, id: \.self) { x in Chip(title: x, icon: "xmark", on: true) { withAnimation(DS.quick) { prep.bring.removeAll { $0 == x } } }.accessibilityHint(L("Убрать")) }
                    ForEach(more, id: \.self) { x in Chip(title: x, icon: "plus", on: false) { withAnimation(DS.quick) { prep.bring.append(x) } } }
                }
                .padding(.leading, 45).padding(.bottom, 4)
            }
            HStack { TextField(L("Добавить своё"), text: $text).font(.subheadline).submitLabel(.done).onSubmit(add); if !text.isEmpty { Button(action: add) { Image(systemName: "arrow.up.circle.fill").font(.title3).frame(width: 40, height: 36) }.accessibilityLabel(L("Добавить")) } }.frame(minHeight: 38)
            .padding(.leading, 45)
        }
        .foregroundStyle(DS.ink).padding(.horizontal, 13).padding(.vertical, 5).card(24).sensoryFeedback(.selection, trigger: prep)
    }
    private var divider: some View { Divider().padding(.leading, 45) }
    private func name(_ m: Prep.Moment) -> String { m.title + (Prep.minute(m, place, sunset: sunset).map { ", \(Fmt.time($0))" } ?? "") }
    /// Строка с выбором справа. Догадка по виду места бледная и со звёздочкой, пока её не подтвердили.
    private func line(_ icon: String, _ t: String, _ value: String?, _ hint: String?, plain: Bool = false) -> some View {
        HStack(spacing: 11) {
            Plate(icon: icon, hex: 0x1669C0, size: 34); Text(t).font(.subheadline.weight(.semibold)); Spacer(minLength: 6)
            if !plain {
                HStack(spacing: 5) {
                    if value == nil, hint != nil { Image(systemName: "sparkles").font(.caption2) }
                    Text(value ?? hint ?? L("Выбрать")).font(.footnote.weight(value == nil ? .medium : .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(value == nil ? DS.mut : DS.ink)
            }
        }
        .foregroundStyle(DS.ink).frame(minHeight: 48).contentShape(.rect).accessibilityElement(children: .combine)
    }
    private func add() { let s = text.trimmingCharacters(in: .whitespaces); text = ""; if !s.isEmpty, !prep.bring.contains(s) { withAnimation(DS.quick) { prep.bring.append(String(s.prefix(40))) } } }
}

extension PrepCard where Extra == EmptyView { init(place: Place, prep: Binding<Prep>, sunset: Int? = nil, by: String? = nil) { self.init(place: place, prep: prep, sunset: sunset, by: by) { EmptyView() } } }

/// Где ещё встретилось это место: ролики, статьи и списки, которые его советуют.
struct MetIn: View {
    var place: Place
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    var body: some View {
        let s = store.world.shelf, l = s.spots.first { Shelf.same($0.place, place) }.map(s.origins) ?? []
        if !l.isEmpty {
            Head(l.count > 1 ? L("Советуют в \(Fmt.plural(l.count, L("источнике"), L("источниках"), L("источниках")))") : L("Откуда это место"))
            ScrollView(.horizontal) { HStack(alignment: .top, spacing: 10) { ForEach(l) { o in Button { ui.page = .source(o.id) } label: { OriginCard(origin: o, places: s.spots(from: o.id).map(\.place)) }.buttonStyle(Press()) } }.padding(.horizontal, 16) }
                .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
    }
}
