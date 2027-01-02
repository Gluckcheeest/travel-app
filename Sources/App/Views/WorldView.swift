import SwiftUI

extension Mark {
    var tint: Color { switch self { case .been: DS.accent; case .plan: DS.route; case .dream: Color.tint(0xB02A66) } }
    var soft: Color { switch self { case .been: DS.accent.opacity(0.13); case .plan: DS.fill; case .dream: Color.soft(0xB02A66) } }
    var icon: String { switch self { case .been: "checkmark"; case .plan: "airplane"; case .dream: "heart.fill" } }
}

struct WorldHeader: View {
    @Environment(Store.self) private var store
    var body: some View {
        let _ = Library.shared.towns.count
        let m = store.world.all(store.trips, today: DayText.text(store.now, tz: .current))
        let n = World.count(m)
        Text(n == 0 ? L("Мир") : Fmt.plural(n, L("страна"), L("страны"), L("стран"))).title().contentTransition(.numericText())
        Text(n == 0 ? L("Отметь, где уже был") : L("\(max(1, Int((Double(n) / 193 * 100).rounded())))% из 193 государств ООН")).font(.footnote).foregroundStyle(DS.mut)
    }
}

struct WorldView: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var filter: Mark = .been

    var body: some View {
        // Обращение к снимкам нужно, чтобы список обновился, когда они прочитаны.
        let photos = Dictionary(grouping: Library.shared.towns, by: \.code).mapValues { $0.reduce(0) { $0 + $1.count } }
        let all = store.world.all(store.trips, today: DayText.text(store.now, tz: .current)), own = store.world.home?.code ?? Library.shared.homeTown.map { String($0.prefix(2)) }
        let list = all.filter { $0.value == filter }.keys.sorted { Atlas.name($0) < Atlas.name($1) }
        let been = World.count(all)
        VStack(alignment: .leading, spacing: 11) {
            if been > 0 {
                let goal = [5, 10, 25, 50, 75, 100, 150, 193].first { $0 > been } ?? 193
                HStack(spacing: 10) { Ruler(part: Double(been) / Double(goal), color: DS.accent); if goal > been { Text(L("ещё \(goal - been) до \(goal)")).font(.caption).foregroundStyle(DS.mut).fixedSize() } }
            }
            if Library.shared.snaps.isEmpty {
                Button { ui.page = .photos } label: { Row(icon: "photo.stack.fill", title: L("Собрать карту из фото"), sub: L("Страны, города и поездки по геометкам"), hex: 0x9A2C8F) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }.padding(.horizontal, 12).padding(.vertical, 3).card() }.buttonStyle(Press())
            }
            Head(L("Где я был"))
            Tiles {
                Tile(icon: "book.closed.fill", title: L("Паспорт"), hex: 0x14614A) { ui.page = .passport }
                Tile(icon: "flag.checkered", title: L("Вехи"), hex: 0xA35C00) { ui.page = .milestones }
                Tile(icon: "chart.bar.fill", title: L("Итоги"), hex: 0x1669C0) { ui.page = .stats }
                Tile(icon: "calendar", title: L("Календарь"), hex: 0xB4470B) { ui.page = .calendar }
                Tile(icon: "clock.arrow.circlepath", title: L("Хроника"), hex: 0x6A45C8) { ui.page = .timeline }
                Tile(icon: "photo.on.rectangle.angled", title: L("Фото"), hex: 0x9A2C8F) { ui.page = .photos }
                Tile(icon: "sparkles.rectangle.stack.fill", title: L("В этот день"), hex: 0xB02A66) { ui.page = .memories }
                Tile(icon: "flashlight.on.fill", title: L("Карта света"), hex: 0xA35C00) { ui.page = .lit }
                Tile(icon: "map.fill", title: L("Картинка"), hex: 0x0F6170) { ui.page = .atlas }
                Tile(icon: "building.columns.fill", title: L("Наследие"), hex: 0x8A4B10) { ui.page = .heritage(nil) }
            }
            Head(L("Создать"))
            Tiles {
                Tile(icon: "film.stack", title: L("Фильм"), hex: 0xC02860) { ui.page = .film(nil) }
                Tile(icon: "envelope.fill", title: L("Открытка"), hex: 0xB02A4E) { ui.page = .card(nil) }
                Tile(icon: "sparkles", title: L("Год"), hex: 0xA35C00) { ui.page = .year(nil) }
                Tile(icon: "tablecells", title: L("Выгрузка"), hex: 0x0F6170) { ui.page = .export }
            }
            Head(L("Дальше"))
            Tiles {
                Tile(icon: "hourglass", title: L("Дни"), hex: 0xB4470B) { ui.page = .limits }
                Tile(icon: "flag.fill", title: L("Границы"), hex: 0x16834F) { ui.page = .borders }
                Tile(icon: "target", title: L("Цели"), hex: 0xC4213A) { ui.page = .goals }
                Tile(icon: "figure.walk", title: L("Характер"), hex: 0x4338B8) { ui.page = .temper }
                Tile(icon: "qrcode", title: L("Сравнить"), hex: 0x16834F) { ui.page = .compare(nil) }
                Tile(icon: "wrench.and.screwdriver.fill", title: L("Инструменты"), hex: 0x0F6170) { ui.page = .kits }
                Tile(icon: "gearshape.fill", title: L("Настройки"), hex: 0x50555E) { ui.page = .settings }
            }
            HStack {
                ForEach(Mark.allCases) { m in Chip(title: "\(m.title) \(all.filter { $0.value == m }.count)", icon: m.icon, on: filter == m) { withAnimation(DS.quick) { filter = m } } }
                Spacer(minLength: 0)
                Button { ui.page = .countries } label: { Image(systemName: "plus").font(.footnote.bold()).foregroundStyle(DS.onSolid).frame(width: 34, height: 34).background(DS.solid, in: .circle).contentShape(Rectangle().inset(by: -5)) }.buttonStyle(Press()).accessibilityLabel(L("Отметить"))
            }
            .padding(.top, 6)
            if list.isEmpty {
                Blank(icons: [("globe.europe.africa.fill", 0x2F6BD8), (filter.icon, filter == .been ? 0xC76A00 : filter == .plan ? 0x1669C0 : 0xB02A66), ("flag.fill", 0x16834F)], hex: filter == .been ? 0xC76A00 : filter == .plan ? 0x1669C0 : 0xB02A66,
                      title: filter == .been ? L("Отметь первую страну") : filter == .plan ? L("Куда дальше?") : L("О чём мечтаешь?"),
                      text: filter == .been ? L("Нажми на страну на глобусе или собери прошлые поездки из фото.") : filter == .plan ? L("Страны будущих поездок появятся здесь сами.") : L("Отметь страны, куда хочется.")) {
                    if filter != .plan { Button { ui.page = .countries } label: { Label(L("Выбрать страны"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true)) }
                }
            }
            if filter == .been, !list.isEmpty {
                ScrollView(.horizontal) { HStack(spacing: 14) { ForEach(list, id: \.self) { c in Button { ui.page = .country(c) } label: { Stamp(code: c, date: stampDate(c)) }.buttonStyle(Press()) } }.padding(.horizontal, 16).padding(.vertical, 12) }
                    .scrollIndicators(.hidden).background(Color(0xF3EFE4, 0x221F18, 0.8, 0.8)).clipShape(.rect(cornerRadius: 18))
            }
            ForEach(list, id: \.self) { c in
                Button { ui.page = .country(c) } label: {
                    HStack(spacing: 12) {
                        Text(Atlas.flag(c)).font(.body).frame(width: 34, height: 34).background(DS.fill, in: .rect(cornerRadius: 10))
                        Text(Atlas.name(c)).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink)
                        Spacer()
                        let n = store.world.visits.filter { $0.code == c }.count + store.trips.filter { $0.code == c && !$0.isSample }.count + store.world.past.filter { $0.code == c }.count
                        if c == own { Tag(text: L("дом"), icon: "house.fill", bg: Color.soft(0x16A35F), fg: Color.tint(0x16834F)) }
                        else if n > 0 { Text(Fmt.plural(n, L("поездка"), L("поездки"), L("поездок"))).font(.caption).foregroundStyle(DS.mut) }
                        else if let k = photos[c] { Text(L("\(k) фото")).font(.caption).foregroundStyle(DS.mut) }
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(DS.mut)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(Press())
            }
        }
        .sensoryFeedback(.success, trigger: been)
    }
}

