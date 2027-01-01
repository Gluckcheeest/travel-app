import AVFoundation
import MapKit
import Observation
import SwiftUI

enum Travel: String, CaseIterable, Identifiable {
    case walk, bike, car, transit
    var id: String { rawValue }
    var icon: String { switch self { case .walk: "figure.walk"; case .bike: "bicycle"; case .car: "car.fill"; case .transit: "tram.fill" } }
    var title: String { switch self { case .walk: L("Пешком"); case .bike: L("Велосипед"); case .car: L("Машина"); case .transit: L("Транспорт") } }
    /// Apple отдаёт велосипедные дороги с iOS 26.
    static var all: [Travel] { if #available(iOS 26, *) { allCases } else { [.walk, .car, .transit] } }
    var type: MKDirectionsTransportType {
        switch self {
        case .walk: return .walking
        case .car: return .automobile
        case .transit: return .transit
        case .bike:
            #if compiler(>=6.2)
            if #available(iOS 26, *) { return .cycling }
            #endif
            return .walking
        }
    }
}

/// Маршрут внутри приложения: варианты, ведение по шагам, голос и пересчёт, если свернул.
@Observable
final class Navigator: NSObject, CLLocationManagerDelegate {
    struct Step: Identifiable { var id: Int; var text: String; var at: Double; var length: Double; var turn: Turn }
    struct Way: Identifiable { var id: Int; var track: Track; var line: [CLLocationCoordinate2D]; var minutes: Int; var steps: [Step]; var name: String }
    enum Stage: Equatable { case loading, ready, failed, going, arrived }

    let place: Place
    private(set) var origin: Coord
    /// Откуда идём, если телефон не рядом: место из плана.
    private(set) var originName: String?
    var mode: Travel
    private(set) var stage: Stage = .loading
    private(set) var ways: [Travel: [Way]] = [:]
    private(set) var times: [Travel: Int] = [:]
    var chosen = 0
    /// Сколько метров пройдено по линии.
    private(set) var done = 0.0
    private(set) var spot: Coord?
    private(set) var course = 0.0
    /// Показ пути по карте без движения.
    private(set) var flying = false
    private(set) var off = false
    /// Телефон далеко от пути: шаги листает человек, а рядом с дорогой дальше ведёт GPS.
    private(set) var manual = false
    /// Сколько километров до пути.
    private(set) var away: Double?
    var voice: Bool { didSet { UserDefaults.standard.set(voice, forKey: "voice"); if !voice { talk.stopSpeaking(at: .immediate) } } }

    @ObservationIgnored private let m = CLLocationManager()
    @ObservationIgnored private let talk = AVSpeechSynthesizer()
    @ObservationIgnored private var told = Set<String>()
    @ObservationIgnored private var strays = 0
    @ObservationIgnored private var flight: Task<Void, Never>?
    @ObservationIgnored private var asking = false

    init(_ p: Place, from: Coord, name: String?, mode: Travel) {
        place = p; origin = from; originName = name; self.mode = mode
        voice = UserDefaults.standard.object(forKey: "voice") as? Bool ?? true
        super.init()
        m.delegate = self
        m.activityType = .otherNavigation
    }

    var way: Way? { let w = ways[mode] ?? []; return w.indices.contains(chosen) ? w[chosen] : w.first }
    var left: Double { max(0, (way?.track.length ?? 0) - done) }
    var minutesLeft: Int { guard let w = way, w.track.length > 0 else { return times[mode] ?? 0 }; return max(1, Int((Double(w.minutes) * left / w.track.length).rounded(.up))) }
    /// Телефон рядом с началом: можно вести по-настоящему.
    var live: Bool { originName == nil }
    var next: Step? { way?.steps.first { $0.at > done + 4 } }
    var toNext: Double { max(0, (next?.at ?? 0) - done) }

    /// Новое начало пути. Без имени: от самого человека.
    func relocate(_ c: Coord, _ name: String? = nil) { origin = c; originName = name; ways = [:]; times = [:]; chosen = 0 }

    // MARK: дороги

