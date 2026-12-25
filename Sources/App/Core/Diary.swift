import Foundation

struct Entry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: String
    var minute: Int?
    var title: String = ""
    var text: String = ""
    var placeID: UUID?
    /// Имена файлов в папке Media.
    var photos: [String] = []
    /// Рисунок для записей из примера.
    var art: String?
}

/// Что известно о снимке из его метаданных. Время местное, как его записала камера.
struct PhotoInfo: Equatable { var file: String; var date: String?; var minute: Int?; var coord: Coord? }

enum DiarySorter {
    /// Раскладывает снимки по дням и местам поездки. Возвращает записи и файлы, которым день не нашёлся.
    static func sort(_ photos: [PhotoInfo], trip: Trip) -> (entries: [Entry], rest: [String]) {
        var rest: [String] = []
        var groups: [(date: String, place: UUID?, list: [PhotoInfo])] = []
        for p in photos.sorted(by: { ($0.date ?? "", $0.minute ?? 0) < ($1.date ?? "", $1.minute ?? 0) }) {
            guard let d = p.date, let day = trip.dayIndex(ofDate: d) else { rest.append(p.file); continue }
            let place = place(p, trip: trip, day: day)
            if let i = groups.firstIndex(where: { $0.date == d && $0.place == place }) { groups[i].list.append(p) } else { groups.append((d, place, [p])) }
        }
        return (groups.map { g in
            Entry(date: g.date, minute: g.list.first?.minute, title: g.place.flatMap { trip.place($0)?.name } ?? "", placeID: g.place, photos: g.list.map(\.file))
        }, rest)
    }

    /// Ближайшее место не дальше 300 м, сначала среди мест этого дня.
    private static func place(_ p: PhotoInfo, trip: Trip, day: Int) -> UUID? {
        guard let c = p.coord else { return nil }
        for list in [trip.items(day).map(\.place), trip.places] {
            if let best = list.min(by: { Planner.distance($0.coord, c) < Planner.distance($1.coord, c) }), Planner.distance(best.coord, c) <= 0.3 { return best.id }
        }
        return nil
    }
}
