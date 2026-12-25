import MapKit
import SwiftUI

struct SettingsPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var prefs = Prefs.shared
    @State private var cache = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Настройки")).title()
                group(L("Маршруты")) {
                    row(L("Открывать в")) { Picker(L("Открывать в"), selection: $prefs.maps) { Text(L("Спрашивать")).tag(MapsApp?.none); ForEach(MapsApp.allCases) { Text($0.title).tag(MapsApp?.some($0)) } }.labelsHidden() }
                }
                group(L("Единицы")) {
                    row(L("Расстояние")) { Picker(L("Расстояние"), selection: $prefs.miles) { Text(L("Километры")).tag(false); Text(L("Мили")).tag(true) }.labelsHidden() }
                    Divider()
                    row(L("Температура")) { Picker(L("Температура"), selection: $prefs.fahrenheit) { Text(L("Цельсий")).tag(false); Text(L("Фаренгейт")).tag(true) }.labelsHidden() }
                }
                group(L("Язык")) {
                    row(L("Язык приложения")) { Picker(L("Язык приложения"), selection: $prefs.lang) { Text(verbatim: L("Русский")).tag("ru"); Text(verbatim: "English").tag("en") }.labelsHidden() }
                }
                Text(L("Иконка")).font(.headline)
                ScrollView(.horizontal) {
                    HStack(spacing: 14) {
                        ForEach(Prefs.icons, id: \.0) { k, n in
                            Button { Task { await prefs.setIcon(k) } } label: {
                                VStack(spacing: 6) {
                                    Image("icon-" + k).resizable().frame(width: 68, height: 68).clipShape(.rect(cornerRadius: 17)).padding(4).overlay { RoundedRectangle(cornerRadius: 21).stroke(prefs.icon == k ? DS.blue : .clear, lineWidth: 2.5) }
                                    Text(n).font(.footnote.weight(.semibold)).foregroundStyle(DS.ink)
                                }
                            }
                            .buttonStyle(Press()).accessibilityAddTraits(prefs.icon == k ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .scrollIndicators(.hidden).padding(.horizontal, -18)
                group(L("Обо мне")) {
                    Button { ui.page = .home } label: { row(L("Дом")) { Text(store.world.home?.name ?? L("Указать")).foregroundStyle(DS.blue) } }.buttonStyle(.plain)
                    Divider()
                    Button { ui.page = .passport } label: { row(L("Паспорт путешественника")) { Image(systemName: "chevron.right").foregroundStyle(DS.mut) } }.buttonStyle(.plain)
                }
                group(L("Мои данные")) {
                    Button { ui.page = .backup } label: { row(L("Резервная копия")) { Image(systemName: "chevron.right").foregroundStyle(DS.mut) } }.buttonStyle(.plain)
                }
                group(L("Память")) {
                    row(L("Фото мест и дороги")) { Text(ByteCountFormatter.string(fromByteCount: Int64(cache), countStyle: .file)).foregroundStyle(DS.mut) }
                    Divider()
                    Button(L("Очистить")) { PhotoStore.shared.clear(); Roads.shared.clear(); cache = 0 }.frame(maxWidth: .infinity, minHeight: 50)
                }
                Text(L("Скачаются снова, когда понадобятся. Твои фото, поездки и документы не тронутся.")).font(.footnote).foregroundStyle(DS.mut)
                Text(L("Откуда данные")).font(.headline)
                VStack(alignment: .leading, spacing: 10) {
                    SourceLink(title: L("Карты, поиск и дороги: Apple"), url: "https://www.apple.com/maps/")
                    SourceLink(title: L("Наследие, парки, горы, аэропорты: Wikidata, CC0"), url: "https://www.wikidata.org")
                    SourceLink(title: L("Регионы и контуры стран: Natural Earth"), url: "https://www.naturalearthdata.com")
                    SourceLink(title: L("Фото мест: Википедия и Wikimedia Commons"), url: "https://commons.wikimedia.org")
                    SourceLink(title: L("Курсы валют: open.er-api.com"), url: "https://www.exchangerate-api.com")
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 18).padding(.top, 30).padding(.bottom, 30)
        }
        .onAppear { cache = PhotoStore.shared.bytes + Roads.bytes }
        .sensoryFeedback(.selection, trigger: prefs.icon)
    }
    private func group(_ t: String, @ViewBuilder _ v: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) { Text(t).font(.headline); VStack(spacing: 0) { v() }.padding(.horizontal, 16).card() }
    }
    private func row(_ t: String, @ViewBuilder _ v: () -> some View) -> some View { HStack { Text(t); Spacer(); v() }.frame(minHeight: 52).contentShape(.rect) }
}

/// Город, откуда ездим: от него считаются километры.
struct HomePage: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var cities: [City] = []
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Где твой дом?")).title().padding(.top, 30)
            Text(L("От него считаются километры и дни за границей. Хранится только на телефоне.")).foregroundStyle(DS.mut)
            TextField(store.world.home?.name ?? L("Город"), text: $text).autocorrectionDisabled().padding(.horizontal, 16).frame(minHeight: 52).background(DS.fill, in: .rect(cornerRadius: 18))
            ForEach(cities.prefix(6)) { c in
                Button { store.changeWorld(L("Дом: \(c.name)")) { $0.home = Home(name: c.name, code: c.code ?? Atlas.country(at: c.coord), coord: c.coord) }; dismiss() } label: {
                    HStack { Image(systemName: "house.fill").foregroundStyle(DS.blue).frame(width: 44, height: 44).background(Color(hex: 0xDCEDFF), in: .rect(cornerRadius: 15)); VStack(alignment: .leading) { Text(c.name).font(.headline); Text(c.country).font(.footnote).foregroundStyle(DS.mut) }; Spacer() }.contentShape(.rect)
                }
                .buttonStyle(Press())
            }
            Spacer()
        }
        .foregroundStyle(DS.ink).padding(.horizontal, 18)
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
