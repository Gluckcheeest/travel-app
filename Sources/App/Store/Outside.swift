import ActivityKit
import Foundation
import WatchConnectivity
import WidgetKit

/// Отдаёт план наружу: виджетам, экрану блокировки и часам.
final class Outside: NSObject, WCSessionDelegate {
    static let shared = Outside()
    private var last: Glance?

    static func glance(_ t: Trip, now: Date) -> Glance {
        let live: Int? = if case .during(let d) = t.phase(at: now) { d } else { nil }
        var stops: [Glance.Stop] = []
        // Два дня вперёд, чтобы после полуночи виджет не пустел.
        for d in (live.map { [$0, $0 + 1] } ?? [0]) where t.days.indices.contains(d) {
            let items = t.items(d)
            for (i, e) in items.enumerated() {
                let leg = i > 0 ? Planner.leg(items[i - 1].place, e.place, by: e.stop.by) : nil
                func at(_ m: Int) -> Date { DayText.date(t.start, tz: t.timeZone, plus: d, minute: m) }
                stops.append(.init(id: e.id, name: e.place.name, icon: e.place.kind.icon, start: at(e.stop.start), end: at(e.stop.end), leave: at(e.stop.start - (leg?.minutes ?? 0)), leg: leg?.text ?? ""))
            }
        }
        let money = live.flatMap { Money.today(t, day: $0) }.map { $0.left >= 0 ? L("Осталось \(Money.text($0.left.rounded(), t.currency))") : L("Перерасход \(Money.text(-$0.left.rounded(), t.currency))") }
        return Glance(trip: t.title, day: live.map { L("День \($0 + 1)") } ?? "", tz: t.timeZoneID, stops: stops, money: money, sos: t.sos ?? Emergency.info(t.code)?.main, firstDay: t.date(ofDay: 0), lang: Lang.current)
    }

    func push(_ x: Trip?, now: Date) {
        // Без дат показывать на экране блокировки нечего.
        let t = x.flatMap { $0.undated ? nil : $0 }
        let g = t.map { Self.glance($0, now: now) }
        if g != last {
            last = g
            Glance.store(g)
            WidgetCenter.shared.reloadAllTimelines()
            if WCSession.isSupported() {
                let s = WCSession.default
                if s.delegate == nil { s.delegate = self; s.activate() }
                send()
            }
        }
        if let g { Task { await refresh(g, now: now) } }
    }
    private func send() {
        let s = WCSession.default
        guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled, let g = last, let d = try? JSONEncoder().encode(g) else { return }
        try? s.updateApplicationContext(["glance": d])
    }
    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) { DispatchQueue.main.async { self.send() } }
    func sessionDidBecomeInactive(_ s: WCSession) {}
    func sessionDidDeactivate(_ s: WCSession) { s.activate() }
    func sessionWatchStateDidChange(_ s: WCSession) { DispatchQueue.main.async { self.send() } }

    // MARK: экран блокировки

    static var liveOn: Bool {
        get { UserDefaults.standard.bool(forKey: "live") }
        set { UserDefaults.standard.set(newValue, forKey: "live") }
    }
    private func content(_ g: Glance, now: Date) -> ActivityContent<TripActivity.ContentState>? {
        guard let i = g.stops.firstIndex(where: { $0.start > now }), g.stops[i].start.timeIntervalSince(now) < 8 * 3600 else { return nil }
        let s = g.stops[i], next = g.stops.indices.contains(i + 1) ? g.stops[i + 1] : nil
        return .init(state: .init(stop: s, then: next.map { "\(g.time($0.start)) \($0.name)" }, time: g.time(s.start)), staleDate: s.start)
    }
    @MainActor
    private func refresh(_ g: Glance, now: Date) async {
        let running = Activity<TripActivity>.activities.first
        guard Self.liveOn, let c = content(g, now: now) else { for a in Activity<TripActivity>.activities { await a.end(nil, dismissalPolicy: .immediate) }; return }
        if let running { if running.content.state != c.state { await running.update(c) } } else if ActivityAuthorizationInfo().areActivitiesEnabled { _ = try? Activity<TripActivity>.request(attributes: TripActivity(trip: g.trip), content: c) }
    }
}
