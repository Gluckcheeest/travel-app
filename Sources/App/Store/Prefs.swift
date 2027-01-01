import Observation
import UIKit

enum MapsApp: String, CaseIterable, Identifiable {
    /// Порядок общий для всех меню.
    case google, apple, waze
    var id: String { rawValue }
    var title: String { switch self { case .apple: L("Apple Карты"); case .google: L("Google Карты"); case .waze: "Waze" } }
}

enum MapLook: String, CaseIterable, Identifiable {
    case calm, bright, relief, space
    var id: String { rawValue }
    var title: String { switch self { case .calm: L("Спокойная"); case .bright: L("Яркая"); case .relief: L("Объёмная"); case .space: L("Спутник") } }
}

enum Theme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { switch self { case .system: L("Как в iPhone"); case .light: L("Светлая"); case .dark: L("Тёмная") } }
}

/// Настройки приложения. Лежат в UserDefaults этого телефона.
@Observable
final class Prefs {
    static let shared = Prefs()
    /// nil: маршрут внутри приложения.
    var maps: MapsApp? { didSet { UserDefaults.standard.set(maps?.rawValue, forKey: "maps") } }
    var miles: Bool { didSet { UserDefaults.standard.set(miles, forKey: "miles") } }
    var fahrenheit: Bool { didSet { UserDefaults.standard.set(fahrenheit, forKey: "fahrenheit") } }
    var lang: String { didSet { Lang.current = lang } }
    /// Замечать новую страну, пока приложение открыто, и отдельно в фоне.
    var borders: Bool { didSet { UserDefaults.standard.set(borders, forKey: "borders") } }
    var patrol: Bool { didSet { UserDefaults.standard.set(patrol, forKey: "patrol") } }
    /// Вид всех карт приложения.
    var map: MapLook { didSet { UserDefaults.standard.set(map.rawValue, forKey: "mapLook") } }
    var theme: Theme { didSet { UserDefaults.standard.set(theme.rawValue, forKey: "theme") } }
    /// Тема самого iPhone. Обновляется, когда приложение становится активным.
    private(set) var phoneDark = false
    var dark: Bool { theme == .dark || (theme == .system && phoneDark) }
    @MainActor func look() { let d = UIScreen.main.traitCollection.userInterfaceStyle == .dark; if d != phoneDark { phoneDark = d } }
    private(set) var icon: String

    static var icons: [(String, String)] { [("day", L("День")), ("night", L("Ночь")), ("forest", L("Лес")), ("sunset", L("Закат")), ("paper", L("Бумага"))] }

    init() {
        let d = UserDefaults.standard
        maps = d.string(forKey: "maps").flatMap(MapsApp.init)
        miles = d.bool(forKey: "miles")
        fahrenheit = d.bool(forKey: "fahrenheit")
        lang = Lang.current
        borders = d.object(forKey: "borders") as? Bool ?? true
        patrol = d.bool(forKey: "patrol")
        map = d.string(forKey: "mapLook").flatMap(MapLook.init) ?? .calm
        theme = d.string(forKey: "theme").flatMap(Theme.init) ?? .system
        phoneDark = UIScreen.main.traitCollection.userInterfaceStyle == .dark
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
