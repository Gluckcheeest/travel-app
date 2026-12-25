import Observation
import UIKit

enum MapsApp: String, CaseIterable, Identifiable {
    case apple, google, waze
    var id: String { rawValue }
    var title: String { switch self { case .apple: "Apple Карты"; case .google: "Google Карты"; case .waze: "Waze" } }
}

/// Настройки приложения. Лежат в UserDefaults этого телефона.
@Observable
final class Prefs {
    static let shared = Prefs()
    /// nil: спрашивать каждый раз.
    var maps: MapsApp? { didSet { UserDefaults.standard.set(maps?.rawValue, forKey: "maps") } }
    var miles: Bool { didSet { UserDefaults.standard.set(miles, forKey: "miles") } }
    var fahrenheit: Bool { didSet { UserDefaults.standard.set(fahrenheit, forKey: "fahrenheit") } }
    private(set) var icon: String

    static let icons: [(String, String)] = [("day", "День"), ("night", "Ночь"), ("forest", "Лес"), ("sunset", "Закат"), ("paper", "Бумага")]

    init() {
        let d = UserDefaults.standard
        maps = d.string(forKey: "maps").flatMap(MapsApp.init)
        miles = d.bool(forKey: "miles")
        fahrenheit = d.bool(forKey: "fahrenheit")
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