extension WorldView {
    /// Дата последней поездки, если приложение её знает.
    private func stampDate(_ c: String) -> String? {
        let today = DayText.text(store.now, tz: .current)
        return (store.world.past.filter { $0.code == c }.map(\.to) + store.world.visits.filter { $0.code == c }.map(\.to) + store.trips.filter { $0.code == c && !$0.isSample && $0.start <= today }.map(\.start)).max()
    }
}

/// Штамп в паспорте. Форма, цвет и наклон у каждой страны свои и не меняются.
struct Stamp: View {
    var code: String
    var date: String?
    private var seed: Int { code.unicodeScalars.reduce(7) { $0 * 31 + Int($1.value) } }
    var body: some View {
        let ink = Color.tint([0x1F4E9E, 0x9A2340, 0x1E6B45, 0x5A3591, 0x8A4B10][seed % 5])
        VStack(spacing: 3) {
            Text(Atlas.name(code).uppercased()).font(.face(13, .heavy)).lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center)
            Text(date.map { let p = DayText.parts($0); return String(format: "%02d.%02d.%04d", p.2, p.1, p.0) } ?? "✓").font(.system(size: 12, weight: .bold, design: .monospaced))
            Text(code).font(.system(size: 11, weight: .semibold, design: .monospaced))
        }
        .foregroundStyle(ink).padding(12).frame(width: 112, height: 88)
        .overlay { let r: CGFloat = [8, 44, 22][seed / 5 % 3]; RoundedRectangle(cornerRadius: r).strokeBorder(ink, lineWidth: 2.5); RoundedRectangle(cornerRadius: max(2, r - 5)).strokeBorder(ink.opacity(0.6), lineWidth: 1).padding(5) }
        .rotationEffect(.degrees(Double(seed % 13) - 6)).opacity(0.88)
        .accessibilityLabel(L("Штамп: \(Atlas.name(code))"))
    }
}

