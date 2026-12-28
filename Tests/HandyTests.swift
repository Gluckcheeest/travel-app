import AVFoundation
import UIKit
import XCTest
@testable import Travel

final class HandyTests: XCTestCase {
    func testWorldData() {
        XCTAssertEqual(Atlas.un.count, 193)
        XCTAssertEqual(Atlas.country(at: Coord(lat: 41.39, lon: 2.17)), "ES")
        XCTAssertEqual(Atlas.country(at: Coord(lat: 44.43, lon: 26.10)), "RO")
        XCTAssertEqual(Atlas.country(at: Coord(lat: 47.01, lon: 28.86)), "MD")
        XCTAssertEqual(Atlas.country(at: Coord(lat: 44.95, lon: 34.1)), "UA")
        XCTAssertEqual(Atlas.country(at: Coord(lat: 35.9, lon: 14.5)), "MT")
        XCTAssertNil(Atlas.country(at: Coord(lat: 30, lon: -40)))
        XCTAssertEqual(Atlas.name("ES"), "Испания")
        XCTAssertEqual(Atlas.flag("ES"), "🇪🇸")
    }
    func testSchengen() {
        XCTAssertEqual(Schengen.zone.count, 29); XCTAssertEqual(Schengen.eu.count, 27)
        let ninety = [Stay(from: "2026-10-01", to: "2026-12-29")]
        let r = Schengen.check(ninety, on: "2026-12-29")
        XCTAssertEqual(r.used, 90); XCTAssertNil(r.firstOver)
        XCTAssertEqual(Schengen.check(ninety, on: "2026-12-30").canStay, 0)
        XCTAssertEqual(Schengen.check([Stay(from: "2026-10-01", to: "2026-12-30")], on: "2026-12-30").firstOver, "2026-12-30")
        // 1 октября выпадает из окна через 180 дней: 30 марта. Дальше освобождается по дню в день.
        XCTAssertEqual(Schengen.check(ninety, on: "2027-03-29").canStay, 0)
        XCTAssertEqual(Schengen.check(ninety, on: "2027-03-30").canStay, 90)
        XCTAssertEqual(Schengen.check([], on: "2027-01-01"), .init(used: 0, firstOver: nil, canStay: 90, until: "2027-03-31"))
    }
    func testPassport() {
        XCTAssertEqual(Passport.check(issued: "2017-01-13", expires: "2027-04-17", start: "2027-01-14", end: "2027-01-18"), [.expiresEarly("2027-04-18"), .tooOld])
        XCTAssertEqual(Passport.check(issued: "2017-01-14", expires: "2027-04-18", start: "2027-01-14", end: "2027-01-18"), [])
        XCTAssertEqual(Passport.check(issued: nil, expires: "2027-01-01", start: "2027-01-14", end: "2027-01-18"), [.expired])
    }
    func testPoll() {
        let a = UUID(), b = UUID()
        var p = Poll(question: "?", options: [PollOption(title: "1"), PollOption(title: "2")])
        p.vote(a, for: p.options[0].id); p.vote(b, for: p.options[1].id)
        XCTAssertNil(p.winner)
        p.vote(b, for: p.options[0].id)
        XCTAssertEqual(p.winner?.title, "1"); XCTAssertEqual(p.options[1].votes.count, 0)
        p.vote(b, for: p.options[0].id)
        XCTAssertEqual(p.options[0].votes, [a])
    }
    func testPlanBRain() {
        let t = Sample.trip(start: "2027-01-14")
        let items = t.items(1)
        let pool = t.places.filter { PlanB.indoor.contains($0.kind) || $0.art == "music" || $0.art == "batllo" }
        let s = PlanB.swaps(items, remove: { $0.place.kind == .nature || $0.place.kind == .view }, pool: pool)
        XCTAssertEqual(s.count, 2)
        let r = PlanB.apply(s, to: items)
        XCTAssertFalse(r.contains { $0.place.kind == .nature || $0.place.kind == .view })
        XCTAssertFalse(Planner.hasConflicts(r))
        XCTAssertEqual(r.first { $0.stop.locked }?.stop.start, items.first { $0.stop.locked }?.stop.start)
    }
    func testImport() {
        let r = Importer.parse("""
        1. Casa Vicens
        • El Xampanyet
        https://www.google.com/maps/place/Sagrada+Familia/@41.40,2.17,17z/data=!3m1!4b1!4m6!3m5!1s0x0!8m2!3d41.4036299!4d2.1743558
        https://maps.apple.com/?ll=41.3851,2.1734&q=Barrio%20Gotico
        https://maps.app.goo.gl/abc123
        12
        """)
        XCTAssertEqual(r[0], .name("Casa Vicens")); XCTAssertEqual(r[1], .name("El Xampanyet"))
        XCTAssertEqual(r[2], .place("Sagrada Familia", Coord(lat: 41.4036299, lon: 2.1743558)))
        XCTAssertEqual(r[3], .place("Barrio Gotico", Coord(lat: 41.3851, lon: 2.1734)))
        XCTAssertEqual(r[4], .short(URL(string: "https://maps.app.goo.gl/abc123")!))
        XCTAssertEqual(r.count, 5)
    }
    func testMerge() throws {
        var mine = Sample.trip(start: "2027-01-14")
        let me = mine.people[0].id, anya = mine.people[1].id
        mine.polls = [Poll(question: "Ужин?", options: [PollOption(title: "A", votes: [me]), PollOption(title: "B")])]
        var file = Merger.outgoing(mine, name: "Стас")
        XCTAssertEqual(file.people[0].name, "Стас"); XCTAssertTrue(file.entries.isEmpty)
        file.polls[0].options[0].votes = []
        file.polls[0].options[1].votes = [anya]
        let p = Place(name: "Новое", kind: .cafe, coord: Coord(lat: 41.4, lon: 2.17))
        file.places.append(p); file.days[0].stops.append(Stop(placeID: p.id, start: 1300, duration: 30))
        let r = Merger.merge(mine, with: file)
        XCTAssertEqual(r.places.count, mine.places.count + 1)
        XCTAssertEqual(r.days[0].stops.count, mine.days[0].stops.count + 1)
        XCTAssertEqual(r.entries, mine.entries)
        XCTAssertEqual(r.polls[0].options.map(\.votes), [[me], [anya]])
        XCTAssertEqual(Merger.merge(r, with: file), r)
    }
    func testPastTripsFromPhotos() {
        let c: (Coord) -> String? = { $0.lat > 45 ? "HU" : $0.lat > 43 ? "RO" : "ES" }
        func s(_ d: String, _ lat: Double) -> PastFinder.Shot { .init(date: d, coord: Coord(lat: lat, lon: 0)) }
        let shots = [s("2025-01-01", 44), s("2025-02-01", 44), s("2025-03-01", 44), s("2025-03-02", 44), s("2025-05-01", 41), s("2025-05-03", 41), s("2025-05-04", 47), s("2025-09-01", 41)]
        XCTAssertEqual(PastFinder.home(shots, country: c), "RO")
        let r = PastFinder.find(shots, home: "RO", country: c)
        XCTAssertEqual(r.map(\.code), ["ES", "HU", "ES"]); XCTAssertEqual(r[0].to, "2025-05-03"); XCTAssertEqual(r[0].photos, 2)
    }
    func testSunLight() {
        let tz = TimeZone(identifier: "Europe/Madrid")!
        let s = Sun(Coord(lat: 41.39, lon: 2.17), day: DayText.date("2027-01-15", tz: tz), tz: tz)!
        XCTAssertEqual(s.golden, 17 * 60 + 2, accuracy: 4); XCTAssertEqual(s.blue, 18 * 60 + 16, accuracy: 4)
        XCTAssertEqual(s.setAzimuth, 242, accuracy: 3); XCTAssertEqual(Sun.side(s.setAzimuth), "юго-запад")
    }
    func testOldPlaceFileOpens() throws {
        let old = #"{"id":"5D0F3C1E-3B0A-4E67-9B0D-0C8D6B4F3A11","name":"A","kind":"cafe","coord":{"lat":1,"lon":2},"address":"","note":""}"#
        XCTAssertNil(try JSONDecoder().decode(Place.self, from: Data(old.utf8)).list)
    }
}

