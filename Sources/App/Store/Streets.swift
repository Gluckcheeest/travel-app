import CoreLocation
import Foundation

/// Улица и дом по точке: у мест из готовых маршрутов в адресе стоял только город.
enum Streets {
    private static var book = UserDefaults.standard.dictionary(forKey: "streets") as? [String: String] ?? [:]
    private static func key(_ c: Coord) -> String { String(format: "%.5f,%.5f", c.lat, c.lon) + (Lang.en ? "e" : "") }

    /// Адрес уже настоящий: в нём есть номер дома или индекс. «Париж, Франция» это ещё не адрес.
    static func full(_ s: String) -> Bool { s.contains(where: \.isNumber) }

    @MainActor static func known(_ p: Place) -> String { full(p.address) ? p.address : book[key(p.coord)] ?? p.address }
    @MainActor static func of(_ p: Place) async -> String? {
        if full(p.address) { return p.address }
        let k = key(p.coord)
        if let s = book[k] { return s }
        guard let m = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: p.coord.lat, longitude: p.coord.lon), preferredLocale: Lang.locale).first else { return nil }
        let street = [m.thoroughfare, m.subThoroughfare].compactMap { $0 }.joined(separator: " ")
        guard !street.isEmpty else { return nil }
        let s = [street, [m.postalCode, m.locality].compactMap { $0 }.joined(separator: " ")].filter { !$0.isEmpty }.joined(separator: ", ")
        if book.count > 800 { book = [:] }
        book[k] = s; UserDefaults.standard.set(book, forKey: "streets")
        return s
    }
}
