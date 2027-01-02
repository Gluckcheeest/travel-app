import Foundation

/// Где ещё искать, если рядом с днём пусто: другие остановки поездки, не чаще чем через apart километров.
enum Nearby {
    static func centers(_ c: Coord, _ all: [Coord], apart: Double = 25, limit: Int = 4) -> [Coord] {
        var r = [c]
        for x in all.sorted(by: { Planner.distance($0, c) < Planner.distance($1, c) }) where r.count <= limit && r.allSatisfy({ Planner.distance($0, x) >= apart }) { r.append(x) }
        return Array(r.dropFirst())
    }
}

/// Открытая карта мира: смотровые, площадки, ветеринары и прочее, чего в картах Apple часто нет. Без ключей и оплаты.
enum OpenMap {
    /// Как вид места помечен на карте.
    static func tags(_ topic: String) -> [String] {
        switch topic {
        case "view": [#""tourism"="viewpoint""#]
        case "playground": [#""leisure"="playground""#]
        case "park": [#""leisure"="park""#]
        case "garden": [#""leisure"="garden"]["name""#]
        case "museum": [#""tourism"="museum""#]
        case "beach": [#""natural"="beach""#]
        case "church": [#""amenity"="place_of_worship"]["religion"="christian""#]
        case "market": [#""amenity"="marketplace""#]
        case "cafe": [#""amenity"="cafe""#]
        case "food": [#""amenity"="restaurant""#]
        case "bar": [#""amenity"~"^(bar|pub)$""#]
        case "bakery": [#""shop"="bakery""#]
        case "super": [#""shop"="supermarket""#]
        case "pharmacy": [#""amenity"="pharmacy""#]
        case "hotel": [#""tourism"~"^(hotel|guest_house|hostel)$""#]
        case "mall": [#""shop"="mall""#]
        case "vet": [#""amenity"="veterinary""#]
        case "pets": [#""shop"="pet""#]
        case "hospital": [#""amenity"~"^(hospital|clinic)$""#]
        case "dentist": [#""amenity"="dentist""#]
        case "atm": [#""amenity"="atm""#]
        case "bank": [#""amenity"="bank""#]
        case "exchange": [#""amenity"="bureau_de_change""#]
        case "gas": [#""amenity"="fuel""#]
        case "charge": [#""amenity"="charging_station""#]
        case "parking": [#""amenity"="parking"]["access"!="private""#]
        case "police": [#""amenity"="police""#]
        case "post": [#""amenity"="post_office""#]
        case "laundry": [#""shop"~"^(laundry|dry_cleaning)$""#]
        case "gym": [#""leisure"="fitness_centre""#]
        case "pool": [#""leisure"="sports_centre"]["sport"="swimming""#, #""leisure"="swimming_pool"]["access"="yes""#]
        case "hair": [#""shop"="hairdresser""#]
        case "spa": [#""leisure"="spa""#, #""shop"="massage""#]
        case "cinema": [#""amenity"="cinema""#]
        case "theatre": [#""amenity"="theatre""#]
        case "zoo": [#""tourism"="zoo""#]
        case "aquarium": [#""tourism"="aquarium""#]
        case "station": [#""railway"="station"]["station"!="subway""#]
        case "metro": [#""railway"="station"]["station"="subway""#]
        case "airport": [#""aeroway"="aerodrome"]["iata""#]
        case "rent": [#""amenity"="car_rental""#]
        case "baggage": [#""amenity"~"^(luggage_locker|left_luggage)$""#]
        case "clothes": [#""shop"="clothes""#]
        case "electronics": [#""shop"="electronics""#]
        case "coworking": [#""amenity"="coworking_space""#]
        default: []
        }
    }
    static func query(_ topic: String, near c: Coord, km: Double) -> String? {
        let t = tags(topic)
        guard !t.isEmpty else { return nil }
        let at = String(format: "(around:%d,%.5f,%.5f)", locale: Locale(identifier: "en_US_POSIX"), Int(km * 1000), c.lat, c.lon)
        return "[out:json][timeout:10];(" + t.map { "nwr[\($0)]\(at);" }.joined() + ");out center tags 250;"
    }
    /// Ответ карты: сначала места с названием, потом ближние без него.
    static func parse(_ d: Data, kind: PlaceKind, title: String, lang: String, near c: Coord) -> [Place] {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let l = j["elements"] as? [[String: Any]] else { return [] }
        let all = l.compactMap { e -> (Place, Bool)? in
            let at = e["center"] as? [String: Any] ?? e, t = e["tags"] as? [String: String] ?? [:]
            guard let la = at["lat"] as? Double, let lo = at["lon"] as? Double else { return nil }
            let name = t["name:" + lang] ?? t["name"] ?? t["name:en"]
            let street = [t["addr:street"], t["addr:housenumber"]].compactMap { $0 }.joined(separator: " ")
            return (Place(name: name ?? title, kind: kind, coord: Coord(lat: la, lon: lo), address: [street, t["addr:city"] ?? ""].filter { !$0.isEmpty }.joined(separator: ", "), phone: t["phone"] ?? t["contact:phone"], url: t["website"] ?? t["contact:website"]), name != nil)
        }
        .sorted { Planner.distance($0.0.coord, c) < Planner.distance($1.0.coord, c) }
        let named = all.filter(\.1).map(\.0), bare = all.filter { !$0.1 }.map(\.0)
        return named + bare.filter { b in !named.contains { Planner.distance($0.coord, b.coord) < 0.15 } }.prefix(named.count >= 8 ? 0 : 8)
    }
    /// Ответ поиска по имени.
    static func names(_ d: Data) -> [Place] {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let l = j["features"] as? [[String: Any]] else { return [] }
        return l.compactMap { f in
            guard let p = f["properties"] as? [String: Any], let name = p["name"] as? String, let x = (f["geometry"] as? [String: Any])?["coordinates"] as? [Double], x.count == 2 else { return nil }
            let kind: PlaceKind = switch (p["osm_key"] as? String, p["osm_value"] as? String) { case (_, "museum"): .museum; case (_, "viewpoint"): .view; case (_, "restaurant"), (_, "bar"), (_, "pub"): .food; case (_, "cafe"): .cafe; case (_, "hotel"), (_, "hostel"), (_, "guest_house"): .stay; case ("shop", _): .shop; case ("natural", _), ("leisure", "park"): .nature; case ("tourism", _), ("historic", _): .sight; default: .other }
            let street = [p["street"] as? String, p["housenumber"] as? String].compactMap { $0 }.joined(separator: " ")
            return Place(name: name, kind: kind, coord: Coord(lat: x[1], lon: x[0]), address: [street, p["city"] as? String ?? "", p["country"] as? String ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
        }
    }
}
