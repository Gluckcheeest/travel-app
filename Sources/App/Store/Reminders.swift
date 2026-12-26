import Foundation
import UserNotifications

enum Reminders {
    /// Вечером накануне, если вещи ещё не собраны.
    private static func pack(_ t: Trip, now: Date) {
        guard t.pack.remind, !t.undated else { return }
        let n = UNMutableNotificationContent()
        n.title = L("Завтра в путь: \(t.title)")
        n.body = L("Открой чемодан и проверь, всё ли собрано")
        n.sound = .default
        // Дома время телефона, а не города поездки.
        let at = DayText.date(t.start, tz: .current, plus: -1, minute: 1140)
        guard at > now else { return }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "pack", content: n, trigger: UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at), repeats: false)))
    }

    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// За 10 минут до выхода к каждому месту. iOS хранит до 64 напоминаний, берём ближайшие.
    static func schedule(_ trip: Trip?, now: Date) {
        defer { if let trip { pack(trip, now: now) } }
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
        guard let trip, trip.reminders, !trip.undated else { return }
        var list: [(Date, Item, Leg?)] = []
        for d in trip.days.indices {
            let items = trip.items(d)
            for (i, e) in items.enumerated() {
                let leg = i > 0 ? Planner.leg(items[i - 1].place, e.place, by: e.stop.by) : nil
                let leave = DayText.date(trip.start, tz: trip.timeZone, plus: d, minute: e.stop.start - (leg?.minutes ?? 0))
                let at = leave.addingTimeInterval(-600)
                if at > now { list.append((at, e, leg)) }
            }
        }
        for (at, e, leg) in list.sorted(by: { $0.0 < $1.0 }).prefix(60) {
            let n = UNMutableNotificationContent()
            n.title = L("Выходи через 10 минут")
            n.body = "\(e.place.name), \(Fmt.time(e.stop.start))" + (leg.map { L(". \($0.text), примерно") } ?? "")
            n.sound = .default
            var parts = DayText.calendar(trip.timeZone).dateComponents([.year, .month, .day, .hour, .minute], from: at)
            parts.timeZone = trip.timeZone
            c.add(UNNotificationRequest(identifier: e.stop.id.uuidString, content: n,
                                        trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }
}
