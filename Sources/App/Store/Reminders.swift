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

    /// Билеты во всех поездках: в десять утра того дня, когда пора покупать.
    private static func tickets(_ all: [Trip], now: Date) {
        let l = all.filter { !$0.isSample }.flatMap { t in t.places.compactMap { p in t.buyBy(p).map { (t, p, DayText.date($0, tz: .current, minute: 600)) } } }.filter { $0.2 > now }.sorted { $0.2 < $1.2 }
        for (t, p, at) in l.prefix(15) {
            let n = UNMutableNotificationContent()
            n.title = L("Пора купить билет: \(p.name)")
            n.body = L("\(t.title), визит через \(Fmt.plural(p.prep?.lead ?? 0, L("день"), L("дня"), L("дней")))")
            n.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "ticket-\(p.id)", content: n, trigger: UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at), repeats: false)))
        }
    }

    struct Limit: Equatable { var id: UUID; var title: String; var last: String }
    /// Последний разрешённый день: за две недели и за три дня, в десять утра.
    private static func limits(_ l: [Limit], now: Date) {
        for x in l { for d in [14, 3] {
            let at = DayText.date(x.last, tz: .current, plus: -d, minute: 600)
            guard at > now else { continue }
            let n = UNMutableNotificationContent()
            n.title = L("\(x.title): осталось \(Fmt.plural(d, L("день"), L("дня"), L("дней")))")
            n.body = L("Последний разрешённый день \(DocDate.text(x.last))")
            n.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "limit-\(x.id)-\(d)", content: n, trigger: UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at), repeats: false)))
        } }
    }
    /// Новая страна. Уходит сразу, если уведомления разрешены.
    static func arrived(_ x: Crossing) {
        let n = UNMutableNotificationContent()
        n.title = "\(Atlas.flag(x.code)) \(Atlas.name(x.code))"
        n.body = L("Поставить штамп в паспорт?")
        n.sound = .default
        // Со своим временем: общий пересчёт напоминаний его не сотрёт.
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "border-\(x.id)", content: n, trigger: nil))
    }

    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// За 10 минут до выхода к каждому месту. iOS хранит до 64 напоминаний, берём ближайшие.
    static func schedule(_ trip: Trip?, all: [Trip], limits l: [Limit] = [], now: Date) {
        defer { if let trip { pack(trip, now: now) }; tickets(all, now: now); limits(l, now: now) }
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
        for (at, e, leg) in list.sorted(by: { $0.0 < $1.0 }).prefix(45) {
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
