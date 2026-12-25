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
        VStack(alignment: .leading, spacing: 14) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Shown.allCases) { s in Chip(title: s.title, icon: s == .trip ? "suitcase.rolling.fill" : s == .shelf ? "books.vertical.fill" : "location.fill", on: ui.shown == s) { withAnimation(DS.quick) { ui.shown = s } } }
                    Chip(title: L("Готовые маршруты"), icon: "signpost.right.fill", on: false) { ui.page = .guides }
                }
                .padding(.horizontal, 18)
            }
            .scrollIndicators(.hidden).padding(.horizontal, -18)
            switch ui.shown {
            case .trip: own(kinds, lists, shown)
            case .shelf: ShelfView()
            case .near: NearbyView(trip: trip)
            }
        }
    }

    @ViewBuilder private func own(_ kinds: [PlaceKind], _ lists: [String], _ shown: [Place]) -> some View {
        Group {
            Button { ui.page = .add } label: {
                Label(L("Найти место"), systemImage: "magnifyingglass").foregroundStyle(DS.mut)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading).padding(.horizontal, 16).background(DS.fill, in: .rect(cornerRadius: 18))
            }
            .buttonStyle(Press())
            Button { ui.page = .tool(.importer) } label: { Label(L("Из ссылок, заметок и скриншотов"), systemImage: "square.and.arrow.down").font(.subheadline.weight(.semibold)).foregroundStyle(DS.blue).frame(minHeight: 36) }.buttonStyle(Press())
            if !trip.places.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        Chip(title: L("Без дня"), icon: "tray", on: loose) { withAnimation(DS.quick) { loose.toggle() } }
                        ForEach(lists, id: \.self) { l in Chip(title: l, icon: "folder.fill", on: list == l) { withAnimation(DS.quick) { list = list == l ? nil : l } } }
                    }
                    .padding(.horizontal, 18)
                }
                .scrollIndicators(.hidden).padding(.horizontal, -18)
            }
            if kinds.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(kinds) { k in Chip(title: k.title, icon: k.icon, on: kind == k) { withAnimation(DS.quick) { kind = kind == k ? nil : k } } }
                    }
                    .padding(.horizontal, 18)
                }
                .scrollIndicators(.hidden).padding(.horizontal, -18)
            }
            if trip.places.isEmpty {
                Text(L("Здесь будут все места поездки. Сохраняй сюда и то, что ещё не попало в план.")).foregroundStyle(DS.mut)
            }
            if shown.isEmpty, !trip.places.isEmpty { Text(loose ? L("Все места уже разложены по дням.") : L("Таких мест пока нет.")).foregroundStyle(DS.mut) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 16) {
                ForEach(shown) { p in
                    let d = trip.dayIndex(of: p.id)
                    let stop = d.flatMap { i in trip.days[i].stops.first { $0.placeID == p.id }?.id }
                    Button { ui.page = .place(p.id, day: d, stop: stop) } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            PlacePicture(place: p).aspectRatio(1.15, contentMode: .fit).clipShape(.rect(cornerRadius: 22))
                                .overlay(alignment: .bottomLeading) { if let d { Tag(text: L("День \(d + 1)"), bg: DS.day(d), fg: .white).padding(8) } }
                            Text(p.name).font(.subheadline.bold()).foregroundStyle(DS.ink).multilineTextAlignment(.leading)
                            Tag(text: p.kind.title, icon: p.kind.icon, bg: p.kind.soft, fg: p.kind.tint)
                        }
                    }
                    .buttonStyle(Press())
                }
            }
        }
    }
}
