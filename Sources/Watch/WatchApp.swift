import SwiftUI
import WatchConnectivity

@main
struct WatchApp: App {
    @State private var model = WatchModel()
    var body: some Scene { WindowGroup { WatchHome(model: model).environment(\.locale, Lang.locale) } }
}

@Observable
final class WatchModel: NSObject, WCSessionDelegate {
    var glance: Glance?
    override init() {
        super.init()
        glance = UserDefaults.standard.data(forKey: "glance").flatMap { try? JSONDecoder().decode(Glance.self, from: $0) }
        if let l = glance?.lang { Lang.current = l }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "demo") {
            func s(_ n: String, _ i: String, _ m: Double) -> Glance.Stop { .init(id: UUID(), name: n, icon: i, start: .now + (m + 26) * 60, end: .now + (m + 90) * 60, leave: .now + m * 60, leg: L("26 мин")) }
            glance = Glance(trip: L("Барселона"), day: L("День 2"), tz: TimeZone.current.identifier, stops: [s(L("Бункеры Кармель"), "binoculars.fill", 24), s(L("Ужин в Грасии"), "fork.knife", 150)], money: L("Осталось 126 €"), sos: "112", firstDay: .now)
            return
        }
        #endif
        WCSession.default.delegate = self
        WCSession.default.activate()
    }
    private func take(_ c: [String: Any]) {
        guard let d = c["glance"] as? Data, let g = try? JSONDecoder().decode(Glance.self, from: d) else { return }
        UserDefaults.standard.set(d, forKey: "glance")
        DispatchQueue.main.async { if let l = g.lang { Lang.current = l }; self.glance = g }
    }
    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) { take(s.receivedApplicationContext) }
    func session(_ s: WCSession, didReceiveApplicationContext c: [String: Any]) { take(c) }
}

struct WatchHome: View {
    var model: WatchModel
    var body: some View {
        TimelineView(.everyMinute) { t in
            if let g = model.glance {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        card(g, t.date)
                        ForEach(g.stops.filter { $0.end > t.date }.prefix(8)) { s in
                            HStack { Text(g.time(s.start)).font(.footnote.bold()).monospacedDigit(); Text(s.name).font(.footnote).lineLimit(2); Spacer() }.padding(8).background(.white.opacity(0.1), in: .rect(cornerRadius: 12))
                        }
                        if let m = g.money { Label(m, systemImage: "creditcard.fill").font(.footnote) }
                        if let n = g.sos, let u = URL(string: "tel:\(n)") { Link(destination: u) { Label("SOS \(n)", systemImage: "phone.fill").font(.headline).frame(maxWidth: .infinity, minHeight: 44).background(.red, in: .capsule) }.buttonStyle(.plain) }
                    }
                }
                .navigationTitle(g.trip)
            } else {
                VStack(spacing: 8) { Image(systemName: "iphone.gen3").font(.title); Text(L("Открой «Поездки» на iPhone, и план появится здесь")).font(.footnote).multilineTextAlignment(.center) }
            }
        }
    }
    @ViewBuilder private func card(_ g: Glance, _ now: Date) -> some View {
        let (top, name, until): (String, String, Date?) = switch g.state(at: now) {
        case .before(let d): (L("До поездки"), g.trip, d)
        case .go(let s): (L("Пора выходить"), s.name, s.start)
        case .wait(let s): (L("Выходи через"), s.name, s.leave)
        case .stay(let c, let n): n.map { (L("Выходи через"), $0.name, $0.leave) } ?? (L("Ты здесь до \(g.time(c.end))"), c.name, nil)
        case .done: (g.trip, L("На сегодня всё"), nil)
        }
        VStack(alignment: .leading, spacing: 2) {
            Text(top).font(.footnote)
            if let until { Text(until, style: .relative).font(.title2.bold()).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1) }
            Text(name).font(.headline).lineLimit(2)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(LinearGradient(colors: [Color(red: 0.09, green: 0.41, blue: 0.75), Color(red: 0.09, green: 0.44, blue: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 18))
    }
}