final class GuideAndVideoTests: XCTestCase {
    func testGuideAnswersFromPlan() {
        let t = Sample.trip(start: "2027-01-14"), now = DayText.date("2027-01-15", tz: t.timeZone, minute: 700)
        func a(_ q: String) -> Answer? { GuideBrain.answer(q, trip: t, now: now, sky: nil) }
        XCTAssertTrue(a("Что дальше?")!.text.contains("Музей Пикассо"))
        XCTAssertTrue(a("Где встретить закат?")!.text.contains("Бункеры Кармель"))
        XCTAssertEqual(a("Сколько могу потратить?")!.action, .budget)
        XCTAssertEqual(a("Что завтра?")!.action, .day(2))
        XCTAssertNil(a("Расскажи анекдот"))
    }
    /// Собирает настоящий ролик и проверяет длину и размер кадра.
    @MainActor func testVideo() async throws {
        let store = Store(memoryOnly: true)
        store.fixedNow = DayText.date("2027-01-16", tz: .current); store.tick()
        store.add(Sample.trip(start: "2027-01-14"))
        var t = try XCTUnwrap(store.tale("trip/\(store.trips[0].id)"))
        XCTAssertGreaterThan(t.frames.count, 0)
        t.days = Array(t.days.prefix(2))
        let film = await Film.make(t, home: Coord(lat: 44.43, lon: 26.1), marks: ["ES": .been], .init(), draft: false)
        let u = try await film.write { _ in }
        let a = AVURLAsset(url: u)
        let d = try await a.load(.duration).seconds
        XCTAssertEqual(d, film.seconds, accuracy: 0.2); XCTAssertGreaterThan(d, 9)
        let s = try await a.loadTracks(withMediaType: .video)[0].load(.naturalSize)
        XCTAssertEqual(s, CGSize(width: 1080, height: 1920))
        let g = AVAssetImageGenerator(asset: a)
        g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            for (i, sec) in [1.6, 3.2, 6.4, 8.2, 9.6, d - 0.4].enumerated() where sec < d { let c = try await g.image(at: CMTime(seconds: sec, preferredTimescale: 600)).image; try UIImage(cgImage: c).pngData()?.write(to: URL(fileURLWithPath: dir + "/video\(i).png")) }
        }
    }
}

