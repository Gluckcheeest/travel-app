import MapKit
import PhotosUI
import SwiftUI

struct PlaceView: View {
    var placeID: UUID
    var day: Int?
    var stopID: UUID?
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var place: Place?
    @State private var stop: Stop?
    @State private var toDay = 0
    @State private var scene: MKLookAroundScene?
    @State private var own: PhotosPickerItem?

    var body: some View {
        ScrollView {
            if let place, let trip = store.trip { content(place, trip) }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if changed {
                Button(L("Сохранить")) { save() }.buttonStyle(Pill(look: .dark, wide: true)).padding(.horizontal, 16).padding(.vertical, 8).background(.ultraThinMaterial)
            }
        }
        .onAppear {
            guard place == nil, let t = store.trip else { return }
            place = t.place(placeID)
            if let day, let stopID, t.days.indices.contains(day) { stop = t.days[day].stops.first { $0.id == stopID } }
            toDay = day ?? ui.day
        }
        .task {
            guard let c = store.trip?.place(placeID)?.coord else { return }
            scene = try? await MKLookAroundSceneRequest(coordinate: c.cl).scene
        }
    }

    private var changed: Bool {
        guard let t = store.trip, let place else { return false }
        if place != t.place(placeID) { return true }
        guard let day, let stop, t.days.indices.contains(day) else { return false }
        return toDay != day || stop != t.days[day].stops.first { $0.id == stop.id }
    }

    private func save() {
        guard var p = place else { return }
        if p.name.trimmingCharacters(in: .whitespaces).isEmpty { p.name = store.trip?.place(placeID)?.name ?? L("Место") }
        store.update(place: p, stop: stop, from: stop == nil ? nil : day, to: stop == nil ? nil : toDay)
        dismiss()
    }

