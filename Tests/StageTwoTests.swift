import CryptoKit
import UIKit
import XCTest
@testable import Travel

final class StageTwoTests: XCTestCase {
    var trip: Trip {
        Trip(title: "Т", center: Coord(lat: 41.39, lon: 2.17), timeZoneID: "Europe/Madrid", start: "2027-01-14", days: Array(repeating: TripDay(), count: 4))
    }

    func testOldFileStillOpens() throws {
        let old = #"{"id":"5D0F3C1E-3B0A-4E67-9B0D-0C8D6B4F3A11","title":"Рим","country":"Италия","center":{"lat":41.9,"lon":12.5},"timeZoneID":"Europe/Rome","start":"2027-02-05","days":[{"stops":[]}],"places":[],"reminders":true,"isSample":false}"#
        let t = try JSONDecoder().decode(Trip.self, from: Data(old.utf8))
        XCTAssertEqual(t.title, "Рим")
        XCTAssertTrue(t.reminders)
        XCTAssertEqual(t.people.count, 1)
        XCTAssertEqual(try JSONDecoder().decode(Trip.self, from: JSONEncoder().encode(t)), t)
    }

    func testDailyLimitAndOneOff() {
        var t = trip
        let me = t.people[0].id
        t.budget = 500
        t.expenses = [
            Expense(title: "Отель", amount: 100, currency: "EUR", date: "2027-01-14", payer: me, split: [me], oneOff: true),
            Expense(title: "Обед", amount: 200, currency: "RON", rate: 0.2, date: "2027-01-14", payer: me, split: [me]),
            Expense(title: "Кофе", amount: 20, currency: "EUR", date: "2027-01-15", payer: me, split: [me])]
        XCTAssertEqual(Money.total(t), 160, accuracy: 0.001)
        let d = Money.today(t, day: 1)!
        XCTAssertEqual(d.limit, 120, accuracy: 0.001)
        XCTAssertEqual(d.left, 100, accuracy: 0.001)
        XCTAssertNil(Money.today(trip, day: 1))
    }

    func testDebtsSettle() {
        var t = trip
        let a = Person(name: "А"), b = Person(name: "Б"), c = Person(name: "В")
        t.people = [a, b, c]
        t.expenses = [Expense(title: "Ужин", amount: 100, currency: "EUR", date: t.start, payer: a.id, split: [a.id, b.id, c.id]),
                      Expense(title: "Такси", amount: 30, currency: "EUR", date: t.start, payer: b.id, split: [b.id, c.id])]
        XCTAssertEqual(Money.balances(t).values.reduce(0, +), 0, accuracy: 0.0001)
        let d = Money.debts(t)
        XCTAssertEqual(d.count, 2)
        t.transfers = d.map { Transfer(from: $0.from.id, to: $0.to.id, amount: $0.amount, date: t.start) }
        XCTAssertTrue(Money.debts(t).isEmpty)
    }

    func testMoneyText() {
        XCTAssertEqual(Money.text(1234.5, "EUR"), "1\u{00A0}234,50\u{00A0}€")
        XCTAssertEqual(Money.text(-5, "RON"), "−5\u{00A0}лей")
        XCTAssertEqual(Money.parse("1 234,5"), 1234.5)
        XCTAssertNil(Money.parse("0"))
        XCTAssertNil(Money.parse("абв"))
    }

    func testReceipt() {
        let ro = Receipt.parse(["MEGA IMAGE SRL", "PAINE 2 x 4,50 9,00", "SUBTOTAL 41,00", "TOTAL LEI 41,00", "TOTAL TVA 3,38", "NUMERAR 50,00", "REST 9,00"])
        XCTAssertEqual(ro.total, 41); XCTAssertEqual(ro.currency, "RON"); XCTAssertEqual(ro.title, "MEGA IMAGE SRL")
        let es = Receipt.parse(["Bar Marsella", "2 Cafè 4,40", "IVA 10% 1,14", "Total 1.012,50 €"])
        XCTAssertEqual(es.total, 1012.5); XCTAssertEqual(es.currency, "EUR")
        XCTAssertEqual(Receipt.parse(["Shop", "A 3.00", "B 12.50", "CASH 20.00"]).total, 12.5)
        XCTAssertNil(Receipt.parse(["нет цифр"]).total)
    }

