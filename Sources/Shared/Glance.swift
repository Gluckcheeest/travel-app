import Foundation

/// Короткая выжимка дня для виджетов, экрана блокировки и часов.
struct Glance: Codable, Hashable {
    struct Stop: Codable, Hashable, Identifiable {
        var id: UUID
        var name: String
        var icon: String
        var start: Date
        var end: Date
        /// Когда выходить от прошлого места.
        var leave: Date
        var leg: String
    }
    var trip: String
    var day: String
    var tz: String
    var stops: [Stop]
    var money: String?
    var sos: String?
    var firstDay: Date
    /// Язык приложения, чтобы часы говорили на нём же.
    var lang: String?

    static let group = "group.com.stanislav.travelapp"
    private static var file: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appending(path: "glance.json") }
    static func load() -> Glance? { file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Glance.self, from: $0) } }
    static func store(_ g: Glance?) {
        guard let file else { return }
        if let g, let d = try? JSONEncoder().encode(g) { try? d.write(to: file, options: .atomic) } else { try? FileManager.default.removeItem(at: file) }
    }

    enum State: Hashable { case before(Date), stay(Stop, next: Stop?), go(Stop), wait(Stop), done }
    func state(at now: Date) -> State {
        let next = stops.first { $0.start > now }
        if let next, now >= next.leave { return .go(next) }
        if let cur = stops.last(where: { $0.start <= now }), now < cur.end { return .stay(cur, next: next) }
        if let next { return Calendar.current.isDate(next.start, inSameDayAs: now) || next.start.timeIntervalSince(now) < 86400 ? .wait(next) : .before(next.start) }
        return .done
    }
    /// Моменты, когда меняется картинка.
    func moments(from now: Date) -> [Date] { ([now] + stops.flatMap { [$0.leave, $0.start, $0.end] }.filter { $0 > now }).sorted().reduce(into: []) { if $0.last != $1 { $0.append($1) } } }
    func time(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; f.timeZone = TimeZone(identifier: tz); return f.string(from: d)
    }
}

#if os(iOS)
import ActivityKit

struct TripActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable { var stop: Glance.Stop; var then: String?; var time: String }
    var trip: String
}
#endif
