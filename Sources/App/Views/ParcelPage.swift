import SwiftUI
import VisionKit

/// Что отправляем: список коллекции (nil: вся) или поездку.
enum Sending: Equatable { case list(UUID?), trip(UUID) }

extension Parcel {
    var link: String? { link { try? ($0 as NSData).compressed(using: .zlib) as Data } }
    init?(link: String) { self.init(link: link) { try? ($0 as NSData).decompressed(using: .zlib) as Data } }
    /// Файл для тех, кто далеко: открывается в Daleko нажатием.
    var file: URL? {
        let u = URL.temporaryDirectory.appending(path: (title.isEmpty ? "Daleko" : title).replacingOccurrences(of: "/", with: "-") + ".poezdka")
        return (try? Data(text.utf8).write(to: u)).map { u }
    }
}

/// Отдать места другу: код с экрана, ссылка или файл. Сервера нет, всё едет в самом коде.
struct SendPage: View {
    var what: Sending
    @Environment(Store.self) private var store
    /// Один код или несколько, которые сменяют друг друга.
    @State private var codes: [UIImage] = []
    @State private var link: String?
    @State private var file: URL?
    @State private var ready = false
    var body: some View {
        let p = parcel
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(p.title).title(Fmt.plural(p.count, L("место"), L("места"), L("мест")) + (p.route ? ", " + Fmt.plural(p.days.count - (p.extra ? 1 : 0), L("день"), L("дня"), L("дней")) : "")).lineLimit(2)
                VStack(spacing: 14) {
                    if !codes.isEmpty {
                        TimelineView(.periodic(from: .now, by: 0.55)) { c in
                            let i = Int(c.date.timeIntervalSinceReferenceDate / 0.55) % codes.count
                            VStack(spacing: 10) {
                                Image(uiImage: codes[i]).interpolation(.none).resizable().scaledToFit().padding(14).frame(maxWidth: codes.count > 1 ? 300 : 270).background(.white, in: .rect(cornerRadius: 24, style: .continuous))
                                if codes.count > 1 { HStack(spacing: 4) { ForEach(codes.indices, id: \.self) { k in Capsule().fill(k == i ? DS.ink : DS.mut.opacity(0.3)).frame(height: 4) } }.frame(maxWidth: 200) }
                            }
                        }
                        .accessibilityElement().accessibilityLabel(L("Код со списком мест")).transition(.scale(scale: 0.9).combined(with: .opacity))
                        VStack(spacing: 2) { Text(L("Друг рядом? Пусть наведёт камеру")).font(.headline); Text(codes.count > 1 ? L("Код меняется сам. Держи телефон ровно, за несколько секунд он соберётся целиком") : L("Места откроются у него в Daleko")).font(.footnote).foregroundStyle(DS.mut) }.multilineTextAlignment(.center)
                    } else if ready { Note(text: L("Код не собрался. Отправь места файлом."), icon: "qrcode") } else { ProgressView().frame(height: 240) }
                }
                .padding(18).frame(maxWidth: .infinity).card(28)
                if let file { ShareLink(item: file) { Label(L("Отправить файлом"), systemImage: "square.and.arrow.up") }.buttonStyle(Pill(look: .dark, wide: true)) }
                if let link, link.count < 8000 { ShareLink(item: link) { Label(L("Отправить ссылкой"), systemImage: "link") }.buttonStyle(Pill(wide: true)) }
                Text(L("Внутри только названия, вид и точки на карте. Заметок, фото, трат и документов нет. Другу нужен Daleko. Не все мессенджеры открывают такую ссылку нажатием, файл надёжнее.")).font(.footnote).foregroundStyle(DS.mut)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .task {
            let r = await Task.detached(priority: .userInitiated) { () -> (String?, URL?, [UIImage]) in
                let l = p.link, parts = l.map { $0.count <= Parcel.scannable ? [$0] : ParcelParts.split($0) } ?? []
                // Слишком много частей камера собирала бы минуту: тогда остаётся файл.
                return (l, p.file, parts.count > 40 ? [] : parts.compactMap { ComparePage.qr($0, level: parts.count > 1 ? "L" : "M") })
            }.value
            withAnimation(DS.move) { link = r.0; file = r.1; codes = r.2; ready = true }
        }
    }
    private var parcel: Parcel {
        switch what {
        case .trip(let id): return store.trips.first { $0.id == id }.map(Parcel.init(trip:)) ?? Parcel(title: "", places: [])
        case .list(let id):
            let s = store.world.shelf
            return Parcel(title: s.lists.first { $0.id == id }?.title ?? L("Мои места"), places: (id.map { s.spots(in: $0) } ?? s.spots).reversed().map(\.place))
        }
    }
}

