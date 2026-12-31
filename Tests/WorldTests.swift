import UIKit
import XCTest
@testable import Travel

final class WorldTests: XCTestCase {
    private func p(_ n: String, _ lat: Double, _ lon: Double) -> Place { Place(name: n, kind: .sight, coord: Coord(lat: lat, lon: lon)) }

    /// Сорок оценок снимков сразу не должны останавливать остальное: раньше из-за этого пропадали фото и карта.
    func testVisionLeavesRoom() async {
        let pic = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300)).image { c in UIColor.orange.setFill(); c.fill(CGRect(x: 0, y: 0, width: 300, height: 300)); UIColor.blue.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 60, y: 60, width: 160, height: 160)) }
        let jobs = (0..<40).map { _ in Task.detached { await Heavy.see { Library.charm(pic) } } }
        let from = Date(); await Task.detached { }.value; for _ in 0..<20 { await Task.detached(priority: .utility) { }.value }
        XCTAssertLessThan(Date().timeIntervalSince(from), 1.5)
        for j in jobs { j.cancel() }
    }

    func testDataLoads() {
        XCTAssertGreaterThan(Heritage.all(.unesco).count, 1200)
        for k in Heritage.Kind.allCases { XCTAssertGreaterThan(Heritage.all(k).count, 40, k.rawValue); XCTAssertEqual(Set(Heritage.all(k).map(\.q)).count, Heritage.all(k).count) }
        XCTAssertEqual(CityGuide.all.count, 16)
        XCTAssertEqual(Regions.of("RO").count, 42)
        XCTAssertTrue(Regions.of("UA").contains { $0.i == "UA-43" })
        XCTAssertEqual(Regions.continent("ES"), "eu")
        for c in Atlas.un { XCTAssertNotNil(Regions.continent(c), c) }
    }
    func testGuidesMakeWorkingDays() {
        for g in CityGuide.all {
            let t = g.trip(start: "2027-03-01")
            XCTAssertNotNil(TimeZone(identifier: g.tz), g.city)
            for d in t.days.indices {
                let i = t.items(d)
                XCTAssertEqual(i.count, g.days[d].count)
                XCTAssertFalse(Planner.hasConflicts(i), "\(g.city) \(d + 1)")
                XCTAssertLessThan(i.last!.stop.end, 1320, "\(g.city) \(d + 1)")
                XCTAssertLessThan(Planner.totalKm(i), 45, "\(g.city) \(d + 1)")
            }
        }
    }
    func testDayBegins() {
        let a = p("A", 41.40, 2.17), b = p("B", 41.401, 2.171), c = p("C", 41.402, 2.172)
        var i = [Item(stop: Stop(placeID: a.id, start: 540, duration: 60), place: a), Item(stop: Stop(placeID: b.id, start: 660, duration: 60), place: b), Item(stop: Stop(placeID: c.id, start: 900, duration: 60, locked: true), place: c)]
        XCTAssertEqual(Planner.begin(i, at: 600)?.map(\.stop.start), [600, 720, 900])
        i[0].stop.locked = true
        XCTAssertNil(Planner.begin(i, at: 600))
    }
    func testChosenTransport() {
        let a = p("A", 41.40, 2.17), b = p("B", 41.43, 2.17)
        XCTAssertEqual(Planner.leg(a, b).mode, .transit)
        XCTAssertEqual(Planner.leg(a, b, by: .walk).mode, .walk)
        XCTAssertGreaterThan(Planner.leg(a, b, by: .walk).minutes, Planner.leg(a, b, by: .ride).minutes)
    }
    func testShelf() {
        var s = Shelf()
        let l = SpotList(title: "Рим", created: "2026-01-01"); s.lists = [l]
        XCTAssertEqual(s.add([p("A", 1, 1), p("B", 2, 2)], date: "2026-01-02") { _ in "IT" }, 2)
        XCTAssertEqual(s.add([p("A", 1, 1)], date: "2026-01-03", list: l.id) { _ in nil }, 0)
        XCTAssertEqual(s.unsorted.map(\.place.name), ["B"])
        let copy = s.duplicate(l.id, date: "2026-01-04")!
        XCTAssertEqual(s.spots(in: copy).count, 1)
        s.remove(list: l.id); s.remove(list: copy)
        XCTAssertEqual(s.spots.count, 2); XCTAssertEqual(s.unsorted.count, 2)
    }
    func testStats() {
        var w = World()
        w.home = Home(name: "Бухарест", code: "RO", coord: Coord(lat: 44.43, lon: 26.10))
        w.visits = [Visit(code: "HU", from: "2025-10-10", to: "2025-10-13"), Visit(code: "RO", from: "2025-01-01", to: "2025-01-09")]
        // Та же поездка из фото не считается второй раз.
        w.past = [PastTrip(code: "HU", from: "2025-10-11", to: "2025-10-12", photos: 5), PastTrip(code: "JP", from: "2024-04-01", to: "2024-04-02", photos: 9)]
        let s = Stats.make([], w, today: "2026-12-25", center: { ["HU": Coord(lat: 47.5, lon: 19.04), "JP": Coord(lat: 35.68, lon: 139.7), "RO": Coord(lat: 45.8, lon: 24.9)][$0] }, continent: { $0 == "JP" ? "as" : "eu" })
        XCTAssertEqual(s.countries, 3); XCTAssertEqual(s.continents, 2); XCTAssertEqual(s.trips, 3)
        XCTAssertEqual(s.days, 6); XCTAssertEqual(s.furthest?.name, Atlas.name("JP")); XCTAssertEqual(s.longest?.value, 9)
        XCTAssertGreaterThan(s.km ?? 0, 17000)
    }
    func testOldFilesOpen() throws {
        let old = #"{"marks":{"ES":"been"},"past":[],"stays":[],"euStatus":false}"#
        XCTAssertEqual(try JSONDecoder().decode(World.self, from: Data(old.utf8)).marks["ES"], .been)
        let day = #"{"stops":[{"id":"6A2A2B5E-0000-4000-8000-000000000001","placeID":"6A2A2B5E-0000-4000-8000-000000000002","start":540,"duration":60,"locked":false}]}"#
        XCTAssertNil(try JSONDecoder().decode(TripDay.self, from: Data(day.utf8)).begins)
    }
    func testHotelNight() {
        var t = Sample.trip(start: "2027-01-14")
        let p = t.places.first { $0.kind == .stay }!
        t.hotels = [Hotel(placeID: p.id, from: "2027-01-14", to: "2027-01-16"), Hotel(placeID: p.id, from: "2027-01-16", to: "2027-01-18")]
        XCTAssertEqual(t.hotel(0)?.nights, 2); XCTAssertEqual(t.hotel(2)?.from, "2027-01-16")
    }
    func testBackupRoundTrip() throws {
        let tmp = URL.temporaryDirectory, a = tmp.appending(path: "t1." + Backup.ext), dir = tmp.appending(path: "t1dir"), big = tmp.appending(path: "big.bin")
        // Больше одного куска, чтобы проверить порядок.
        let bytes = Data((0..<9_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try bytes.write(to: big)
        let h = Backup.Head(date: Date(), trips: 1, places: 2, files: 1, docs: 1), main = Data("привет".utf8)
        for pw in [nil, "секрет-12"] as [String?] {
            try Backup.write(to: a, head: h, main: main, files: [("media/x.jpg", big)], docs: [("doc/index", Data("тайна".utf8))], password: pw)
            try Backup.unpack(a, password: pw, to: dir)
            XCTAssertEqual(try Data(contentsOf: dir.appending(path: "main")), main)
            XCTAssertEqual(try Data(contentsOf: dir.appending(path: "media/x.jpg")), bytes)
            // Документы без пароля в файл не попадают.
            XCTAssertEqual(FileManager.default.fileExists(atPath: dir.appending(path: "doc/index").path), pw != nil)
        }
        XCTAssertNil(try Data(contentsOf: a).range(of: main))
        XCTAssertThrowsError(try Backup.unpack(a, password: "не тот", to: dir)) { XCTAssertEqual($0 as? Backup.Failure, .password) }
        // Обрезанный файл не принимаем.
        let cut = try Data(contentsOf: a); try cut.prefix(cut.count - 40).write(to: a)
        XCTAssertThrowsError(try Backup.unpack(a, password: "секрет-12", to: dir))
        try Data("ерунда".utf8).write(to: a)
        XCTAssertThrowsError(try Backup.head(a))
    }
    func testBackupRestore() throws {
        let one = Store(memoryOnly: true)
        one.add(Sample.trip(start: "2027-01-14"))
        one.keep([p("Башня", 48.85, 2.29)]); one.newList("Париж")
        let k = try one.pack(), dir = URL.temporaryDirectory.appending(path: "t2dir")
        try FileManager.default.createDirectory(at: dir.appending(path: "media"), withIntermediateDirectories: true)
        try k.main.write(to: dir.appending(path: "main"))
        let two = Store(memoryOnly: true)
        two.add(Trip(title: "Рим", center: Coord(lat: 41.9, lon: 12.5), timeZoneID: "Europe/Rome", start: "2027-03-01", days: [TripDay()]))
        XCTAssertTrue(two.restore(from: dir, replace: false)); XCTAssertTrue(two.restore(from: dir, replace: false))
        XCTAssertEqual(two.trips.count, 2); XCTAssertEqual(two.trip?.title, "Рим"); XCTAssertEqual(two.world.shelf.spots.count, 1); XCTAssertEqual(two.world.shelf.lists.count, 1)
        XCTAssertTrue(two.restore(from: dir, replace: true))
        XCTAssertEqual(two.trips.map(\.title), ["Барселона"])
    }
    func testMapSeam() {
        XCTAssertEqual(AtlasCard.unwrap([170, 60, -175, 60, -170, 65, 175, 66]), [170, 185, 190, 175])
        for c in Atlas.countries where c.i != "AQ" { for r in c.p { let l = AtlasCard.unwrap(r); XCTAssertLessThanOrEqual(zip(l, l.dropFirst()).map { abs($0 - $1) }.max() ?? 0, 180, c.i) } }
    }
    func testBuilder() {
        let g = CityGuide.all[0], all = g.days.flatMap { $0 }.map(g.place), s = TripBuilder.split(all.shuffled(), days: 3)
        XCTAssertEqual(s.map(\.count).reduce(0, +), all.count); XCTAssertEqual(Set(s.flatMap { $0 }.map(\.id)).count, all.count)
        for d in s {
            let items = zip(TripBuilder.day(d).stops, d).map { Item(stop: $0, place: $1) }
            XCTAssertFalse(Planner.hasConflicts(items)); XCTAssertLessThan(items.last!.stop.end, 1380)
        }
        XCTAssertEqual(TripBuilder.split([], days: 2).count, 2)
    }
    func testUndated() {
        let store = Store(memoryOnly: true)
        store.add(Sample.trip(start: "2027-01-14"))
        let p = store.trip!.places.first { $0.kind == .stay }!
        store.saveHotel(Hotel(placeID: p.id, from: "2027-01-14", to: "2027-01-18"), place: p)
        store.resize(start: Trip.someday, count: 5)
        XCTAssertTrue(store.trip!.undated); XCTAssertEqual(store.trip!.hotel(1)?.nights, 4)
        XCTAssertEqual(RuDate.range(store.trip!), "5 дней, без дат"); XCTAssertEqual(RuDate.short(store.trip!.date(ofDay: 2), store.trip!.timeZone), "День 3")
        store.resize(start: "2027-05-10", count: 3)
        XCTAssertEqual(store.trip!.hotels.map(\.to), ["2027-05-12"]); XCTAssertEqual(store.trip!.hotels.map(\.from), ["2027-05-10"])
    }
    func testUnits() {
        UserDefaults.standard.set(true, forKey: "miles"); UserDefaults.standard.set(true, forKey: "fahrenheit")
        defer { UserDefaults.standard.removeObject(forKey: "miles"); UserDefaults.standard.removeObject(forKey: "fahrenheit") }
        XCTAssertEqual(Fmt.km(10), "6,2 мили"); XCTAssertEqual(Sky.deg(20), "68°")
    }
    func testEnglish() {
        Lang.current = "en"
        defer { Lang.current = "ru" }
        XCTAssertEqual(L("До \(10) осталось \(4)"), "4 to go until 10")
        XCTAssertEqual(L("День \(2)"), "Day 2")
        XCTAssertEqual(Fmt.plural(21, L("место"), L("места"), L("мест")), "21 places")
        XCTAssertEqual(Fmt.km(3.4), "3.4 km")
        XCTAssertEqual(Heritage.all(.wonder)[2].title, "Colosseum")
        XCTAssertNotNil(GuideBrain.answer("What's the weather?", trip: Sample.trip(start: "2027-01-14"), now: Date(), sky: nil))
        for q in [L("Что дальше?"), L("Где встретить закат?"), L("Что поесть рядом?"), L("Сколько могу потратить?"), L("Что завтра?")] { XCTAssertNotNil(GuideBrain.answer(q, trip: Sample.trip(start: "2027-01-14"), now: Date(), sky: nil), q) }
    }
    func testRegionShapes() {
        for c in ["RO", "RU", "FR", "US"] { XCTAssertGreaterThan(RegionMap.paths(Regions.of(c), CGSize(width: 300, height: 300)).count, 10, c) }
    }
    /// Живая проверка дорог Apple. Без сети пропускаем.
    @MainActor func testRealRoads() async throws {
        let t = Sample.trip(start: "2027-01-14")
        let r = Roads()
        await r.load(t, first: 1)
        let log = r.book.map { "\($0.key): \($0.value.minutes) мин, \($0.value.km) км, точек \($0.value.line.count / 2)" }.sorted().joined(separator: "\n")
        if let d = ProcessInfo.processInfo.environment["SHOTS_DIR"] { try? log.write(toFile: d + "/roads.txt", atomically: true, encoding: .utf8) }
        if r.book.isEmpty { throw XCTSkip("нет ответа") }
        XCTAssertTrue(r.book.values.contains { $0.line.count > 6 })
    }
}
