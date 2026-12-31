import PhotosUI
import SwiftUI

struct DiaryView: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var picked: [PhotosPickerItem] = []
    @State private var progress: Double?

    var body: some View {
        let groups = Dictionary(grouping: trip.entries, by: \.date).sorted { $0.key > $1.key }
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Button { ui.page = .entry(nil) } label: { Label(L("Запись"), systemImage: "square.and.pencil") }.buttonStyle(Pill(look: .dark, wide: true))
                PhotosPicker(selection: $picked, maxSelectionCount: 100, matching: .images) { Label(L("Из фото"), systemImage: "photo.stack") }.buttonStyle(Pill(wide: true))
            }
            if let progress { ProgressView(value: progress) { Text(L("Раскладываю фото по дням")).font(.footnote) } }
            if trip.entries.isEmpty, progress == nil {
                Blank(icons: [("photo.fill", 0x9A2C8F), ("mappin", 0x1669C0), ("book.fill", 0xD0326A)], hex: 0xD0326A, title: L("Дневник пока пустой"), text: L("Выбери фото из поездки, и они сами разложатся по дням и местам. Останется дописать пару слов."))
            }
            ForEach(groups, id: \.key) { date, list in
                let day = trip.dayIndex(ofDate: date)
                HStack(spacing: 8) {
                    if let day { Circle().fill(DS.day(day)).frame(width: 10, height: 10) }
                    Text(RuDate.long(DayText.date(date, tz: trip.timeZone), trip.timeZone)).font(.subheadline.bold())
                    if let day { Text(L("день \(day + 1)")).foregroundStyle(DS.mut) }
                }
                .padding(.top, 8)
                ForEach(list.sorted { ($0.minute ?? 0) < ($1.minute ?? 0) }) { e in
                    Button { ui.page = .entry(e.id) } label: { EntryCard(entry: e, place: e.placeID.flatMap(trip.place)) }.buttonStyle(Press())
                }
            }
        }
        .onChange(of: picked) { if !picked.isEmpty { load() } }
    }

    private func load() {
        let items = picked
        picked = []
        let trip = trip
        progress = 0
        Task { @MainActor in
            var infos: [PhotoInfo] = [], failed = 0
            for (i, p) in items.enumerated() {
                if let d = try? await p.loadTransferable(type: Data.self) {
                    let info = await Task.detached { Media.save(d).map { Media.info(d, file: $0) } }.value
                    if let info { infos.append(info) } else { failed += 1 }
                } else { failed += 1 }
                withAnimation { progress = Double(i + 1) / Double(items.count) }
            }
            progress = nil
            guard store.trip?.id == trip.id else { return }
            let r = DiarySorter.sort(infos, trip: trip)
            let placed = infos.count - r.rest.count
            if r.entries.isEmpty {
                store.toast = Toast(text: failed > 0 ? L("Не удалось открыть фото") : L("Эти фото сняты не в дни поездки. Добавь их в запись вручную"), undo: false)
            } else {
                var m = L("Разложено \(placed) фото")
                if !r.rest.isEmpty { m += L(", \(r.rest.count) не из этих дней") }
                if failed > 0 { m += L(", \(failed) не открылось") }
                withAnimation(DS.move) { store.addEntries(r.entries, message: m) }
            }
        }
    }
}

