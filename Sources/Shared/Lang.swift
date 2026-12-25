import Foundation

/// Язык интерфейса. Русский текст в коде служит ключом, английский лежит в en.json.
enum Lang {
    private static let store = UserDefaults(suiteName: Glance.group) ?? .standard
    static var current: String = UserDefaults.standard.string(forKey: "forceLang") ?? store.string(forKey: "lang") ?? "ru" { didSet { store.set(current, forKey: "lang") } }
    static var en: Bool { current == "en" }
    static var locale: Locale { Locale(identifier: en ? "en_GB" : "ru_RU") }
    static var decimal: String { en ? "." : "," }
    fileprivate static let words: [String: String] = {
        guard let u = Bundle.main.url(forResource: "en", withExtension: "json"), let d = try? Data(contentsOf: u) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: d)) ?? [:]
    }()
    /// Перевод готовой строки без вставок.
    static func word(_ s: String) -> String { en ? words[s] ?? s : s }
}

/// Строка со вставками, которая помнит свой шаблон.
struct Phrased: ExpressibleByStringInterpolation {
    var key: String
    var args: [String]
    init(stringLiteral v: String) { key = v; args = [] }
    init(stringInterpolation s: StringInterpolation) { key = s.key; args = s.args }
    struct StringInterpolation: StringInterpolationProtocol {
        var key = "", args: [String] = []
        init(literalCapacity: Int, interpolationCount: Int) {}
        mutating func appendLiteral(_ s: String) { key += s }
        mutating func appendInterpolation<T>(_ v: T) { key += "%@"; args.append(String(describing: v)) }
    }
}

func L(_ p: Phrased) -> String {
    let f = Lang.en ? Lang.words[p.key] ?? p.key : p.key
    guard !p.args.isEmpty else { return f }
    // %1 и %2 нужны там, где порядок слов другой.
    if !f.contains("%@") { return p.args.enumerated().reversed().reduce(f) { $0.replacingOccurrences(of: "%\($1.offset + 1)", with: $1.element) } }
    var r = "", i = 0
    let parts = f.components(separatedBy: "%@")
    for (n, x) in parts.enumerated() {
        r += x
        if n < parts.count - 1 { r += i < p.args.count ? p.args[i] : ""; i += 1 }
    }
    return r
}
