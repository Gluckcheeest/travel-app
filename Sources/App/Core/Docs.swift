import Foundation

enum DocKind: String, Codable, CaseIterable, Identifiable {
    case passport, visa, insurance, flight, train, stay, ticket, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .passport: L("Паспорт")
        case .visa: L("Виза")
        case .insurance: L("Страховка")
        case .flight: L("Рейс")
        case .train: L("Поезд или автобус")
        case .stay: L("Жильё")
        case .ticket: L("Билет")
        case .other: L("Документ")
        }
    }
    var numberTitle: String {
        switch self {
        case .passport, .visa: L("Номер")
        case .insurance: L("Номер полиса")
        case .flight: L("Номер рейса")
        case .train, .ticket, .stay, .other: L("Номер брони")
        }
    }
    /// Личные документы нужны во всех поездках.
    var personal: Bool { self == .passport || self == .visa }
    /// Документы со сроком действия, а не с датой события.
    var expires: Bool { personal || self == .insurance }
}

struct DocFile: Codable, Identifiable, Hashable { var id = UUID(); var pdf: Bool }

struct Doc: Codable, Identifiable, Hashable {
    var id = UUID()
    var kind: DocKind
    var title: String = ""
    var number: String = ""
    /// Срок действия или день события, ГГГГ-ММ-ДД.
    var date: String?
    var note: String = ""
    var files: [DocFile] = []
    /// nil: общий для всех поездок.
    var tripID: UUID?

    var name: String { title.isEmpty ? kind.title : title }

    enum Warning: Equatable { case expired, beforeTripEnds, soonAfter }
    /// Проверка срока относительно конца поездки.
    func warning(tripEnd: String, today: String) -> Warning? {
        guard kind.expires, let date else { return nil }
        if date < today { return .expired }
        if date < tripEnd { return .beforeTripEnds }
        let utc = TimeZone(secondsFromGMT: 0)!
        let (y, m, d) = DayText.parts(tripEnd)
        let limit = DayText.text(DayText.calendar(utc).date(from: DateComponents(year: y, month: m + 3, day: d)) ?? .distantPast, tz: utc)
        return kind == .passport && date < limit ? .soonAfter : nil
    }
}
