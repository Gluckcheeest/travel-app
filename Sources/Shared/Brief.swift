import Foundation

/// Выжимка мира для виджетов: штампы, остаток дней и ближайшая поездка.
struct Brief: Codable, Hashable {
    struct Seal: Codable, Hashable { var code: String; var name: String; var date: String? }
    struct Limit: Codable, Hashable {
        var flag: String
        var title: String
        var total: Int
        /// Остаток на сегодня и на каждый следующий день: виджет меняет число сам.
        var left: [Int]
        var last: String?
        var inside: Bool
    }
    struct Next: Codable, Hashable { var title: String; var flag: String; var start: Date; var dates: String; var length: Int }
    var day: Date
    var seals: [Seal] = []
    var countries = 0
    var limits: [Limit] = []
    var next: Next?
    var lang: String?

    private static var file: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Glance.group)?.appending(path: "brief.json") }
    static func load() -> Brief? { file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Brief.self, from: $0) } }
    static func store(_ b: Brief) { if let file, let d = try? JSONEncoder().encode(b) { try? d.write(to: file, options: .atomic) } }

    private func passed(_ now: Date) -> Int { max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: day), to: Calendar.current.startOfDay(for: now)).day ?? 0) }
    func left(_ l: Limit, _ now: Date) -> Int { l.left.isEmpty ? 0 : l.left[min(passed(now), l.left.count - 1)] }
    /// Сколько ночей до поездки. 0: сегодня или уже идёт.
    func wait(_ now: Date) -> Int? { next.map { max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: Calendar.current.startOfDay(for: $0.start)).day ?? 0) } }
}
