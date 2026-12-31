import SwiftUI

struct BlogPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var after = false
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(L("Режим блогера")).title()
            HStack(spacing: 8) { Chip(title: L("Съёмка"), icon: "sun.horizon.fill", on: !after) { withAnimation(DS.quick) { after = false } }; Chip(title: L("После поездки"), icon: "film.stack", on: after) { withAnimation(DS.quick) { after = true } } }
            if after { result } else { shoot }
        }
        .onAppear { if case .after = trip.phase(at: store.now) { after = true } }
    }

    @ViewBuilder private var shoot: some View {
        let d = min(ui.day, trip.days.count - 1)
        if trip.undated { Note(text: L("Выбери даты поездки, и здесь появится лучший свет на каждый день.")) } else if let s = Sun(trip.center(d), day: trip.date(ofDay: d), tz: trip.zone(d)) {
            VStack(alignment: .leading, spacing: 5) {
                Text(L("Лучший свет, \(RuDate.long(trip.date(ofDay: d), trip.timeZone))")).font(.footnote)
                Text("\(Fmt.time(s.golden))–\(Fmt.time(s.set))").font(.face(42, .bold)).tracking(-1).monospacedDigit()
                Text(L("Золотой час. Синий час до \(Fmt.time(s.blue)). Утром золотой свет \(Fmt.time(s.rise))–\(Fmt.time(s.goldenEnd)).")).font(.subheadline)
                Label(L("Солнце сядет на \(Sun.side(s.setAzimuth)), \(s.setAzimuth)°"), systemImage: "location.north.line.fill").font(.footnote.weight(.semibold)).padding(.top, 4)
            }
            .foregroundStyle(.white).padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Color(hex: 0xC4481F), in: .rect(cornerRadius: 20))
            let views = trip.places.filter { $0.kind == .view || $0.kind == .nature }.sorted { ($0.kind == .view ? 0 : 1) < ($1.kind == .view ? 0 : 1) }
            if !views.isEmpty {
                Head(L("Где встретить"))
                ForEach(views.prefix(3)) { p in
                    HStack(spacing: 12) {
                        PlacePicture(place: p).frame(width: 56, height: 56).clipShape(.rect(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 2) { Text(p.name).font(.subheadline.weight(.semibold)); Text((p.closes.map { $0 < s.set } ?? false) ? L("Закроется до заката, в \(Fmt.time(p.closes!))") : L("Приходи к \(Fmt.time(Planner.up5(max(0, s.golden - 15))))")).font(.caption).foregroundStyle(DS.mut) }
                        Spacer()
                        GoPair(place: p)
                    }
                }
            }
            Button { ui.searchText = L("Смотровая площадка"); ui.page = .add } label: { Label(L("Найти точку для съёмки"), systemImage: "binoculars.fill") }.buttonStyle(Pill(wide: true))
        }
        HStack { Text(L("Кадры")).font(.subheadline.bold()); Spacer(); Text(L("\(trip.shots.filter(\.done).count) из \(trip.shots.count)")).foregroundStyle(DS.mut).monospacedDigit() }.padding(.top, 6)
        if trip.shots.isEmpty { Button(L("Составить по плану")) { store.change(L("Кадры добавлены")) { $0.shots = ShotIdeas.make($0) } }.buttonStyle(Pill(look: .dark, wide: true)) }
        ForEach(trip.shots) { s in
            Button { withAnimation(DS.quick) { store.change(nil) { t in if let i = t.shots.firstIndex(where: { $0.id == s.id }) { t.shots[i].done.toggle() } } } } label: {
                HStack(alignment: .top, spacing: 12) { Image(systemName: s.done ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(s.done ? DS.accent : DS.mut).contentTransition(.symbolEffect(.replace)); VStack(alignment: .leading, spacing: 1) { Text(s.title).font(.subheadline.weight(.medium)).strikethrough(s.done).multilineTextAlignment(.leading); if let p = s.placeID.flatMap(trip.place) { Text(p.name).font(.caption).foregroundStyle(DS.mut) } }; Spacer() }.foregroundStyle(DS.ink).contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityAddTraits(s.done ? .isSelected : [])
            .contextMenu { Button(role: .destructive) { store.change(L("Кадр убран")) { $0.shots.removeAll { $0.id == s.id } } } label: { Label(L("Убрать"), systemImage: "trash") } }
        }
        HStack { TextField(L("Свой кадр"), text: $text).submitLabel(.done).onSubmit(add); Button(action: add) { Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(DS.ink).frame(width: 44, height: 44) }.accessibilityLabel(L("Добавить кадр")) }.padding(.leading, 16).frame(minHeight: 46).background(DS.card, in: .rect(cornerRadius: 16, style: .continuous))
        Button { ui.page = .entry(nil) } label: { Label(L("Голосовая заметка в дневник"), systemImage: "mic.fill") }.buttonStyle(Pill(wide: true))
    }

    @ViewBuilder private var result: some View {
        Button { ui.page = .film("trip/\(trip.id)") } label: {
            Row(icon: "film.stack", title: L("Фильм поездки"), sub: L("Перелёт, дорога каждого дня и твои снимки"), hex: 0xC02860) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }.padding(.horizontal, 13).padding(.vertical, 6).card()
        }
        .buttonStyle(Press())
        copy(L("Сценарий"), Story.script(trip).map { "\($0.0)  \($0.1)" }.joined(separator: "\n"))
        copy(L("Описание"), Story.description(trip))
        copy(L("Места для подписчиков"), Story.places(trip))
    }

    private func copy(_ title: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(title).font(.subheadline.bold()); Spacer(); Button { UIPasteboard.general.string = s; store.toast = Toast(text: L("\(title): скопировано"), undo: false) } label: { Label(L("Копировать"), systemImage: "doc.on.doc").font(.footnote.weight(.semibold)).frame(minHeight: 44) } }
            Text(s).font(.footnote).lineLimit(9).frame(maxWidth: .infinity, alignment: .leading).field().textSelection(.enabled)
        }
        .padding(.top, 6)
    }
    private func add() { let s = text.trimmingCharacters(in: .whitespaces); guard !s.isEmpty else { return }; store.change(nil) { $0.shots.append(Shot(title: s)) }; text = "" }
}