struct EntryCard: View {
    var entry: Entry
    var place: Place?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            pictures
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if let m = entry.minute { Text(Fmt.time(m)).monospacedDigit() }
                    if let place { Label(place.name, systemImage: "mappin").lineLimit(1) }
                }
                .font(.caption.weight(.semibold)).foregroundStyle(DS.mut)
                if !entry.title.isEmpty, entry.title != place?.name { Text(entry.title).font(.headline).tracking(-0.3) }
                if !entry.text.isEmpty { Text(entry.text).lineLimit(5) }
                if !entry.items.isEmpty { HStack(spacing: 6) { ForEach(entry.items.prefix(4)) { AttachTile(item: $0).frame(maxWidth: 110).frame(height: 72) } }.padding(.top, 4) }
            }
            .foregroundStyle(DS.ink).multilineTextAlignment(.leading).padding(.horizontal, 14).padding(.bottom, 14).padding(.top, entry.photos.isEmpty && place == nil ? 14 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading).background(DS.card).clipShape(.rect(cornerRadius: 26, style: .continuous)).contentShape(.rect)
    }

    @ViewBuilder private var pictures: some View {
        let p = entry.photos
        if p.isEmpty {
            if let place { PlacePicture(place: place, size: 1200).frame(height: 200) }
        } else if p.count == 1 {
            MediaPicture(name: p[0], size: 1200).frame(height: 230)
        } else {
            HStack(spacing: 3) {
                MediaPicture(name: p[0], size: 1000)
                VStack(spacing: 3) {
                    MediaPicture(name: p[1])
                    if p.count > 2 { MediaPicture(name: p[2]).overlay { if p.count > 3 { Color.black.opacity(0.45); Text("+\(p.count - 3)").font(.title3.bold()).foregroundStyle(.white) } } }
                }
                .frame(width: 122)
            }
            .frame(height: 220)
        }
    }
}

struct EntryView: View {
    var id: UUID?
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Entry?
    @State private var picked: [PhotosPickerItem] = []
    @State private var loading = false
    @State private var viewing: Shown?
    @State private var mic = Dictation()
    @State private var before = ""
    private struct Shown: Identifiable { var id: String }

