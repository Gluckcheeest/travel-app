import Photos
import SwiftUI

extension Mark {
    var tint: Color { switch self { case .been: Color(hex: 0xA35C00); case .plan: DS.blue; case .dream: Color(hex: 0xB02A66) } }
    var soft: Color { switch self { case .been: Color(hex: 0xFFF0D3); case .plan: Color(hex: 0xDCEDFF); case .dream: Color(hex: 0xFDE3EE) } }
    var icon: String { switch self { case .been: "checkmark"; case .plan: "airplane"; case .dream: "heart.fill" } }
}

struct WorldHeader: View {
    @Environment(Store.self) private var store
    var body: some View {
        let m = store.world.all(store.trips, today: DayText.text(store.now, tz: .current))
        let n = m.filter { $0.value == .been && Atlas.un.contains($0.key) }.count
        Text(n == 0 ? L("Мир") : Fmt.plural(n, L("страна"), L("страны"), L("стран"))).title().contentTransition(.numericText())
        Text(n == 0 ? L("Отметь, где уже был") : L("\(max(1, Int((Double(n) / 193 * 100).rounded())))% из 193 государств ООН")).font(.subheadline).foregroundStyle(DS.mut)
    }
}

struct WorldView: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var filter: Mark = .been

    var body: some View {
        let all = store.world.all(store.trips, today: DayText.text(store.now, tz: .current))
        let list = all.filter { $0.value == filter }.keys.sorted { Atlas.name($0) < Atlas.name($1) }
        let been = all.filter { $0.value == .been && Atlas.un.contains($0.key) }.count
        VStack(alignment: .leading, spacing: 14) {
            if been > 0 {
                let goal = [5, 10, 25, 50, 75, 100, 150, 193].first { $0 > been } ?? 193
                Bar(part: Double(been) / Double(goal), color: Color(hex: 0xF08C1B))
                if goal > been { Text(L("До \(goal) осталось \(goal - been)")).font(.footnote).foregroundStyle(DS.mut) }
            }
            HStack(spacing: 8) { ForEach(Mark.allCases) { m in Chip(title: "\(m.title) \(all.filter { $0.value == m }.count)", icon: m.icon, on: filter == m) { withAnimation(DS.quick) { filter = m } } } }
            HStack(spacing: 8) {
                Button { ui.page = .countries } label: { Label(L("Отметить"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true))
                Button { ui.page = .tool(.photos) } label: { Label(L("Из фото"), systemImage: "photo.stack") }.buttonStyle(Pill(wide: true))
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                door(L("Паспорт"), been == 0 ? L("Штампы стран") : Fmt.plural(been, L("штамп"), L("штампа"), L("штампов")), "book.closed.fill", 0x14614A) { ui.page = .passport }
                door(L("Статистика"), L("Километры и дни"), "chart.bar.fill", 0x1669C0) { ui.page = .stats }
                door(L("Наследие"), L("ЮНЕСКО, парки, горы"), "building.columns.fill", 0xA35C00) { ui.page = .heritage(nil) }
                door(L("Хроника"), L("Все поездки по годам"), "clock.arrow.circlepath", 0x6A45C8) { ui.page = .timeline }
                door(L("Карта мира"), L("Картинкой и списком"), "map.fill", 0x0F6170) { ui.page = .atlas }
                door(L("Настройки"), L("Единицы, карты, иконка"), "gearshape.fill", 0x50555E) { ui.page = .settings }
            }
            if list.isEmpty { Text(filter == .been ? L("Нажми на страну на глобусе или собери прошлые поездки из фото.") : filter == .plan ? L("Страны будущих поездок появятся здесь сами.") : L("Отметь страны, куда хочется.")).foregroundStyle(DS.mut) }
            if filter == .been, !list.isEmpty {
                ScrollView(.horizontal) { HStack(spacing: 14) { ForEach(list, id: \.self) { c in Button { ui.page = .country(c) } label: { Stamp(code: c, date: stampDate(c)) }.buttonStyle(Press()) } }.padding(.horizontal, 24).padding(.vertical, 12) }
                    .scrollIndicators(.hidden).background(Color(hex: 0xF3EFE4)).padding(.horizontal, -18)
            }
            ForEach(list, id: \.self) { c in
                Button { ui.page = .country(c) } label: {
                    HStack(spacing: 12) {
                        Text(Atlas.flag(c)).font(.title2).frame(width: 46, height: 46).background(filter.soft, in: .rect(cornerRadius: 15))
                        Text(Atlas.name(c)).font(.callout.weight(.semibold)).foregroundStyle(DS.ink)
                        Spacer()
                        let n = store.world.visits.filter { $0.code == c }.count + store.trips.filter { $0.code == c && !$0.isSample }.count + store.world.past.filter { $0.code == c }.count
                        if n > 0 { Text(Fmt.plural(n, L("поездка"), L("поездки"), L("поездок"))).font(.footnote).foregroundStyle(DS.mut) }
                        Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(DS.mut)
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
    private func door(_ a: String, _ b: String, _ icon: String, _ hex: UInt32, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon).font(.title3).foregroundStyle(Color(hex: hex))
                VStack(alignment: .leading, spacing: 1) { Text(a).font(.callout.bold()).foregroundStyle(DS.ink); Text(b).font(.caption).foregroundStyle(DS.mut).lineLimit(1).minimumScaleFactor(0.8) }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Color(hex: hex).opacity(0.09), in: .rect(cornerRadius: 22)).contentShape(.rect)
        }
        .buttonStyle(Press())
    }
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
        let ink = Color(hex: [0x1F4E9E, 0x9A2340, 0x1E6B45, 0x5A3591, 0x8A4B10][seed % 5])
        VStack(spacing: 3) {
            Text(Atlas.name(code).uppercased()).font(.system(size: 13, weight: .heavy)).lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center)
            Text(date.map { let p = DayText.parts($0); return String(format: "%02d.%02d.%04d", p.2, p.1, p.0) } ?? "✓").font(.system(size: 12, weight: .bold, design: .monospaced))
            Text(code).font(.system(size: 11, weight: .semibold, design: .monospaced))
        }
        .foregroundStyle(ink).padding(12).frame(width: 112, height: 88)
        .overlay { let r: CGFloat = [8, 44, 22][seed / 5 % 3]; RoundedRectangle(cornerRadius: r).strokeBorder(ink, lineWidth: 2.5); RoundedRectangle(cornerRadius: max(2, r - 5)).strokeBorder(ink.opacity(0.6), lineWidth: 1).padding(5) }
        .rotationEffect(.degrees(Double(seed % 13) - 6)).opacity(0.88)
        .accessibilityLabel(L("Штамп: \(Atlas.name(code))"))
    }
}

