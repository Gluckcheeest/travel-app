import Observation
import UIKit

enum MapsApp: String, CaseIterable, Identifiable {
    case apple, google, waze
    var id: String { rawValue }
    var title: String { switch self { case .apple: L("Apple Карты"); case .google: L("Google Карты"); case .waze: "Waze" } }
}

/// Настройки приложения. Лежат в UserDefaults этого телефона.
@Observable
final class Prefs {
    static let shared = Prefs()
    /// nil: спрашивать каждый раз.
    var maps: MapsApp? { didSet { UserDefaults.standard.set(maps?.rawValue, forKey: "maps") } }
    var miles: Bool { didSet { UserDefaults.standard.set(miles, forKey: "miles") } }
    var fahrenheit: Bool { didSet { UserDefaults.standard.set(fahrenheit, forKey: "fahrenheit") } }
    var lang: String { didSet { Lang.current = lang } }
    private(set) var icon: String

    static var icons: [(String, String)] { [("day", L("День")), ("night", L("Ночь")), ("forest", L("Лес")), ("sunset", L("Закат")), ("paper", L("Бумага"))] }

    init() {
        let d = UserDefaults.standard
        maps = d.string(forKey: "maps").flatMap(MapsApp.init)
        miles = d.bool(forKey: "miles")
        fahrenheit = d.bool(forKey: "fahrenheit")
        lang = Lang.current
        icon = d.string(forKey: "icon") ?? "day"
    }

    @MainActor
    func setIcon(_ i: String) async {
        do {
            try await UIApplication.shared.setAlternateIconName(i == "day" ? nil : "AppIcon-" + i.capitalized)
            icon = i
            UserDefaults.standard.set(i, forKey: "icon")
        } catch {}
    }
}
