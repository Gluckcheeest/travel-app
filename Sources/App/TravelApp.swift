import SwiftUI

@main
struct TravelApp: App {
    @State private var store: Store
    @State private var ui = UIState()

    init() {
        #if DEBUG
        let shot = UserDefaults.standard.string(forKey: "shot")
        _store = State(initialValue: Store(memoryOnly: shot != nil))
        #else
        _store = State(initialValue: Store())
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(ui)
                .environment(\.locale, Locale(identifier: "ru_RU"))
                .tint(DS.blue)
                .onAppear {
                    #if DEBUG
                    if let s = UserDefaults.standard.string(forKey: "shot") { Shots.prepare(s, store, ui) }
                    #endif
                }
        }
    }
}

#if DEBUG
/// Готовит экран для автоматического снимка в GitHub Actions.
enum Shots {
    static func prepare(_ s: String, _ store: Store, _ ui: UIState) {
        guard s != "first" else { return }
        let tz = TimeZone(identifier: "Europe/Madrid")!
        let minute = s == "night" ? 1175 : s == "late" || s == "now" ? 970 : 700
        store.fixedNow = DayText.date("2027-01-15", tz: tz, minute: minute)
        store.tick()
        store.add(Sample.trip(start: s == "before" ? "2027-01-27" : "2027-01-14"))
        if s == "empty" { store.add(Trip(title: "Рим", country: "Италия", center: Coord(lat: 41.9, lon: 12.49), timeZoneID: "Europe/Rome", start: "2027-02-05", days: Array(repeating: TripDay(), count: 3))) }
        ui.day = s == "empty" ? 0 : 1
        let t = store.trip!
        switch s {
        case "late":
            if case .moved(let r) = Planner.late(t.items(1), now: minute, by: 20) { store.setStops(r, day: 1, message: "План сдвинут на 20 мин") }
        case "plan", "empty": ui.tab = .plan
        case "planfull": ui.tab = .plan; ui.detent = .full
        case "conflict":
            var x = t.items(1); x[2].stop.start = 640
            store.setStops(x, day: 1, message: ""); store.toast = nil
            ui.tab = .plan; ui.detent = .full
        case "places": ui.tab = .places; ui.detent = .full
        case "place": let e = t.items(1)[1]; ui.tab = .plan; ui.page = .place(e.place.id, day: 1, stop: e.id)
        case "add": ui.tab = .plan; ui.searchText = "Кофе"; ui.page = .add
        case "find": ui.tab = .plan; ui.searchText = "Casa Vicens"; ui.page = .add
        case "trips": ui.page = .trips
        case "new": ui.searchText = "Лиссабон"; ui.page = .newTrip
        default: break
        }
    }
}
#endif