struct CountryPage: View {
    var code: String
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let trips = store.trips.filter { $0.code == code }, past = store.world.past.filter { $0.code == code }.sorted { $0.from > $1.from }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) { Text(Atlas.flag(code)).font(.system(size: 56)); Text(Atlas.name(code)).font(.largeTitle.bold()).tracking(-0.8) }
                HStack(spacing: 8) {
                    ForEach(Mark.allCases) { m in
                        Chip(title: m.title, icon: m.icon, on: store.world.marks[code] == m) {
                            store.changeWorld(nil) { $0.marks[code] = $0.marks[code] == m ? nil : m }
                        }
                    }
                }
                let visits = store.world.visits.filter { $0.code == code }.sorted { $0.from > $1.from }, r = Regions.of(code)
                HStack(spacing: 8) {
                    if !r.isEmpty { Button { ui.page = .regions(code) } label: { Text(L("Регионы: \(r.filter { store.world.regions(of: code).contains($0.i) }.count) из \(r.count)")) }.buttonStyle(Pill(wide: true)) }
                    let u = Heritage.all(.unesco).filter { $0.c == code }
                    if !u.isEmpty { Button { ui.page = .heritage(code) } label: { Text(L("ЮНЕСКО: \(u.filter { store.world.seen.contains($0.q) }.count) из \(u.count)")) }.buttonStyle(Pill(wide: true)) }
                }
                Button { ui.page = .visit(nil, code) } label: { Label(L("Добавить визит"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true))
                ForEach(visits) { v in
                    Button { ui.page = .visit(v.id, code) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(v.title.isEmpty ? L("Визит") : v.title).font(.callout.bold())
                            Text(v.from == v.to ? DocDate.text(v.from) : "\(DocDate.text(v.from)) – \(DocDate.text(v.to))").font(.footnote).foregroundStyle(DS.mut)
                            if !v.note.isEmpty { Text(v.note).font(.subheadline).lineLimit(3).multilineTextAlignment(.leading) }
                            if !v.photos.isEmpty { Tag(text: L("\(v.photos.count) фото"), icon: "photo.fill") }
                        }
                        .foregroundStyle(DS.ink).padding(14).frame(maxWidth: .infinity, alignment: .leading).card(20).contentShape(.rect)
                    }
                    .buttonStyle(Press())
                }
                if trips.isEmpty, past.isEmpty, visits.isEmpty { Text(L("Поездок сюда пока нет.")).foregroundStyle(DS.mut) }
                ForEach(trips) { t in
                    Button { store.select(t.id); ui.tab = .plan; dismiss() } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack { Text(t.title).font(.title3.bold()); if t.isSample { Tag(text: L("Пример")) }; Spacer(); Text(RuDate.range(t)).font(.subheadline).foregroundStyle(DS.mut) }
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
                            Text(p.from == p.to ? DocDate.text(p.from) : "\(DocDate.text(p.from)) – \(DocDate.text(p.to))").font(.callout.weight(.semibold))
                            Text(L("Найдено по фото: \(p.photos)")).font(.footnote).foregroundStyle(DS.mut)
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
            .padding(.horizontal, 18).padding(.top, 30).padding(.bottom, 30)
        }
    }
}

