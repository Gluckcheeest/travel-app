import SwiftUI

struct PlacesView: View {
    var trip: Trip
    @State private var kind: PlaceKind?
    @Environment(UIState.self) private var ui

    var body: some View {
        let kinds = PlaceKind.allCases.filter { k in trip.places.contains { $0.kind == k } }
        let list = trip.places.filter { kind == nil || $0.kind == kind }
        VStack(alignment: .leading, spacing: 14) {
            Button { ui.page = .add } label: {
                Label("Найти место", systemImage: "magnifyingglass").foregroundStyle(DS.mut)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading).padding(.horizontal, 16).background(DS.fill, in: .rect(cornerRadius: 18))
            }
            .buttonStyle(Press())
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
                Text("Здесь будут все места поездки. Сохраняй сюда и то, что ещё не попало в план.").foregroundStyle(DS.mut)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 16) {
                ForEach(list) { p in
                    let d = trip.dayIndex(of: p.id)
                    let stop = d.flatMap { i in trip.days[i].stops.first { $0.placeID == p.id }?.id }
                    Button { ui.page = .place(p.id, day: d, stop: stop) } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            PlacePicture(place: p, icon: 40).aspectRatio(1.15, contentMode: .fit).clipShape(.rect(cornerRadius: 22))
                                .overlay(alignment: .bottomLeading) { if let d { Tag(text: "День \(d + 1)", bg: DS.day(d), fg: .white).padding(8) } }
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
