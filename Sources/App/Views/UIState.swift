import MapKit
import Observation
import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case now, plan, places, feed, world
    var id: String { rawValue }
    var title: String { switch self { case .now: L("Сейчас"); case .plan: L("Поездка"); case .places: L("Места"); case .feed: L("Лента"); case .world: L("Мир") } }
    var icon: String { switch self { case .now: "safari.fill"; case .plan: "point.topleft.down.to.point.bottomright.curvepath.fill"; case .places: "mappin.and.ellipse"; case .feed: "play.rectangle.fill"; case .world: "globe.europe.africa.fill" } }
}

enum Segment: String, CaseIterable, Identifiable {
    case plan = "План", diary = "Дневник", money = "Бюджет"
    var id: String { rawValue }
}

enum Page: Identifiable, Equatable {
    case add, trips, newTrip, docs, budget, place(UUID, day: Int?, stop: UUID?), expense(UUID?, scan: Bool), entry(UUID?), tool(Tool), country(String), countries, incoming
    case hotel(UUID?), spot(UUID), list(UUID?), sorter, find, guides, guide(String), passport, stats, heritage(String?), visit(UUID?, String), regions(String), settings, home, backup, build, arrange, timeline, atlas
    case photos, photoCountry(String, String?), outing(String), memories, albums, strange, screens
    case milestones, milestone(String), goals, temper, calendar, lit, compare(String?), source(UUID), when, ready, why, send(Sending), parcel(String)
    case kits, kit(Kit), chip, stamps, agenda, welcome, widgets
    case cities, memo(UUID?, day: Int?, place: UUID?)
    case limits, borders, export, film(String?), card(String?), year(Int?)
    var id: String { "\(self)" }
}

/// Что показывает вкладка «Места».
enum Shown: String, CaseIterable, Identifiable {
    case trip, shelf, near
    var id: String { rawValue }
    var title: String { switch self { case .trip: L("В поездке"); case .shelf: L("Коллекция"); case .near: L("Рядом") } }
}

enum Tool: String, CaseIterable, Identifiable {
    case guide, sos, entry, pack, menu, planB, polls, blog, pet, importer, share, photos
    var id: String { rawValue }
    var title: String {
        switch self {
        case .guide: L("Гид")
        case .sos: "SOS"
        case .entry: L("Въезд")
        case .pack: L("Чемодан")
        case .menu: L("Фразы")
        case .planB: L("План Б")
        case .polls: L("Голосование")
        case .blog: L("Блогер")
        case .pet: L("Питомец")
        case .importer: L("Импорт")
        case .share: L("Поделиться")
        case .photos: L("Из фото")
        }
    }
    var icon: String {
        switch self {
        case .guide: "sparkles"
        case .sos: "sos"
        case .entry: "person.text.rectangle.fill"
        case .pack: "suitcase.fill"
        case .menu: "character.bubble.fill"
        case .planB: "umbrella.fill"
        case .polls: "hand.thumbsup.fill"
        case .blog: "video.fill"
        case .pet: "pawprint.fill"
        case .importer: "square.and.arrow.down.fill"
        case .share: "person.2.fill"
        case .photos: "photo.stack.fill"
        }
    }
    var color: UInt32 {
        switch self {
        case .guide: 0x6A45C8
        case .sos: 0xC4213A
        case .entry: 0x1669C0
        case .pack: 0xA35C00
        case .menu: 0xB4470B
        case .planB: 0x155FB3
        case .polls: 0x16834F
        case .blog: 0xC02860
        case .pet: 0x187A3B
        case .importer: 0x4338B8
        case .share: 0x0F6170
        case .photos: 0x9A2C8F
        }
    }
    /// То, что лежит на «Сейчас». Остальное открывается со своих экранов.
    static let handy: [Tool] = [.guide, .sos, .planB, .menu, .entry, .pack, .polls, .blog, .pet, .share]
}

enum Detent { case low, mid, full }

