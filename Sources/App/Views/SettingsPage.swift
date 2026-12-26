import MapKit
import SwiftUI

struct SettingsPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var prefs = Prefs.shared
    @State private var cache = 0

    var body: some View {
        @Bindable var ui = ui
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                Text(L("Настройки")).title()
                Picker(L("Тема"), selection: $prefs.theme) { ForEach(Theme.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                VStack(spacing: 0) {
                    row(L("Язык приложения")) { Picker(L("Язык приложения"), selection: $prefs.lang) { Text(verbatim: L("Русский")).tag("ru"); Text(verbatim: "English").tag("en") }.labelsHidden() }; Divider()
                    row(L("Расстояние")) { Picker(L("Расстояние"), selection: $prefs.miles) { Text(L("Километры")).tag(false); Text(L("Мили")).tag(true) }.labelsHidden() }; Divider()
                    row(L("Температура")) { Picker(L("Температура"), selection: $prefs.fahrenheit) { Text(L("Цельсий")).tag(false); Text(L("Фаренгейт")).tag(true) }.labelsHidden() }; Divider()
                    row(L("Маршруты открывать в")) { Picker(L("Маршруты открывать в"), selection: $prefs.maps) { Text(L("Спрашивать")).tag(MapsApp?.none); ForEach(MapsApp.allCases) { Text($0.title).tag(MapsApp?.some($0)) } }.labelsHidden() }; Divider()
                    Toggle(L("Огни и флаги на глобусе"), isOn: $ui.lights).tint(Color(hex: 0x16A35F)).frame(minHeight: 44)
                }
                .padding(.horizontal, 13).card()
                Text(L("Иконка")).font(.subheadline.bold())
                ScrollView(.horizontal) {
                    HStack(spacing: 14) {
                        ForEach(Prefs.icons, id: \.0) { k, n in
                            Button { Task { await prefs.setIcon(k) } } label: {
                                VStack(spacing: 6) {
                                    Image("icon-" + k).resizable().frame(width: 50, height: 50).clipShape(.rect(cornerRadius: 12)).padding(3).overlay { RoundedRectangle(cornerRadius: 15).stroke(prefs.icon == k ? DS.blue : .clear, lineWidth: 2.5) }
                                    Text(n).font(.caption.weight(.semibold)).foregroundStyle(DS.ink)
                                }
                            }
                            .buttonStyle(Press()).accessibilityAddTraits(prefs.icon == k ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden).padding(.horizontal, -16)
                VStack(spacing: 0) {
                    Button { ui.page = .home } label: { row(L("Дом")) { Text(store.world.home?.name ?? L("Указать")).foregroundStyle(DS.blue) } }.buttonStyle(.plain); Divider()
                    Button { ui.page = .passport } label: { row(L("Паспорт путешественника")) { arrow } }.buttonStyle(.plain); Divider()
                    Button { ui.page = .backup } label: { row(L("Резервная копия")) { arrow } }.buttonStyle(.plain); Divider()
                    row(L("Скачанные фото и дороги")) { Text(ByteCountFormatter.string(fromByteCount: Int64(cache), countStyle: .file)).foregroundStyle(DS.mut); Button(L("Очистить")) { PhotoStore.shared.clear(); Roads.shared.clear(); cache = 0 }.foregroundStyle(DS.blue) }
                }
                .padding(.horizontal, 13).card()
                Text(L("Скачаются снова, когда понадобятся. Твои фото, поездки и документы не тронутся.")).font(.caption).foregroundStyle(DS.mut)
                Text(L("Откуда данные")).font(.subheadline.bold())
                VStack(alignment: .leading, spacing: 10) {
                    SourceLink(title: L("Карты, поиск и дороги: Apple"), url: "https://www.apple.com/maps/")
                    SourceLink(title: L("Наследие, парки, горы, аэропорты: Wikidata, CC0"), url: "https://www.wikidata.org")
                    SourceLink(title: L("Регионы и контуры стран: Natural Earth"), url: "https://www.naturalearthdata.com")
                    SourceLink(title: L("Фото мест: Википедия и Wikimedia Commons"), url: "https://commons.wikimedia.org")
                    SourceLink(title: L("Города и страны: GeoNames, CC BY 4.0"), url: "https://www.geonames.org")
                    SourceLink(title: L("Курсы валют: open.er-api.com"), url: "https://www.exchangerate-api.com")
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
        }
        .onAppear { cache = PhotoStore.shared.bytes + Roads.bytes }
        .sensoryFeedback(.selection, trigger: prefs.icon)
    }
    private var arrow: some View { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }
    private func row(_ t: String, @ViewBuilder _ v: () -> some View) -> some View { HStack { Text(t); Spacer(); v() }.frame(minHeight: 44).contentShape(.rect) }
}

/// Город, откуда ездим: от него считаются километры.
struct HomePage: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var cities: [City] = []
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Где твой дом?")).title().padding(.top, 24)
            Text(L("От него считаются километры и дни за границей. Хранится только на телефоне.")).foregroundStyle(DS.mut)
            TextField(store.world.home?.name ?? L("Город"), text: $text).autocorrectionDisabled().padding(.horizontal, 16).frame(minHeight: 34).background(DS.fill, in: .rect(cornerRadius: 13))
            ForEach(cities.prefix(6)) { c in
                Button { store.changeWorld(L("Дом: \(c.name)")) { $0.home = Home(name: c.name, code: c.code ?? Atlas.country(at: c.coord), coord: c.coord) }; dismiss() } label: {
                    HStack { Image(systemName: "house.fill").foregroundStyle(DS.blue).frame(width: 44, height: 44).background(Color.soft(0x1669C0), in: .rect(cornerRadius: 10)); VStack(alignment: .leading) { Text(c.name).font(.subheadline.bold()); Text(c.country).font(.caption).foregroundStyle(DS.mut) }; Spacer() }.contentShape(.rect)
                }
                .buttonStyle(Press())
            }
            Spacer()
        }
        .foregroundStyle(DS.ink).padding(.horizontal, 16)
        .task(id: text) {
            let q = text.trimmingCharacters(in: .whitespaces)
            guard q.count > 1 else { cities = []; return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            let r = (try? await PlaceSearch.cities(q)) ?? []
            if !Task.isCancelled { cities = r }
        }
    }
}