/// Места от друга: посмотреть, выбрать и взять к себе.
struct ParcelPage: View {
    var code: String
    /// Длинный маршрут собирается из нескольких кодов прямо тут.
    @State private var parts = ParcelParts()
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var days: [[Place]] = []
    @State private var off = Set<UUID>()
    @State private var busy = false
    @State private var bad = false
    @State private var info: Parcel?
    var body: some View {
        let all = days.flatMap { $0 }, use = all.filter { !off.contains($0.id) }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let info {
                    Text(info.title.isEmpty ? L("Места от друга") : info.title).title(L("От друга, \(Cluster.line(Cluster.make(all)))")).lineLimit(2)
                    if info.route { RouteMini(days: info.extra ? Array(days.dropLast()) : days, height: 210) } else { ScanMap(places: use, live: false).frame(height: 200) }
                    ForEach(days.indices, id: \.self) { d in
                        VStack(alignment: .leading, spacing: 4) {
                            if info.route { let rest = info.extra && d == days.count - 1; Text(rest ? L("Без дня") : L("День \(d + 1)")).font(.caption.bold()).foregroundStyle(rest ? DS.ink : .white).padding(.horizontal, 11).padding(.vertical, 5).background(rest ? DS.fill : DS.day(d), in: .capsule) }
                            ForEach(days[d]) { p in
                                let on = !off.contains(p.id)
                                Button { withAnimation(DS.quick) { if on { off.insert(p.id) } else { off.remove(p.id) } } } label: { PlaceLine(place: p, sub: store.world.shelf.has(p) ? L("Уже в твоей коллекции") : p.kind.title) { Check(on: on) }.opacity(on ? 1 : 0.5) }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        .padding(13).card(24)
                    }
                } else if parts.total > 0 {
                    Text(L("Собираю места")).title(L("Код у друга меняется, держи на нём камеру"))
                    if ScanCode.works { CodeScanner(keep: true) { s in take(s) }.frame(height: 320).clipShape(.rect(cornerRadius: 28, style: .continuous)) } else { Note(text: L("Камера тут не умеет читать коды. Попроси друга прислать файл."), icon: "qrcode") }
                    PartsBar(parts: parts).padding(.top, 4)
                } else if bad {
                    Text(L("Код не читается")).title()
                    Note(text: L("Попроси друга показать его ещё раз или прислать файл. Возможно, у него более новая версия Daleko."), icon: "qrcode", bad: true)
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .safeAreaInset(edge: .bottom) {
            if let info, !use.isEmpty {
                VStack(spacing: 8) {
                    Button { if info.route { trip(info) } else { keep(info, use) } } label: { if busy { ProgressView().tint(DS.onSolid) } else { Text(info.route ? L("Сделать своей поездкой") : L("В коллекцию: \(Fmt.plural(use.count, L("место"), L("места"), L("мест")))")).contentTransition(.numericText()) } }.buttonStyle(Pill(look: .dark, wide: true))
                    Button { if info.route { keep(info, use) } else { ui.draft = Draft(title: info.title, places: use); ui.page = .build } } label: { Text(info.route ? L("Только места в коллекцию") : L("Собрать поездку")) }.buttonStyle(Pill(wide: true))
                }
                .disabled(busy).dock()
            }
        }
        .onAppear { guard info == nil else { return }; if ParcelParts.read(code) != nil { take(code) } else { open(code) } }
        .sensoryFeedback(.selection, trigger: parts.count)
        .sensoryFeedback(.selection, trigger: off)
    }
    private func open(_ s: String) { if let p = Parcel(link: s) ?? Parcel(text: s) { withAnimation(DS.move) { info = p; days = p.places } } else { bad = true } }
    private func take(_ s: String) {
        guard info == nil else { return }
        withAnimation(DS.move) { _ = parts.add(s) }
        if let l = parts.link { open(l) }
    }
    private func origin(_ p: Parcel) -> Origin { Origin(kind: .friend, title: p.title, date: store.today) }
    private func keep(_ p: Parcel, _ use: [Place]) {
        let id = store.newList(p.title.isEmpty ? L("От друга") : p.title)
        store.keep(use, list: id, origin: origin(p)); ui.tab = .places; ui.shown = .shelf; ui.page = .list(id)
    }
    private func trip(_ p: Parcel) {
        busy = true
        let d = days.map { $0.filter { !off.contains($0.id) } }
        Task { @MainActor in await store.make(title: p.title, days: p.extra ? Array(d.dropLast()) : d, left: p.extra ? d.last ?? [] : [], origin: origin(p)); busy = false; ui.landed() }
    }
}

/// Камера для кода друга: список, маршрут или карта стран.
struct ScanCode: View {
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var bad = 0
    @State private var parts = ParcelParts()
    @State private var done = false
    @State private var last = ""
    static var works: Bool { DataScannerViewController.isSupported }
    var body: some View {
        CodeScanner(keep: true) { s in
            guard !done else { return }
            if ParcelParts.read(s) != nil {
                withAnimation(DS.move) { _ = parts.add(s) }
                if let l = parts.link { done = true; dismiss(); ui.page = .parcel(l) }
                return
            }
            if parts.total == 0, s == last { return }
            last = s; done = s.hasPrefix("daleko://list") || MapCard(s) != nil
            if s.hasPrefix("daleko://list") { dismiss(); ui.page = .parcel(s) } else if MapCard(s) != nil { dismiss(); ui.page = .compare(s) } else { bad += 1 }
        }
        .ignoresSafeArea()
        .overlay(alignment: .topTrailing) { Button { dismiss() } label: { Image(systemName: "xmark").font(.subheadline.bold()).foregroundStyle(.white).frame(width: 44, height: 44).background(.black.opacity(0.5), in: .circle) }.padding(16).accessibilityLabel(L("Закрыть")) }
        .overlay(alignment: .bottom) { if parts.total > 0 { PartsBar(parts: parts).padding(16).glass(.rect(cornerRadius: 24)).padding(.horizontal, 24).padding(.bottom, 40) } else { Text(bad > 0 ? L("Это не код Daleko") : L("Наведи на код в телефоне друга")).font(.subheadline.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 18).frame(height: 44).background(.black.opacity(0.55), in: .capsule).padding(.bottom, 40).contentTransition(.opacity) } }
        .sensoryFeedback(.error, trigger: bad)
    }
}

/// Сколько кодов длинного маршрута уже поймано.
struct PartsBar: View {
    var parts: ParcelParts
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack { Text(L("Собрано")).font(.subheadline.weight(.semibold)); Spacer(); Text(L("\(parts.count) из \(parts.total)")).font(.subheadline.weight(.semibold)).monospacedDigit().contentTransition(.numericText()) }
            HStack(spacing: 4) { ForEach(0..<parts.total, id: \.self) { i in Capsule().fill(i < parts.count ? DS.ink : DS.mut.opacity(0.3)).frame(height: 6) } }
        }
        .foregroundStyle(DS.ink).accessibilityElement(children: .combine)
    }
}
