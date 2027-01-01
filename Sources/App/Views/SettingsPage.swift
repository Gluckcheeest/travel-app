import MapKit
import SwiftUI

struct SettingsPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var prefs = Prefs.shared
    @State private var cache = 0
    @State private var photo: UIImage?

    var body: some View {
        @Bindable var ui = ui
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Настройки")).title()
                traveller.rise()
                Head(L("Тема"))
                HStack(spacing: 10) { ForEach(Theme.allCases) { look($0) } }.rise(1)
                Head(L("Иконка на экране"))
                icons.rise(2)
                VStack(spacing: 0) { link("rectangle.3.group.fill", 0x1669C0, L("Виджеты и часы"), L("День поездки без открытия приложения"), nil, .widgets) }.padding(.horizontal, 13).padding(.vertical, 2).card().rise(3)
                Head(L("Единицы и язык"))
                VStack(spacing: 0) {
                    pick("character.bubble.fill", 0x4F6BD8, L("Язык"), [("ru", "Русский"), ("en", "English")], $prefs.lang); line
                    pick("ruler.fill", 0xC76A00, L("Расстояние"), [(false, L("км")), (true, L("мили"))], $prefs.miles); line
                    pick("thermometer.medium", 0xD0326A, L("Температура"), [(false, "°C"), (true, "°F")], $prefs.fahrenheit)
                }
                .padding(.horizontal, 13).padding(.vertical, 4).card().rise(3)
                Head(L("Карты"))
                MapLooks().rise(4)
                VStack(spacing: 0) {
                    Menu {
                        Picker(L("Маршруты открывать в"), selection: $prefs.maps) { Text("Daleko").tag(MapsApp?.none); ForEach(MapsApp.allCases) { Text($0.title).tag(MapsApp?.some($0)) } }
                    } label: { Row(icon: "location.north.fill", title: L("Маршруты открывать в"), hex: 0x1669C0) { value(prefs.maps?.title ?? "Daleko", "chevron.up.chevron.down") }.padding(.vertical, 3) }.buttonStyle(.plain)
                    line
                    Toggle(isOn: $ui.lights) { Row(icon: "globe.europe.africa.fill", title: L("Огни и флаги на глобусе"), hex: 0x274A78) }.padding(.vertical, 3)
                }
                .padding(.horizontal, 13).padding(.vertical, 2).card().rise(4)
                Head(L("Данные"))
                VStack(spacing: 0) {
                    link("flag.fill", 0x16834F, L("Границы"), L("Новая страна запишется сама"), nil, .borders); line
                    link("house.fill", 0x16834F, L("Дом"), L("От него считаются километры"), store.world.home?.name ?? L("Указать"), .home); line
                    link("externaldrive.fill.badge.icloud", 0x0F6170, L("Резервная копия"), L("Всё в одном файле"), nil, .backup); line
                    Row(icon: "arrow.down.circle.fill", title: L("Скачанные фото и дороги"), sub: ByteCountFormatter.string(fromByteCount: Int64(cache), countStyle: .file), hex: 0x6A45C8) {
                        Button(L("Очистить")) { PhotoStore.shared.clear(); Roads.shared.clear(); withAnimation { cache = 0 } }.font(.footnote.weight(.semibold)).padding(.horizontal, 12).frame(height: 32).track(.capsule).buttonStyle(Press()).disabled(cache == 0).opacity(cache == 0 ? 0.4 : 1)
                    }
                    .padding(.vertical, 3); line
                    Button { UserDefaults.standard.removeObject(forKey: "lessons"); store.toast = Toast(text: L("Подсказки снова появятся на экранах"), undo: false); ui.page = nil } label: { Row(icon: "questionmark.bubble.fill", title: L("Показать подсказки снова"), sub: L("Объяснения на каждом экране"), hex: 0xE8501F) { arrow }.padding(.vertical, 3) }.buttonStyle(Press())
                }
                .padding(.horizontal, 13).padding(.vertical, 2).card().rise(5)
                Text(L("Фото и дороги скачаются снова, когда понадобятся. Твои снимки, поездки и документы не тронутся.")).font(.caption).foregroundStyle(DS.mut).padding(.horizontal, 4)
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        SourceLink(title: L("Карты, поиск и дороги: Apple"), url: "https://www.apple.com/maps/")
                        SourceLink(title: L("Наследие, парки, горы, аэропорты: Wikidata, CC0"), url: "https://www.wikidata.org")
                        SourceLink(title: L("Регионы и контуры стран: Natural Earth"), url: "https://www.naturalearthdata.com")
                        SourceLink(title: L("Фото мест: Википедия и Wikimedia Commons"), url: "https://commons.wikimedia.org")
                        SourceLink(title: L("Города и страны: GeoNames, CC BY 4.0"), url: "https://www.geonames.org")
                        SourceLink(title: L("Курсы валют: open.er-api.com"), url: "https://www.exchangerate-api.com")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                } label: { Row(icon: "checkmark.seal.fill", title: L("Откуда данные"), hex: 0x50555E) }
                    .padding(.horizontal, 13).padding(.vertical, 5).card()
                Text("Daleko \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").font(.caption).foregroundStyle(DS.mut).frame(maxWidth: .infinity)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .defaultScrollAnchor(Look.anchor)
        .onAppear { cache = PhotoStore.shared.bytes + Roads.bytes }
        .task(id: store.world.photo) { photo = if let f = store.world.photo { await Media.image(f, size: 240) } else { nil } }
        .sensoryFeedback(.selection, trigger: prefs.icon).sensoryFeedback(.selection, trigger: prefs.theme)
    }

    /// Карточка владельца: лицо, имя и три числа. Ведёт в паспорт.
    private var traveller: some View {
        let w = store.world, been = store.totals().countries
        return Button { ui.page = .passport } label: {
            VStack(spacing: 14) {
                HStack(spacing: 13) {
                    ZStack {
                        Circle().fill(DS.night)
                        if let photo { Image(uiImage: photo).resizable().scaledToFill().allowsHitTesting(false) } else if let c = w.name.first { Text(String(c)).font(.title.bold()).foregroundStyle(.white) } else { Image(systemName: "figure.walk").font(.title2.weight(.semibold)).foregroundStyle(.white) }
                    }
                    .frame(width: 60, height: 60).clipShape(.circle).overlay { Circle().strokeBorder(.white.opacity(0.7), lineWidth: 2) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(w.name.isEmpty ? L("Путешественник") : w.name).font(.title3.weight(.bold)).tracking(-0.4)
                        Text(w.name.isEmpty ? L("Добавь имя и фото в паспорт") : L("Открыть паспорт")).font(.footnote).foregroundStyle(DS.mut)
                    }
                    Spacer(); arrow
                }
                HStack(spacing: 8) {
                    number(been, Fmt.word(been, L("страна"), L("страны"), L("стран")))
                    let t = store.totals().trips
                    number(t, Fmt.word(t, L("поездка"), L("поездки"), L("поездок")))
                    number(w.shelf.spots.count, L("в коллекции"))
                }
            }
            .padding(14).card(28).contentShape(.rect)
        }
        .buttonStyle(Press())
    }
    private func number(_ n: Int, _ t: String) -> some View {
        VStack(alignment: .leading, spacing: 0) { Text("\(n)").font(.title3.weight(.bold)).monospacedDigit(); Text(t).font(.caption).foregroundStyle(DS.mut).lineLimit(1).minimumScaleFactor(0.8) }
            .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading).background(DS.fill, in: .rect(cornerRadius: 15, style: .continuous))
    }

    /// Тема маленьким экраном: видно, что выбираешь.
    private func look(_ t: Theme) -> some View {
        let on = prefs.theme == t
        return Button { withAnimation(DS.move) { prefs.theme = t } } label: {
            VStack(spacing: 7) {
                ZStack {
                    mini(false); if t == .dark { mini(true) }
                    if t == .system { mini(true).mask { GeometryReader { g in Path { p in p.move(to: CGPoint(x: g.size.width, y: 0)); p.addLine(to: CGPoint(x: g.size.width, y: g.size.height)); p.addLine(to: CGPoint(x: 0, y: g.size.height)); p.closeSubpath() } } } }
                }
                .frame(height: 104).clipShape(.rect(cornerRadius: 18, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? DS.solid : DS.line, lineWidth: on ? 2.5 : 1) }
                HStack(spacing: 4) { if on { Image(systemName: "checkmark").font(.caption2.bold()) }; Text(t.title).font(.footnote.weight(on ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.75) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func mini(_ dark: Bool) -> some View {
        ZStack(alignment: .bottom) {
            (dark ? Color(hex: 0x101012) : Color(hex: 0xE4E5E3))
            Voyage.Road().stroke(DS.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 4])).frame(height: 44).frame(maxHeight: .infinity, alignment: .top).padding(.top, 6)
            VStack(alignment: .leading, spacing: 5) { ForEach(0..<2, id: \.self) { i in HStack(spacing: 5) { RoundedRectangle(cornerRadius: 4).fill(i == 0 ? Color(hex: 0xE8501F) : Color(hex: 0x0E8A66)).frame(width: 13, height: 13); Capsule().fill(dark ? .white.opacity(0.35) : .black.opacity(0.2)).frame(height: 5) } } }
                .padding(9).background(dark ? Color(hex: 0x29292D) : .white, in: .rect(cornerRadius: 12)).padding(6)
        }
    }

    private var icons: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(Prefs.icons, id: \.0) { k, n in
                    let on = prefs.icon == k
                    Button { Task { await prefs.setIcon(k) } } label: {
                        VStack(spacing: 6) {
                            Image("icon-" + k).resizable().frame(width: 60, height: 60).clipShape(.rect(cornerRadius: 15, style: .continuous)).padding(4).overlay { RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(on ? DS.solid : .clear, lineWidth: 2.5) }.scaleEffect(on ? 1 : 0.94)
                            Text(n).font(.caption.weight(on ? .bold : .medium))
                        }
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 2)
        }
        .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16).animation(.spring(duration: 0.35, bounce: 0.3), value: prefs.icon)
    }

    private var line: some View { Divider().padding(.leading, 45) }
    private var arrow: some View { Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(DS.mut) }
    private func value(_ t: String, _ i: String) -> some View { HStack(spacing: 5) { Text(t).lineLimit(1); Image(systemName: i).font(.caption2.bold()) }.foregroundStyle(DS.mut) }
    private func link(_ i: String, _ h: UInt32, _ t: String, _ s: String, _ v: String?, _ p: Page) -> some View {
        Button { ui.page = p } label: { Row(icon: i, title: t, sub: s, hex: h) { value(v ?? "", "chevron.right") }.padding(.vertical, 3) }.buttonStyle(Press())
    }
    private func pick<V: Hashable>(_ i: String, _ h: UInt32, _ t: String, _ o: [(V, String)], _ b: Binding<V>) -> some View {
        Row(icon: i, title: t, hex: h) { Segments(o, b).frame(width: 158) }.padding(.vertical, 5)
    }
}

