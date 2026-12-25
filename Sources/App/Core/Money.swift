import Foundation

struct Person: Codable, Identifiable, Hashable { var id = UUID(); var name: String }

enum Spend: String, Codable, CaseIterable, Identifiable {
    case food, transport, stay, tickets, shopping, health, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .food: L("Еда")
        case .transport: L("Дорога")
        case .stay: L("Жильё")
        case .tickets: L("Билеты")
        case .shopping: L("Покупки")
        case .health: L("Здоровье")
        case .other: L("Другое")
        }
    }
}

struct Expense: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var amount: Double
    var currency: String
    /// Сколько валюты поездки стоит единица этой валюты. Запоминается в день траты.
    var rate: Double = 1
    var kind: Spend = .other
    var date: String
    var payer: UUID
    /// За кого заплачено. Поровну.
    var split: [UUID]
    /// Разовая трата (жильё, билеты) не съедает дневной лимит.
    var oneOff = false
    var value: Double { amount * rate }
}

/// Возврат долга между участниками.
struct Transfer: Codable, Identifiable, Hashable { var id = UUID(); var from: UUID; var to: UUID; var amount: Double; var date: String }

struct DayBudget: Equatable { var limit: Double; var spent: Double; var left: Double { limit - spent } }

enum Money {
    static func total(_ t: Trip) -> Double { t.expenses.reduce(0) { $0 + $1.value } }

    static func byKind(_ t: Trip) -> [(Spend, Double)] {
        let groups = Dictionary(grouping: t.expenses, by: \.kind)
        return groups.map { kind, list in (kind, list.reduce(0) { $0 + $1.value }) }.sorted { $0.1 > $1.1 }
    }

    /// Лимит на день: остаток бюджета без разовых трат делится на оставшиеся дни.
    static func today(_ t: Trip, day: Int) -> DayBudget? {
        guard let budget = t.budget, t.days.indices.contains(day) else { return nil }
        let date = t.dateText(ofDay: day)
        let big = t.expenses.filter(\.oneOff).reduce(0) { $0 + $1.value }
        let daily = t.expenses.filter { !$0.oneOff }
        let before = daily.filter { $0.date < date }.reduce(0) { $0 + $1.value }
        let spent = daily.filter { $0.date == date }.reduce(0) { $0 + $1.value }
        return DayBudget(limit: max(0, budget - big - before) / Double(t.days.count - day), spent: spent)
    }

    /// Плюс: человеку должны. Минус: должен он.
    static func balances(_ t: Trip) -> [UUID: Double] {
        var b = Dictionary(uniqueKeysWithValues: t.people.map { ($0.id, 0.0) })
        for e in t.expenses {
            let who = e.split.filter { b[$0] != nil }
            guard b[e.payer] != nil, !who.isEmpty else { continue }
            b[e.payer]! += e.value
            for w in who { b[w]! -= e.value / Double(who.count) }
        }
        for x in t.transfers where b[x.from] != nil && b[x.to] != nil { b[x.from]! += x.amount; b[x.to]! -= x.amount }
        return b
    }

    /// Кто кому переводит, чтобы закрыть долги за наименьшее число переводов.
    static func debts(_ t: Trip) -> [(from: Person, to: Person, amount: Double)] {
        let b = balances(t)
        var list = t.people.map { ($0, b[$0.id] ?? 0) }
        var r: [(from: Person, to: Person, amount: Double)] = []
        for _ in 0..<max(1, t.people.count * 2) {
            list.sort { $0.1 < $1.1 }
            guard let low = list.first, let high = list.last else { break }
            let v = ((min(-low.1, high.1)) * 100).rounded() / 100
            guard v >= 0.01 else { break }
            r.append((low.0, high.0, v))
            list[0].1 += v
            list[list.count - 1].1 -= v
        }
        return r
    }

    private static let signs = ["EUR": "€", "USD": "$", "GBP": "£", "RON": "лей", "UAH": "₴", "PLN": "zł", "TRY": "₺", "JPY": "¥", "KZT": "₸", "GEL": "₾", "RUB": "₽", "ILS": "₪", "INR": "₹", "CZK": "Kč", "HUF": "Ft"]
    static let popular = ["EUR", "RON", "MDL", "UAH", "USD", "GBP", "PLN", "HUF", "CZK", "CHF", "TRY", "BGN", "GEL", "AED", "THB", "JPY"]