struct CountriesPage: View {
    @Environment(Store.self) private var store
    @State private var text = ""
    private static let all = Atlas.countries.map { ($0.i, $0.name) }.filter { $0.0 != "AQ" }.sorted { $0.1 < $1.1 }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Где был и куда хочешь")).title().padding(.top, 30)
            HStack { Image(systemName: "magnifyingglass").foregroundStyle(DS.mut); TextField(L("Страна"), text: $text).autocorrectionDisabled() }.padding(.horizontal, 16).frame(minHeight: 52).background(DS.fill, in: .rect(cornerRadius: 18))
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Self.all.filter { text.isEmpty || $0.1.localizedCaseInsensitiveContains(text) }, id: \.0) { c, n in
                        HStack(spacing: 6) {
                            Text(Atlas.flag(c)).font(.title2)
                            Text(n).font(.callout.weight(.medium)).lineLimit(2)
                            Spacer()
                            ForEach(Mark.allCases) { m in
                                let on = store.world.marks[c] == m
                                Button { store.changeWorld(nil) { $0.marks[c] = on ? nil : m } } label: {
                                    Image(systemName: m.icon).font(.footnote.bold()).foregroundStyle(on ? .white : Color(hex: 0x737882)).frame(width: 34, height: 34).background(on ? m.tint : DS.fill, in: .circle).frame(width: 42, height: 44)
                                }
                                .buttonStyle(Press()).accessibilityLabel("\(n): \(m.title)").accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        .frame(minHeight: 50)
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .padding(.horizontal, 18).sensoryFeedback(.selection, trigger: store.world.marks)
    }
}

/// Прошлые поездки по геометкам. Сами фото приложение не копирует.
struct PhotoTripsPage: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var found: [PastTrip] = []
    @State private var chosen = Set<UUID>()
    @State private var home: String?
    @State private var state = 0
    @State private var shots: [PastFinder.Shot] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Прошлые поездки из фото")).title()
            switch state {
            case 0:
                Text(L("Приложение прочитает даты и геометки снимков на этом телефоне, соберёт из них поездки и отметит страны. Фото никуда не отправляются.")).foregroundStyle(DS.mut)
                Button(L("Найти поездки")) { scan() }.buttonStyle(Pill(look: .dark, wide: true))
            case 1: ProgressView(L("Читаю геометки")).frame(maxWidth: .infinity).padding(40)
            case 2:
                Text(L("Нет доступа к фото. Разреши его в Настройках iPhone: Приложения, Поездки, Фото.")).foregroundStyle(DS.mut)
                Button(L("Открыть Настройки")) { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.buttonStyle(Pill(wide: true))
            default:
                if let home {
                    HStack { Text(L("Дом: \(Atlas.name(home))")).font(.subheadline); Spacer()
                        Menu(L("Изменить")) { ForEach(Set(shotsCountries + [home]).sorted { Atlas.name($0) < Atlas.name($1) }, id: \.self) { c in Button(Atlas.name(c)) { self.home = c; collect() } } }.font(.subheadline.weight(.semibold)) }
                }
                if found.isEmpty { Text(L("Снимков с геометками из других стран не нашлось.")).foregroundStyle(DS.mut) }
                ForEach(found) { p in
                    let on = chosen.contains(p.id)
                    Button { if on { chosen.remove(p.id) } else { chosen.insert(p.id) } } label: {
                        HStack(spacing: 12) {
                            Text(Atlas.flag(p.code)).font(.title2)
                            VStack(alignment: .leading, spacing: 1) { Text(Atlas.name(p.code)).font(.callout.weight(.semibold)); Text(L("\(DocDate.text(p.from))\(p.from == p.to ? "" : " – " + DocDate.text(p.to)), \(p.photos) фото")).font(.footnote).foregroundStyle(DS.mut) }
                            Spacer()
                            Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(on ? Color(hex: 0x16834F) : DS.mut)
                        }
                        .foregroundStyle(DS.ink).frame(minHeight: 52).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                }
                if !chosen.isEmpty {
                    Button(L("Добавить: \(chosen.count)")) {
                        let new = found.filter { chosen.contains($0.id) }
                        store.changeWorld(L("Добавлено: \(Fmt.plural(new.count, L("поездка"), L("поездки"), L("поездок")))")) { w in w.past = w.past.filter { o in !new.contains { $0.code == o.code && $0.from <= o.to && o.from <= $0.to } } + new }
                        dismiss()
                    }
                    .buttonStyle(Pill(look: .dark, wide: true))
                    if !store.world.euStatus { Text(L("Поездки в Шенген можно добавить в счётчик 90/180 на экране «Въезд».")).font(.footnote).foregroundStyle(DS.mut) }
                }
            }
        }
    }

    @State private var shotsCountries: [String] = []

    private func scan() {
        Task { @MainActor in
            let s = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            guard s == .authorized || s == .limited else { state = 2; return }
            state = 1
            let r = await Task.detached(priority: .userInitiated) { () -> ([PastFinder.Shot], String?) in
                var list: [PastFinder.Shot] = []
                let o = PHFetchOptions()
                o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
                PHAsset.fetchAssets(with: .image, options: o).enumerateObjects { a, _, _ in
                    if let l = a.location, let d = a.creationDate { list.append(.init(date: DayText.text(d, tz: .current), coord: Coord(lat: l.coordinate.latitude, lon: l.coordinate.longitude))) }
                }
                return (list, PastFinder.home(list) { Atlas.country(at: $0) })
            }.value
            shots = r.0; home = r.1
            collect()
        }
    }
    private func collect() {
        state = 1
        let s = shots, h = home
        Task { @MainActor in
            let r = await Task.detached(priority: .userInitiated) { PastFinder.find(s, home: h) { Atlas.country(at: $0) } }.value
            found = r.reversed(); chosen = Set(r.map(\.id)); state = 3
            shotsCountries = Array(Set(shotsCountries + r.map(\.code) + [h].compactMap { $0 }))
        }
    }
}