    @ViewBuilder private func content(_ p: Place, _ trip: Trip) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                PlacePicture(place: p, size: 1200).frame(height: 180).clipShape(.rect(cornerRadius: 18))
                    .overlay(alignment: .bottomTrailing) {
                        PhotosPicker(selection: $own, matching: .images) { Label(p.photo == nil ? L("Своё фото") : L("Другое фото"), systemImage: "camera.fill").font(.caption.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 14).frame(minHeight: 40).background(.regularMaterial, in: .capsule) }.buttonStyle(Press()).padding(10)
                    }
                if p.photo != nil { Button(L("Вернуть найденное фото")) { place?.photo = nil }.font(.caption.weight(.semibold)).frame(minHeight: 36) } else if let r = PhotoStore.shared.rec(p), r.file != nil, let u = URL(string: r.page) {
                    Link(L("Фото: \(r.credit)\(r.license.isEmpty ? "" : ", \(r.license), Wikimedia Commons")"), destination: u).font(.caption).foregroundStyle(DS.mut).lineLimit(2)
                }
            }
            .onChange(of: own) {
                guard let own else { return }
                Task { @MainActor in
                    if let d = try? await own.loadTransferable(type: Data.self), let n = await Task.detached(operation: { Media.save(d) }).value { withAnimation { place?.photo = n } }
                    self.own = nil
                }
            }
            HStack(alignment: .firstTextBaseline) {
                TextField(L("Название"), text: bind(\.name), axis: .vertical).font(.title3.bold()).tracking(-0.4)
                Menu {
                    ForEach(PlaceKind.allCases) { k in Button { place?.kind = k } label: { Label(k.title, systemImage: k.icon) } }
                } label: { Tag(text: p.kind.title, icon: p.kind.icon, bg: p.kind.soft, fg: p.kind.tint).frame(minHeight: 44) }
            }
            if !p.address.isEmpty { Text(p.address).font(.footnote).foregroundStyle(DS.mut).textSelection(.enabled).padding(.top, -8) }
            let kept = store.world.shelf.has(p)
            HStack(spacing: 8) {
                quick(L("Маршрут"), "location.north.fill", main: true) { Directions.open(p, walk: false) }
                Menu { ForEach(MapsApp.allCases) { a in Button(a.title) { Directions.out(p, false, a) } } } label: { quickLook(L("Другие карты"), "arrow.up.forward.app", main: false) }.accessibilityLabel(L("Открыть в другом приложении"))
                quick(L("На карте"), "map.fill") { dismiss(); ui.focus = p.id; ui.detent = .low; ui.show(p.coord) }
                quick(kept ? L("В коллекции") : L("В коллекцию"), kept ? "bookmark.fill" : "bookmark") { store.keep([place ?? p]) }.disabled(kept)
                if let s = p.phone, let u = URL(string: "tel:" + s.filter { "+0123456789".contains($0) }) { quick(L("Позвонить"), "phone.fill") { openURL(u) } }
                if let s = p.url, let u = URL(string: s) { quick(L("Сайт"), "globe") { openURL(u) } }
            }
            if stop != nil { timing(trip) } else {
                Text(L("Добавить в план")).font(.subheadline.bold())
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(trip.days.indices, id: \.self) { i in
                            Chip(title: RuDate.short(trip.date(ofDay: i), trip.timeZone), dot: DS.day(i), on: false) { store.plan(place ?? p, day: i); ui.day = i; dismiss() }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden).padding(.horizontal, -16)
            }
            if let scene { LookAroundPreview(initialScene: scene, allowsNavigation: true, badgePosition: .topTrailing).frame(height: 150).clipShape(.rect(cornerRadius: 18)) }
            ClipStrip(place: p)
            hours
            HStack {
                Image(systemName: "folder.fill").foregroundStyle(DS.mut)
                TextField(L("Список, например «Кофейни»"), text: Binding(get: { place?.list ?? "" }, set: { place?.list = $0.isEmpty ? nil : $0 }))
                let lists = Set(trip.places.compactMap(\.list)).sorted()
                if !lists.isEmpty { Menu { ForEach(lists, id: \.self) { l in Button(l) { place?.list = l } } } label: { Image(systemName: "chevron.up.chevron.down").frame(width: 44, height: 44) }.accessibilityLabel(L("Выбрать список")) }
            }
            .padding(.leading, 16).frame(minHeight: 34).background(DS.fill, in: .rect(cornerRadius: 14))
            TextField(L("Заметка"), text: bind(\.note), axis: .vertical).lineLimit(3...8).padding(13).background(DS.fill, in: .rect(cornerRadius: 14))
            if let day, let stopID {
                Button { store.removeStop(stopID, day: day); dismiss() } label: { Label(L("Убрать из плана"), systemImage: "minus.circle") }.buttonStyle(Pill(wide: true))
            }
            Button(role: .destructive) { store.removePlace(placeID); dismiss() } label: {
                Text(L("Удалить место")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
    }

    private func quick(_ t: String, _ icon: String, main: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { quickLook(t, icon, main: main) }.buttonStyle(Press())
    }
    private func quickLook(_ t: String, _ icon: String, main: Bool) -> some View {
            VStack(spacing: 4) { Image(systemName: icon).font(.subheadline.weight(.semibold)).contentTransition(.symbolEffect(.replace)); Text(t).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7) }
                .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 50).foregroundStyle(main ? DS.onSolid : DS.ink)
                .background(main ? DS.solid : DS.fill, in: .rect(cornerRadius: 15)).overlay { if !main { RoundedRectangle(cornerRadius: 15).strokeBorder(DS.rim, lineWidth: 0.7) } }.contentShape(.rect)
    }

    private func timing(_ trip: Trip) -> some View {
        VStack(spacing: 0) {
            row(L("День")) {
                Picker(L("День"), selection: $toDay) {
                    ForEach(trip.days.indices, id: \.self) { i in Text("\(RuDate.short(trip.date(ofDay: i), trip.timeZone))").tag(i) }
                }
                .labelsHidden()
            }
            Divider()
            row(L("Начало")) { MinutePicker(minute: Binding(get: { stop?.start ?? 540 }, set: { stop?.start = $0 })) }
            Divider()
            row(L("Сколько там")) {
                Stepper(value: Binding(get: { stop?.duration ?? 60 }, set: { stop?.duration = $0 }), in: 15...720, step: 15) {
                    Text(Fmt.span(stop?.duration ?? 60)).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            Divider()
            Toggle(L("Закрепить время"), isOn: Binding(get: { stop?.locked ?? false }, set: { stop?.locked = $0 })).tint(Color(hex: 0x16A35F)).frame(minHeight: 44)
        }
        .padding(.horizontal, 16).card()
    }

    private var hours: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle(L("Часы работы"), isOn: Binding(get: { place?.opens != nil }, set: { on in
                withAnimation(DS.quick) { place?.opens = on ? 600 : nil; place?.closes = on ? 1080 : nil }
            })).tint(Color(hex: 0x16A35F)).frame(minHeight: 44)
            if place?.opens != nil {
                Divider()
                row(L("Открыто")) {
                    HStack(spacing: 6) {
                        MinutePicker(minute: Binding(get: { place?.opens ?? 600 }, set: { place?.opens = $0 }))
                        Text(L("до")).fixedSize()
                        MinutePicker(minute: Binding(get: { place?.closes ?? 1080 }, set: { v in place?.closes = v <= (place?.opens ?? 0) ? v + 1440 : v }))
                    }
                }
            } else {
                Text(L("Впиши их, и план предупредит, если место будет закрыто.")).font(.caption).foregroundStyle(DS.mut).padding(.bottom, 14)
            }
        }
        .padding(.horizontal, 16).card()
    }

    private func row(_ t: String, @ViewBuilder _ v: () -> some View) -> some View {
        HStack { Text(t); Spacer(); v() }.frame(minHeight: 44)
    }
    private func bind(_ k: WritableKeyPath<Place, String>) -> Binding<String> {
        Binding(get: { place?[keyPath: k] ?? "" }, set: { place?[keyPath: k] = $0 })
    }
}

struct MinutePicker: View {
    @Binding var minute: Int
    private static let utc = TimeZone(secondsFromGMT: 0)!
    var body: some View {
        DatePicker(L("Время"), selection: Binding(
            get: { DayText.date("2026-01-01", tz: Self.utc, minute: minute % 1440) },
            set: { minute = DayText.minute($0, tz: Self.utc) }), displayedComponents: .hourAndMinute)
            .labelsHidden().environment(\.timeZone, Self.utc)
    }
}

/// Ролики из ленты, где есть это место.
struct ClipStrip: View {
    var place: Place
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    var body: some View {
        let list = store.clips.filter { c in c.places.contains { Shelf.same($0, place) } }
        if !list.isEmpty {
            Text(L("Ролики об этом месте")).font(.subheadline.bold())
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(list) { c in
                        Button { ui.clip = c.id; ui.page = nil; ui.tab = .feed } label: {
                            ZStack(alignment: .bottomLeading) {
                                Color(hex: 0x1B2230)
                                if let u = c.thumb.flatMap(URL.init) { Color.clear.overlay { AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear } }.clipped() }
                                LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
                                Image(systemName: "play.fill").font(.title3).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                                Text(c.title.isEmpty ? c.source.title : c.title).font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(2).multilineTextAlignment(.leading).padding(8)
                            }
                            .frame(width: 118, height: 168).clipShape(.rect(cornerRadius: 14))
                        }
                        .buttonStyle(Press())
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).padding(.horizontal, -16)
        }
    }
}