    static func sign(_ code: String) -> String { code == "RON" ? L("лей") : signs[code] ?? code }
    static func text(_ v: Double, _ code: String) -> String {
        let cents = Int((abs(v) * 100).rounded())
        var whole = String(cents / 100), out = ""
        while whole.count > 3 { out = "\u{00A0}" + whole.suffix(3) + out; whole = String(whole.dropLast(3)) }
        let tail = cents % 100 == 0 || cents >= 1_000_000 ? "" : Lang.decimal + String(format: "%02d", cents % 100)
        return (v < 0 && cents > 0 ? "−" : "") + whole + out + tail + "\u{00A0}" + sign(code)
    }
    /// Понимает и «12,50», и «1 234.5».
    static func parse(_ s: String) -> Double? {
        let x = s.filter { !$0.isWhitespace && $0 != "\u{00A0}" }.replacingOccurrences(of: ",", with: ".")
        guard let v = Double(x), v.isFinite, v > 0, v < 1e9 else { return nil }
        return v
    }
    /// Число для поля ввода.
    static func input(_ v: Double) -> String {
        let s = String(format: "%.2f", v)
        return (s.hasSuffix(".00") ? String(s.dropLast(3)) : s).replacingOccurrences(of: ".", with: Lang.decimal)
    }
}

/// Разбор строк чека, которые распознал телефон.
enum Receipt {
    struct Result: Equatable { var total: Double?; var currency: String?; var title: String? }

    private static let totals = ["total", "итог", "всього", "до сплати", "к оплате", "importe", "suma", "sumă", "de plata", "de plată", "summe", "gesamt", "montant", "a payer", "à payer", "toplam", "razem", "összesen", "celkem", "σύνολο"]
    private static let notTotal = ["subtotal", "sub total", "sub-total", "tva", "iva", "vat", "tax", "mwst", "пдв", "ндс", "base", "discount", "reducere", "descuento", "знижка", "скидка", "items", "articole"]
    private static let cash = ["cash", "efectivo", "cambio", "change", "rest", "numerar", "готівка", "решта", "наличн", "сдача", "entregado"]

    static func numbers(_ s: String) -> [Double] {
        let re = try! NSRegularExpression(pattern: #"(?<![\d.,])(\d{1,3}(?:[ .,]\d{3})+|\d+)[.,](\d{2})(?![\d.,]*\d)"#)
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { m in
            guard let a = Range(m.range(at: 1), in: s), let b = Range(m.range(at: 2), in: s) else { return nil }
            return Double(s[a].filter(\.isNumber) + "." + s[b])
        }
    }

    static func parse(_ rows: [String]) -> Result {
        var total: Double?
        for r in rows {
            let l = r.lowercased()
            guard totals.contains(where: l.contains), !notTotal.contains(where: l.contains), let v = numbers(r).max() else { continue }
            total = max(total ?? 0, v)
        }
        if total == nil {
            total = rows.filter { r in let l = r.lowercased(); return !cash.contains(where: l.contains) && !notTotal.contains(where: l.contains) }.flatMap(numbers).max()
        }
        let all = " " + rows.joined(separator: " ").lowercased() + " "
        let marks: [(String, [String])] = [("EUR", ["€", " eur"]), ("RON", [" ron", " lei "]), ("MDL", [" mdl"]), ("UAH", ["₴", " грн", " uah"]), ("GBP", ["£", " gbp"]),
                                           ("PLN", [" pln", " zł"]), ("TRY", ["₺"]), ("HUF", [" huf", " ft "]), ("CZK", [" kč", " czk"]), ("USD", ["$", " usd"])]
        let currency = marks.first { $0.1.contains(where: all.contains) }?.0
        let title = rows.first { r in r.filter(\.isLetter).count >= 3 && numbers(r).isEmpty }.map { String($0.trimmingCharacters(in: .whitespaces).prefix(40)) }
        return Result(total: total, currency: currency, title: title)
    }
}
