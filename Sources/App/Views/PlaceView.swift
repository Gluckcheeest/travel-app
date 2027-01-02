import MapKit
import PhotosUI
import SwiftUI

struct PlaceView: View {
    var placeID: UUID
    var day: Int?
    var stopID: UUID?
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Leaving private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var place: Place?
    @State private var stop: Stop?
    @State private var toDay = 0
    @State private var scene: MKLookAroundScene?
    @State private var own: PhotosPickerItem?
    @State private var about: About.Text?
    @State private var more = false
    @State private var copied = 0
    @State private var street = ""
    @State private var looking = false
    @State private var deleting = false

    var body: some View {
        ScrollView {
            if let place, let trip = store.trip { content(place, trip) }
        }
        .scrollDismissesKeyboard(.interactively).defaultScrollAnchor(Look.anchor)
        .safeAreaInset(edge: .bottom) {
            if changed {
                Button(L("Сохранить")) { save() }.buttonStyle(Pill(look: .dark, wide: true)).dock().transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            guard place == nil, let t = store.trip else { return }
            place = t.place(placeID)
            if let day, let stopID, t.days.indices.contains(day) { stop = t.days[day].stops.first { $0.id == stopID } }
            toDay = day ?? ui.day
            guard let x = Drafts.take(key, as: Left.self) else { return }
            place = x.place; toDay = min(x.toDay, t.days.count - 1)
            if stop != nil, let s = x.stop { stop = s }
            back = PageFit.shared.returning == nil && changed
        }
        .keeping(key, changed ? place.map { Left(place: $0, stop: stop, toDay: toDay) } : nil)
        .task { if let p = store.trip?.place(placeID) { street = Streets.known(p); if let s = await Streets.of(p), s != street { withAnimation(DS.move) { street = s } } } }
        .task {
            if let p = store.trip?.place(placeID), let t = await About.of(p) { withAnimation(DS.move) { about = t } }
        }
        .task {
            // У парка, вида и «Отеля» без имени съёмка с ближайшей улицы показывает случайную стену.
            guard let p = store.trip?.place(placeID), p.kind != .view, p.kind != .nature, !Known.vague(p) else { return }
            scene = try? await MKLookAroundSceneRequest(coordinate: p.coord.cl).scene
        }
        .lookAroundViewer(isPresented: $looking, initialScene: scene)
        .confirmationDialog(L("Удалить место?"), isPresented: $deleting, titleVisibility: .visible) {
            Button(L("Удалить место"), role: .destructive) { store.removePlace(placeID); Drafts.finish(key); dismiss() }
        }
    }

    /// Правки, которые ещё не сохранили: переживают заметку, «Назад» и закрытое приложение.
    private struct Left: Codable { var place: Place; var stop: Stop?; var toDay: Int }
    @State private var back = false
    private var key: String { "place-\(placeID)-\(stopID?.uuidString ?? "")" }
    private func reset() {
        guard let t = store.trip else { return }
        Drafts.drop(key)
        withAnimation(DS.move) { back = false; place = t.place(placeID); if let day, let stopID, t.days.indices.contains(day) { stop = t.days[day].stops.first { $0.id == stopID } }; toDay = day ?? ui.day }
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
        // Новые вещи из подготовки сразу ложатся в список чемодана.
        let old = Set(store.trip?.place(placeID)?.prep?.bring ?? []), new = (p.prep?.bring ?? []).filter { !old.contains($0) && store.trip?.pack.extra.contains($0) == false }
        if !new.isEmpty { store.change(nil) { $0.pack.extra += new } }
        store.update(place: p, stop: stop, from: stop == nil ? nil : day, to: stop == nil ? nil : toDay)
        Drafts.finish(key); dismiss()
    }

    @ViewBuilder private func content(_ p: Place, _ trip: Trip) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Hero(height: 262) { PlacePicture(place: p, size: 1200) } over: {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField(L("Название"), text: bind(\.name), axis: .vertical).font(.title.bold()).tracking(-0.7).foregroundStyle(.white).tint(.white).shadow(color: .black.opacity(0.35), radius: 6)
                        HStack(spacing: 8) {
                            Menu {
                                ForEach(PlaceKind.allCases) { k in Button { place?.kind = k } label: { Label(k.title, systemImage: k.icon) } }
                            } label: { heroChip(p.kind.title, p.kind.icon) }.accessibilityHint(L("Сменить вид места"))
                            if scene != nil { Button { looking = true } label: { heroChip(L("Осмотреться"), "binoculars.fill") }.buttonStyle(Press()) }
                            Spacer(minLength: 0)
                            PhotosPicker(selection: $own, matching: .images) { Image(systemName: "camera.fill").font(.footnote.weight(.semibold)).foregroundStyle(.white).frame(width: 36, height: 36).background(.ultraThinMaterial, in: .circle).environment(\.colorScheme, .dark).contentShape(Rectangle().inset(by: -5)) }.buttonStyle(Press()).accessibilityLabel(p.photo == nil ? L("Своё фото") : L("Другое фото"))
                        }
                    }
                }
                if p.photo != nil { Button(L("Вернуть найденное фото")) { place?.photo = nil }.font(.caption.weight(.semibold)).frame(minHeight: 36) } else if let r = PhotoStore.shared.rec(p), r.file != nil, let u = URL(string: r.page) {
                    Link(L("Фото: \(r.credit)\(r.license.isEmpty ? "" : ", \(r.license), Wikimedia Commons")"), destination: u).font(.caption2).foregroundStyle(DS.mut).lineLimit(1)
                }
            }
            .onChange(of: own) {
                guard let own else { return }
                Task { @MainActor in
                    if let d = try? await own.loadTransferable(type: Data.self), let n = await Task.detached(operation: { Media.save(d) }).value { withAnimation { place?.photo = n } }
                    self.own = nil
                }
            }
            if back { DraftNote(reset: reset) }
            if !street.isEmpty {
                Button { UIPasteboard.general.string = street; copied += 1 } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) { Image(systemName: "mappin.and.ellipse"); Text(street).multilineTextAlignment(.leading); Image(systemName: copied > 0 ? "checkmark" : "doc.on.doc").font(.caption2).contentTransition(.symbolEffect(.replace)) }.font(.footnote).foregroundStyle(DS.mut).frame(minHeight: 28).contentShape(Rectangle().inset(by: -6))
                }
                .buttonStyle(Press()).accessibilityHint(L("Скопировать адрес")).sensoryFeedback(.success, trigger: copied)
            }
            let kept = store.world.shelf.has(p)
            HStack(spacing: 8) {
                quick(L("Маршрут"), "location.north.fill", main: true) { Directions.open(p, walk: false) }
                Menu { MapsList(place: p) } label: { quickLook(L("Другие карты"), "arrow.up.forward.app", main: false) }.menuOrder(.fixed).accessibilityLabel(L("Открыть в другом приложении"))
                quick(L("На карте"), "map.fill") { dismiss.all(); ui.focus = p.id; ui.detent = .low; ui.show(p.coord) }
                quick(kept ? L("В коллекции") : L("В коллекцию"), kept ? "bookmark.fill" : "bookmark") { store.bookmark(place ?? p) }
            }
            if let about {
                VStack(alignment: .leading, spacing: 8) {
                    Text(about.text).font(.subheadline).lineSpacing(2).lineLimit(more ? nil : 4)
                    HStack {
                        if about.text.count > 170 { Button(more ? L("Свернуть") : L("Читать дальше")) { withAnimation(DS.move) { more.toggle() } }.fontWeight(.semibold).foregroundStyle(DS.ink) }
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
                            Chip(title: RuDate.short(trip.date(ofDay: i), trip.timeZone), dot: DS.day(i), on: false) { store.plan(place ?? p, day: i); ui.day = i; Drafts.finish(key); dismiss() }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
            }
            Head(L("Подготовка"))
            PrepCard(place: p, prep: Binding(get: { place?.prep ?? Prep() }, set: { place?.prep = $0.empty ? nil : $0 }), sunset: stop == nil || trip.undated ? nil : Sun(trip.center(toDay), day: trip.date(ofDay: toDay), tz: trip.zone(toDay))?.set, by: buyBy(trip)) { hours }
            Head(L("Заметки"))
            notes(trip)
            MetIn(place: p)
            ClipStrip(place: p)
            contacts(p)
            PlaceMap(place: p)
            HStack(spacing: 8) {
                if let day, let stopID { Button { store.removeStop(stopID, day: day); Drafts.finish(key); dismiss() } label: { Label(L("Убрать из плана"), systemImage: "calendar.badge.minus") }.buttonStyle(Pill(wide: true)) }
                Button { deleting = true } label: { Label(stopID == nil ? L("Удалить место") : L("Удалить"), systemImage: "trash").foregroundStyle(DS.bad) }.buttonStyle(Pill(wide: true)).accessibilityLabel(L("Удалить место"))
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 16).page()
    }

    private func buyBy(_ t: Trip) -> String? { guard let place else { return nil }; var x = t; if let i = x.places.firstIndex(where: { $0.id == place.id }) { x.places[i] = place }; return x.buyBy(place) }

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

    private func heroChip(_ t: String, _ icon: String) -> some View {
        Label(t, systemImage: icon).labelStyle(.titleAndIcon).font(.footnote.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 13).frame(height: 36).background(.ultraThinMaterial, in: .capsule).environment(\.colorScheme, .dark).contentShape(Rectangle().inset(by: -4))
    }

    /// Короткая запись, метка и вложения одной карточкой.
    private func notes(_ trip: Trip) -> some View {
        let lists = Set(trip.places.compactMap(\.list)).union([L("Не забыть"), L("Если успеем"), L("На вечер")]).sorted(), own = trip.memos(place: placeID)
        return VStack(alignment: .leading, spacing: 12) {
            TextField(L("Код двери, что заказать, где вход"), text: bind(\.note), axis: .vertical).accessibilityIdentifier("placeNote").lineLimit(2...8).padding(.horizontal, 3).padding(.top, 3)
            ForEach(own) { m in Button { ui.page = .memo(m.id, day: nil, place: nil) } label: { Row(icon: "note.text", title: m.title.isEmpty ? String(m.text.prefix(60)) : m.title, sub: m.items.isEmpty ? nil : L("Вложений: \(m.items.count)"), hex: 0xC76A00) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) } }.buttonStyle(Press()) }
            HStack(spacing: 8) {
                Button { ui.page = .memo(nil, day: nil, place: placeID) } label: { pill(L("Фото, PDF, ссылка"), "paperclip") }.buttonStyle(Press()).accessibilityLabel(L("Добавить заметку"))
                Menu {
                    ForEach(lists, id: \.self) { l in Button { place?.list = l } label: { Label(l, systemImage: place?.list == l ? "checkmark" : "tag") } }
                    if place?.list != nil { Button(role: .destructive) { place?.list = nil } label: { Label(L("Без метки"), systemImage: "xmark") } }
                } label: { pill(place?.list ?? L("Метка"), place?.list == nil ? "tag" : "tag.fill") }
            }
        }
        .padding(13).card(24)
    }
    private func pill(_ t: String, _ i: String) -> some View {
        HStack(spacing: 7) { Image(systemName: i).font(.footnote.weight(.semibold)); Text(t).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75) }.foregroundStyle(DS.ink).padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 40).track(.capsule).contentShape(.capsule)
    }

    private func quick(_ t: String, _ icon: String, main: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { quickLook(t, icon, main: main) }.buttonStyle(Press())
    }
    private func quickLook(_ t: String, _ icon: String, main: Bool) -> some View {
        VStack(spacing: 5) { Image(systemName: icon).font(.body.weight(.semibold)).contentTransition(.symbolEffect(.replace)).frame(height: 22); Text(t).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7) }
            .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 58).foregroundStyle(main ? DS.onSolid : DS.ink)
            .background { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(main ? DS.solid : DS.card) }.contentShape(.rect)
    }

    /// Визит: во сколько, до скольки, какой день. Меняется в одном месте, без отдельных полей.
    private func timing(_ trip: Trip) -> some View {
        let long = Binding(get: { stop?.duration ?? 60 }, set: { v in withAnimation(DS.quick) { stop?.duration = v } })
        return VStack(spacing: 13) {
            if let s = stop {
                HStack(spacing: 9) {
                    MinutePicker(minute: Binding(get: { s.start }, set: { stop?.start = $0 })).fixedSize()
                    Image(systemName: "arrow.right").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut)
                    Text(Fmt.time(s.end)).font(.headline).monospacedDigit().contentTransition(.numericText()).accessibilityLabel(L("Уйдём в \(Fmt.time(s.end))"))
                    Spacer(minLength: 6)
                    Menu { Picker(L("День"), selection: $toDay) { ForEach(trip.days.indices, id: \.self) { i in Text(trip.undated ? L("День \(i + 1)") : RuDate.short(trip.date(ofDay: i), trip.timeZone)).tag(i) } } } label: {
                        HStack(spacing: 6) { Circle().fill(DS.day(toDay)).frame(width: 8, height: 8); Text(trip.undated ? L("День \(toDay + 1)") : RuDate.short(trip.date(ofDay: toDay), trip.timeZone)); Image(systemName: "chevron.down").font(.system(size: 8, weight: .heavy)).foregroundStyle(DS.mut) }.font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 12).frame(height: 36).track(.capsule).contentShape(.capsule)
                    }
                    .accessibilityLabel(L("День"))
                }
            }
            HStack {
                Round(icon: "minus", label: L("Меньше"), size: 38) { long.wrappedValue = max(15, long.wrappedValue - 15) }
                Text(Fmt.span(long.wrappedValue)).font(.face(25, .bold)).monospacedDigit().contentTransition(.numericText(value: Double(long.wrappedValue))).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
                Round(icon: "plus", label: L("Больше"), size: 38) { long.wrappedValue = min(720, long.wrappedValue + 15) }
            }
            .padding(5).track(.capsule).accessibilityElement(children: .contain).accessibilityLabel(L("Сколько пробудешь"))
            HStack(spacing: 6) {
                ForEach([30, 60, 120, 240], id: \.self) { m in
                    let on = long.wrappedValue == m
                    Button { long.wrappedValue = m } label: { Text(m == 240 ? L("Полдня") : Fmt.span(m)).font(.footnote.weight(.semibold)).foregroundStyle(on ? DS.onSolid : DS.ink).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, minHeight: 34).chipBack(on).contentShape(.capsule) }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Divider()
            Toggle(isOn: Binding(get: { stop?.locked ?? false }, set: { stop?.locked = $0 })) {
                VStack(alignment: .leading, spacing: 1) { Text(L("Закрепить время")).font(.subheadline.weight(.semibold)); Text(stop?.locked == true ? L("План подстроится вокруг этого места") : L("Время сдвинется, если поменяется день")).font(.caption).foregroundStyle(DS.mut).contentTransition(.opacity) }
            }
        }
        .padding(13).card(26).sensoryFeedback(.selection, trigger: stop?.duration)
    }

    private var hours: some View {
        HoursRow(opens: Binding(get: { place?.opens }, set: { place?.opens = $0 }), closes: Binding(get: { place?.closes }, set: { place?.closes = $0 }), visit: stop.map { $0.start...max($0.start, $0.end) }) { stop?.start = $0 }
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
                                if let u = c.thumb.flatMap(URL.init) { Color.clear.overlay { AsyncImage(url: u) { $0.resizable().scaledToFill().allowsHitTesting(false) } placeholder: { Color.clear } }.clipped() }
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
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
    }
}