    @MainActor
    func load() async {
        stage = .loading
        Roads.quiet = Date().addingTimeInterval(12)
        await ask(mode)
        stage = way != nil || times[mode] != nil ? .ready : .failed
        for x in Travel.all where x != mode && times[x] == nil { if stage == .going { return }; await ask(x) }
        if stage == .failed, let other = Travel.all.first(where: { ways[$0] != nil }) { mode = other; stage = .ready }
    }

    @MainActor
    private func ask(_ x: Travel, from: Coord? = nil) async {
        let r = MKDirections.Request()
        r.source = MKMapItem(placemark: MKPlacemark(coordinate: (from ?? origin).cl))
        r.destination = MKMapItem(placemark: MKPlacemark(coordinate: place.coord.cl))
        r.transportType = x.type
        if x == .transit {
            if let e = try? await MKDirections(request: r).calculateETA() { times[x] = max(1, Int((e.expectedTravelTime / 60).rounded())) }
            return
        }
        r.requestsAlternateRoutes = from == nil
        guard let a = try? await MKDirections(request: r).calculate() else { return }
        let list = a.routes.sorted { $0.expectedTravelTime < $1.expectedTravelTime }.prefix(3).enumerated().map { Self.way($0.offset, $0.element) }
        guard !list.isEmpty else { return }
        ways[x] = Array(list); times[x] = list[0].minutes
    }

    private static func way(_ id: Int, _ r: MKRoute) -> Way {
        let n = r.polyline.pointCount, p = r.polyline.points()
        let line = (0..<n).map { p[$0].coordinate }
        let t = Track(line.map { Coord(lat: $0.latitude, lon: $0.longitude) })
        let k = r.distance > 0 ? t.length / r.distance : 1
        var at = 0.0, steps: [Step] = []
        for (i, s) in r.steps.enumerated() {
            let text = s.instructions.trimmingCharacters(in: .whitespaces)
            // Последняя фраза бывает и у самого финиша, и за сотни метров до него: финиш всегда в конце пути.
            let last = i == r.steps.count - 1 && t.length - at < 30
            if !text.isEmpty { steps.append(Step(id: i, text: text, at: last ? t.length : min(at, t.length), length: s.distance, turn: last ? .arrive : t.turn(at))) }
            at += s.distance * k
        }
        if steps.last?.turn != .arrive { steps.append(Step(id: 9999, text: L("Ты на месте"), at: t.length, length: 0, turn: .arrive)) }
        return Way(id: id, track: t, line: line, minutes: max(1, Int((r.expectedTravelTime / 60).rounded())), steps: steps, name: r.name)
    }

    // MARK: ведение

    @MainActor
    func go() {
        guard way != nil else { return }
        done = 0; told = []; strays = 0; off = false
        stage = .going
        UIApplication.shared.isIdleTimerDisabled = true
        if live {
            m.desiredAccuracy = kCLLocationAccuracyBestForNavigation
            m.distanceFilter = 4
            m.startUpdatingLocation()
            spot = origin; course = way?.track.at(5).bearing ?? 0
            say()
        } else {
            manual = true; away = nil
            spot = way?.track.at(0).coord ?? origin; course = way?.track.at(5).bearing ?? 0
            m.desiredAccuracy = kCLLocationAccuracyBestForNavigation
            m.distanceFilter = 10
            m.startUpdatingLocation()
            say()
        }
    }

    /// Следующий или прошлый поворот.
    @MainActor func step(_ forward: Bool) {
        guard manual, let t = way?.track else { return }
        let to: Double
        if forward {
            guard let n = next, n.turn != .arrive, t.length - n.at > 5 else { finish(); return }
            to = n.at
        } else { to = way?.steps.last { $0.at < done - 4 }?.at ?? 0 }
        let p = t.at(to)
        withAnimation(.easeInOut(duration: 0.6)) { done = to; spot = p.coord; course = t.at(min(t.length, to + 6)).bearing }
        if let n = next { talk.stopSpeaking(at: .immediate); speak(n.text) }
    }

    @MainActor func preview() { guard way != nil else { return }; done = 0; manual = false; stage = .going; fly() }