final class GlanceTests: XCTestCase {
    func testStates() {
        let t = Sample.trip(start: "2027-01-14")
        func at(_ m: Int) -> Date { DayText.date("2027-01-15", tz: t.timeZone, minute: m) }
        let g = Outside.glance(t, now: at(970))
        guard case .wait(let s) = g.state(at: at(975)) else { return XCTFail("\(g.state(at: at(975)))") }
        XCTAssertEqual(s.name, "Бункеры Кармель"); XCTAssertEqual(s.leave, at(994))
        guard case .go = g.state(at: at(1000)) else { return XCTFail() }
        guard case .stay(let c, _) = g.state(at: at(1030)) else { return XCTFail() }
        XCTAssertEqual(c.name, "Бункеры Кармель")
        XCTAssertEqual(g.sos, "112"); XCTAssertEqual(g.time(s.start), "17:00")
        // Виджет: что крупно, что подписью и сколько дня пройдено.
        let wait = Cue(g, at: at(975)), go = Cue(g, at: at(1000)), day = g.today(at(975))
        XCTAssertEqual(wait.big, "16:34"); XCTAssertEqual(wait.name, "Бункеры Кармель"); XCTAssertEqual(wait.until, at(994)); XCTAssertFalse(wait.hurry)
        XCTAssertEqual(go.big, "17:00"); XCTAssertTrue(go.hurry)
        XCTAssertEqual(day.count, t.days[1].stops.count)
        XCTAssertEqual(g.passed(day, at(1000)) - g.passed(day, at(975)), 0.5)
        XCTAssertEqual([1, 3, 11, 22].map(Cue.days), ["1 день", "3 дня", "11 дней", "22 дня"])
        let early = Outside.glance(t, now: DayText.date("2027-01-01", tz: t.timeZone))
        guard case .before = early.state(at: DayText.date("2027-01-01", tz: t.timeZone)) else { return XCTFail() }
        XCTAssertEqual(Cue(early, at: DayText.date("2027-01-01", tz: t.timeZone)).big, "13 дней")
    }
}
