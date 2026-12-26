import SwiftUI

struct PlacesView: View {
    var trip: Trip
    @State private var kind: PlaceKind?
    @State private var list: String?
    @State private var loose = false
    @Environment(UIState.self) private var ui

    var body: some View {
        let kinds = PlaceKind.allCases.filter { k in trip.places.contains { $0.kind == k } }
        let lists = Set(trip.places.compactMap(\.list)).sorted()
        let shown = trip.places.filter { p in (kind == nil || p.kind == kind) && (list == nil || p.list == list) && (!loose || trip.dayIndex(of: p.id) == nil) }
        VStack(alignment: .leading, spacing: 11) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Shown.allCases) { s in Chip(title: s.title, icon: s == .trip ? "suitcase.rolling.fill" : s == .shelf ? "books.vertical.fill" : "location.fill", on: ui.shown == s) { withAnimation(DS.quick) { ui.shown = s } } }
                    Chip(title: L("Готовые маршруты"), icon: "signpost.right.fill", on: false) { ui.page = .guides }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
            switch ui.shown {
            case .trip: own(kinds, lists, shown)
            case .shelf: ShelfView()
            case .near: NearbyView(trip: trip)
            }
        }
    }

    @ViewBuilder private func own(_ kinds: [PlaceKind], _ lists: [String], _ shown: [Place]) -> some View {
        Group {
            HStack(spacing: 8) {
                Button { ui.page = .add } label: {
                    Label(L("Найти место"), systemImage: "magnifyingglass").foregroundStyle(DS.mut)
                        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading).padding(.horizontal, 14).background(DS.card, in: .rect(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(Press())
                Button { ui.page = .tool(.importer) } label: { Label(L("Импорт"), systemImage: "square.and.arrow.down").font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 14).frame(minHeight: 46).background(DS.card, in: .rect(cornerRadius: 16, style: .continuous)) }.buttonStyle(Press()).accessibilityHint(L("Из ссылок, заметок и скриншотов"))
            }
            if !trip.places.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        Chip(title: L("Без дня"), icon: "tray", on: loose) { withAnimation(DS.quick) { loose.toggle() } }
                        ForEach(lists, id: \.self) { l in Chip(title: l, icon: "folder.fill", on: list == l) { withAnimation(DS.quick) { list = list == l ? nil : l } } }
                        if kinds.count > 1 { ForEach(kinds) { k in Chip(title: k.title, icon: k.icon, on: kind == k) { withAnimation(DS.quick) { kind = kind == k ? nil : k } } } }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
            }
            if trip.places.isEmpty {
                Blank(icons: [("magnifyingglass", 0x1669C0), ("mappin", 0x0E8A66), ("calendar", 0xE8501F)], hex: 0x0E8A66, title: L("Собери места поездки"), text: L("Ищи, импортируй списком или возьми готовый маршрут. По дням разложим потом.")) {
                    Button { ui.page = .add } label: { Label(L("Найти место"), systemImage: "magnifyingglass") }.buttonStyle(Pill(look: .dark, wide: true))
                    Button { ui.page = .guides } label: { Label(L("Готовые маршруты"), systemImage: "signpost.right.fill") }.buttonStyle(Pill(wide: true))
                }
            }
            if shown.isEmpty, !trip.places.isEmpty { Text(loose ? L("Все места уже разложены по дням.") : L("Таких мест пока нет.")).foregroundStyle(DS.mut) }
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(Array(stride(from: 0, to: shown.count, by: 5)), id: \.self) { i in
                    tile(shown[i], wide: true)
                    let rest = shown[min(i + 1, shown.count)..<min(i + 5, shown.count)]
                    if !rest.isEmpty { LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 16) { ForEach(rest) { tile($0) } } }
                }
            }
        }
    }

    private func tile(_ p: Place, wide: Bool = false) -> some View {
        let d = trip.dayIndex(of: p.id)
        let stop = d.flatMap { i in trip.days[i].stops.first { $0.placeID == p.id }?.id }
        return Button { ui.page = .place(p.id, day: d, stop: stop) } label: {
            VStack(alignment: .leading, spacing: 8) {
                PlacePicture(place: p, size: wide ? 900 : 420).aspectRatio(wide ? 1.9 : 1.12, contentMode: .fit).clipShape(.rect(cornerRadius: 24, style: .continuous))
                    .overlay(alignment: .topLeading) { if let d { Tag(text: L("День \(d + 1)"), bg: DS.day(d), fg: .white).padding(10) } }
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).font((wide ? Font.headline : .subheadline).weight(.semibold)).foregroundStyle(DS.ink).lineLimit(2).multilineTextAlignment(.leading)
                    HStack(spacing: 5) { Image(systemName: p.kind.icon).font(.caption2).foregroundStyle(p.kind.tint); Text(p.kind.title).font(.caption).foregroundStyle(DS.mut) }
                }
                .padding(.horizontal, 4)
            }
        }
        .buttonStyle(Press())
    }
}