    var body: some View {
        ScrollView { if let t = store.trip, let d = draft { form(t, d) } }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                Button(L("Сохранить")) { if let d = draft { store.saveEntry(d); dismiss() } }.buttonStyle(Pill(look: .dark, wide: true)).disabled(empty || loading)
                    .padding(.horizontal, 16).padding(.vertical, 8)
            }
            .onAppear {
                guard draft == nil, let t = store.trip else { return }
                if let e = t.entries.first(where: { $0.id == id }) { draft = e; return }
                let now = DayText.text(store.now, tz: t.timeZone), minute = t.minute(store.now)
                let live = t.dayIndex(ofDate: now)
                // Подставляем место, где ты сейчас по плану.
                draft = Entry(date: live == nil ? t.dateText(ofDay: min(ui.day, t.days.count - 1)) : now, minute: live == nil ? nil : minute,
                              placeID: live.flatMap { Moment(t.items($0), minute: minute).current?.place.id })
            }
            .onChange(of: picked) { if !picked.isEmpty { load() } }
            .onChange(of: mic.text) { if !mic.text.isEmpty { draft?.text = before + (before.isEmpty ? "" : "\n") + mic.text } }
            .onDisappear { mic.stop() }
            .fullScreenCover(item: $viewing) { PhotoViewer(names: draft?.photos ?? [], start: $0.id) }
    }

    private var empty: Bool {
        guard let d = draft else { return true }
        return d.photos.isEmpty && d.items.isEmpty && d.art == nil && (d.title + d.text).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func load() {
        let items = picked
        picked = []; loading = true
        Task { @MainActor in
            for p in items {
                if let d = try? await p.loadTransferable(type: Data.self), let n = await Task.detached(operation: { Media.save(d) }).value { withAnimation(DS.quick) { draft?.photos.append(n) } }
            }
            loading = false
        }
    }

    private func form(_ t: Trip, _ d: Entry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(L("Заголовок"), text: Binding(get: { d.title }, set: { draft?.title = $0 }), axis: .vertical).font(.title2.bold()).tracking(-0.6)
            TextField(L("Что запомнилось?"), text: Binding(get: { d.text }, set: { draft?.text = $0 }), axis: .vertical).lineLimit(5...30).font(.body)
                .padding(14).background(DS.card, in: .rect(cornerRadius: 20, style: .continuous))
            Button {
                if mic.on { mic.stop() } else { before = d.text; Task { await mic.start() } }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: mic.on ? "stop.fill" : "mic.fill").foregroundStyle(.white).frame(width: 40, height: 40).background(DS.bad, in: .circle).scaleEffect(1 + CGFloat(mic.level) * 0.25)
                    Text(mic.on ? L("Слушаю. Нажми, когда закончишь") : L("Рассказать голосом")).font(.subheadline.weight(.semibold))
                    Spacer()
                }
                .foregroundStyle(DS.ink).padding(8).track(.capsule).animation(.easeOut(duration: 0.1), value: mic.level)
            }
            .buttonStyle(Press())
            if let p = mic.problem { Text(p).font(.caption).foregroundStyle(DS.bad) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(d.photos, id: \.self) { n in
                    Button { viewing = Shown(id: n) } label: { MediaPicture(name: n).aspectRatio(1, contentMode: .fit).clipShape(.rect(cornerRadius: 13)) }
                        .buttonStyle(Press())
                        .overlay(alignment: .topTrailing) {
                            Button { withAnimation(DS.quick) { draft?.photos.removeAll { $0 == n } } } label: { Image(systemName: "xmark.circle.fill").font(.body).symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.6)).frame(width: 44, height: 44) }.accessibilityLabel(L("Убрать фото"))
                        }
                }
                PhotosPicker(selection: $picked, maxSelectionCount: 30, matching: .images) {
                    VStack(spacing: 6) { if loading { ProgressView() } else { Image(systemName: "photo.badge.plus").font(.title3); Text(L("Фото")).font(.caption.weight(.semibold)) } }
                        .foregroundStyle(DS.ink).frame(maxWidth: .infinity, maxHeight: .infinity).aspectRatio(1, contentMode: .fit).background(DS.fill, in: .rect(cornerRadius: 13))
                }
            }
            AttachBox(items: Binding(get: { draft?.items ?? [] }, set: { draft?.items = $0 }), photos: false, busy: $loading)
            VStack(spacing: 0) {
                DatePicker(L("День"), selection: Binding(get: { DayText.date(d.date, tz: t.timeZone) }, set: { draft?.date = DayText.text($0, tz: t.timeZone) }), displayedComponents: .date).environment(\.timeZone, t.timeZone).frame(minHeight: 44)
                Divider()
                FormRow(title: L("Место")) {
                    Menu {
                        Picker(L("Место"), selection: Binding(get: { d.placeID }, set: { draft?.placeID = $0 })) {
                            Text(L("не указано")).tag(UUID?.none)
                            ForEach(t.places) { Text($0.name).tag(UUID?.some($0.id)) }
                        }
                    } label: {
                        HStack(spacing: 5) { Text(d.placeID.flatMap(t.place)?.name ?? L("не указано")).lineLimit(1); Image(systemName: "chevron.up.chevron.down").font(.caption2) }.foregroundStyle(DS.ink).frame(minHeight: 44).contentShape(.rect)
                    }
                }
            }
            .padding(.horizontal, 16).card()
            if let id { Button { store.deleteEntry(id); dismiss() } label: { Text(L("Удалить запись")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44) } }
        }
        .padding(.horizontal, 16).padding(.top, 34).padding(.bottom, 20)
    }
}

struct PhotoViewer: View {
    var names: [String]
    @State var start: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        TabView(selection: $start) { ForEach(names, id: \.self) { Big(name: $0).tag($0) } }
            .tabViewStyle(.page).background(.black).ignoresSafeArea()
            .overlay(alignment: .topTrailing) {
                Button { dismiss() } label: { Image(systemName: "xmark").font(.subheadline.bold()).foregroundStyle(.white).frame(width: 40, height: 40).background(.black.opacity(0.5), in: .circle) }.padding(13).accessibilityLabel(L("Закрыть"))
            }
    }
    private struct Big: View {
        var name: String
        @State private var image: UIImage?
        var body: some View { ZStack { Color.black; if let image { ZoomImage(image: image) } else { ProgressView().tint(.white) } }.task { image = await Media.image(name, size: 2400) } }
    }
}
