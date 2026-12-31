import SwiftUI

extension View {
    /// Значок вида в углу фото: по нему видно, что это, не глядя на подпись. Пока фото нет, значок уже стоит в середине.
    func kindBadge(_ p: Place, size: CGFloat = 58) -> some View { modifier(KindBadge(place: p, size: size)) }
}
/// PlacePicture сообщает, что вместо заглушки стоит картинка.
struct HasPicture: PreferenceKey { static let defaultValue = false; static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() } }
private struct KindBadge: ViewModifier {
    var place: Place
    var size: CGFloat
    @State private var on = false
    func body(content: Content) -> some View {
        let s = max(18, size * 0.36)
        content.onPreferenceChange(HasPicture.self) { v in withAnimation(DS.quick) { on = v } }.overlay(alignment: .bottomTrailing) {
            if on {
                Image(systemName: place.kind.icon).font(.system(size: s * 0.48, weight: .bold)).foregroundStyle(.white).frame(width: s, height: s)
                    .background(Color(hex: place.kind.hex), in: .circle).overlay { Circle().strokeBorder(DS.card, lineWidth: 2) }.offset(x: 4, y: 4).accessibilityHidden(true).transition(.scale)
            }
        }
    }
}

/// Раздел поиска: снимок места этого вида, поверх него значок.
struct PhotoTile: View {
    var icon: String
    var title: String
    var place: Place?
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    DS.card
                    if let place { PlacePicture(place: place); Color.black.opacity(0.38) }
                    Image(systemName: icon).font(.system(size: 21, weight: .semibold)).foregroundStyle(place == nil ? DS.ink : .white).shadow(color: .black.opacity(place == nil ? 0 : 0.35), radius: 4)
                }
                .frame(maxWidth: .infinity).frame(height: 62).clipShape(.rect(cornerRadius: 18, style: .continuous))
                Text(title).font(.caption2.weight(.medium)).foregroundStyle(DS.ink).lineLimit(1).minimumScaleFactor(0.75)
            }
            .contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

/// Какое место показать на плитке раздела: своё рядом, иначе известное из ближайшего готового города.
@MainActor enum Scenes {
    static func kind(_ icon: String) -> PlaceKind? {
        switch icon {
        case "cup.and.saucer.fill": .cafe
        case "fork.knife": .food
        case "building.columns.fill": .museum
        case "tree.fill": .nature
        case "binoculars.fill": .view
        case "beach.umbrella.fill": .nature
        case "basket.fill", "bag.fill", "cart.fill": .shop
        case "bed.double.fill": .stay
        case "camera.fill": .sight
        default: nil
        }
    }
    static func pick(_ icon: String, _ store: Store, _ ui: UIState) -> Place? {
        guard let k = kind(icon) else { return nil }
        let at = ui.spot(store) ?? store.world.home?.coord ?? Coord(lat: 41.39, lon: 2.17)
        let own = ((store.trip?.places ?? []) + store.world.shelf.spots.map(\.place)).filter { $0.kind == k && PhotoStore.shared.shown($0) }
        let beach = icon.hasPrefix("beach")
        func fits(_ p: Place) -> Bool { let sea = p.name.lowercased().contains("пляж") || p.name.lowercased().contains("beach"); return k != .nature || beach == sea }
        if let p = own.first(where: fits) { return p }
        let near = CityGuide.all.sorted { Planner.distance($0.coord, at) < Planner.distance($1.coord, at) }.lazy.flatMap { g in g.days.flatMap { $0 }.map(g.place) }.filter { $0.kind == k && fits($0) }.prefix(4)
        // Скачанное показываем сразу, остальное попросит сама плитка.
        return near.first { PhotoStore.shared.shown($0) } ?? near.first
    }
}

/// Авторы скачанных фото: снимки Wikimedia свободные, но с указанием автора и лицензии.
struct PhotoCredits: View {
    @State private var open = false
    var body: some View {
        Button { open = true } label: { Text(L("Фото: авторы и лицензии")).font(.caption2).underline().foregroundStyle(DS.mut).frame(maxWidth: .infinity, alignment: .trailing).contentShape(Rectangle().inset(by: -8)) }.buttonStyle(Press())
            .sheet(isPresented: $open) {
                let l = PhotoStore.shared.recs.filter { $0.value.file != nil && !$0.value.page.isEmpty }.sorted { $0.key < $1.key }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Text(L("Авторы фото")).title().padding(.bottom, 8)
                        ForEach(l, id: \.key) { k, r in
                            if let u = URL(string: r.page) {
                                Link(destination: u) {
                                    VStack(alignment: .leading, spacing: 1) { Text(k.components(separatedBy: "|")[0]).font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink); Text([r.credit, r.license].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut).lineLimit(2) }
                                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(.rect)
                                }
                                Divider()
                            }
                        }
                    }
                    .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
                }
                .sheetLook(nil)
            }
    }
}
