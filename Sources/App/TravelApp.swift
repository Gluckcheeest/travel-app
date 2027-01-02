import SwiftUI

@main
struct TravelApp: App {
    @State private var store: Store
    @State private var ui = UIState()
    @State private var vault = Vault()
    @State private var weather: WeatherStore

    init() {
        #if DEBUG
        let shot = UserDefaults.standard.string(forKey: "shot")
        let s = Store(memoryOnly: shot != nil)
        _weather = State(initialValue: WeatherStore(demo: shot != nil))
        #else
        let s = Store()
        _weather = State(initialValue: WeatherStore())
        #endif
        _store = State(initialValue: s)
        // Здесь, а не на экране: система может разбудить приложение на границе без единого окна.
        Whereabouts.shared.moved = { s.tick(); s.crossed($0) }
        Whereabouts.shared.watch()
        _ = Keys.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .id(Prefs.shared.lang)
                .environment(store)
                .environment(ui)
                .environment(vault)
                .environment(weather)
                .environment(\.locale, Lang.locale)
                .tint(DS.ink)
                .scrollDismissesKeyboard(.interactively)
                .background { TapAway().accessibilityHidden(true) }
                .onAppear {
                    #if DEBUG
                    if let s = UserDefaults.standard.string(forKey: "shot") { Shots.prepare(s, store, ui, vault, weather) }
                    #endif
                }
        }
    }
}