extension World.Origin {
    var short: String { switch self { case .visit: L("визит"); case .photo: L("по фото"); case .trip: L("из поездки"); case .home: L("дом") } }
    var why: String { switch self { case .visit: L("Здесь есть записанный визит. Удали его, и отметка снимется."); case .photo: L("Страна найдена по твоим фото, поэтому отметка останется."); case .trip: L("Сюда есть поездка в приложении, поэтому отметка останется."); case .home: L("Это твой дом, поэтому отметка останется.") } }
}
extension Store {
    /// false: отметку держит что-то кроме руки, менять нечего.
    func toggle(_ code: String, _ m: Mark) -> Bool {
        guard let n = world.toggled(code, m, trips, today: today) else { return false }
        changeWorld(nil) { $0.marks = n }; return true
    }
}

struct CountryPage: View {
    var code: String
    @State private var held = false

    /// Сколько пройдено: кольцо, число и переход.
    private func part(_ t: String, _ i: String, _ h: UInt32, _ n: Int, _ all: Int, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 10) {
                Ring3(part: Double(n) / Double(max(1, all)), icon: i, hex: h, size: 40)
                VStack(alignment: .leading, spacing: 0) { Text(t).font(.footnote.weight(.semibold)); Text(L("\(n) из \(all)")).font(.caption).foregroundStyle(DS.mut).monospacedDigit() }
                Spacer(minLength: 0); Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut)
            }
            .foregroundStyle(DS.ink).padding(11).frame(maxWidth: .infinity).card(22).contentShape(.rect)
        }
        .buttonStyle(Press())
    }

    /// Страна начинается с её столицы.
    private var hero: some View {
        let f = Facts.all[code], place = f?.capitalCoord.map { Place(name: f?.capital ?? "", kind: .sight, coord: $0) }
        return Hero(height: 262) {
            ZStack {
                if place == nil { DS.night }
                if let place { PlacePicture(place: place, size: 1000) }
            }
        } over: {
            HStack(spacing: 12) { Text(Atlas.flag(code)).font(.system(size: 42)); VStack(alignment: .leading, spacing: 0) { Text(Atlas.name(code)).font(.face(32, .bold)).tracking(-0.9).lineLimit(1).minimumScaleFactor(0.6); if let c = f?.capital { Text(L("Столица: \(c)")).font(.subheadline) } } }
        }
        .accessibilityElement(children: .combine)
    }

    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Leaving private var dismiss

    var body: some View {
        let trips = store.trips.filter { $0.code == code }, past = store.world.past.filter { $0.code == code }.sorted { $0.from > $1.from }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                hero
                HStack(spacing: 6) {
                    let _ = Library.shared.towns.count
                    let mark = store.world.all(store.trips, today: store.today)[code]
                    ForEach(Mark.allCases) { m in
                        let on = mark == m
                        Button { withAnimation(DS.quick) { held = !store.toggle(code, m) } } label: {
                            Label(m.title, systemImage: m.icon).labelStyle(.titleAndIcon).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(on ? DS.onSolid : DS.ink).frame(maxWidth: .infinity, minHeight: 40).chipBack(on).contentShape(.capsule)
                        }
                        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .sensoryFeedback(.selection, trigger: store.world.marks[code]).sensoryFeedback(.warning, trigger: held) { _, n in n }
                if held, let o = store.world.origin(code, store.trips) { Text(o.why).font(.footnote).foregroundStyle(DS.mut).transition(.opacity) }
                HStack(spacing: 8) {
                    Button { ui.page = .visit(nil, code) } label: { Label(L("Записать визит"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true))
                    if Library.shared.towns.contains(where: { $0.code == code }) { Round(icon: "photo.stack", label: L("Фото"), size: 48) { ui.page = .photoCountry(code, nil) } }
                }
                let visits = store.world.visits.filter { $0.code == code }.sorted { $0.from > $1.from }, r = Regions.of(code)
                let u = Heritage.all(.unesco).filter { $0.c == code }
                if !r.isEmpty || !u.isEmpty {
                    HStack(spacing: 10) {
                        if !r.isEmpty { part(L("Регионы"), "map.fill", 0xC76A00, r.filter { store.world.regions(of: code).contains($0.i) }.count, r.count) { ui.page = .regions(code) } }
                        if !u.isEmpty { part(L("ЮНЕСКО"), "building.columns.fill", 0x8A4B10, u.filter { store.world.seen.contains($0.q) }.count, u.count) { ui.page = .heritage(code) } }
                    }
                }
                CountryFacts(code: code)
                ForEach(visits) { v in
                    Button { ui.page = .visit(v.id, code) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(v.title.isEmpty ? L("Визит") : v.title).font(.subheadline.weight(.semibold))
                            Text(v.from == v.to ? DocDate.text(v.from) : "\(DocDate.text(v.from)) – \(DocDate.text(v.to))").font(.caption).foregroundStyle(DS.mut)
                            if !v.note.isEmpty { Text(v.note).font(.footnote).lineLimit(3).multilineTextAlignment(.leading) }
                            if !v.photos.isEmpty { Tag(text: L("\(v.photos.count) фото"), icon: "photo.fill") }
                        }
                        .foregroundStyle(DS.ink).padding(14).frame(maxWidth: .infinity, alignment: .leading).card(14).contentShape(.rect)
                    }
                    .buttonStyle(Press())
                }
                ForEach(trips) { t in
                    Button { store.select(t.id); ui.tab = .plan; dismiss.all() } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack { Text(t.title).font(.headline); if t.isSample { Tag(text: L("Пример")) }; Spacer(); Text(RuDate.range(t)).font(.footnote).foregroundStyle(DS.mut) }
                            HStack(spacing: 6) {
                                Tag(text: Fmt.plural(t.places.count, L("место"), L("места"), L("мест")), icon: "mappin")
                                if !t.expenses.isEmpty { Tag(text: Money.text(Money.total(t).rounded(), t.currency), icon: "creditcard.fill") }
                                if !t.entries.isEmpty { Tag(text: Fmt.plural(t.entries.count, L("запись"), L("записи"), L("записей")), icon: "book.fill") }
                            }
                            if let e = t.entries.first { EntryCard(entry: e, place: e.placeID.flatMap(t.place)) }
                        }
                        .foregroundStyle(DS.ink).padding(14).card().contentShape(.rect)
                    }
                    .buttonStyle(Press())
                }
                ForEach(past) { p in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.from == p.to ? DocDate.text(p.from) : "\(DocDate.text(p.from)) – \(DocDate.text(p.to))").font(.subheadline.weight(.semibold))
                            Text(L("Найдено по фото: \(p.photos)")).font(.caption).foregroundStyle(DS.mut)
                        }
                        Spacer()
                        Button { store.changeWorld(L("Поездка убрана")) { $0.past.removeAll { $0.id == p.id } } } label: { Image(systemName: "minus.circle.fill").foregroundStyle(DS.bad).frame(width: 44, height: 44) }.accessibilityLabel(L("Убрать"))
                    }
                    .padding(.leading, 16).padding(.vertical, 8).card()
                }
                if Schengen.zone.contains(code) || code == "CY" || code == "IE" {
                    Button { ui.page = .tool(.entry) } label: { Label(L("Правила въезда"), systemImage: "person.text.rectangle.fill") }.buttonStyle(Pill(wide: true))
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
    }
}

