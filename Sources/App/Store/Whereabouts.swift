import CoreLocation
import Observation

/// Где сейчас телефон. Спрашивает на экране «Рядом» и в маршруте, никуда не отправляет.
@Observable
final class Whereabouts: NSObject, CLLocationManagerDelegate {
    static let shared = Whereabouts()
    private(set) var coord: Coord?
    private(set) var denied = false
    @ObservationIgnored private let m = CLLocationManager()
    @ObservationIgnored var demo: Coord?
    /// Кому сказать о новой точке: так приложение замечает границу.
    @ObservationIgnored var moved: (@MainActor (Coord) -> Void)?
    @ObservationIgnored private var climbing = false

    override init() {
        super.init()
        m.delegate = self
        m.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }
    func ask() {
        if let demo { coord = demo; return }
        switch m.authorizationStatus {
        case .notDetermined: m.requestWhenInUseAuthorization()
        case .denied, .restricted: denied = true
        default: denied = false; m.requestLocation()
        }
    }
    /// Обновляет место, если доступ уже есть. Сам ничего не спрашивает.
    func refresh() { if demo != nil || m.authorizationStatus == .authorizedWhenInUse || m.authorizationStatus == .authorizedAlways { ask() } }
    /// Крупные перемещения система сообщает и закрытому приложению, если доступ «Всегда».
    func watch() {
        guard demo == nil else { return }
        if Prefs.shared.borders, Prefs.shared.patrol, m.authorizationStatus == .authorizedAlways { m.startMonitoringSignificantLocationChanges() } else { m.stopMonitoringSignificantLocationChanges() }
    }
    /// «Всегда» система даёт только после «При использовании».
    func always() {
        switch m.authorizationStatus {
        case .notDetermined: climbing = true; m.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: m.requestAlwaysAuthorization()
        case .denied, .restricted: denied = true
        default: watch()
        }
    }
    func locationManagerDidChangeAuthorization(_ x: CLLocationManager) {
        let s = x.authorizationStatus
        denied = s == .denied || s == .restricted
        if s == .authorizedWhenInUse || s == .authorizedAlways { x.requestLocation() }
        if climbing, s == .authorizedWhenInUse { climbing = false; x.requestAlwaysAuthorization() }
        watch()
    }
    func locationManager(_ x: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let p = l.last else { return }
        let c = Coord(lat: p.coordinate.latitude, lon: p.coordinate.longitude)
        coord = c
        // Старая или размытая точка могла бы «перенести» через границу.
        if abs(p.timestamp.timeIntervalSinceNow) < 900, p.horizontalAccuracy >= 0, p.horizontalAccuracy < 5000 { Task { @MainActor in self.moved?(c) } }
    }
    func locationManager(_ x: CLLocationManager, didFailWithError e: Error) {}
}
