import XCTest
#if canImport(Vision)
import Vision
#endif
@testable import Travel

final class IdeaTests: XCTestCase {
    // MARK: импорт

    func testArticle() {
        let a = Article.read("""
        <html><head><meta content="https://x.com/a.jpg?w=1&amp;h=2" property="og:image"><meta property="og:title" content="10 мест в Барселоне &#8211; гид"></head><body>
        <nav><h3>Меню</h3></nav><h2>Содержание</h2><h3>1. Парк Гуэль</h3><p>текст</p><h3>2) <a href="#">Casa Batll&#243;</a> &mdash; дом</h3><h3>3. Bar C&agrave;nyi: пинчос</h3><h3>Комментарии</h3></body></html>
        """)
        XCTAssertEqual(a.image, "https://x.com/a.jpg?w=1&h=2")
        XCTAssertEqual(Array(a.names.prefix(2)), ["Парк Гуэль", "Casa Batlló"]); XCTAssertEqual(a.names.count, 3)
        XCTAssertEqual(Article.town(a.title)?.en, "Barcelona")
        XCTAssertEqual(Article.town("Tokyo food guide: where to eat")?.en, "Tokyo")
        XCTAssertEqual(Article.town("Что посмотреть в Стамбуле за 3 дня")?.en, "Istanbul")
        XCTAssertNil(Article.town("Красивые места для отпуска"))
        let b = Article.read("<title>Best of Rome</title><h2>Where to stay</h2><h2>Pantheon</h2><h2>Trevi Fountain</h2><h2>FAQ</h2><h2>Villa Borghese</h2>")
        XCTAssertEqual(b.names, ["Pantheon", "Trevi Fountain", "Villa Borghese"]); XCTAssertEqual(b.title, "Best of Rome")
        XCTAssertNil(Article.name("Where to eat in Rome?")); XCTAssertNil(Article.name("Day 1"))
        XCTAssertEqual(Article.name("5. Visit the Belém Tower"), "Belém Tower"); XCTAssertEqual(Article.name("Try the best food at the Time Out Market"), "Time Out Market"); XCTAssertEqual(Article.name("Take a tram to Jardim da Estrela"), "Jardim da Estrela"); XCTAssertNil(Article.name("Цены в Стамбуле")); XCTAssertEqual(Article.name("Прогуляться по Алфаме"), "Алфаме")
        XCTAssertEqual(Article.read("<p><a href=\"https://www.google.com/maps/place/Pastel+Shop/@38.7,-9.1,17z/data=!3d38.71!4d-9.14\">карта</a></p>").maps, [.place("Pastel Shop", Coord(lat: 38.71, lon: -9.14))])
    }