    /// Пролетает путь за несколько секунд, чтобы увидеть повороты заранее.
    @MainActor
    private func fly() {
        guard let t = way?.track else { return }
        flying = true
        let steps = 46
        flight = Task { @MainActor in
            for i in 0...steps {
                let x = t.at(t.length * Double(i) / Double(steps))
                withAnimation(.linear(duration: 0.42)) { done = t.length * Double(i) / Double(steps); spot = x.coord; course = x.bearing }
                try? await Task.sleep(for: .milliseconds(420))
                if Task.isCancelled { return }
            }
            finish()
        }
    }

    @MainActor
    func stop() {
        flight?.cancel(); flight = nil; flying = false
        m.stopUpdatingLocation(); talk.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        UIApplication.shared.isIdleTimerDisabled = false
        done = 0; spot = nil; off = false; manual = false; away = nil
        stage = way == nil && times[mode] == nil ? .failed : .ready
    }

    @MainActor
    private func finish() {
        flight = nil; manual = false
        m.stopUpdatingLocation()
        UIApplication.shared.isIdleTimerDisabled = false
        withAnimation(DS.move) { stage = .arrived }
        if !flying { speak(L("Ты на месте. \(place.name)")) }
        flying = false
    }

    func locationManager(_ x: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let a = l.last, a.horizontalAccuracy >= 0, a.horizontalAccuracy < 80 else { return }
        Task { @MainActor in move(a) }
    }
    func locationManager(_ x: CLLocationManager, didFailWithError e: Error) {}

    @MainActor
    private func move(_ a: CLLocation) {
        guard stage == .going, let t = way?.track else { return }
        let c = Coord(lat: a.coordinate.latitude, lon: a.coordinate.longitude), s = t.snap(c, last: done)
        let limit = max(mode == .car ? 55 : 38, a.horizontalAccuracy * 1.2)
        if manual {
            // Вышел на путь: дальше ведём по-настоящему.
            guard s.off <= limit * 1.5 else { away = s.off / 1000; return }
            withAnimation(DS.move) { manual = false; away = nil }
            strays = 0
        }
        if s.off > limit {
            strays += 1
            withAnimation(.linear(duration: 0.8)) { spot = c; if a.course >= 0 { course = a.course } }
            if strays >= 4 { again(from: c) }
            return
        }
        strays = 0; off = false
        let p = t.at(s.at)
        withAnimation(.linear(duration: 0.8)) { done = s.at; spot = p.coord; course = p.bearing }
        if t.length - s.at < (mode == .car ? 35 : 18) { finish() } else { say() }
    }

    /// Свернул с пути: строим новый от текущей точки.
    @MainActor
    private func again(from c: Coord) {
        guard !asking else { return }
        asking = true; off = true
        speak(L("Перестраиваю маршрут"))
        Task { @MainActor in
            Roads.quiet = Date().addingTimeInterval(8)
            await ask(mode, from: c)
            chosen = 0; done = 0; told = []; strays = 0; asking = false; off = false
            say()
        }
    }

    // MARK: голос

    /// Заранее и у самого поворота, каждое по одному разу.
    @MainActor
    private func say() {
        guard let n = next else { return }
        let near = mode == .car ? 60.0 : 18.0, far = mode == .car ? 350.0 : 80.0
        let k = "\(n.id)", d = toNext
        if d <= near { if told.insert(k + "n").inserted { told.insert(k + "f"); speak(n.text) } }
        else if d <= far || told.isEmpty { if told.insert(k + "f").inserted { speak(L("Через \(Fmt.km(d / 1000)). \(n.text)")) } }
    }
    @MainActor
    private func speak(_ s: String) {
        guard voice else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        let u = AVSpeechUtterance(string: s)
        // Подсказки Apple приходят на языке телефона, им и читаем.
        u.voice = AVSpeechSynthesisVoice(language: Locale.preferredLanguages.first) ?? AVSpeechSynthesisVoice(language: Lang.en ? "en-US" : "ru-RU")
        talk.speak(u)
    }
}