/// Отметить страны: сверху выбираешь, что отмечаешь, дальше одно касание по стране.
struct CountriesPage: View {
    @Environment(Store.self) private var store
    @State private var text = ""
    @State private var mode = Mark.been
    @State private var part: String?
    /// Страна, которую попробовали снять, но её держат фото или поездка: объясняем прямо в строке.
    @State private var held: String?
    private static let all = Atlas.countries.map { ($0.i, $0.name) }.filter { $0.0 != "AQ" }.sorted { $0.1 < $1.1 }
    private static let parts = ["eu", "as", "af", "na", "sa", "oc"]
    private static func name(_ p: String) -> String { switch p { case "eu": L("Европа"); case "as": L("Азия"); case "af": L("Африка"); case "na": L("Северная Америка"); case "sa": L("Южная Америка"); default: L("Океания") } }

    var body: some View {
        // Те же отметки, что в паспорте: рукой, из фото, визитов, поездок и дома.
        let _ = Library.shared.towns.count
        let marks = store.world.all(store.trips, today: store.today)
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Где был и куда хочешь")).title().padding(.top, 16)
            Segments(Mark.allCases.map { m in (m, "\(m.title) \(m == .been ? World.count(marks) : marks.filter { $0.value == m }.count)") }, $mode)
            TextField(L("Страна"), text: $text).autocorrectionDisabled().field("magnifyingglass")
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if text.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) { ForEach(Self.parts.filter { p in Self.all.contains { Regions.continent($0.0) == p } }, id: \.self) { p in Chip(title: Self.name(p), on: part == p) { withAnimation(DS.quick) { part = part == p ? nil : p } } } }.padding(.horizontal, 16)
                        }
                        .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
                        let mine = Self.all.filter { marks[$0.0] == mode }
                        if !mine.isEmpty, part == nil { group(mode.title, mine, marks) }
                        ForEach(Self.parts.filter { part == nil || part == $0 }, id: \.self) { p in
                            let l = Self.all.filter { Regions.continent($0.0) == p }
                            if !l.isEmpty { group(Self.name(p), l, marks) }
                        }
                        let rest = Self.all.filter { c in !Self.parts.contains { $0 == Regions.continent(c.0) } }
                        if part == nil, !rest.isEmpty { group(L("Другие"), rest, marks) }
                    } else {
                        let l = Self.all.filter { $0.1.localizedCaseInsensitiveContains(text) }
                        if l.isEmpty { Text(L("Такой страны нет в списке.")).foregroundStyle(DS.mut).padding(.top, 12) } else { group(L("Нашлось"), l, marks) }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately).padding(.horizontal, -16)
        }
        .foregroundStyle(DS.ink).padding(.horizontal, 16).sensoryFeedback(.selection, trigger: store.world.marks).sensoryFeedback(.warning, trigger: held) { _, n in n != nil }
    }

    private func group(_ title: String, _ l: [(String, String)], _ marks: [String: Mark]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(title).font(.headline); Spacer(); Text(L("\(l.filter { marks[$0.0] == mode }.count) из \(l.count)")).font(.caption).foregroundStyle(DS.mut).monospacedDigit().contentTransition(.numericText()) }
            LazyVStack(spacing: 0) {
                ForEach(l, id: \.0) { c, n in
                    let m = marks[c], o = m == nil || m == .dream ? nil : store.world.origin(c, store.trips)
                    let sub = [o?.short, m == .been && !Atlas.un.contains(c) ? L("вне списка ООН") : nil].compactMap { $0 }.joined(separator: ", ")
                    Button { withAnimation(DS.quick) { held = store.toggle(c, mode) ? nil : c } } label: {
                        HStack(spacing: 11) {
                            Text(Atlas.flag(c)).font(.title2)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(n).font(.subheadline.weight(.medium))
                                if held == c, let o { Text(o.why).font(.caption).foregroundStyle(DS.mut).fixedSize(horizontal: false, vertical: true) } else if !sub.isEmpty { Text(sub).font(.caption).foregroundStyle(DS.mut) }
                            }
                            .multilineTextAlignment(.leading).padding(.vertical, 5)
                            Spacer(minLength: 4)
                            if let m, m != mode { Label(m.title, systemImage: m.icon).labelStyle(.titleAndIcon).font(.caption).foregroundStyle(DS.mut) }
                            Check(on: m == mode)
                        }
                        .frame(minHeight: 48).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityLabel("\(n): \(mode.title)").accessibilityAddTraits(m == mode ? .isSelected : [])
                }
            }
            .padding(.horizontal, 13).padding(.vertical, 4).card(24)
        }
    }
}
