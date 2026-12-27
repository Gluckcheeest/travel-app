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
                let cue = Cue(g, at: t.date), day = g.today(t.date)
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        VStack(alignment: .leading, spacing: 8) {
                            CueView(cue: cue, now: t.date, size: 36)
                            if day.count > 1 { DayThread(count: day.count, passed: g.passed(day, t.date)) }
                        }
                        .padding(12).background(Tone.card, in: .rect(cornerRadius: 20, style: .continuous))
                        ForEach(day.filter { $0.end > t.date && $0.name != cue.name }.prefix(8)) { s in
                            HStack(spacing: 8) {
                                Image(systemName: s.icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(Tone.accent).frame(width: 20)
                                VStack(alignment: .leading, spacing: 0) { Text(s.name).font(.footnote.weight(.semibold)).lineLimit(2); Text(g.time(s.start)).font(.caption).monospacedDigit().foregroundStyle(Tone.mut) }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8).background(Tone.card, in: .rect(cornerRadius: 16, style: .continuous))
                        }
                        if let m = g.money { Text(m).font(.footnote).foregroundStyle(Tone.mut).padding(.horizontal, 6).padding(.vertical, 2) }
                        if let n = g.sos, let u = URL(string: "tel:\(n)") { Link(destination: u) { Label("SOS \(n)", systemImage: "phone.fill").font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 44).background(Color(red: 0.81, green: 0.165, blue: 0.25), in: .capsule) }.buttonStyle(.plain) }
                    }
                }
                .navigationTitle(g.trip)
            } else {
                VStack(spacing: 8) { Image(systemName: "iphone.gen3").font(.title2).foregroundStyle(Tone.accent); Text(L("Открой Daleko на iPhone, и план появится здесь")).font(.footnote).multilineTextAlignment(.center) }.padding(.horizontal, 6)
            }
        }
    }
}