    func testPhotosGoToDaysAndPlaces() {
        var t = trip
        let p = Place(name: "Саграда", kind: .sight, coord: Coord(lat: 41.4036, lon: 2.1744))
        t.places = [p]
        let r = DiarySorter.sort([
            PhotoInfo(file: "b", date: "2027-01-15", minute: 610, coord: Coord(lat: 41.4040, lon: 2.1746)),
            PhotoInfo(file: "a", date: "2027-01-15", minute: 600, coord: Coord(lat: 41.4037, lon: 2.1744)),
            PhotoInfo(file: "c", date: "2027-01-16", minute: 600, coord: nil),
            PhotoInfo(file: "old", date: "2026-05-01", minute: 1, coord: nil), PhotoInfo(file: "x", date: nil, minute: nil, coord: nil)], trip: t)
        XCTAssertEqual(r.entries.count, 2)
        XCTAssertEqual(r.entries[0].photos, ["a", "b"])
        XCTAssertEqual(r.entries[0].placeID, p.id)
        XCTAssertEqual(r.entries[0].minute, 600)
        XCTAssertEqual(Set(r.rest), ["old", "x"])
    }

    func testPassportWarning() {
        func w(_ d: String) -> Doc.Warning? { Doc(kind: .passport, date: d).warning(tripEnd: "2027-01-18", today: "2027-01-01") }
        XCTAssertEqual(w("2026-12-31"), .expired)
        XCTAssertEqual(w("2027-01-17"), .beforeTripEnds)
        XCTAssertEqual(w("2027-04-17"), .soonAfter)
        XCTAssertNil(w("2027-04-18"))
    }

    func testVaultEncryptsAndReads() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let key = SymmetricKey(size: .bits256)
        let v = VaultFiles(dir: dir, key: key)
        let secret = Data("НОМЕР-ПАСПОРТА-0000".utf8)
        try v.write(secret, "a")
        let raw = try Data(contentsOf: dir.appending(path: "a.bin"))
        XCTAssertNil(raw.range(of: secret))
        XCTAssertEqual(try v.read("a"), secret)
        XCTAssertThrowsError(try VaultFiles(dir: dir, key: SymmetricKey(size: .bits256)).read("a"))
    }

    func testChangeCurrencyKeepsValue() {
        let s = Store(memoryOnly: true)
        s.add(trip)
        s.setBudget(100, currency: "EUR", factor: 1)
        let me = s.trip!.people[0].id
        s.saveExpense(Expense(title: "Т", amount: 10, currency: "EUR", date: "2027-01-14", payer: me, split: [me]))
        s.setBudget(500, currency: "RON", factor: 5)
        XCTAssertEqual(Money.total(s.trip!), 50, accuracy: 0.001)
        XCTAssertEqual(s.trip!.expenses[0].amount, 10)
        s.undo()
        XCTAssertEqual(s.trip!.currency, "EUR")
    }
}

final class VaultKeyTests: XCTestCase {
    func testKeyStaysTheSame() throws {
        let a = try VaultKey.load(), b = try VaultKey.load()
        XCTAssertEqual(a.withUnsafeBytes { Data($0) }, b.withUnsafeBytes { Data($0) })
    }
}

final class TextReaderTests: XCTestCase {
    /// Рисует чек и прогоняет его через настоящее распознавание.
    func testReadsDrawnReceipt() async {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 700, height: 700)).image { c in
            UIColor.white.setFill(); c.fill(CGRect(x: 0, y: 0, width: 700, height: 700))
            let f: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 40), .foregroundColor: UIColor.black]
            for (i, r) in [("Bar Marina", ""), ("2 Coffee", "4,40"), ("Sandwich", "7,10"), ("SUBTOTAL", "10,45"), ("IVA 10%", "1,05"), ("TOTAL", "11,50 €")].enumerated() {
                (r.0 as NSString).draw(at: CGPoint(x: 40, y: 60 + i * 90), withAttributes: f)
                (r.1 as NSString).draw(at: CGPoint(x: 480, y: 60 + i * 90), withAttributes: f)
            }
        }
        let rows = await TextReader.rows(image)
        let r = Receipt.parse(rows)
        XCTAssertEqual(r.total, 11.5, "\(rows)")
        XCTAssertEqual(r.currency, "EUR")
    }
}

final class SkyTests: XCTestCase {
    func testRange() {
        XCTAssertEqual(SkyRange.of("2027-01-14", today: "2027-01-15"), .past)
        XCTAssertEqual(SkyRange.of("2027-01-24", today: "2027-01-15"), .ready)
        XCTAssertEqual(SkyRange.of("2027-01-25", today: "2027-01-15"), .tooEarly(1))
    }
    func testTipOnlyForOpenPlacesAhead() {
        let t = Sample.trip(start: "2027-01-14")
        let wet = Sky(date: "", icon: "cloud.rain", text: "", low: -2, high: 5, rain: 60)
        XCTAssertTrue(wet.tip(t.items(1))!.contains("Парк Сьютаделья, Бункеры Кармель"))
        XCTAssertFalse(wet.tip(t.items(1), after: 1000)!.contains("Парк"))
        XCTAssertNil(wet.tip(t.items(1), after: 1100))
        XCTAssertNil(Sky(date: "", icon: "", text: "", low: 1, high: 2, rain: 40).tip(t.items(1)))
        XCTAssertEqual(wet.range, "−2°…5°")
    }
}
