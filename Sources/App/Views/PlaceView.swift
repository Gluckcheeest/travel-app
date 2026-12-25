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
                Button("Сохранить") { save() }.buttonStyle(Pill(look: .dark, wide: true)).padding(.horizontal, 18).padding(.vertical, 8).background(.white)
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
        if p.name.trimmingCharacters(in: .whitespaces).isEmpty { p.name = store.trip?.place(placeID)?.name ?? "Место" }
        store.update(place: p, stop: stop, from: stop == nil ? nil : day, to: stop == nil ? nil : toDay)
        dismiss()
    }

    @ViewBuilder private func content(_ p: Place, _ trip: Trip) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                PlacePicture(place: p, size: 1200).frame(height: 230).clipShape(.rect(cornerRadius: 26))
                    .overlay(alignment: .bottomTrailing) {
                        PhotosPicker(selection: $own, matching: .images) { Label(p.photo == nil ? "Своё фото" : "Другое фото", systemImage: "camera.fill").font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 14).frame(minHeight: 40).background(.white.opacity(0.92), in: .capsule) }.buttonStyle(Press()).padding(10)
                    }
                if p.photo != nil { Button("Вернуть найденное фото") { place?.photo = nil }.font(.footnote.weight(.semibold)).frame(minHeight: 36) } else if let r = PhotoStore.shared.rec(p), r.file != nil, let u = URL(string: r.page) {
                    Link("Фото: \(r.credit)\(r.license.isEmpty ? "" : ", \(r.license), Wikimedia Commons")", destination: u).font(.caption).foregroundStyle(DS.mut).lineLimit(2)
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
                TextField("Название", text: bind(\.name), axis: .vertical).font(.title.bold()).tracking(-0.6)
                Menu {
                    ForEach(PlaceKind.allCases) { k in Button { place?.kind = k } label: { Label(k.title, systemImage: k.icon) } }
                } label: { Tag(text: p.kind.title, icon: p.kind.icon, bg: p.kind.soft, fg: p.kind.tint).frame(minHeight: 44) }
            }
            if !p.address.isEmpty { Text(p.address).foregroundStyle(DS.mut).textSelection(.enabled) }
            HStack(spacing: 8) {
                Button { Directions.open(p, walk: false) } label: { Label("Маршрут", systemImage: "location.north.fill") }.buttonStyle(Pill(look: .dark, wide: true))
                Button {
                    dismiss(); ui.focus = p.id; ui.detent = .low; ui.show(p.coord)
                } label: { Label("На карте", systemImage: "map.fill") }.buttonStyle(Pill(wide: true))
            }
            if p.phone != nil || p.url != nil {
                HStack(spacing: 8) {
                    if let s = p.phone, let u = URL(string: "tel:" + s.filter { "+0123456789".contains($0) }) {
                        Button { openURL(u) } label: { Label("Позвонить", systemImage: "phone.fill") }.buttonStyle(Pill(wide: true))
                    }
                    if let s = p.url, let u = URL(string: s) {
                        Button { openURL(u) } label: { Label("Сайт", systemImage: "globe") }.buttonStyle(Pill(wide: true))
                    }
                }
            }
            Button { store.keep([place ?? p]) } label: { Label(store.world.shelf.has(p) ? "В коллекции" : "В коллекцию", systemImage: store.world.shelf.has(p) ? "bookmark.fill" : "bookmark").contentTransition(.symbolEffect(.replace)) }.buttonStyle(Pill(wide: true)).disabled(store.world.shelf.has(p))
            if stop != nil { timing(trip) } else {
                Text("Добавить в план").font(.headline)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(trip.days.indices, id: \.self) { i in
                            Chip(title: RuDate.short(trip.date(ofDay: i), trip.timeZone), dot: DS.day(i), on: false) { store.plan(place ?? p, day: i); ui.day = i; dismiss() }
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .scrollIndicators(.hidden).padding(.horizontal, -18)
            }
            if let scene { LookAroundPreview(initialScene: scene, allowsNavigation: true, badgePosition: .topTrailing).frame(height: 190).clipShape(.rect(cornerRadius: 26)) }
            hours
            HStack {
                Image(systemName: "folder.fill").foregroundStyle(DS.mut)
                TextField("Список, например «Кофейни»", text: Binding(get: { place?.list ?? "" }, set: { place?.list = $0.isEmpty ? nil : $0 }))
                let lists = Set(trip.places.compactMap(\.list)).sorted()
                if !lists.isEmpty { Menu { ForEach(lists, id: \.self) { l in Button(l) { place?.list = l } } } label: { Image(systemName: "chevron.up.chevron.down").frame(width: 44, height: 44) }.accessibilityLabel("Выбрать список") }
            }
            .padding(.leading, 16).frame(minHeight: 52).background(DS.fill, in: .rect(cornerRadius: 20))
            TextField("Заметка", text: bind(\.note), axis: .vertical).lineLimit(3...8).padding(16).background(DS.fill, in: .rect(cornerRadius: 20))
            if let day, let stopID {
                Button { store.removeStop(stopID, day: day); dismiss() } label: { Label("Убрать из плана", systemImage: "minus.circle") }.buttonStyle(Pill(wide: true))
            }
            Button(role: .destructive) { store.removePlace(placeID); dismiss() } label: {
                Text("Удалить место").font(.callout.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(.horizontal, 18).padding(.top, 30).padding(.bottom, 30)
    }

    private func timing(_ trip: Trip) -> some View {
        VStack(spacing: 0) {
            row("День") {
                Picker("День", selection: $toDay) {
                    ForEach(trip.days.indices, id: \.self) { i in Text("\(RuDate.short(trip.date(ofDay: i), trip.timeZone))").tag(i) }
                }
                .labelsHidden()
            }
            Divider()
            row("Начало") { MinutePicker(minute: Binding(get: { stop?.start ?? 540 }, set: { stop?.start = $0 })) }
            Divider()
            row("Сколько там") {
                Stepper(value: Binding(get: { stop?.duration ?? 60 }, set: { stop?.duration = $0 }), in: 15...720, step: 15) {
                    Text(Fmt.span(stop?.duration ?? 60)).font(.callout.weight(.semibold)).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            Divider()
            Toggle("Закрепить время", isOn: Binding(get: { stop?.locked ?? false }, set: { stop?.locked = $0 })).tint(Color(hex: 0x16A35F)).frame(minHeight: 52)
        }
        .padding(.horizontal, 16).card()
    }

    private var hours: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle("Часы работы", isOn: Binding(get: { place?.opens != nil }, set: { on in
                withAnimation(DS.quick) { place?.opens = on ? 600 : nil; place?.closes = on ? 1080 : nil }
            })).tint(Color(hex: 0x16A35F)).frame(minHeight: 52)
            if place?.opens != nil {
                Divider()
                row("Открыто") {
                    HStack(spacing: 6) {
                        MinutePicker(minute: Binding(get: { place?.opens ?? 600 }, set: { place?.opens = $0 }))
                        Text("до").fixedSize()
                        MinutePicker(minute: Binding(get: { place?.closes ?? 1080 }, set: { v in place?.closes = v <= (place?.opens ?? 0) ? v + 1440 : v }))
                    }
                }
            } else {
                Text("Впиши их, и план предупредит, если место будет закрыто.").font(.footnote).foregroundStyle(DS.mut).padding(.bottom, 14)
            }
        }
        .padding(.horizontal, 16).card()
    }

    private func row(_ t: String, @ViewBuilder _ v: () -> some View) -> some View {
        HStack { Text(t); Spacer(); v() }.frame(minHeight: 52)
    }
    private func bind(_ k: WritableKeyPath<Place, String>) -> Binding<String> {
        Binding(get: { place?[keyPath: k] ?? "" }, set: { place?[keyPath: k] = $0 })
    }
}

struct MinutePicker: View {
    @Binding var minute: Int
    private static let utc = TimeZone(secondsFromGMT: 0)!
    var body: some View {
        DatePicker("Время", selection: Binding(
            get: { DayText.date("2026-01-01", tz: Self.utc, minute: minute % 1440) },
            set: { minute = DayText.minute($0, tz: Self.utc) }), displayedComponents: .hourAndMinute)
            .labelsHidden().environment(\.timeZone, Self.utc)
    }
}
