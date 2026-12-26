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
    @State private var about: About.Text?
    @State private var more = false
    @State private var copied = 0

    var body: some View {
        ScrollView {
            if let place, let trip = store.trip { content(place, trip) }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if changed {
                Button(L("Сохранить")) { save() }.buttonStyle(Pill(look: .dark, wide: true)).padding(.horizontal, 16).padding(.vertical, 8)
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
            if let p = store.trip?.place(placeID), let t = await About.of(p) { withAnimation(DS.move) { about = t } }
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
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                PlacePicture(place: p, size: 1200).frame(height: 250)
                    .overlay(alignment: .bottom) { LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom).frame(height: 90) }
                    .overlay(alignment: .bottomLeading) {
                        Menu {
                            ForEach(PlaceKind.allCases) { k in Button { place?.kind = k } label: { Label(k.title, systemImage: k.icon) } }
                        } label: { Label(p.kind.title, systemImage: p.kind.icon).font(.footnote.weight(.semibold)).labelStyle(.titleAndIcon).foregroundStyle(.white).padding(.horizontal, 12).frame(height: 32).background(Color(hex: p.kind.hex), in: .capsule) }.padding(14)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        PhotosPicker(selection: $own, matching: .images) { RoundFace(icon: "camera.fill") }.buttonStyle(Press()).glass(.circle).padding(12).accessibilityLabel(p.photo == nil ? L("Своё фото") : L("Другое фото"))
                    }
                    .clipShape(.rect(cornerRadius: 26, style: .continuous))
                if p.photo != nil { Button(L("Вернуть найденное фото")) { place?.photo = nil }.font(.caption.weight(.semibold)).frame(minHeight: 36) } else if let r = PhotoStore.shared.rec(p), r.file != nil, let u = URL(string: r.page) {
                    Link(L("Фото: \(r.credit)\(r.license.isEmpty ? "" : ", \(r.license), Wikimedia Commons")"), destination: u).font(.caption2).foregroundStyle(DS.mut).lineLimit(1).padding(.horizontal, 4)
                }
            }
            .onChange(of: own) {
                guard let own else { return }
                Task { @MainActor in
                    if let d = try? await own.loadTransferable(type: Data.self), let n = await Task.detached(operation: { Media.save(d) }).value { withAnimation { place?.photo = n } }
                    self.own = nil
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                TextField(L("Название"), text: bind(\.name), axis: .vertical).font(.title2.bold()).tracking(-0.5)
                if !p.address.isEmpty {
                    Button { UIPasteboard.general.string = p.address; copied += 1 } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 5) { Image(systemName: "mappin.and.ellipse"); Text(p.address).multilineTextAlignment(.leading); Image(systemName: copied > 0 ? "checkmark" : "doc.on.doc").font(.caption2).contentTransition(.symbolEffect(.replace)) }.font(.footnote).foregroundStyle(DS.mut).frame(minHeight: 26).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityHint(L("Скопировать адрес")).sensoryFeedback(.success, trigger: copied)
                }
            }
            let kept = store.world.shelf.has(p)
            HStack(spacing: 8) {
                quick(L("Маршрут"), "location.north.fill", main: true) { Directions.open(p, walk: false) }
                Menu { ForEach(MapsApp.allCases) { a in Button(a.title) { Directions.out(p, false, a) } } } label: { quickLook(L("Другие карты"), "arrow.up.forward.app", main: false) }.accessibilityLabel(L("Открыть в другом приложении"))
                quick(L("На карте"), "map.fill") { dismiss(); ui.focus = p.id; ui.detent = .low; ui.show(p.coord) }
                quick(kept ? L("В коллекции") : L("В коллекцию"), kept ? "bookmark.fill" : "bookmark") { store.keep([place ?? p]) }.disabled(kept)
            }
            if let about {
                VStack(alignment: .leading, spacing: 8) {
                    Text(about.text).font(.subheadline).lineSpacing(2).lineLimit(more ? nil : 4)
                    HStack {
                        Button(more ? L("Свернуть") : L("Читать дальше")) { withAnimation(DS.move) { more.toggle() } }.fontWeight(.semibold).foregroundStyle(DS.ink)
                        Spacer()
                        if let u = URL(string: about.page) { Link(destination: u) { Label(L("Википедия, CC BY-SA"), systemImage: "arrow.up.right").foregroundStyle(DS.mut) } }
                    }
                    .font(.caption)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).card().transition(.opacity)
            }
            if stop != nil { timing(trip) } else {
                Head(L("Добавить в план"))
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
            if let scene { LookAroundPreview(initialScene: scene, allowsNavigation: true, badgePosition: .topTrailing).frame(height: 170).clipShape(.rect(cornerRadius: 24, style: .continuous)) }
            ClipStrip(place: p)
            hours
            contacts(p)
            Head(L("Мои заметки"))
            HStack {
                Image(systemName: "folder.fill").foregroundStyle(DS.mut)
                TextField(L("Список, например «Кофейни»"), text: Binding(get: { place?.list ?? "" }, set: { place?.list = $0.isEmpty ? nil : $0 }))
                let lists = Set(trip.places.compactMap(\.list)).sorted()
                if !lists.isEmpty { Menu { ForEach(lists, id: \.self) { l in Button(l) { place?.list = l } } } label: { Image(systemName: "chevron.up.chevron.down").frame(width: 44, height: 44) }.accessibilityLabel(L("Выбрать список")) }
            }
            .padding(.leading, 16).frame(minHeight: 46).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous))
            TextField(L("Заметка"), text: bind(\.note), axis: .vertical).lineLimit(3...8).field()
            if let day, let stopID {
                Button { store.removeStop(stopID, day: day); dismiss() } label: { Label(L("Убрать из плана"), systemImage: "minus.circle") }.buttonStyle(Pill(wide: true))
            }
            Button(role: .destructive) { store.removePlace(placeID); dismiss() } label: {
                Text(L("Удалить место")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
    }

    /// Телефон и сайт строками, если Apple Карты их знают.
    @ViewBuilder private func contacts(_ p: Place) -> some View {
        let tel = p.phone.flatMap { s in URL(string: "tel:" + s.filter { "+0123456789".contains($0) }).map { (s, $0) } }, web = p.url.flatMap { s in URL(string: s).map { ($0.host()?.replacingOccurrences(of: "www.", with: "") ?? s, $0) } }
        if tel != nil || web != nil {
            VStack(spacing: 0) {
                if let tel { Button { openURL(tel.1) } label: { Row(icon: "phone.fill", title: tel.0, sub: L("Позвонить"), hex: 0x16834F) { Image(systemName: "arrow.up.right").font(.caption.bold()).foregroundStyle(DS.mut) }.padding(.vertical, 3) }.buttonStyle(Press()) }
                if tel != nil, web != nil { Divider().padding(.leading, 45) }
                if let web { Button { openURL(web.1) } label: { Row(icon: "globe", title: web.0, sub: L("Сайт"), hex: 0x1669C0) { Image(systemName: "arrow.up.right").font(.caption.bold()).foregroundStyle(DS.mut) }.padding(.vertical, 3) }.buttonStyle(Press()) }
            }
            .padding(.horizontal, 13).padding(.vertical, 2).card()
        }
    }

    private func quick(_ t: String, _ icon: String, main: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { quickLook(t, icon, main: main) }.buttonStyle(Press())
    }
    private func quickLook(_ t: String, _ icon: String, main: Bool) -> some View {
        VStack(spacing: 5) { Image(systemName: icon).font(.body.weight(.semibold)).contentTransition(.symbolEffect(.replace)); Text(t).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7) }
            .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 58).foregroundStyle(main ? DS.onSolid : DS.ink)
            .background { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(main ? DS.solid : DS.card) }.contentShape(.rect)
    }

    /// Когда и сколько. Число часов крупно: его меняют чаще всего.
    private func timing(_ trip: Trip) -> some View {
        let long = Binding(get: { stop?.duration ?? 60 }, set: { v in withAnimation(DS.quick) { stop?.duration = v } })
        return VStack(spacing: 14) {
            VStack(spacing: 8) {
                Text(L("Сколько пробудешь")).font(.footnote).foregroundStyle(DS.mut)
                HStack {
                    Round(icon: "minus", label: L("Меньше"), size: 42) { long.wrappedValue = max(15, long.wrappedValue - 15) }
                    Text(Fmt.span(long.wrappedValue)).font(.system(size: 32, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText(value: Double(long.wrappedValue))).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
                    Round(icon: "plus", label: L("Больше"), size: 42) { long.wrappedValue = min(720, long.wrappedValue + 15) }
                }
                HStack(spacing: 6) { ForEach([30, 60, 120, 240], id: \.self) { m in Chip(title: m == 240 ? L("Полдня") : Fmt.span(m), on: long.wrappedValue == m) { long.wrappedValue = m } } }
            }
            .sensoryFeedback(.selection, trigger: stop?.duration)
            Divider()
            HStack(spacing: 10) {
                if let s = stop {
                    VStack(alignment: .leading, spacing: 4) { Text(L("Начало")).font(.caption).foregroundStyle(DS.mut); MinutePicker(minute: Binding(get: { s.start }, set: { stop?.start = $0 })) }
                    Image(systemName: "arrow.right").foregroundStyle(DS.mut).padding(.top, 16)
                    VStack(alignment: .leading, spacing: 4) { Text(L("Уйдём в")).font(.caption).foregroundStyle(DS.mut); Text(Fmt.time(s.end)).font(.body.weight(.semibold)).monospacedDigit().contentTransition(.numericText()).frame(minHeight: 34) }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(L("День")).font(.caption).foregroundStyle(DS.mut)
                        Picker(L("День"), selection: $toDay) { ForEach(trip.days.indices, id: \.self) { i in Text("\(RuDate.short(trip.date(ofDay: i), trip.timeZone))").tag(i) } }.labelsHidden()
                    }
                }
            }
            Divider()
            Toggle(isOn: Binding(get: { stop?.locked ?? false }, set: { stop?.locked = $0 })) {
                VStack(alignment: .leading, spacing: 1) { Text(L("Закрепить время")).font(.subheadline.weight(.semibold)); Text(stop?.locked == true ? L("План подстроится вокруг этого места") : L("Время сдвинется, если поменяется день")).font(.caption).foregroundStyle(DS.mut).contentTransition(.opacity) }
            }
        }
        .padding(16).card(26, glow: DS.dayHex(toDay))
    }

    private var hours: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: Binding(get: { place?.opens != nil }, set: { on in
                withAnimation(DS.quick) { place?.opens = on ? 600 : nil; place?.closes = on ? 1080 : nil }
            })) { Row(icon: "clock.fill", title: L("Часы работы"), sub: place?.opens == nil ? L("Впиши, и план предупредит, если закрыто") : nil, hex: 0xC76A00) }.padding(.vertical, 4)
            if place?.opens != nil {
                Divider()
                row(L("Открыто")) {
                    HStack(spacing: 6) {
                        MinutePicker(minute: Binding(get: { place?.opens ?? 600 }, set: { place?.opens = $0 }))
                        Text(L("до")).fixedSize()
                        MinutePicker(minute: Binding(get: { place?.closes ?? 1080 }, set: { v in place?.closes = v <= (place?.opens ?? 0) ? v + 1440 : v }))
                    }
                }
            }
        }
        .padding(.horizontal, 13).card()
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
            Head(L("Ролики об этом месте"))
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
