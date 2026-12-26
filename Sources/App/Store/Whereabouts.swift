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
    func locationManagerDidChangeAuthorization(_ x: CLLocationManager) {
        let s = x.authorizationStatus
        denied = s == .denied || s == .restricted
        if s == .authorizedWhenInUse || s == .authorizedAlways { x.requestLocation() }
    }
    func locationManager(_ x: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        if let c = l.last?.coordinate { coord = Coord(lat: c.latitude, lon: c.longitude) }
    }
    func locationManager(_ x: CLLocationManager, didFailWithError e: Error) {}
}
