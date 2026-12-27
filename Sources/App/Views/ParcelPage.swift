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
    @State private var code: UIImage?
    @State private var link: String?
    @State private var file: URL?
    @State private var ready = false
    var body: some View {
        let p = parcel
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(p.title).title(Fmt.plural(p.count, L("место"), L("места"), L("мест")) + (p.route ? ", " + Fmt.plural(p.days.count - (p.extra ? 1 : 0), L("день"), L("дня"), L("дней")) : "")).lineLimit(2)
                VStack(spacing: 14) {
                    if let code {
                        Image(uiImage: code).interpolation(.none).resizable().scaledToFit().padding(16).frame(maxWidth: 270).background(.white, in: .rect(cornerRadius: 24, style: .continuous)).accessibilityLabel(L("Код со списком мест")).transition(.scale(scale: 0.9).combined(with: .opacity))
                        VStack(spacing: 2) { Text(L("Друг рядом? Пусть наведёт камеру")).font(.headline); Text(L("Места откроются у него в Daleko")).font(.footnote).foregroundStyle(DS.mut) }.multilineTextAlignment(.center)
                    } else if ready { Voyage(icons: [("mappin", 0xE8501F), ("doc.fill", 0x1669C0), ("person.2.fill", 0x16834F)]); Text(L("Мест много, в один код они не помещаются. Отправь файлом.")).font(.subheadline).foregroundStyle(DS.mut).multilineTextAlignment(.center) } else { ProgressView().frame(height: 240) }
                }
                .padding(18).frame(maxWidth: .infinity).card(28)
                if let file { ShareLink(item: file) { Label(L("Отправить файлом"), systemImage: "square.and.arrow.up") }.buttonStyle(Pill(look: .dark, wide: true)) }
                if let link, link.count < 8000 { ShareLink(item: link) { Label(L("Отправить ссылкой"), systemImage: "link") }.buttonStyle(Pill(wide: true)) }
                Text(L("Внутри только названия, вид и точки на карте. Заметок, фото, трат и документов нет. Другу нужен Daleko. Не все мессенджеры открывают такую ссылку нажатием, файл надёжнее.")).font(.footnote).foregroundStyle(DS.mut)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 30)
        }
        .task {
            let l = p.link
            withAnimation(DS.move) { link = l; file = p.file; code = l.flatMap { $0.count <= Parcel.scannable ? ComparePage.qr($0) : nil }; ready = true }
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
                } else if bad {
                    Text(L("Код не читается")).title()
                    Note(text: L("Попроси друга показать его ещё раз или прислать файл. Возможно, у него более новая версия Daleko."), icon: "qrcode", bad: true)
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 24)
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
        .onAppear { guard info == nil else { return }; if let p = Parcel(link: code) ?? Parcel(text: code) { info = p; days = p.places } else { bad = true } }
        .sensoryFeedback(.selection, trigger: off)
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
    static var works: Bool { DataScannerViewController.isSupported }
    var body: some View {
        CodeScanner { s in
            if s.hasPrefix("daleko://list") { dismiss(); ui.page = .parcel(s) } else if MapCard(s) != nil { dismiss(); ui.page = .compare(s) } else { bad += 1 }
        }
        .ignoresSafeArea()
        .overlay(alignment: .topTrailing) { Button { dismiss() } label: { Image(systemName: "xmark").font(.subheadline.bold()).foregroundStyle(.white).frame(width: 44, height: 44).background(.black.opacity(0.5), in: .circle) }.padding(16).accessibilityLabel(L("Закрыть")) }
        .overlay(alignment: .bottom) { Text(bad > 0 ? L("Это не код Daleko") : L("Наведи на код в телефоне друга")).font(.subheadline.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 18).frame(height: 44).background(.black.opacity(0.55), in: .capsule).padding(.bottom, 40).contentTransition(.opacity) }
        .sensoryFeedback(.error, trigger: bad)
    }
}