@Observable
final class UIState {
    var tab: Tab = .now
    var segment: Segment = .plan
    var day = 0
    /// Растёт, когда план открыт заново: панель показывает его с начала.
    var landing = 0
    /// Вся поездка на карте сразу.
    var whole = false
    var shown: Shown = .trip
    /// Найденное на экране «Рядом», чтобы показать на карте.
    var near: [Place] = []
    /// Найденное место, которого ещё нет в поездке: открыто его описание.
    var look: Place?
    /// Из чего собираем поездку на странице «Собрать план».
    var draft: Draft?
    /// Город, с которого начали на первом экране, и нужен ли его готовый маршрут.
    var city: (City, Bool)?
    /// Ролик, который надо открыть в ленте.
    var clip: UUID?
    var detent: Detent = .mid
    /// Открытый лист. Новый экран поверх открытого сменяется в том же листе, а прежний ждёт под кнопкой «Назад».
    var page: Page? {
        didSet {
            guard page != oldValue else { return }
            if let page { last = page; if let oldValue, !popping { trail.append(oldValue); PageFit.shared.keep(oldValue.id) }; PageFit.shared.comeBack(popping ? page.id : nil) } else { trail = [] }
        }
    }
    private(set) var last: Page?
    private(set) var trail: [Page] = []
    @ObservationIgnored private var popping = false
    func back() { popping = true; page = trail.popLast(); popping = false }
    /// Открыта панель «Добавить».
    var plus = false
    /// Минута, которую показывает солнце, пока его двигают. nil: настоящее время.
    var preview: Int?
    var focus: UUID?
    var camera: MapCameraPosition = .automatic
    var searchText = ""
    var night = false
    var globe = Globe.Look()
    /// Огни городов и флаги на глобусе.
    var lights = UserDefaults.standard.object(forKey: "lights") as? Bool ?? true { didSet { UserDefaults.standard.set(lights, forKey: "lights") } }
    /// Документ, найденный на скриншоте: откроется после Face ID.
    var newDoc: (Doc, [Data])?

    /// Объёмная карта смотрит под углом, остальные прямо сверху.
    private func view(_ r: MKMapRect) -> MapCameraPosition {
        guard Prefs.shared.map == .relief, !r.isNull else { return .rect(r) }
        let c = MKMapPoint(x: r.midX, y: r.midY).coordinate, m = max(r.width, r.height) / MKMapPointsPerMeterAtLatitude(c.latitude)
        return .camera(MapCamera(centerCoordinate: c, distance: min(20_000_000, max(900, m * (m < 3000 ? 2.1 : 3.3))), heading: 0, pitch: m < 400_000 ? 65 : 0))
    }

    func fit(_ places: [Place]) {
        guard !places.isEmpty else { return }
        var r = MKMapRect.null
        for p in places {
            let m = MKMapPoint(p.coord.cl)
            r = r.union(MKMapRect(x: m.x, y: m.y, width: 0.1, height: 0.1))
        }
        let least = 9000.0
        r = r.insetBy(dx: -max(r.width * 0.22, (least - r.width) / 2), dy: -max(r.height * 0.22, (least - r.height) / 2))
        withAnimation(.easeInOut(duration: 0.7)) { camera = view(r) }
    }

    /// Приблизить к кучке мест так, чтобы она распалась.
    func zoom(_ p: [Place]) {
        guard let a = p.first else { return }
        var r = MKMapRect.null
        for x in p { let m = MKMapPoint(x.coord.cl); r = r.union(MKMapRect(x: m.x, y: m.y, width: 0.1, height: 0.1)) }
        let least = 500 * MKMapPointsPerMeterAtLatitude(a.coord.lat)
        r = r.insetBy(dx: -max(r.width * 0.25, (least - r.width) / 2), dy: -max(r.height * 0.25, (least - r.height) / 2))
        withAnimation(.easeInOut(duration: 0.6)) { camera = view(r) }
    }

    func show(_ c: Coord, meters: Double = 1400) {
        withAnimation(.easeInOut(duration: 0.7)) {
            let m = MKMapPoint(c.cl), w = meters * MKMapPointsPerMeterAtLatitude(c.lat)
            camera = Prefs.shared.map == .relief ? view(MKMapRect(x: m.x - w / 2, y: m.y - w / 2, width: w, height: w)) : .region(MKCoordinateRegion(center: c.cl, latitudinalMeters: meters, longitudinalMeters: meters))
        }
    }
}

extension UIState {
    /// Точка, рядом с которой искать: город открытого дня, а в обзоре тот, где ты сейчас.
    func spot(_ s: Store) -> Coord? { s.trip.map { t in t.center(whole ? t.live(s.now) : min(day, max(0, t.days.count - 1))) } }
}