#if DEBUG
/// Готовит экран для автоматического снимка в GitHub Actions.
@MainActor
enum Shots {
    static func prepare(_ s: String, _ store: Store, _ ui: UIState, _ vault: Vault, _ weather: WeatherStore) {
        guard s != "first" else { return }
        UserDefaults.standard.removeObject(forKey: "drafts")
        let tz = TimeZone(identifier: "Europe/Madrid")!
        let minute = s == "night" ? 1175 : s == "late" || s == "now" ? 970 : 700
        store.fixedNow = DayText.date("2027-01-15", tz: tz, minute: minute)
        store.tick()
        store.add(Sample.trip(start: s == "before" ? "2027-01-27" : "2027-01-14"))
        if s == "empty" { store.add(Trip(title: L("Рим"), country: L("Италия"), center: Coord(lat: 41.9, lon: 12.49), timeZoneID: "Europe/Rome", start: "2027-02-05", days: Array(repeating: TripDay(), count: 3))) }
        ui.day = s == "empty" ? 0 : 1
        let t = store.trip!
        if ["photos", "photocountry", "outing", "memories", "milestones", "milestone", "ladder", "goals", "temper", "calendar", "lit", "screens", "welcome", "photosearch"].contains(s) || s.hasPrefix("year") { Library.shared.openDemo(today: "2027-01-15"); seed(store) }
        if s != "before", s != "empty" { weather.openDemo(t) }
        switch s {
        case "late":
            if case .moved(let r) = Planner.late(t.items(1), now: minute, by: 20) { store.setStops(r, day: 1, message: L("План сдвинут на 20 мин")) }
        case "plan", "empty": ui.tab = .plan
        case "nowfull": ui.detent = .full
        case "planfull": ui.tab = .plan; ui.detent = .full
        case "conflict":
            var x = t.items(1); x[2].stop.start = 640
            store.setStops(x, day: 1, message: ""); store.toast = nil
            ui.tab = .plan; ui.detent = .full
        case "tall":
            // Очень высокое фото у каждого места: видно, не забирает ли обрезанная часть чужие нажатия.
            let tall = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 1800), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { c in UIColor.systemTeal.setFill(); c.fill(CGRect(x: 0, y: 0, width: 300, height: 1800)) }
            if let d = tall.jpegData(compressionQuality: 0.8), let f = Media.save(d) { store.change(nil) { x in for i in x.places.indices { x.places[i].photo = f } } }
            ui.tab = .places
        case "places": ui.tab = .places; ui.detent = .full
        case "place": let e = t.items(1)[1]; ui.tab = .plan; ui.page = .place(e.place.id, day: 1, stop: e.id)
        case "hours", "hoursrow": let e = t.items(1)[2]; store.change(nil) { x in if let i = x.places.firstIndex(where: { $0.id == e.place.id }) { x.places[i].opens = e.stop.start + 60; x.places[i].closes = 1200; x.places[i].prep = Prep(bring: [L("Наушники")]) } }; ui.tab = .plan; ui.page = .place(e.place.id, day: 1, stop: e.id)
        case "add": ui.tab = .plan; ui.searchText = "Кофе"; ui.page = .add
        case "viewpoints": ui.tab = .plan; ui.searchText = "Смотровая площадка"; ui.page = .add
        case "vet": ui.tab = .plan; ui.searchText = "ветеринар"; ui.page = .add
        case "find": ui.tab = .plan; ui.searchText = "Casa Vicens"; ui.page = .add
        case "money": ui.tab = .plan; ui.segment = .money; ui.detent = .full
        case "diary": ui.tab = .plan; ui.segment = .diary; ui.detent = .full
        case "expense": ui.tab = .plan; ui.segment = .money; ui.page = .expense(t.expenses[3].id, scan: false)
        case "budget": ui.tab = .plan; ui.segment = .money; ui.page = .budget
        case "entry": ui.tab = .plan; ui.segment = .diary; ui.page = .entry(t.entries[0].id)
        case "locked": ui.page = .docs
        case "doc": vault.openDemo(t); ui.newDoc = (Doc(kind: .flight, tripID: t.id), []); ui.page = .docs
        case "docfull": vault.openDemo(t); ui.newDoc = (Doc(kind: .passport, title: L("Пример"), number: "ПРИМЕР 0000", date: "2031-03-30"), []); ui.page = .docs
        case "home": ui.page = .home; store.changeWorld(nil) { $0.home = Home(name: L("Бухарест"), code: "RO", coord: Coord(lat: 44.4268, lon: 26.1025)) }; Whereabouts.shared.demo = Coord(lat: 41.3870, lon: 2.1701); Whereabouts.shared.ask()
        case "docs": vault.openDemo(t); ui.page = .docs
        case "feed": ui.tab = .feed
        case "feedtiktok": ui.tab = .feed
            Task { @MainActor in _ = await store.addClips([URL(string: "https://www.tiktok.com/@scout2015/video/6718335390845095173")!], trip: t) }
        case "feedgrid", "feedreel":
            store.change(nil) { _ in }; let some = t.places.filter { $0.kind != .stay && $0.kind != .move }
            for (i, r) in ["6718335390845095173", "aqz-KE-bpKQ", "M7lc1UVf-VE", "ysz5S6PUM-U"].enumerated() { store.addClip(Clip(source: i == 0 ? .tiktok : .youtube, ref: r, title: [L("Барселона за три дня"), L("Где завтракают местные"), L("Виды сверху"), L("Бесплатно")][i], author: "Daleko", thumb: i == 0 ? nil : "https://i.ytimg.com/vi/\(r)/hqdefault.jpg", tall: i == 0, places: Array(some.dropFirst(i).prefix(4 - i)), code: "ES")) }
            store.toast = nil; UserDefaults.standard.set(s == "feedgrid", forKey: "feedGrid"); ui.tab = .feed; if s == "feedreel" { ui.clip = store.clips.first { $0.source == .tiktok }?.id }
        case "feedyoutube": ui.tab = .feed
            Task { @MainActor in _ = await store.addClips([URL(string: "https://www.youtube.com/watch?v=M7lc1UVf-VE")!], trip: t) }
        case "world": ui.tab = .world
            store.changeWorld(nil) { w in for c in ["ES", "HU", "CY", "MD", "RO", "UA", "AT", "SK"] { w.marks[c] = .been }; w.marks["IT"] = .plan; w.marks["JP"] = .dream }
        case "country": ui.tab = .world; ui.page = .country("ES")
        case "entry90": store.changeWorld(nil) { w in w.stays = [Stay(from: "2026-10-01", to: "2026-11-20")]; w.passportIssued = "2018-05-01"; w.passportExpires = "2027-03-30" }; ui.page = .tool(.entry)
        case "blog": store.change(nil) { $0.shots = ShotIdeas.make($0); $0.shots[0].done = true }; ui.page = .tool(.blog)
        case "route", "routenav":
            Whereabouts.shared.demo = Coord(lat: 41.3962, lon: 2.1722); Whereabouts.shared.ask()
            Task { @MainActor in try? await Task.sleep(for: .seconds(1)); Directions.demo = s == "routenav"; Directions.open(t.items(1)[1].place, walk: true) }
        case "packhalf", "packdone":
            let all = t.pack.things(PackContext(days: 5, low: 5, high: 16, rain: "Пт")).filter(\.packs)
            store.change(nil) { $0.pack.done = Set((s == "packdone" ? all : Array(all.prefix(13))).map(\.id)) }; ui.page = .tool(.pack)
        case "imports": ui.page = .tool(.importer)
        case _ where Tool(rawValue: s) != nil: ui.page = .tool(Tool(rawValue: s)!)
        case "low": ui.tab = .plan; ui.detent = .low
        case "panel":
            // Панель ездит сама: на записи видно, что делает карта под ней.
            ui.tab = .plan; ui.detent = .full
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(6))
                for d in [Detent.low, .full, .low, .mid, .low, .mid, .full] { withAnimation(DS.move) { ui.detent = d }; try? await Task.sleep(for: .seconds(1.6)) }
            }
        case "whole": ui.tab = .plan; ui.whole = true; hotel(store, t)
        case "wholefull": ui.tab = .plan; ui.whole = true; ui.detent = .full; hotel(store, t)
        case "hotel": hotel(store, t); ui.tab = .plan; ui.page = .hotel(store.trip!.hotels[0].id)
        case "shelf": shelf(store, t); ui.tab = .places; ui.shown = .shelf; ui.detent = .full
        case "list": shelf(store, t); ui.tab = .places; ui.shown = .shelf; ui.page = .list(store.world.shelf.lists[0].id)
        case "sorter": shelf(store, t); ui.tab = .places; ui.shown = .shelf; ui.page = .sorter
        case "near": Whereabouts.shared.demo = Coord(lat: 41.3870, lon: 2.1701); ui.tab = .places; ui.shown = .near; ui.detent = .full
        case "guides": ui.page = .guides
        case "guidecity": ui.page = .guide("Rome")
        case "passport", "passportglow", "stats", "heritage", "regions", "visit":
            ui.tab = .world
            store.changeWorld(nil) { w in
                for c in ["ES", "HU", "CY", "MD", "RO", "UA", "AT", "SK"] { w.marks[c] = .been }
                w.name = "Stanislav D"; w.home = Home(name: L("Бухарест"), code: "RO", coord: Coord(lat: 44.4268, lon: 26.1025))
                w.visits = [Visit(code: "HU", title: L("Выходные в Будапеште"), from: "2025-10-10", to: "2025-10-13", note: L("Купальни и мост ночью")), Visit(code: "CY", from: "2024-06-01", to: "2024-06-14")]
                w.regions = Set(Regions.of("RO").prefix(9).map(\.i)); w.seen = Set(Heritage.all(.unesco).filter { $0.c == "ES" }.prefix(5).map(\.q))
            }
            ui.page = switch s { case "stats": .stats; case "heritage": .heritage("ES"); case "regions": .regions("RO"); case "visit": .visit(store.world.visits[0].id, "HU"); default: .passport }
        case "settings", "setmaps": ui.page = .settings
        case "reliefnear": Prefs.shared.map = .relief; ui.tab = .plan; ui.detent = .low; Task { @MainActor in try? await Task.sleep(for: .seconds(2)); ui.show(Coord(lat: 41.4036, lon: 2.1744), meters: 900) }
        case "relief": Prefs.shared.map = .relief; ui.tab = .plan; ui.fit(t.items(1).map(\.place))
        case "backup": ui.page = .backup
        case "timeline", "atlas":
            ui.tab = .world
            store.changeWorld(nil) { w in
                for c in ["ES", "HU", "CY", "MD", "RO", "UA", "TR", "GR"] { w.marks[c] = .been }; w.marks["IT"] = .plan; w.marks["JP"] = .dream
                w.visits = [Visit(code: "HU", title: L("Выходные в Будапеште"), from: "2025-10-10", to: "2025-10-13"), Visit(code: "CY", from: "2024-06-01", to: "2024-06-14"), Visit(code: "GR", from: "2024-09-03", to: "2024-09-10")]
                w.past = [PastTrip(code: "TR", from: "2025-05-02", to: "2025-05-09", photos: 214)]
            }
            ui.page = s == "atlas" ? .atlas : .timeline
        case "build": shelf(store, t); ui.tab = .places; ui.shown = .shelf; ui.draft = Draft(title: L("Виды сверху"), places: CityGuide.all[2].days.flatMap { $0 }.map(CityGuide.all[2].place)); ui.page = .build
        case "arrange": shelf(store, t); ui.tab = .places; ui.shown = .shelf; ui.page = .arrange
        case "undated": store.resize(start: Trip.someday, count: 5); ui.tab = .plan; ui.whole = true; ui.detent = .full
        case "undatednow": store.resize(start: Trip.someday, count: 5); ui.detent = .full
        case "trips": store.add(CityGuide.all[1].trip(start: "2027-04-09")); store.add(CityGuide.all[2].trip(start: "2026-05-02")); store.select(t.id); ui.page = .trips
        case "plus": ui.plus = true
        case "lesson": ui.page = .tool(.importer)
        case "newempty": ui.page = .newTrip
        case "newcity": ui.searchText = "Рим"; ui.page = .newTrip
        case "photos": ui.tab = .world; ui.page = .photos
        case "photocountry": ui.page = .photoCountry("HU", nil)
        case "outing": ui.page = .outing(Library.shared.outings.first { $0.codes.contains("HU") && $0.codes.contains("AT") }?.id ?? "")
        case "memories": ui.page = .memories
        case "milestones": ui.tab = .world; ui.page = .milestones
        case "milestone": ui.tab = .world; ui.page = .milestone("danube")
        case "ladder": ui.page = .milestone("towns")
        case "goals": store.changeWorld(nil) { $0.goals = [Goal(year: 2027, kind: .countries, target: 5), Goal(year: 2027, kind: .days, target: 30), Goal(year: 2026, kind: .trips, target: 2)] }; ui.page = .goals
        case "temper": ui.page = .temper
        case "calendar": ui.page = .calendar
        case "lit": ui.page = .lit
        case "screens": ui.page = .screens
        case "welcome": ui.page = .welcome
        case "hello0", "hello2", "hello3", "hello4": if s != "hello0" { seed(store) }; ui.page = .welcome
        case "limits":
            seed(store); store.changeWorld(nil) { w in
                w.limits = [StayRule(code: StayRule.schengen, days: 90, window: 180), StayRule(code: "TR", days: 90, window: 180, until: "2027-02-20"), StayRule(code: "AE", days: 30)]; w.stays = [Stay(from: "2026-10-05", to: "2026-12-20")]
            }
            store.add(CityGuide.all[1].trip(start: "2027-02-05")); store.select(t.id); ui.page = .limits
        case "limitsempty": ui.page = .limits
        case "borders": seed(store); store.changeWorld(nil) { $0.crossings = [Crossing(code: "RO", from: "2026-12-20", to: "2027-01-10", state: .skipped), Crossing(code: "HU", from: "2027-01-11", to: "2027-01-13", state: .stamped), Crossing(code: "ES", from: "2027-01-14", to: "2027-01-15")] }; ui.page = .borders
        case "export": seed(store); store.changeWorld(nil) { $0.past = [PastTrip(code: "TR", from: "2025-05-02", to: "2025-05-09", photos: 214), PastTrip(code: "GR", from: "2024-09-03", to: "2024-09-12", photos: 90)] }; ui.page = .export
        case _ where s.hasPrefix("film"): seed(store); ui.page = .film("trip/\(t.id)")
        case "card", "cardmosaic", "cardfilm", "cardticket": seed(store); ui.page = .card("trip/\(t.id)")
        case _ where s.hasPrefix("year"): seed(store); ui.page = .year(2025)
        case "cities", "whole2", "moveday": seed(store); route(store); ui.tab = .plan; ui.detent = .full; if s == "cities" { ui.page = .cities } else if s == "whole2" { ui.whole = true } else { ui.day = 5 }
        case "memo", "memos":
            later { ui.day = 5 }; route(store); let m = Memo(title: L("Билеты на поезд"), text: L("Вагон 7, места 12 и 14. Приехать за 30 минут."), items: [Attachment(kind: .link, ref: "https://www.renfe.com", title: "Renfe")], day: 5)
            store.saveMemo(m); store.toast = nil; ui.tab = .plan; ui.detent = .full; ui.day = 5; if s == "memo" { ui.page = .memo(m.id, day: nil, place: nil) }
        case "memonew": later { ui.day = 5 }; route(store); ui.tab = .plan; ui.detent = .full; ui.day = 5; ui.page = .memo(nil, day: 5, place: nil)
        case "find": shelf(store, t); ui.page = .find
        case "covers": seed(store); store.changeWorld(nil) { $0.skin = "wine"; $0.emblem = "airplane" }; ui.page = .passport
        case "compare": seed(store); ui.page = .compare(MapCard(name: "Макс", been: ["ES", "IT", "FR", "HU", "PT"], dream: ["JP", "IS"]).link)
        case "qr": seed(store); ui.page = .compare(nil)
        case "kits": ui.page = .kits
        case "widgets", "widgets2": ui.page = .widgets
        case "countries": seed(store); ui.page = .countries
        case "hotelnew": ui.tab = .plan; ui.page = .hotel(nil)
        case "findspot": ui.page = .find
        case "spot": shelf(store, t); ui.tab = .places; ui.shown = .shelf; ui.page = .spot(store.world.shelf.spots[0].id)
        case "expensenew": ui.tab = .plan; ui.segment = .money; ui.page = .expense(nil, scan: false)
        case "placebal": ui.tab = .plan; if let e = t.items(0).first(where: { $0.place.art == "batllo" }) { ui.page = .place(e.place.id, day: 0, stop: e.id) }
        case "screensnew": Library.shared.openDemo(today: "2027-01-15"); ui.page = .screens
        case "arrived": Whereabouts.shared.demo = Coord(lat: 41.3962, lon: 2.1722); Whereabouts.shared.ask()
            Task { @MainActor in try? await Task.sleep(for: .seconds(1)); Directions.demo = true; Directions.open(t.items(1)[1].place, walk: true) }
        case "chip", "chipdone": ui.page = .chip
        case "stamps": store.changeWorld(nil) { $0.visits = [Visit(code: "GE", title: L("Штамп в паспорте"), from: "2023-05-02", to: "2023-05-02"), Visit(code: "TR", title: L("Штамп в паспорте"), from: "2024-09-14", to: "2024-09-14")] }; ui.page = .stamps
        case "agenda": ui.page = .agenda
        case "clocks": seed(store); store.changeWorld(nil) { $0.clocks = ["Bucharest", "Barcelona", "New York City", "Bangkok"].compactMap { Cities.shared.find($0, limit: 1).first?.id } }; ui.page = .kit(.clocks)
        case _ where Kit(rawValue: s) != nil: seed(store); ui.page = .kit(Kit(rawValue: s)!)
        case "found", "foundroute", "scan":
            let l = CityGuide.all.filter { ["Barcelona", "Rome"].contains($0.en) }.flatMap { g in (g.en == "Rome" ? Array(g.days[0].prefix(4)) : g.days[0]).map(g.place) }
            Importing.shared.demo(l, stage: s == "scan" ? .finding : .ready); ui.page = .tool(.importer)
        case "pill": Importing.shared.demo(CityGuide.all[0].days[0].map(CityGuide.all[0].place), stage: .finding); ui.tab = .places
        case "shelfplaces", "shelffilter", "shelfsources": shelf(store, t); ui.tab = .places; ui.shown = .shelf; ui.detent = .full; UserDefaults.standard.set(s, forKey: "shelfDemo")
        case "source": shelf(store, t); ui.tab = .places; ui.shown = .shelf; ui.page = .source(store.world.shelf.origins[0].id)
        case "source77":
            var l: [Place] = []
            for i in 0..<77 {
                var p = Place(name: "Bar \(i + 1)", kind: i % 2 == 0 ? .food : .cafe, coord: Coord(lat: 41.38 + Double(i % 9) * 0.004, lon: 2.15 + Double(i / 9) * 0.004))
                if i % 6 == 0 { p.url = "https://github.com" }
                l.append(p)
            }
            store.keep(l, origin: Origin(kind: .google, title: "Рио / кафе", link: "https://maps.app.goo.gl", date: "2027-01-14")); store.toast = nil
            ui.tab = .places; ui.shown = .shelf; ui.page = .source(store.world.shelf.origins[0].id)
        case "loose", "pick": store.resize(start: t.start, count: 2); ui.tab = .plan; ui.whole = true; ui.detent = .full
            store.change(nil) { x in x.days[0].stops = Array(x.days[0].stops.prefix(2)); x.days[1].stops = Array(x.days[1].stops.prefix(3)); x.links = [Origin(kind: .tiktok, title: L("Барселона за три дня"), link: "https://www.tiktok.com"), Origin(kind: .article, title: L("Где завтракают местные"), link: "https://example.com")] }
        case "ready", "why": store.change(nil) { x in x.start = "2027-02-10"; x.wishes = [.calm, .late]; if let i = x.places.firstIndex(where: { $0.kind == .museum }) { x.places[i].prep = Prep(moment: .opening, ticket: .ahead, lead: 21, bring: [L("Наушники")]) } }; ui.tab = .plan; ui.page = s == "why" ? .why : .ready
        case "readycard": store.change(nil) { $0.start = "2027-02-10" }
        case "prep": let e = t.items(1)[2]; store.change(nil) { x in if let i = x.places.firstIndex(where: { $0.id == e.place.id }) { x.places[i].prep = Prep(moment: .opening, ticket: .ahead, lead: 10, bring: [L("Наушники")]) } }; ui.tab = .plan; ui.page = .place(e.place.id, day: 1, stop: e.id)
        case "sendbig":
            let id = store.newList("Таиланд")
            store.keep((0..<88).map { Place(name: "Thip \(String($0 &* 2_654_435 % 999_983, radix: 30)) Bar \($0 &* 7919 % 9973)", kind: .food, coord: Coord(lat: 7.8 + Double($0 &* 7919 % 9973) * 0.00003, lon: 98.3 + Double($0 &* 104_729 % 9967) * 0.00003)) }, list: id); store.toast = nil
            ui.page = .send(.list(id))
        case "blogafter": ui.page = .tool(.blog)
        case "entrynew": ui.tab = .plan; ui.segment = .diary; ui.page = .entry(nil)
        case "guidetool": ui.page = .tool(.guide)
        case "toast": ui.tab = .plan; ui.segment = .plan; later { store.toast = Toast(text: "День 5 добавлен", undo: true) }
        case "land": ui.city = (City(name: "Индия", country: "Индия", region: "", coord: Coord(lat: 22, lon: 79), tz: "Asia/Kolkata", currency: "INR", code: "IN"), false); ui.page = .newTrip
        case "whyempty": store.change(nil) { x in for i in x.days.indices.dropFirst(2) { x.days[i].stops = [] } }; ui.page = .why
        case "routestep": Task { @MainActor in try? await Task.sleep(for: .seconds(1)); Directions.demo = true; Directions.manual = true; Directions.open(t.items(1)[1].place, walk: true) }
        case "cityone": ui.tab = .plan; ui.page = .cities
        case "docslocked": UserDefaults.standard.set(3, forKey: "vaultcount"); vault.openDemo(t); vault.shut(); ui.page = .docs
        case "routemap": ui.page = .guide("Budapest")
        case "tripedit": ui.page = .trips
        case "send": shelf(store, t); ui.page = .send(.list(store.world.shelf.lists[1].id))
        case "parcel": ui.page = .parcel(Parcel(trip: t).link ?? "")
        case "mapall": shelf(store, t); store.keep(CityGuide.all.flatMap { g in g.days.flatMap { $0 }.map(g.place) }); ui.tab = .places; ui.shown = .shelf; ui.detent = .low
        case "when": ui.tab = .plan; ui.page = .when
        case "step1", "step2", "step3", "step4", "step5": shelf(store, t); store.keep(CityGuide.all[0].days.flatMap { $0 }.map(CityGuide.all[0].place)); UserDefaults.standard.set(String(s.dropFirst(4)), forKey: "stepDemo"); ui.page = .newTrip
        case "new": ui.searchText = "Лиссабон"; ui.page = .newTrip
        default: break
        }
        store.toast = s == "late" ? store.toast : nil
    }
    /// После запуска день ставится на сегодняшний, нужный показываем следом.
    private static func later(_ f: @escaping @MainActor () -> Void) { Task { @MainActor in try? await Task.sleep(for: .milliseconds(900)); f() } }
    /// Барселона и дальше: Валенсия и Мадрид.
    private static func route(_ store: Store) {
        store.change(nil) { t in
            t.addCity(TripCity(name: L("Валенсия"), code: "ES", coord: Coord(lat: 39.4699, lon: -0.3763), tz: "Europe/Madrid", days: 2)); t.addCity(TripCity(name: L("Мадрид"), code: "ES", coord: Coord(lat: 40.4168, lon: -3.7038), tz: "Europe/Madrid", days: 2))
        }
        store.toast = nil
    }
    private static func seed(_ store: Store) {
        store.changeWorld(nil) { w in
            for c in ["ES", "HU", "CY", "MD", "RO", "UA", "AT", "SK"] { w.marks[c] = .been }; w.marks["IT"] = .plan; w.marks["JP"] = .dream
            w.name = "Stanislav D"; w.home = Home(name: L("Бухарест"), code: "RO", coord: Coord(lat: 44.4268, lon: 26.1025))
            w.visits = [Visit(code: "HU", title: L("Выходные в Будапеште"), from: "2025-10-10", to: "2025-10-13"), Visit(code: "CY", from: "2024-06-01", to: "2024-06-14")]
        }
    }
    private static func hotel(_ store: Store, _ t: Trip) {
        let p = t.places.first { $0.kind == .stay }!
        store.saveHotel(Hotel(placeID: p.id, from: t.start, to: t.dateText(ofDay: 4), note: L("Код двери 2580")), place: p)
    }
    private static func shelf(_ store: Store, _ t: Trip) {
        let guides = ["Barcelona", "Rome"].compactMap { n in CityGuide.all.first { $0.en == n } }
        store.keep(CityGuide.all.flatMap { g in g.days[0].map(g.place) }.filter { !["Barcelona", "Rome"].contains(($0.address == guides[0].title ? "Barcelona" : $0.address == guides[1].title ? "Rome" : "")) })
        store.keep(guides.flatMap { g in g.days[0].map(g.place) }, origin: Origin(kind: .tiktok, title: L("Барселона и Рим за четыре дня"), link: "https://www.tiktok.com", date: "2027-01-14"))
        store.keep(CityGuide.all[1].days[1].map(CityGuide.all[1].place), origin: Origin(kind: .google, title: L("Мой список на весну"), link: "https://maps.app.goo.gl", date: "2027-01-13"))
        let a = store.newList(L("Хочу в Азию"), folder: L("Мечты")), b = store.newList(L("Рим на выходные")), c = store.newList(L("Виды сверху"))
        store.changeWorld(nil) { w in
            for i in w.shelf.spots.indices {
                let s = w.shelf.spots[i]
                if ["JP", "AE", "TR"].contains(s.code ?? "") { w.shelf.spots[i].lists.insert(a) }
                if s.code == "IT" { w.shelf.spots[i].lists.insert(b) }
                if s.place.kind == .view { w.shelf.spots[i].lists.insert(c) }
            }
        }
    }
}
#endif