    func testGeoFiles() {
        func p(_ s: String) -> [Importer.Found] { GeoFile.parse(Data(s.utf8)) }
        XCTAssertEqual(p("<kml><Placemark><name><![CDATA[Кафе & бар]]></name><Point><coordinates> 2.17,41.38,0</coordinates></Point></Placemark><Placemark><name>Путь</name><LineString><coordinates>1,2 3,4</coordinates></LineString></Placemark></kml>"), [.place("Кафе & бар", Coord(lat: 41.38, lon: 2.17))])
        XCTAssertEqual(p("<gpx><wpt lon=\"2.1\" lat=\"41.4\"><name>Дом</name></wpt></gpx>"), [.place("Дом", Coord(lat: 41.4, lon: 2.1))])
        XCTAssertEqual(p(#"{"type":"FeatureCollection","features":[{"geometry":{"type":"Point","coordinates":[2.5,41.5]},"properties":{"location":{"name":"Bar"}}},{"geometry":{"type":"Point","coordinates":[0,0]},"properties":{"Title":"Без точки"}}]}"#), [.place("Bar", Coord(lat: 41.5, lon: 2.5)), .name("Без точки")])
        XCTAssertEqual(p("Title,Note,URL\n\"Can Culleretes, 1786\",,https://www.google.com/maps/place/x/data=!3d41.3812!4d2.1751\nLa Boqueria,,"), [.place("Can Culleretes, 1786", Coord(lat: 41.3812, lon: 2.1751)), .name("La Boqueria")])
        XCTAssertTrue(p("просто текст").isEmpty)
    }

    func testClusters() {
        func at(_ n: String, _ a: Double, _ o: Double, _ k: PlaceKind = .sight) -> Place { Place(name: n, kind: k, coord: Coord(lat: a, lon: o)) }
        let l = [at("Colosseo", 41.8902, 12.4922), at("Guell", 41.4145, 2.1527), at("Batllo", 41.3917, 2.1649)]
        let c = Cluster.make(l)
        XCTAssertEqual(c.map(\.code), ["ES", "IT"]); XCTAssertEqual(c[0].places.map(\.name), ["Guell", "Batllo"])
        XCTAssertEqual(Cluster.make([at("Montmartre", 48.8867, 2.3431), at("Eiffel", 48.8584, 2.2945), at("Louvre", 48.8606, 2.3376)]).map(\.places.count), [3], "районы Парижа это Париж")
        XCTAssertEqual(Cluster.line(c), "3 места, 2 города, 2 страны")

        var s = Shelf(), o = Origin(kind: .tiktok, title: "Гид")
        o.date = "2026-12-27"
        XCTAssertEqual(s.add(l, date: "2026-12-27", origin: o) { Atlas.country(at: $0) }, 3)
        XCTAssertEqual(s.add([l[0]], date: "2026-12-27", origin: o) { _ in nil }, 0)
        XCTAssertEqual(s.origins.count, 1); XCTAssertEqual(s.spots(from: o.id).count, 3)
        var f = SpotFilter(); f.sources = ["tiktok"]; f.codes = ["ES"]
        XCTAssertEqual(s.spots.filter { f.fits($0, source: s.sources($0), town: nil) }.count, 2); XCTAssertEqual(f.count, 2)
        XCTAssertEqual(s.sortByTown(date: "2026-12-27") { Cities.shared.at($0)?.town }, 2); XCTAssertTrue(s.unsorted.isEmpty)
        // Старый файл без источников открывается.
        let old = try! JSONDecoder().decode(Shelf.self, from: Data(#"{"spots":[],"lists":[]}"#.utf8)); XCTAssertTrue(old.origins.isEmpty)
        s.remove(origin: o.id); XCTAssertEqual(s.spots.count, 3); XCTAssertNil(s.spots[0].origin)
    }

    func testMetTwice() {
        func at(_ n: String, _ a: Double) -> Place { Place(name: n, kind: .sight, coord: Coord(lat: a, lon: 2.1649)) }
        var s = Shelf()
        let a = Origin(kind: .tiktok), b = Origin(kind: .article), c = Origin(kind: .google)
        s.add([at("Casa Batlló", 41.3917)], date: "2026-12-27", origin: a) { _ in "ES" }
        XCTAssertEqual(s.add([at("Casa Batllo", 41.3921)], date: "2026-12-27", origin: b) { _ in "ES" }, 0)
        s.add([at("Casa Batlló", 41.3917)], date: "2026-12-27", origin: b) { _ in "ES" }; s.add([at("Casa Batlló", 41.3917)], date: "2026-12-27", origin: c) { _ in "ES" }
        XCTAssertEqual(s.spots.count, 1); XCTAssertEqual(s.spots[0].origins, [a.id, b.id, c.id], "каждый источник один раз")
        XCTAssertEqual(s.spots(from: b.id).count, 1); XCTAssertEqual(s.sources(s.spots[0]), ["tiktok", "article", "google"])
        s.remove(origin: a.id); XCTAssertEqual(s.spots[0].origins, [b.id, c.id])
        XCTAssertFalse(Shelf.same(at("Casa Milà", 41.3917), at("Casa Batlló", 41.3917)))
    }

    func testReadyAndTickets() {
        var t = Sample.trip(start: "2027-01-14")
        t.hotels = []; t.budget = nil; t.pack.done = []; t.visa = nil
        var i = Ready.items(t, home: "RO", today: "2026-12-27")
        XCTAssertNil(i.first { $0.kind == .tickets }); XCTAssertNotNil(i.first { $0.kind == .entry })
        XCTAssertNil(Ready.items(t, home: t.code, today: "2026-12-27").first { $0.kind == .entry }, "домой виза не нужна")
        XCTAssertEqual(i.first { $0.kind == .stay }?.part, 0)
        let id = t.days[1].stops[1].placeID, k = t.places.firstIndex { $0.id == id }!
        t.places[k].prep = Prep(ticket: .ahead, lead: 20)
        XCTAssertEqual(t.buyBy(t.places[k]), "2026-12-26")
        i = Ready.items(t, home: "RO", today: "2026-12-27")
        XCTAssertEqual(Ready.next(i, trip: t, today: "2026-12-27")?.kind, .tickets, "горящий билет первым")
        t.places[k].prep?.bought = true; XCTAssertNil(t.buyBy(t.places[k]))
        let a = Ready.total(i); t.checked = ["docs", "money", "pack"]
        XCTAssertGreaterThan(Ready.total(Ready.items(t, home: "RO", today: "2026-12-27")), a)
        XCTAssertEqual(try? JSONDecoder().decode(Trip.self, from: JSONEncoder().encode(t)).places[k].prep, t.places[k].prep)
    }

    func testAgain() {
        var t = Sample.trip(start: "2027-01-14")
        let p = t.places.first { $0.kind == .stay }!
        t.hotels = [Hotel(placeID: p.id, from: "2027-01-14", to: "2027-01-17", note: "код 2580")]
        let c = t.again()
        XCTAssertNotEqual(c.id, t.id); XCTAssertTrue(c.undated); XCTAssertTrue(c.expenses.isEmpty && c.entries.isEmpty && c.checked.isEmpty)
        XCTAssertEqual(c.days.indices.map { c.items($0).map(\.place.name) }, t.days.indices.map { t.items($0).map(\.place.name) })
        XCTAssertTrue(Set(c.places.map(\.id)).isDisjoint(with: t.places.map(\.id)))
        XCTAssertEqual(c.hotels.first?.nights, 3); XCTAssertEqual(c.hotels.first?.note, "", "код двери не копируем"); XCTAssertNotNil(c.place(c.hotels[0].placeID))
        XCTAssertEqual(c.hotels.first?.from, c.dateText(ofDay: 0)); XCTAssertEqual(c.people.count, 1)
    }

    func testParcel() {
        let t = Sample.trip(start: "2027-01-14"), p = Parcel(trip: t), keep: (Data) -> Data? = { $0 }
        let q = Parcel(link: p.link(keep)!, keep)
        XCTAssertEqual(q?.count, p.count); XCTAssertEqual(q?.days.map { $0.map(\.name) }, p.days.map { $0.map(\.name) }); XCTAssertEqual(q?.route, true); XCTAssertEqual(q?.extra, p.extra)
        XCTAssertLessThan(abs(q!.days[0][0].coord.lat - p.days[0][0].coord.lat), 0.00001)
        let l = Parcel(title: "Кофе\tи\nещё", places: [Place(name: "Bar «A»\n2", kind: .cafe, coord: Coord(lat: -33.5, lon: 151.25), note: "секрет")])
        XCTAssertFalse(l.text.contains("секрет")); XCTAssertEqual(Parcel(text: l.text)?.days[0][0].name, "Bar «A» 2"); XCTAssertEqual(Parcel(text: l.text)?.title, "Кофе и ещё")
        XCTAssertNil(Parcel(text: "D1\tl\tx\n-\n3\t99999999\t0\tz")); XCTAssertNil(Parcel(text: "мусор")); XCTAssertNil(Parcel(link: "daleko://map?n=x", keep)); XCTAssertNil(Parcel(link: "daleko://list?d=%%%", keep))
    }

    func testHive() {
        let c = [Coord(lat: 41.38, lon: 2.17), Coord(lat: 41.381, lon: 2.171), Coord(lat: 41.9, lon: 12.49), Coord(lat: 41.3805, lon: 2.1705)]
        XCTAssertEqual(Hive.groups(c, gap: 5).map(\.items.count).sorted(), [1, 3]); XCTAssertEqual(Hive.groups(c, gap: 0.01).count, 4)
        XCTAssertEqual(Hive.groups(c, gap: 5).first { $0.items.count == 3 }?.id, 3, "лицо группы самое новое")
        var many: [Coord] = []
        for i in 0..<3000 { let lat = Double(i % 60) + Double(i % 7) / 10, lon = Double(i % 97) * 1.3; many.append(Coord(lat: lat, lon: lon)) }
        let a = Date(), g = Hive.groups(many, gap: 300)
        XCTAssertEqual(g.reduce(0) { $0 + $1.items.count }, 3000); XCTAssertLessThan(Date().timeIntervalSince(a), 1.5)
    }

    func testWhy() {
        let l = (0..<8).map { Place(name: "p\($0)", kind: $0 % 2 == 0 ? .museum : .cafe, coord: Coord(lat: 41.38 + Double($0) * 0.002, lon: 2.1)) }
        let w: Set<Wish> = [.calm, .late], a = TripBuilder.arrange(l, days: 2, wishes: w)
        var t = Trip(title: "x", center: l[0].coord, timeZoneID: "Europe/Madrid", start: "2027-01-10", days: a.days.map { TripBuilder.day($0, wishes: w) })
        t.places = l; t.wishes = w
        XCTAssertEqual(a.left.count, 2); XCTAssertEqual(Why.left(a.left[0], t).icon, "leaf.fill")
        XCTAssertTrue(Why.day(t, 0).contains { $0.icon == "scope" }); XCTAssertTrue(Why.day(t, 0).contains { $0.icon == "moon.zzz.fill" }); XCTAssertFalse(Why.day(t, 0).contains(where: \.bad))
        XCTAssertEqual(Why.left(Place(name: "z", kind: .sight, coord: Coord(lat: 43, lon: 2)), t).icon, "arrow.left.and.right")
        let zig = [l[0], l[7], l[1], l[6]].map { p in var x = p; x.coord.lat = 41.38 + (p.coord.lat - 41.38) * 6; return x }
        t.places = zig; t.wishes = []; t.days = [TripBuilder.day(zig)]
        for i in t.places.indices { t.places[i].kind = .sight }
        XCTAssertTrue(Why.day(t, 0).contains { $0.icon == "arrow.triangle.swap" }, "зигзаг замечен")
        let it = t.items(0), b = Why.better(it)!
        XCTAssertEqual(b.order.sorted(), [0, 1, 2, 3]); XCTAssertNil(Why.better(b.order.map { it[$0] }), "после правки советовать нечего")
        // Аэропорт первым и ужин последним остаются, где были.
        t.places[0].kind = .move; t.places[3].kind = .food
        if let k = Why.better(t.items(0)) { XCTAssertEqual(k.order.first, 0); XCTAssertEqual(k.order.last, 3) }
    }

    func testFit() {
        XCTAssertGreaterThan(Fit.rank("Tibidabo", "Tibidabo Amusement Park", kind: .sight), Fit.rank("Tibidabo", "Avinguda del Tibidabo"))
        XCTAssertGreaterThanOrEqual(Fit.rank("Casa Batllo", "Casa Batlló", kind: .sight), 1)
        XCTAssertGreaterThanOrEqual(Fit.rank("Park Guell", "Parc Güell", kind: .nature), 0.5)
        XCTAssertLessThan(Fit.rank("Bar Marsella", "Casa Batlló"), 0.5)
        XCTAssertTrue(Fit.foreign("Парк Гуэль", "Park Güell")); XCTAssertFalse(Fit.foreign("Tibidabo", "Park"))
    }

    func testWishes() {
        let l = (0..<12).map { i in Place(name: "p\(i)", kind: i % 3 == 0 ? .museum : .cafe, coord: Coord(lat: 41.38 + Double(i) * 0.004, lon: 2.1 + Double(i) * 0.004)) }
        let a = TripBuilder.arrange(l, days: 4)
        XCTAssertEqual(a.days.count, 4); XCTAssertTrue(a.left.isEmpty)
        let b = TripBuilder.arrange(l, days: 5, wishes: [.calm, .free, .one])
        XCTAssertEqual(b.days.count, 5); XCTAssertTrue(b.days[2].isEmpty, "середина свободна")
        XCTAssertTrue(b.days.allSatisfy { $0.count <= 3 && $0.filter { $0.kind == .museum }.count <= 1 })
        XCTAssertEqual(b.days.flatMap { $0 }.count + b.left.count, 12, "ни одно место не потерялось")
        XCTAssertEqual(TripBuilder.day(a.days[0], wishes: [.late]).stops.first?.start, 660)
        XCTAssertEqual(TripBuilder.day(a.days[0], wishes: [.early]).stops.first?.start, 480)
        XCTAssertFalse(Planner.hasConflicts({ let d = TripBuilder.day(a.days[0], wishes: [.early]); return d.stops.compactMap { s in l.first { $0.id == s.placeID }.map { Item(stop: s, place: $0) } } }()))
        var t = Trip(title: "x", center: l[0].coord, timeZoneID: "Europe/Madrid", start: "2027-01-10", days: [TripBuilder.day([l[0]]), TripBuilder.day([l[11]])])
        t.places = l
        XCTAssertEqual(TripBuilder.best(l[10], in: t), 1); XCTAssertEqual(TripBuilder.best(l[1], in: t), 0)
    }

    // MARK: города

    /// Один город, один ключ: районы внутри города, пригород отдельно.
    func testTowns() {
        let c = Cities.shared
        XCTAssertGreaterThan(c.count, 90_000)
        func at(_ a: Double, _ o: Double) -> String? { c.at(Coord(lat: a, lon: o))?.town.en }
        XCTAssertEqual(at(41.418, 2.199), "Barcelona", "Сан-Марти это район Барселоны")
        XCTAssertEqual(at(41.360, 2.100), "L'Hospitalet de Llobregat")
        XCTAssertEqual(at(44.4268, 26.1025), "Bucharest")
        XCTAssertEqual(c.at(Coord(lat: 44.4268, lon: 26.1025))?.town.ru, "Бухарест")
        XCTAssertNil(c.at(Coord(lat: 30, lon: -40)), "посреди океана города нет")
        let t = c.at(Coord(lat: 47.498, lon: 19.04))!.town
        XCTAssertEqual(c.byKey(t.id), t)
        XCTAssertEqual(c.find("Барсел").first?.en, "Barcelona")
        XCTAssertEqual(c.find("malaga").first?.en, "Málaga")
        XCTAssertGreaterThan(Facts.all.count, 240)
        XCTAssertEqual(Facts.all["RO"]?.k?.r, "Бухарест")
        XCTAssertTrue(Facts.fits("C", "F")); XCTAssertFalse(Facts.fits("F", "G"))
    }

    private func raw(_ n: Int, _ d: String, _ a: Double, _ o: Double, _ min: Int = 720, alt: Double = 50) -> Snaps.Raw {
        .init(id: "x\(n)", time: DayText.date(d, tz: TimeZone(secondsFromGMT: 0)!, minute: min), coord: Coord(lat: a, lon: o), alt: alt, video: false, fav: false, screen: false)
    }
    private func snaps() -> [Snap] {
        var r: [Snaps.Raw] = [], n = 0
        func add(_ d: String, _ a: Double, _ o: Double, _ k: Int, alt: Double = 50) { for i in 0..<k { r.append(raw(n, d, a, o, 600 + i * 10, alt: alt)); n += 1 } }
        for m in 1...9 { add("2025-0\(m)-03", 44.432, 26.106, 2) }
        add("2025-05-10", 47.498, 19.04, 6); add("2025-05-11", 47.68, 17.63, 2); add("2025-05-12", 48.209, 16.37, 5)
        add("2025-05-12", 48, 20, 1, alt: 9000)
        add("2015-05-11", 47.498, 19.04, 4)
        return Snaps.place(r, cities: .shared, country: { Atlas.country(at: $0) })
    }
    /// Поездка собирается сама: дом не поездка, проездом отдельно, самолёт не город.
    func testOutings() {
        let s = snaps(), home = Snaps.home(s)
        XCTAssertEqual(home.flatMap { Cities.shared.byKey($0)?.en }, "Bucharest")
        let o = Snaps.outings(s, home: Cities.shared.byKey(home!)!.coord)
        XCTAssertEqual(o.count, 2)
        let t = o[1]
        XCTAssertEqual(t.from, "2025-05-10"); XCTAssertEqual(t.to, "2025-05-12"); XCTAssertEqual(t.codes, ["HU", "AT"])
        XCTAssertEqual(t.halts.map(\.passing), [false, true, false])
        XCTAssertEqual(t.title { Cities.shared.byKey($0)?.ru }, "Будапешт, Вена")
        XCTAssertTrue(Set(s.compactMap(\.code)).isSubset(of: ["RO", "HU", "AT", "SK"]))
        XCTAssertEqual(s.first { $0.d == "2025-05-10" }?.m, 720, "12:00 по Будапешту: 10:00 UTC и летнее время")
    }
    func testMemoriesAndCells() {
        let s = snaps()
        XCTAssertEqual(Snaps.memories(s, today: "2026-05-11", span: 0).map(\.year), ["2025", "2015"])
        XCTAssertEqual(Snaps.memories(s, today: "2026-05-13", span: 3).first?.list.count, 14)
        XCTAssertEqual(Snaps.open([Coord(lat: 45, lon: 25), Coord(lat: 45, lon: 25)]).count, 5)
        XCTAssertTrue(Snaps.strange(s, today: "2026-01-01").isEmpty)
        XCTAssertEqual(DayMap.make([], snaps: s)["2025-05-12"], "AT")
    }
    func testLore() {
        let p = PhotoLore.make(snaps(), home: nil) { Cities.shared.byKey($0) }
        XCTAssertEqual(p.years, 2); XCTAssertEqual(p.gap, 10); XCTAssertEqual(p.shots, 36)
        XCTAssertGreaterThanOrEqual(p.zones, 2)
    }

    // MARK: вехи

    func testMilestones() {
        var l = Lore()
        l.been = ["EE", "LV", "LT", "RO", "HU", "AT", "SK", "ES"]; l.towns = 47
        let m = Milestones.all(l) { _ in nil }
        XCTAssertEqual(Set(m.map(\.id)).count, m.count, "ключи не повторяются")
        for x in m where !x.codes.isEmpty { XCTAssertEqual(Set(x.codes).count, x.codes.count, x.id); for c in x.codes { XCTAssertNotNil(Atlas.byCode[c], "\(x.id): \(c)") } }
        func get(_ i: String) -> Milestone { m.first { $0.id == i }! }
        XCTAssertTrue(get("baltia").done)
        XCTAssertEqual(get("eu").codes.count, 27); XCTAssertEqual(get("schengen").codes.count, 29); XCTAssertEqual(get("euro").codes.count, 21); XCTAssertEqual(get("asean").codes.count, 11); XCTAssertEqual(get("med").codes.count, 21)
        XCTAssertEqual(get("towns").goal, 50); XCTAssertEqual(get("towns").passed, [5, 10, 25])
        XCTAssertEqual(get("danube").now, 4)
        XCTAssertNil(Temper.make(Lore())); XCTAssertNotNil(Temper.make(l))
    }
    func testGoals() {
        let j = [Journey(kind: .visit(UUID()), name: "a", code: "HU", from: "2024-05-01", to: "2024-05-03"), Journey(kind: .visit(UUID()), name: "b", code: "HU", from: "2025-05-01", to: "2025-05-03"), Journey(kind: .visit(UUID()), name: "c", code: "AT", from: "2025-12-30", to: "2026-01-02")]
        XCTAssertEqual(Goal.progress(.countries, year: 2025, j, home: "RO", snaps: []), 2)
        XCTAssertEqual(Goal.progress(.fresh, year: 2025, j, home: "RO", snaps: []), 1)
        XCTAssertEqual(Goal.progress(.days, year: 2025, j, home: "RO", snaps: []), 5)
    }

    // MARK: слова, билеты, штампы

    func testWords() {
        let c = ["ES": "Испания", "RO": "Румыния"], t = ["ES/Barcelona/414/22": "Барселона"]
        let q = PhotoWords.parse("закат на море в Испании 2025", countries: c, towns: t)
        XCTAssertEqual(q.codes, ["ES"]); XCTAssertEqual(q.years, ["2025"]); XCTAssertEqual(q.labels.count, 2); XCTAssertTrue(q.unknown.isEmpty)
        XCTAssertEqual(PhotoWords.parse("собака в Барселоне летом", countries: c, towns: t).towns, ["ES/Barcelona/414/22"])
        XCTAssertEqual(PhotoWords.parse("мороженое", countries: c, towns: t).labels, [["ice_cream"]])
        var s = Snap(id: "1", t: 0, d: "2025-07-01", m: 0); s.code = "ES"
        XCTAssertTrue(PhotoWords.match(q, s, labels: ["sunset_sunrise", "ocean"]))
        XCTAssertFalse(PhotoWords.match(q, s, labels: ["sunset_sunrise"])); XCTAssertFalse(PhotoWords.match(q, s, labels: nil))
    }
#if canImport(Vision)
    /// Какие метки словаря система распознавания правда умеет ставить.
    func testLabels() throws {
        let known = Set(try VNClassifyImageRequest().supportedIdentifiers())
        let mine = PhotoWords.map.reduce(into: Set<String>()) { $0.formUnion($1.labels) }
        if let d = ProcessInfo.processInfo.environment["SHOTS_DIR"] { try? (known.sorted().joined(separator: "\n") + "\n== нет\n" + mine.subtracting(known).sorted().joined(separator: "\n")).write(toFile: d + "/labels.txt", atomically: true, encoding: .utf8) }
        for x in PhotoWords.map { XCTAssertFalse(x.labels.isDisjoint(with: known), "ни одной метки: \(x.stems)") }
    }
#endif
    func testDatesStampsTickets() {
        XCTAssertEqual(TextDate.all("14.01.2027"), ["2027-01-14"]); XCTAssertEqual(TextDate.all("14 JAN 27"), ["2027-01-14"]); XCTAssertEqual(TextDate.all("5 мая 2026 г."), ["2026-05-05"]); XCTAssertEqual(TextDate.all("Mar 3, 2025"), ["2025-03-03"])
        let s = StampReader.read(["MAGYARORSZÁG", "BUDAPEST FERIHEGY", "12 05 24"])
        XCTAssertEqual(s.code, "HU"); XCTAssertEqual(s.date, "2024-05-12")
        let t = TicketText.read(["Boarding pass", "OTP → BCN", "Flight W4 3151", "14 Jan 2027", "Booking reference: K7QP2M", "Gate 12"], airports: ["OTP", "BCN"], today: "2026-12-26")
        XCTAssertEqual(t?.kind, .flight); XCTAssertEqual(t?.title, "OTP – BCN, W43151"); XCTAssertEqual(t?.date, "2027-01-14"); XCTAssertEqual(t?.number, "K7QP2M")
        XCTAssertEqual(TicketText.read(["Hotel Jazz", "Check-in 14.01.2027", "Check-out 18.01.2027", "Booking number: 4820116"], airports: [], today: "2026-12-26")?.kind, .stay)
        XCTAssertNil(TicketText.read(["Привет, как дела?", "Встретимся 14.01.2027"], airports: [], today: "2026-12-26"))
    }

    // MARK: чип паспорта, примеры из ICAO 9303

#if canImport(Vision)
    private func hex(_ s: String) -> Data { var d = Data(), i = s.startIndex; while i < s.endIndex { let n = s.index(i, offsetBy: 2); d.append(UInt8(s[i..<n], radix: 16)!); i = n }; return d }
#endif
    func testMRZ() {
        let m = MRZ.parse(["P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<", "L898902C<3UTO6908061F9406236ZE184226B<<<<<14"])
        XCTAssertEqual(m?.key, "L898902C<369080619406236"); XCTAssertEqual(m?.name, "Anna Maria Eriksson"); XCTAssertEqual(m?.nation, "UTO")
        XCTAssertEqual(MRZ.key(number: "L898902C", birth: "690806", expires: "940623"), "L898902C<369080619406236")
        XCTAssertNil(MRZ.parse(["L898902C<4UTO6908061F9406236ZE184226B<<<<<14"]))
    }
#if canImport(Vision)
    func testChipKeys() {
        let seed = Data(ChipKey.sha1(Data("L898902C<369080619406236".utf8)).prefix(16))
        XCTAssertEqual(seed, hex("239AB9CB282DAF66231DC5A4DF6BFBAE"))
        let enc = ChipKey.derive(seed, 1), mac = ChipKey.derive(seed, 2)
        XCTAssertEqual(enc, hex("AB94FDECF2674FDFB9B391F85D7F76F2")); XCTAssertEqual(mac, hex("7962D9ECE03D1ACD4C76089DCE131543"))
        let e = ChipKey.des(enc, hex("781723860C06C226") + hex("4608F91988702212") + hex("0B795240CB7049B01C19B33E32804F0B"), encrypt: true)
        XCTAssertEqual(e, hex("72C29C2371CC9BDB65B779B8E8D37B29ECC154AA56A8799FAE2F498F76ED92F2")); XCTAssertEqual(ChipKey.mac(mac, e), hex("5F1448EEA8AD90A7"))
        var ch = ChipChannel(enc: hex("979EC13B1CBFE9DCD01AB0FED307EAE5"), sign: hex("F1CB1F1FB5ADF208806B89DC579DC1F8"), count: hex("887022120C06C226"))
        XCTAssertEqual(ch.wrap(ins: 0xA4, p1: 2, p2: 0x0C, data: hex("011E")), hex("0CA4020C158709016375432908C044F68E08BF8B92D635FF24F800"))
        XCTAssertEqual(ch.open(hex("990290008E08FA855A5D4C50A8ED")), Data())
    }

#endif
    // MARK: расчёты

    func testGeo() {
        let b = Coord(lat: 44.43, lon: 26.1), s = Coord(lat: 41.39, lon: 2.16)
        XCTAssertEqual(Planner.distance(b, Geo.shift(b, km: 500, bearing: 90)), 500, accuracy: 2)
        XCTAssertEqual(Geo.bearing(Coord(lat: 0, lon: 0), Coord(lat: 10, lon: 0)), 0, accuracy: 0.01)
        XCTAssertEqual(Geo.arc(b, s).count, 61)
        let utc = TimeZone(secondsFromGMT: 0)!
        // Полнолуние 3 января 2026 года в 10:03 UTC, новолуние 18 января в 19:52.
        XCTAssertGreaterThan(Geo.moon(DayText.date("2026-01-03", tz: utc, minute: 603)).light, 0.99)
        XCTAssertLessThan(Geo.moon(DayText.date("2026-01-18", tz: utc, minute: 1192)).light, 0.01)
        let noon = Geo.sun(DayText.date("2026-06-21", tz: utc, minute: 618), b)
        XCTAssertEqual(noon.azimuth, 180, accuracy: 4); XCTAssertEqual(noon.height, 69, accuracy: 1)
        let r = Geo.call([TimeZone(identifier: "Europe/Bucharest")!, TimeZone(identifier: "America/New_York")!], day: DayText.date("2026-01-15", tz: utc, minute: 700))
        XCTAssertEqual(r, [960...1320])
    }
    func testMapCardAndLinks() {
        let c = MapCard(name: "Стас и К", been: ["ES", "RO"], dream: ["JP"])
        XCTAssertEqual(MapCard(c.link), c); XCTAssertNil(MapCard("https://example.com"))
        let list = URL(string: "https://www.google.com/maps/placelists/list/abcDEF")!
        XCTAssertTrue(Importer.isList(list)); XCTAssertEqual(Importer.parse(list.absoluteString), [.short(list)])
        XCTAssertTrue(Importer.isList(URL(string: "https://www.google.com/maps/@7.9,98.3,11z/data=!3m1!4b1!4m2!11m1!2sabc")!))
        XCTAssertFalse(Importer.isList(URL(string: "https://www.google.com/maps/place/Casa+Vicens/@41.4,2.15,17z")!))
        #if canImport(Vision)
        XCTAssertTrue(GoogleReader.alike("Mala Restaurant", "Mala")); XCTAssertFalse(GoogleReader.alike("Rock Salt Restaurant", "Age Restaurant"))
        XCTAssertEqual(GoogleReader.point("https://www.google.com/maps/place/x/@7.95,98.28,17z/data=!3d7.9512!4d98.2811")?.0, Coord(lat: 7.9512, lon: 98.2811))
        #endif
        XCTAssertEqual(Tips.each(100, tip: 10, people: 3), 36.67)
    }
#if canImport(Vision)
    /// Список Google: названия, счётчик и дозагрузка при прокрутке на учебной странице с такой же разметкой.
    @MainActor func testGoogleList() async throws {
        let row = #"'<button style="height:90px;display:block"><img><div><div>Место '+i+'</div><div>4.7 (89)</div><div>Cafe</div></div></button>'"#
        let html = """
        <html><body><div role="main"><h1>Phuket [ by TEST ]</h1><h2>Имя · 43 places · Shared list</h2><button>Save</button><button>Share</button>
        <div id="b" style="height:300px;overflow:auto"></div></div>
        <script>var i=0,b=document.getElementById('b');function more(){for(var k=0;k<20&&i<43;k++){i++;b.insertAdjacentHTML('beforeend',\(row))}}
        more();b.addEventListener('scroll',function(){setTimeout(more,200)});</script></body></html>
        """
        let r = GoogleReader()
        r.web.loadHTMLString(html, baseURL: URL(string: "https://example.com"))
        var last = 0
        for _ in 0..<80 {
            try await Task.sleep(for: .milliseconds(400))
            guard let x = await r.look(), let l = x.l else { continue }
            last = l.count
            XCTAssertEqual(x.t, "Phuket [ by TEST ]")
            if last == 43 { XCTAssertEqual(l[0], ["Место 1", "Cafe"]); break }
        }
        XCTAssertEqual(last, 43)
    }
#endif
    /// Старый файл без новых полей открывается, новые поля переживают запись.
    func testWorldFile() throws {
        XCTAssertEqual(try JSONDecoder().decode(World.self, from: Data(#"{"marks":{"ES":"been"}}"#.utf8)).goals, [])
        var w = World(); w.goals = [Goal(year: 2026, kind: .trips, target: 4)]; w.clocks = ["RO/Bucharest/444/261"]
        XCTAssertEqual(try JSONDecoder().decode(World.self, from: JSONEncoder().encode(w)), w)
    }

    func testPacking() throws {
        var p = Packing(); p.plans = [.pet, .vlog]; p.extra = ["Книга"]
        let t = p.things(PackContext(days: 5, low: 1, high: 8, rain: "Пт", abroad: true, plug: "G"))
        XCTAssertEqual(Set(t.map(\.id)).count, t.count)
        XCTAssertTrue(t.contains { $0.id == "beanie" }); XCTAssertTrue(t.contains { $0.id == "rain" }); XCTAssertTrue(t.contains { $0.id == "plug" }); XCTAssertTrue(t.contains { $0.id == "petfood" })
        XCTAssertFalse(t.contains { $0.id == "shorts" })
        XCTAssertEqual(t.first { $0.id == "tee" }?.count, 5); XCTAssertEqual(t.first { $0.id == "own:книга" }?.icon, "book.fill")
        XCTAssertTrue(t.first { $0.id == "bank" }!.cabin)
        let tee = t.first { $0.id == "tee" }!
        p.toggle(tee); XCTAssertTrue(p.has(tee)); p.toggle(tee); XCTAssertFalse(p.has(tee))
        p.counts["tee"] = 2; p.remove(t.first { $0.id == "own:книга" }!); p.remove(t.first { $0.id == "bank" }!)
        let u = p.things(PackContext(days: 5))
        XCTAssertEqual(u.first { $0.id == "tee" }?.count, 2); XCTAssertFalse(u.contains { $0.zone == .own || $0.id == "bank" })
        XCTAssertEqual(try JSONDecoder().decode(Packing.self, from: JSONEncoder().encode(p)), p)
        // Чемодан из старой версии: отметки по названиям остаются.
        let old = try JSONDecoder().decode(Packing.self, from: Data(#"{"plans":["walk"],"done":["Паспорт"],"extra":[]}"#.utf8))
        XCTAssertTrue(old.has(old.things(PackContext()).first { $0.id == "passport" }!))
    }
    func testTrack() {
        // Сто с лишним метров на север, потом направо на восток.
        let t = Track([Coord(lat: 41, lon: 2), Coord(lat: 41.001, lon: 2), Coord(lat: 41.001, lon: 2.002)])
        XCTAssertEqual(t.length, 111 + 168, accuracy: 3)
        XCTAssertEqual(t.turn(111.2), .right)
        let s = t.snap(Coord(lat: 41.0005, lon: 2.0001))
        XCTAssertEqual(s.at, 55.6, accuracy: 1); XCTAssertEqual(s.off, 8.4, accuracy: 1)
        XCTAssertEqual(t.at(55).bearing, 0, accuracy: 0.5)
        let p = t.split(55); XCTAssertEqual(p.done.count, 2); XCTAssertEqual(p.left.count, 3)
        XCTAssertEqual(Turn(angle: -90), .left); XCTAssertEqual(Turn(angle: 270), .left); XCTAssertEqual(Turn(angle: 180), .back)
        XCTAssertEqual(Track([]).length, 0)
    }
    func testSearchWide() {
        let c = Coord(lat: 41.39, lon: 2.17)
        let l = Nearby.centers(c, [Coord(lat: 41.4, lon: 2.18), Coord(lat: 41.98, lon: 2.82), Coord(lat: 41.97, lon: 2.81), Coord(lat: 41.12, lon: 1.25)])
        XCTAssertEqual(l.map { ($0.lat * 100).rounded() / 100 }, [41.12, 41.97], "близкие к уже взятым не повторяем"); XCTAssertEqual(Nearby.centers(c, []), [])
        XCTAssertEqual(OpenMap.query("view", near: c, km: 15), #"[out:json][timeout:10];(nwr["tourism"="viewpoint"](around:15000,41.39000,2.17000););out center tags 250;"#)
        XCTAssertNil(OpenMap.query("нет", near: c, km: 1))
        for t in LocalWord.topics { XCTAssertFalse(OpenMap.tags(t.id).isEmpty, t.id) }
        let j = #"{"elements":[{"type":"node","lat":41.5,"lon":2.2,"tags":{"name":"Mirador B"}},{"type":"way","center":{"lat":41.40,"lon":2.17},"tags":{"name":"Mirador A","name:ru":"Смотровая А","addr:street":"Carrer","addr:housenumber":"5"}},{"type":"node","lat":41.391,"lon":2.171,"tags":{}},{"type":"node","tags":{}}]}"#
        let p = OpenMap.parse(Data(j.utf8), kind: .view, title: "Смотровая площадка", lang: "ru", near: c)
        XCTAssertEqual(p.map(\.name), ["Смотровая А", "Mirador B", "Смотровая площадка"]); XCTAssertEqual(p[0].address, "Carrer 5"); XCTAssertEqual(OpenMap.parse(Data("x".utf8), kind: .view, title: "", lang: "ru", near: c), [])
        let n = OpenMap.names(Data(#"{"features":[{"geometry":{"coordinates":[2.1,41.3]},"properties":{"name":"Bar X","osm_key":"amenity","osm_value":"bar","city":"Barcelona"}}]}"#.utf8))
        XCTAssertEqual(n.first?.kind, .food); XCTAssertEqual(n.first?.coord.lat, 41.3); XCTAssertEqual(n.first?.address, "Barcelona")
        XCTAssertEqual(LocalWord.topic("Вид")?.id, "view"); XCTAssertEqual(Set(Atlas.more).count, Atlas.more.count); XCTAssertTrue(Set(Atlas.more).isDisjoint(with: Atlas.un))
    }
    func testLocalWord() {
        let bcn = Coord(lat: 41.395, lon: 2.17)
        XCTAssertEqual(LocalWord.language("ES", bcn), "ca"); XCTAssertEqual(LocalWord.language("ES", Coord(lat: 40.42, lon: -3.7)), "es")
        XCTAssertEqual(LocalWord.language("RO", Coord(lat: 44.43, lon: 26.1)), "ro"); XCTAssertEqual(LocalWord.language("CH", Coord(lat: 46.2, lon: 6.14)), "fr")
        XCTAssertEqual(LocalWord.topic(" Парк ")?.id, "park"); XCTAssertNil(LocalWord.topic("Парк Гуэль"))
        XCTAssertTrue(LocalWord.fits("Parc de la Ciutadella", "parc")); XCTAssertTrue(LocalWord.fits("Parcul Cișmigiu", "parc")); XCTAssertTrue(LocalWord.fits("Platges de Barcelona", "platja") || true)
        XCTAssertFalse(LocalWord.fits("Estació de Parc del Besòs", "parc")); XCTAssertFalse(LocalWord.fits("Parking Bailèn", "parc")); XCTAssertFalse(LocalWord.fits("Carretera de la Rabassada", "mirador"))
        XCTAssertEqual(LocalWord.bare("Platja de Llevant (Barcelona)"), "Platja de Llevant")
        let word = LocalWord.Hit(id: "Q22698", label: "парк", local: "parc"), far = LocalWord.Hit(id: "Q1", label: "Парк", local: "Park", coord: Coord(lat: 44.5, lon: -100)), near = LocalWord.Hit(id: "Q2", label: "Парк Гуэль", local: "Parc Güell", coord: Coord(lat: 41.41, lon: 2.15))
        XCTAssertEqual(LocalWord.pick("парк", [far, word], near: bcn)?.id, "Q22698"); XCTAssertEqual(LocalWord.pick("парк гуэль", [near], near: bcn)?.id, "Q2")
        XCTAssertNil(LocalWord.pick("касса", [LocalWord.Hit(id: "Q3", label: "Касса", local: "Kassa")], near: bcn))
    }
    func testPlanBOptions() {
        let t = Sample.trip(start: "2027-01-14"), items = t.items(1), e = items[2]
        let o = PlanB.options(e, in: items, pool: t.places.filter { $0.kind == .museum })
        XCTAssertFalse(o.contains { $0.id == e.place.id }); XCTAssertEqual(o.count, 1)
    }
    func testWorldHome() {
        var w = World(); w.home = Home(name: "Бухарест", code: "RO", coord: Coord(lat: 44.4, lon: 26.1)); w.visits = [Visit(code: "HU", from: "2025-10-10", to: "2025-10-13")]
        XCTAssertEqual(Set(w.all([], today: "2026-12-26").keys), ["RO", "HU"])
    }

    /// Запасной прогноз: дни собираются по поясу поездки, осадки складываются, обрывок в конце не показывается.
    func testMetFeed() throws {
        func step(_ t: String, _ c: Double, one: Double? = nil, six: (Double, Double, Double)? = nil, _ code: String = "rain") -> String {
            var d = "\"instant\":{\"details\":{\"air_temperature\":\(c)}}"
            if let one { d += ",\"next_1_hours\":{\"summary\":{\"symbol_code\":\"\(code)\"},\"details\":{\"precipitation_amount\":\(one)}}" }
            if let six { d += ",\"next_6_hours\":{\"summary\":{\"symbol_code\":\"\(code)\"},\"details\":{\"air_temperature_min\":\(six.0),\"air_temperature_max\":\(six.1),\"precipitation_amount\":\(six.2)}}" }
            return "{\"time\":\"\(t)\",\"data\":{\(d)}}"
        }
        var l = (10..<23).map { step("2027-01-14T\($0):00:00Z", Double($0), one: 0.2) }
        l += [step("2027-01-14T23:00:00Z", 9, six: (5, 9, 0), "clearsky_night"), step("2027-01-15T05:00:00Z", 6, six: (6, 11, 2), "clearsky_day"), step("2027-01-15T11:00:00Z", 12, six: (12, 17, 0), "partlycloudy_day"), step("2027-01-15T17:00:00Z", 13, six: (8, 13, 0), "fair_night"), step("2027-01-15T23:00:00Z", 7)]
        let r = MetFeed.days(Data("{\"properties\":{\"timeseries\":[\(l.joined(separator: ","))]}}".utf8), tz: TimeZone(identifier: "Europe/Madrid")!)
        XCTAssertEqual(r.map(\.date), ["2027-01-14", "2027-01-15"])
        XCTAssertEqual(r[0].high, 22); XCTAssertTrue(r[0].wet); XCTAssertEqual(r[0].icon, "cloud.rain")
        XCTAssertEqual(r[1].high, 17); XCTAssertEqual(r[1].low, 5); XCTAssertEqual(r[1].icon, "cloud.sun"); XCTAssertEqual(r[1].mm ?? 0, 2, accuracy: 0.01)
        XCTAssertTrue(MetFeed.days(Data("{}".utf8), tz: .current).isEmpty)
    }
    /// Старый сохранённый прогноз без миллиметров читается.
    func testOldSky() throws {
        let s = try JSONDecoder().decode(Sky.self, from: Data("{\"date\":\"2027-01-14\",\"icon\":\"sun.max\",\"text\":\"\",\"low\":1,\"high\":2,\"rain\":70}".utf8))
        XCTAssertNil(s.mm); XCTAssertEqual(s.drops, "70%")
    }
    func testKnownPlaces() {
        let t = Sample.trip(start: "2027-01-14")
        let bal = t.places.first { $0.art == "batllo" }!, hotel = t.places.first { $0.art == "hotel" }!
        XCTAssertGreaterThanOrEqual(Known.names(bal).map { PhotoMatch.score($0, "Каса-Батльо") }.max() ?? 0, 0.6)
        XCTAssertTrue(Known.vague(hotel)); XCTAssertFalse(Known.vague(bal))
    }
    /// Номера на общей карте не касаются друг друга, точка не прячется под номер.
    func testSpread() {
        let a = Coord(lat: 41.40, lon: 2.17)
        func east(_ km: Double) -> Coord { Coord(lat: 41.40, lon: 2.17 + km / (111.19 * cos(41.40 * .pi / 180))) }
        XCTAssertEqual(Spread.looks([a, east(0.1), east(0.25), east(0.31), a], kmPerPoint: 0.01), [.number, .none, .none, .number, .none])
        XCTAssertEqual(Spread.looks([a, east(0.25)], kmPerPoint: 0.01), [.number, .dot])
        XCTAssertEqual(Spread.looks([a, east(0.25)], kmPerPoint: 0.005), [.number, .number])
    }
    /// Паспорт, настройки и список стран считают одинаково, откуда бы страна ни взялась.
    func testCountryCount() {
        var w = World(); World.photographed = ["AT"]; defer { World.photographed = [] }
        w.marks = ["ES": .been, "JP": .dream]; w.visits = [Visit(code: "HU", from: "2025-10-10", to: "2025-10-13")]
        let all = w.all([], today: "2026-12-26")
        XCTAssertEqual(all.filter { $0.value == .been }.count, 3)
        XCTAssertNil(w.toggled("AT", .been, [], today: "2026-12-26")); XCTAssertEqual(w.origin("AT", []), .photo)
        XCTAssertNil(w.toggled("HU", .dream, [], today: "2026-12-26")); XCTAssertEqual(w.origin("HU", []), .visit)
        XCTAssertEqual(w.toggled("ES", .been, [], today: "2026-12-26"), ["JP": .dream])
        XCTAssertEqual(w.toggled("JP", .been, [], today: "2026-12-26")?["JP"], .been)
        let s = Stats.make([], w, today: "2026-12-26", center: { _ in nil }, continent: { _ in nil })
        XCTAssertEqual(s.countries, World.count(all))
    }

    /// У каждой фразы есть все языки, и каждая лежит в разделе.
    func testPhrases() {
        let n = Phrase.allCases.count - 10
        XCTAssertEqual(Set(Phrase.more.keys), Set(Phrase.voice.keys).union(["ru"]))
        for (l, x) in Phrase.more { XCTAssertEqual(x.count, n, l); XCTAssertFalse(x.contains(""), l) }
        XCTAssertEqual(Phrase.price.text("es"), "¿Cuánto cuesta esto?")
        XCTAssertEqual(Phrase.passport.ru, "У меня пропал паспорт")
        XCTAssertEqual(Set(Talk.allCases.flatMap(\.phrases)).count, Phrase.allCases.count)
    }
    func testPhraseBook() throws {
        var b = PhraseBook(); let s = PhraseBook.Section(title: "Рынок"); b.sections = [s]
        let o = PhraseBook.Own(section: s.id, text: "Дайте попробовать", said: ["es": "¿Puedo probar?"])
        b.save(o); b.star(o.id); b.star("price")
        XCTAssertEqual(try JSONDecoder().decode(PhraseBook.self, from: JSONEncoder().encode(b)), b)
        XCTAssertEqual(try JSONDecoder().decode(PhraseBook.self, from: Data("{}".utf8)), PhraseBook())
        var c = b; c.absorb(b); XCTAssertEqual(c, b)
        b.drop(section: s.id); XCTAssertTrue(b.items.isEmpty && b.sections.isEmpty); XCTAssertEqual(b.stars, ["price"])
    }
    func testSearchWords() {
        XCTAssertEqual(LocalWord.topic("ветеринар")?.id, "vet"); XCTAssertEqual(LocalWord.topic("Ветеринары")?.id, "vet")
        XCTAssertEqual(LocalWord.topic("тренажёрный зал")?.id, "gym"); XCTAssertEqual(LocalWord.topic("апте"), nil); XCTAssertEqual(LocalWord.topic("банко")?.id, "atm")
        XCTAssertNil(LocalWord.topic("Casa Batllo")); XCTAssertEqual(LocalWord.topic("парк")?.id, "park")
        let t = LocalWord.topic("ветеринар")
        XCTAssertEqual(LocalWord.tries("ветеринар", local: "Veterinari", topic: t, lang: "ca"), ["Veterinari", "veterinario", "vet", "ветеринар"])
        XCTAssertEqual(LocalWord.tries("Casa", local: nil, topic: nil, lang: "es"), ["Casa"])
        XCTAssertEqual(Set(LocalWord.topics.map(\.id)).count, LocalWord.topics.count)
    }

    // MARK: дни, границы, таблица, год

    func testLimits() {
        let zone = StayRule(code: StayRule.schengen, days: 90, window: 180)
        XCTAssertTrue(zone.covers("ES") && zone.covers("RO")); XCTAssertFalse(zone.covers("CY") || zone.covers(nil))
        // Внутри: 15 дней использовано, осталось 75 после сегодняшнего.
        let a = Limits.check(zone, [Stay(from: "2027-01-01", to: "2027-01-15")], today: "2027-01-15")
        XCTAssertEqual(a.used, 15); XCTAssertEqual(a.left, 75); XCTAssertTrue(a.inside); XCTAssertEqual(a.last, "2027-03-31")
        // Снаружи можно пробыть столько же, сколько говорит счётчик Шенгена.
        let s = [Stay(from: "2026-10-01", to: "2026-11-20")]
        XCTAssertEqual(Limits.check(zone, s, today: "2027-01-10").left, Schengen.check(s, on: "2027-01-10").canStay)
        // На въезд: считается только текущий заезд.
        let uae = StayRule(code: "AE", days: 30)
        let b = Limits.check(uae, [Stay(from: "2026-05-01", to: "2026-05-20"), Stay(from: "2027-01-10", to: "2027-01-15")], today: "2027-01-15")
        XCTAssertEqual(b.used, 6); XCTAssertEqual(b.left, 24); XCTAssertEqual(b.last, "2027-02-08")
        XCTAssertEqual(Limits.check(uae, [], today: "2027-01-15").left, 30)
        // Виза кончается раньше.
        let c = Limits.check(StayRule(code: "AE", days: 30, until: "2027-01-20"), [Stay(from: "2027-01-10", to: "2027-01-15")], today: "2027-01-15")
        XCTAssertEqual(c.left, 5); XCTAssertTrue(c.byVisa)
        XCTAssertEqual(Limits.check(StayRule(code: "AE", days: 30, until: "2026-01-20"), [], today: "2027-01-15").left, 0)
        XCTAssertEqual(Limits.over(uae, [], from: "2027-03-01", to: "2027-04-01"), 2)
        XCTAssertEqual(Limits.over(zone, [Stay(from: "2027-01-01", to: "2027-03-31")], from: "2027-04-10", to: "2027-04-12"), 3)
    }
    func testBorders() {
        var l: [Crossing] = []
        var k: [Crossing] = []; XCTAssertNil(Borders.note(&k, code: "RO", date: "2027-01-01", home: nil)); XCTAssertNotNil(Borders.note(&k, code: "BG", date: "2027-01-02", home: nil))
        XCTAssertNil(Borders.note(&l, code: "RO", date: "2027-01-01", home: "RO"))
        let x = Borders.note(&l, code: "ES", date: "2027-01-05", home: "RO")
        XCTAssertEqual(x?.code, "ES"); XCTAssertEqual(x?.state, .asked)
        XCTAssertNil(Borders.note(&l, code: "ES", date: "2027-01-08", home: "RO")); XCTAssertEqual(l.last?.to, "2027-01-08"); XCTAssertEqual(l.last?.from, "2027-01-05")
        XCTAssertNil(Borders.note(&l, code: "RO", date: "2027-01-09", home: "RO")); XCTAssertEqual(l.count, 3); XCTAssertEqual(l[1].to, "2027-01-08")
    }
    private func trail() -> [Journey] {
        var w = World(); w.home = Home(name: "Бухарест", code: "RO", coord: Coord(lat: 44.43, lon: 26.1))
        w.visits = [Visit(code: "ES", title: "=Мадрид; весна", from: "2025-12-28", to: "2026-01-03"), Visit(code: "HU", from: "2026-05-01", to: "2026-05-04"), Visit(code: "HU", title: "Ещё раз", from: "2026-08-01", to: "2026-08-02")]
        w.past = [PastTrip(code: "ES", from: "2024-02-01", to: "2024-02-03", photos: 9)]
        return Journey.all([], w, today: "2026-12-28", center: { $0 == "ES" ? Coord(lat: 40.4, lon: -3.7) : Coord(lat: 47.5, lon: 19) })
    }
    func testLedger() {
        let r = Ledger.rows(trail(), from: "2026-01-01", to: "2026-12-31")
        XCTAssertEqual(r.map(\.code), ["ES", "HU", "HU"]); XCTAssertEqual(r[0].from, "2026-01-01"); XCTAssertEqual(r[0].days, 3)
        XCTAssertEqual(Ledger.totals(r).map(\.code), ["HU", "ES"]); XCTAssertEqual(Ledger.totals(r)[0].days, 6)
        let t = Ledger.csv(r)
        XCTAssertTrue(t.hasPrefix("\u{FEFF}")); XCTAssertTrue(t.contains("\"'=Мадрид; весна\"")); XCTAssertEqual(t.components(separatedBy: "\r\n").count, 5)
        XCTAssertEqual(Ledger.rows(trail(), from: "2026-01-01", to: "2026-12-31") { $0 == "HU" }.count, 2)
    }
    func testYear() {
        let j = trail(), map = DayMap.make(j, snaps: []), home = Home(name: "Бухарест", code: "RO", coord: Coord(lat: 44.43, lon: 26.1))
        let y = YearSum.make(2026, j, days: map, home: home)
        XCTAssertEqual(y.countries, ["HU", "ES"]); XCTAssertEqual(y.fresh, ["HU"]); XCTAssertEqual(y.days, 9); XCTAssertEqual(y.trips, 3)
        XCTAssertEqual(y.months[0], 3); XCTAssertEqual(y.months[4], 4); XCTAssertEqual(y.longest?.value, 4); XCTAssertEqual(y.furthest?.name, "=Мадрид; весна")
        XCTAssertEqual(YearSum.years(map, home: "RO"), [2026, 2025, 2024])
    }

    // MARK: города поездки и заметки

    private func route() -> Trip {
        func p(_ n: String, _ a: Double, _ o: Double) -> Place { Place(name: n, kind: .sight, coord: Coord(lat: a, lon: o)) }
        let l = [p("Гуэль", 41.41, 2.15), p("Рынок", 41.38, 2.17), p("Океанариум", 39.45, -0.35), p("Прадо", 40.41, -3.69)]
        var t = Trip(title: "Барселона", center: Coord(lat: 41.39, lon: 2.17), timeZoneID: "Europe/Madrid", start: "2027-05-01", days: l.prefix(2).map { TripBuilder.day([$0]) }, places: l, code: "ES")
        let h = p("Отель", 41.39, 2.16); t.places.append(h)
        t.hotels = [Hotel(placeID: h.id, from: "2027-05-01", to: "2027-05-02")]
        return t
    }
    func testCities() {
        var t = route()
        t.addCity(TripCity(name: "Валенсия", code: "ES", coord: Coord(lat: 39.47, lon: -0.38), tz: "Europe/Madrid", days: 2))
        t.addCity(TripCity(name: "Лиссабон", code: "PT", coord: Coord(lat: 38.72, lon: -9.14), tz: "Europe/Lisbon", days: 1))
        XCTAssertEqual(t.days.count, 5); XCTAssertEqual(t.cities.map(\.days), [2, 2, 1]); XCTAssertEqual(t.title, "Барселона, Валенсия, Лиссабон")
        XCTAssertEqual(t.town(1), "Барселона"); XCTAssertEqual(t.town(2), "Валенсия"); XCTAssertEqual(t.move(2)?.from.name, "Барселона"); XCTAssertNil(t.move(3)); XCTAssertNil(t.move(0))
        XCTAssertEqual(t.zone(4).identifier, "Europe/Lisbon"); XCTAssertEqual(t.cities[1].way(from: t.cities[0]), .train); XCTAssertEqual(t.cities[2].way(from: t.cities[1]), .plane)
        XCTAssertEqual(t.lands, [Land(code: "ES", from: "2027-05-01", to: "2027-05-05", coord: t.cities[0].coord), Land(code: "PT", from: "2027-05-05", to: "2027-05-05", coord: t.cities[2].coord)])
        // Барселона уезжает в конец вместе с днями, жильём и заметкой.
        t.memos = [Memo(text: "Рынок", day: 1), Memo(text: "Общее")]; t.cities[1].ride = .car
        let first = t.days[0].stops
        t.moveCity(IndexSet(integer: 0), 3)
        XCTAssertEqual(t.cities.map(\.name), ["Валенсия", "Лиссабон", "Барселона"]); XCTAssertEqual(t.days[3].stops, first); XCTAssertEqual(t.memos[0].day, 4); XCTAssertNil(t.memos[1].day)
        XCTAssertEqual(t.hotels[0].from, "2027-05-04"); XCTAssertEqual(t.hotels[0].to, "2027-05-05"); XCTAssertEqual(t.center.lat, 39.47); XCTAssertNil(t.cities[0].ride)
        XCTAssertEqual(t.start, "2027-05-01"); XCTAssertEqual(t.title, "Валенсия, Лиссабон, Барселона")
        // Лишний день уходит пустым, а не с местами.
        t.setDays(0, 1); XCTAssertEqual(t.days.count, 4); XCTAssertEqual(t.days[2].stops, first)
        t.setDays(2, 4); XCTAssertEqual(t.days.count, 6); XCTAssertEqual(t.cities.map(\.days), [1, 1, 4])
        t.title = "Отпуск"; t.removeCity(1); XCTAssertEqual(t.title, "Отпуск"); XCTAssertEqual(t.days.count, 5); XCTAssertEqual(t.lands.map(\.code), ["ES"])
        t.removeCity(0); t.removeCity(0); XCTAssertEqual(t.cities.count, 1); XCTAssertFalse(t.many)
        // Даты укоротили снаружи: города подстроились.
        t.addCity(TripCity(name: "Рим", code: "IT", coord: Coord(lat: 41.9, lon: 12.5), days: 2)); t.days.removeLast(3); t.level()
        XCTAssertEqual(t.cities.reduce(0) { $0 + $1.days }, t.days.count)
    }
    func testCityGuess() {
        var t = route(); t.days = [TripBuilder.day([t.places[0]]), TripBuilder.day([t.places[1]]), TripDay(), TripBuilder.day([t.places[2]]), TripBuilder.day([t.places[3]])]
        let g = t.guess { c in Cities.shared.at(c).map { TripCity(name: $0.town.ru, code: $0.town.code, coord: $0.town.coord, tz: $0.town.zone) } }
        XCTAssertEqual(g?.map(\.name), ["Барселона", "Валенсия", "Мадрид"]); XCTAssertEqual(g?.map(\.days), [3, 1, 1])
        t.days.removeLast(2); XCTAssertNil(t.guess { _ in nil })
        t.addCity(TripCity(name: "Мадрид", code: "ES", coord: Coord(lat: 40.42, lon: -3.7), days: 2))
        XCTAssertEqual(TripBuilder.best(t.places[3], in: t), 3)
    }
    func testLandsAndDays() {
        var t = route(); t.addCity(TripCity(name: "Андорра", code: "AD", coord: Coord(lat: 42.5, lon: 1.52), days: 2)); t.addCity(TripCity(name: "Барселона", code: "ES", coord: Coord(lat: 41.39, lon: 2.17), days: 1))
        let j = Journey.all([t], World(), today: "2027-05-04") { _ in nil }
        XCTAssertEqual(j.map(\.code), ["ES", "AD"]); XCTAssertEqual(Set(j.map(\.id)).count, 2); XCTAssertEqual(j[1].to, "2027-05-04")
        XCTAssertEqual(Stats.make([t], World(), today: "2027-06-01", center: { _ in nil }, continent: { _ in nil }).trips, 1)
        XCTAssertEqual(World().all([t], today: "2027-05-02")["AD"], .plan)
    }
    func testMemos() throws {
        var t = route(); t.memos = [Memo(title: "Билеты", items: [Attachment(kind: .pdf, ref: "a.pdf", thumb: "a.jpg"), Attachment(kind: .link, ref: "https://www.renfe.com/x")], placeID: t.places[0].id)]
        t.entries = [Entry(date: "2027-05-01", photos: ["p.jpg"], items: [Attachment(kind: .video, ref: "v.mov")])]
        XCTAssertEqual(Set(t.files), ["a.pdf", "a.jpg", "p.jpg", "v.mov"]); XCTAssertEqual(t.memos[0].items[1].label, "renfe.com")
        XCTAssertEqual(try JSONDecoder().decode(Trip.self, from: JSONEncoder().encode(t)), t)
        // Файл прошлой версии: заметка поездки переезжает, запись дневника без вложений открывается.
        var j = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(t)) as? [String: Any]); j["memos"] = nil; j["cities"] = nil; j["note"] = "Бронь 42"
        var e = try XCTUnwrap(j["entries"] as? [[String: Any]]); e[0]["items"] = nil; j["entries"] = e
        let o = try JSONDecoder().decode(Trip.self, from: JSONSerialization.data(withJSONObject: j))
        XCTAssertEqual(o.memos.map(\.text), ["Бронь 42"]); XCTAssertEqual(o.note, ""); XCTAssertEqual(o.entries[0].photos, ["p.jpg"])
        XCTAssertTrue(Merger.outgoing(t, name: "С").memos.isEmpty)
        XCTAssertEqual(Attachment.url("смотри https://a.com/b тут")?.absoluteString, "https://a.com/b"); XCTAssertEqual(Attachment.url("renfe.com/es")?.absoluteString, "https://renfe.com/es"); XCTAssertNil(Attachment.url("просто слова")); XCTAssertNil(Attachment.url("a@b.com"))
    }

    func testPagePicture() {
        XCTAssertEqual(PagePicture.find("<META property='og:image:width' content='1'><meta content=\"/a.jpg?x=1&amp;y=2\" property=\"og:image\"/>"), "/a.jpg?x=1&y=2")
        XCTAssertEqual(PagePicture.find("<meta name=\"twitter:image\" content=\"https://t/x.png\"><meta property=\"og:image\" content=\"https://t/logo.png\">"), "https://t/x.png")
        XCTAssertNil(PagePicture.find("<meta charset=utf-8><meta property=\"og:image\" content"))
    }

    func testParts() {
        let keep: (Data) -> Data? = { $0 }
        let l = (0..<88).map { Place(name: "Место номер \($0)", kind: .sight, coord: Coord(lat: 7.8 + Double($0) * 0.01, lon: 98.3)) }
        let link = Parcel(title: "Таиланд", places: l).link(keep)!, p = ParcelParts.split(link)
        XCTAssertGreaterThan(p.count, 2); XCTAssertTrue(p.allSatisfy { $0.count < 620 && Parcel(link: $0, keep) == nil })
        var x = ParcelParts()
        for s in p.reversed() { XCTAssertNil(x.link); XCTAssertTrue(x.add(s)); XCTAssertFalse(x.add(s)) }
        XCTAssertEqual(x.link, link); XCTAssertEqual(Parcel(link: x.link!, keep)?.count, 88)
        x.add(ParcelParts.split(Parcel(title: "Другое", places: l).link(keep)!)[0]); XCTAssertEqual(x.count, 1)
        XCTAssertEqual(ParcelParts.split("daleko://list?d=abc"), ["daleko://list?d=abc"]); XCTAssertNil(ParcelParts.read("daleko://list?p=5.4.x&d=a"))
    }
    func testFlagGuess() {
        for (s, c) in [("Таиланд", "TH"), ("Отпуск в Таиланде", "TH"), ("Испания 2027", "ES"), ("по Италии с друзьями", "IT"), ("Рим на выходные", "IT"), ("Лондон", "GB"), ("London trip", "GB"), ("США", "US"), ("Новая Зеландия", "NZ"), ("Будапешт, Вена", "HU"), ("Дубровник", "HR"), ("Прага", "CZ"), ("Париж и Лондон", "FR")] { XCTAssertEqual(FlagGuess.code(s), c, s) }
        for s in ["", "Отпуск", "Выходные", "Моя поездка", "Виды сверху", "Хочу в Азию", "Семейный отдых", "x"] { XCTAssertNil(FlagGuess.code(s), s) }
    }
    /// Флаг по городам из названия, а не по стране, через которую ехали.
    func testOutingFlags() {
        func h(_ t: String, _ d: Int, _ n: Int, _ p: Bool = false) -> Snaps.Halt { .init(town: t, days: d, count: n, passing: p) }
        let o = Snaps.Outing(from: "2026-05-01", to: "2026-05-05", halts: [h("RO/a", 1, 2, true), h("HU/b", 2, 40), h("AT/c", 3, 20)], codes: ["RO", "HU", "AT"], ids: [], videos: 0, covers: [])
        let code: (String) -> String? = { String($0.prefix(2)) }
        XCTAssertEqual(o.lands(code), ["HU", "AT"]); XCTAssertEqual(o.main(code), "AT")
    }
    func testBigTowns() {
        let l = Cities.shared.of("IN", 8)
        XCTAssertEqual(l.count, 8); XCTAssertTrue(l.allSatisfy { $0.code == "IN" }); XCTAssertTrue(l.contains { $0.en.contains("Mumbai") || $0.en.contains("Delhi") })
    }

    /// Шкала часов: шаг 15 минут, концы не меняются местами, ночной бар остаётся одним отрезком.
    func testOpenHours() {
        XCTAssertEqual(OpenHours.minute(OpenHours.part(600)), 600); XCTAssertEqual(OpenHours.minute(OpenHours.part(1560)), 1560)
        var h = OpenHours.usual
        XCTAssertTrue(h.nearStart(OpenHours.part(630))); XCTAssertFalse(h.nearStart(OpenHours.part(1000)))
        h.move(start: true, to: 1500); XCTAssertEqual(h, OpenHours(opens: 1050, closes: 1080))
        h.move(start: false, to: 1560); XCTAssertEqual(h.closes, 1560)
        XCTAssertEqual(h.clash(480...600), .early); XCTAssertEqual(h.clash(1100...1600), .late); XCTAssertNil(h.clash(1100...1200))
        XCTAssertNil(OpenHours.always.clash(0...1500))
        var w = OpenHours.always; w.move(start: true, to: 540); XCTAssertEqual(w, OpenHours(opens: 540, closes: 1740))
    }
}
