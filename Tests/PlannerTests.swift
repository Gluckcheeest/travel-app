import XCTest
@testable import Travel

final class PlannerTests: XCTestCase {
    func item(_ n: String, _ lat: Double, _ t: Int, _ d: Int, lock: Bool = false, opens: Int? = nil, closes: Int? = nil) -> Item {
        let p = Place(name: n, kind: .sight, coord: Coord(lat: lat, lon: 2.17), opens: opens, closes: closes)
        return Item(stop: Stop(placeID: p.id, start: t, duration: d, locked: lock), place: p)
    }

    func testSunBarcelona() {
        let tz = TimeZone(identifier: "Europe/Madrid")!
        let s = Sun(Coord(lat: 41.39, lon: 2.17), day: DayText.date("2027-01-15", tz: tz), tz: tz)!
        XCTAssertEqual(s.rise, 8 * 60 + 15, accuracy: 3)
        XCTAssertEqual(s.set, 17 * 60 + 45, accuracy: 3)
        XCTAssertLessThan(s.golden, s.set)
        XCTAssertNil(Sun(Coord(lat: 78, lon: 15), day: DayText.date("2027-01-15", tz: tz), tz: tz))
    }

    func testDistance() {
        XCTAssertEqual(Planner.distance(Coord(lat: 41.3851, lon: 2.1734), Coord(lat: 40.4168, lon: -3.7038)), 505, accuracy: 6)
    }

    func testConflicts() {
        let a = item("A", 41.40, 600, 60), far = item("B", 41.45, 665, 30)
        XCTAssertNotNil(Planner.conflict([a, far], 1))
        XCTAssertEqual(Planner.conflict([item("A", 41.4, 500, 30, opens: 540)], 0), .opensLater(540))
        XCTAssertEqual(Planner.conflict([item("A", 41.4, 1000, 60, closes: 1020)], 0), .closesEarlier(1020))
    }

    func testLateKeepsLocked() {
        let day = [item("A", 41.40, 600, 60), item("B", 41.401, 690, 60), item("C", 41.402, 780, 60, lock: true), item("D", 41.403, 900, 60)]
        guard case .moved(let r) = Planner.late(day, now: 620, by: 30) else { return XCTFail() }
        XCTAssertEqual(r[1].stop.start, 720)
        XCTAssertEqual(r[2].stop.start, 780)
        XCTAssertLessThan(r[1].stop.duration, 60)
        XCTAssertEqual(r[3].stop.start, 900)
        XCTAssertFalse(Planner.hasConflicts(r))
        XCTAssertEqual(Planner.late(day, now: 770, by: 30), .lockedNext("C"))
        XCTAssertEqual(Planner.late(day, now: 1000, by: 30), .nothing)
    }

    func testSettleFixesOverlap() {
        let r = Planner.settle([item("A", 41.40, 600, 60), item("B", 41.45, 610, 60)], from: 0)
        XCTAssertFalse(Planner.hasConflicts(r))
        XCTAssertEqual(r[0].stop.start, 600)
    }

    func testSlot() {
        let day = [item("A", 41.40, 540, 60), item("B", 41.401, 720, 60)]
        let p = Place(name: "N", kind: .cafe, coord: Coord(lat: 41.4005, lon: 2.17))
        let t = Planner.slot(day, for: p, duration: 60)!
        XCTAssertTrue(t >= 600 && t + 60 <= 720)
        XCTAssertGreaterThanOrEqual(Planner.slot(day, for: p, duration: 200)!, 780)
        XCTAssertNil(Planner.slot(day, for: p, duration: 900))
        XCTAssertEqual(Planner.slot([], for: p, duration: 60), 540)
    }

    func testMoment() {
        let day = [item("A", 41.40, 600, 60), item("B", 41.401, 720, 60)]
        let m = Moment(day, minute: 620)
        XCTAssertEqual(m.current?.place.name, "A")
        XCTAssertEqual(m.next?.place.name, "B")
        XCTAssertEqual(m.leaveIn, 720 - m.leg!.minutes - 620)
        XCTAssertNil(Moment(day, minute: 800).next)
        XCTAssertNil(Moment(day, minute: 500).current)
    }

    func testTripPhaseUsesTripTimeZone() {
        let t = Trip(title: "Т", center: Coord(lat: 35.6, lon: 139.7), timeZoneID: "Asia/Tokyo", start: "2027-01-15", days: [TripDay(), TripDay()])
        let utc = TimeZone(secondsFromGMT: 0)!
        XCTAssertEqual(t.phase(at: DayText.date("2027-01-14", tz: utc, minute: 16 * 60)), .during(0))
        XCTAssertEqual(t.phase(at: DayText.date("2027-01-14", tz: utc, minute: 60)), .before(1))
        XCTAssertEqual(t.phase(at: DayText.date("2027-01-17", tz: utc)), .after)
    }

    func testStoreEditAndUndo() {
        let s = Store(memoryOnly: true)
        s.addSample()
        let before = s.trip!.days[1].stops
        s.removeStop(before[0].id, day: 1)
        XCTAssertEqual(s.trip!.days[1].stops.count, before.count - 1)
        s.undo()
        XCTAssertEqual(s.trip!.days[1].stops, before)
        s.resize(start: s.trip!.start, count: 1)
        XCTAssertEqual(s.trip!.days.count, 1)
        XCTAssertGreaterThan(s.trip!.places.count, 10)
    }

    func testSampleHasNoConflicts() {
        let t = Sample.trip(start: "2027-01-14")
        for d in t.days.indices { XCTAssertFalse(Planner.hasConflicts(t.items(d)), "день \(d)") }
    }

    func testPlural() {
        XCTAssertEqual(Fmt.plural(1, "день", "дня", "дней"), "1 день")
        XCTAssertEqual(Fmt.plural(3, "день", "дня", "дней"), "3 дня")
        XCTAssertEqual(Fmt.plural(12, "день", "дня", "дней"), "12 дней")
    }
}