/// Город, откуда ездим: от него считаются километры.
struct HomePage: View {
    @Environment(Store.self) private var store
    @Leaving private var leave
    @State private var text = ""
    @State private var cities: [City] = []
    private let here = Whereabouts.shared
    var body: some View {
        let home = store.world.home
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Где твой дом?")).title(L("Отсюда считаются километры"))
                if let home {
                    Map(initialPosition: .region(MKCoordinateRegion(center: home.coord.cl, latitudinalMeters: 26_000, longitudinalMeters: 26_000)), interactionModes: []) {
                        Annotation("", coordinate: home.coord.cl) { Image(systemName: "house.fill").font(.subheadline.weight(.semibold)).foregroundStyle(DS.onSolid).frame(width: 40, height: 40).background(DS.solid, in: .circle).overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }.shadow(color: .black.opacity(0.2), radius: 6, y: 2) }
                    }
                    .mapStyle(.mine()).id(home.name).frame(height: 150).allowsHitTesting(false)
                    .overlay(alignment: .topLeading) { Text("\(home.code.map { Atlas.flag($0) + " " } ?? "")\(home.name)").font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 13).frame(height: 36).background(DS.card, in: .capsule).padding(10) }
                    .clipShape(.rect(cornerRadius: 24, style: .continuous))
                }
                TextField(L("Найти город"), text: $text).autocorrectionDisabled().field("magnifyingglass")
                if text.count < 2 { guesses } else if !cities.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(cities.prefix(6).enumerated()), id: \.element) { i, c in
                            if i > 0 { Divider().padding(.leading, 42) }
                            Button { set(Home(name: c.name, code: c.code ?? Atlas.country(at: c.coord), coord: c.coord)) } label: {
                                HStack(spacing: 12) { Text(c.code.map(Atlas.flag) ?? "").font(.title3).frame(width: 30); VStack(alignment: .leading, spacing: 1) { Text(c.name).font(.subheadline.weight(.semibold)); Text([c.region == c.name ? "" : c.region, c.country].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut).lineLimit(1) }; Spacer() }.frame(minHeight: 52).contentShape(.rect)
                            }
                            .buttonStyle(Press())
                        }
                    }
                    .padding(.horizontal, 13).card(24)
                }
                Text(L("Дни дома не попадают в поездки. Город хранится только на телефоне.")).font(.caption).foregroundStyle(DS.mut)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .scrollDismissesKeyboard(.interactively)
        .task(id: text) {
            let q = text.trimmingCharacters(in: .whitespaces)
            guard q.count > 1 else { cities = []; return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            let r = (try? await PlaceSearch.cities(q)) ?? []
            if !Task.isCancelled { withAnimation(DS.quick) { cities = r } }
        }
    }

    /// Без набора текста: город, где ты сейчас, и город, где больше всего снимал.
    @ViewBuilder private var guesses: some View {
        let now = here.coord.flatMap { Cities.shared.at($0)?.town }, most = Library.shared.homeTown.flatMap { Cities.shared.byKey($0) }, home = store.world.home?.name
        let l = [(now, "location.fill", L("Ты сейчас здесь")), (most?.id == now?.id ? nil : most, "photo.fill", L("Здесь больше всего снимков"))].compactMap { t, i, s in t.flatMap { $0.name == home ? nil : ($0, i, s) } }
        if !l.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(l.enumerated()), id: \.offset) { i, x in
                    if i > 0 { Divider().padding(.leading, 45) }
                    Button { set(Home(name: x.0.name, code: x.0.code, coord: x.0.coord)) } label: { Row(icon: x.1, title: x.0.name, sub: x.2) { Text(Atlas.flag(x.0.code)).font(.title3) }.padding(.vertical, 2) }.buttonStyle(Press())
                }
            }
            .padding(.horizontal, 13).card(24)
        }
    }
    private func set(_ h: Home) { store.changeWorld(L("Дом: \(h.name)")) { $0.home = h }; leave() }
}
