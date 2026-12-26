import SwiftUI

/// Справка о стране плитками: время, деньги, розетки, дорога.
struct CountryFacts: View {
    var code: String
    /// Только то, что нужно в дороге: для экрана въезда.
    var brief = false
    @Environment(Store.self) private var store
    var body: some View {
        if let f = Facts.all[code] {
            let tz = f.tz, me = store.world.home.flatMap { Cities.shared.at($0.coord)?.town.tz } ?? .current
            VStack(alignment: .leading, spacing: 10) {
                VStack(spacing: 0) {
                    let r = rows(f, tz, me)
                    ForEach(Array(stride(from: 0, to: r.count, by: 2)), id: \.self) { i in
                        if i > 0 { Divider() }
                        HStack(alignment: .top, spacing: 10) { r[i]; if i + 1 < r.count { r[i + 1] } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) } }.padding(.vertical, 11)
                    }
                }
                .padding(.horizontal, 13).padding(.vertical, 3).card(24)
                if let g = f.g {
                    HStack(spacing: 12) {
                        ForEach(Array(g.prefix(4)), id: \.self) { k in VStack(spacing: 3) { Plug(kind: k).frame(width: 36, height: 36); Text(String(k)).font(.caption2.weight(.semibold)) } }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L("Розетки \(g.map(String.init).joined(separator: ", "))")).font(.subheadline.weight(.medium))
                            Text([f.v.map { L("\($0.map(String.init).joined(separator: "/")) В") }, adapter(g)].compactMap { $0 }.joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12).card(22)
                }
                if !brief, let tz, let c = f.capitalCoord, let s = Sun(c, day: store.now, tz: tz) {
                    Label(L("\(f.capital ?? ""): восход \(Fmt.time(s.rise)), закат \(Fmt.time(s.set))"), systemImage: "sun.horizon.fill").font(.footnote).foregroundStyle(DS.mut)
                }
                if !brief { Text(L("Данные GeoNames и Wikidata. Экстренные номера сверены \(Emergency.checked).")).font(.caption2).foregroundStyle(DS.mut) }
            }
        }
    }
    private func rows(_ f: Facts, _ tz: TimeZone?, _ me: TimeZone) -> [Cell] {
        var r: [Cell] = []
        func add(_ i: String, _ h: UInt32, _ a: String, _ b: String, _ c: String?) { r.append(Cell(icon: i, hex: h, name: a, value: b, note: c)) }
        if let tz { add("clock.fill", 0x4338B8, L("Там сейчас"), Fmt.time(DayText.minute(store.now, tz: tz)), Geo.gap(me, tz, at: store.now)) }
        add("banknote.fill", 0x16834F, L("Валюта"), f.c, rate(f.c))
        if let e = Emergency.info(code) { add("sos", 0xC4213A, L("Экстренный"), e.main, e.source) }
        add("phone.fill", 0x0F6170, L("Код и домен"), "+\(f.f)", f.t)
        if let d = f.d { add("car.fill", 0x6A45C8, L("Движение"), d == "l" ? L("левостороннее") : L("правостороннее"), differs(d)) }
        if !f.languages.isEmpty { add("character.bubble.fill", 0xC02860, L("Языки"), f.languages, nil) }
        if !brief {
            if let c = f.capital { add("building.columns.fill", 0x8A4B10, L("Столица"), c, near(f)) }
            add("person.2.fill", 0xB4470B, L("Население"), people(f.p), f.a > 0 ? L("\(Fmt.whole(Double(f.a))) км²") : nil)
        }
        return r
    }
    private struct Cell: View {
        var icon: String, hex: UInt32, name: String, value: String, note: String?
        var body: some View {
            HStack(alignment: .top, spacing: 9) {
                Plate(icon: icon, hex: hex, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.caption2).foregroundStyle(DS.mut)
                    Text(value).font(.subheadline.weight(.semibold)).lineLimit(3).minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
                    if let note { Text(note).font(.caption2).foregroundStyle(DS.mut).lineLimit(1).minimumScaleFactor(0.8) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading).accessibilityElement(children: .combine)
        }
    }
    private func people(_ n: Int) -> String { n >= 1_000_000 ? L("\(String(format: "%.1f", Double(n) / 1_000_000).replacingOccurrences(of: ".", with: Lang.decimal)) млн") : Fmt.whole(Double(n)) }
    private func near(_ f: Facts) -> String? {
        guard let c = f.capitalCoord, let a = Heritage.all(.air).filter({ $0.c == code && $0.w != nil }).min(by: { Planner.distance($0.coord, c) < Planner.distance($1.coord, c) }), Planner.distance(a.coord, c) < 70 else { return nil }
        return L("аэропорт \(a.w ?? "")")
    }
    private func rate(_ c: String) -> String? {
        let mine = store.world.home?.code.flatMap { Facts.all[$0]?.c } ?? store.trip?.currency ?? "EUR"
        if mine == c { return L("как дома") }
        guard let r = Rates.rate(mine, c) else { return Lang.locale.localizedString(forCurrencyCode: c) }
        return "1 \(mine) = \(Money.text((r * 100).rounded() / 100, c))"
    }
    private func differs(_ d: String) -> String? { store.world.home?.code.flatMap { Facts.all[$0]?.d }.map { $0 == d ? L("как дома") : L("не как дома") } }
    private func adapter(_ g: String) -> String? { store.world.home?.code.flatMap { $0 == code ? nil : Facts.all[$0]?.g }.map { Facts.fits($0, g) ? L("переходник не нужен") : L("нужен переходник") } }
}

/// Лицо розетки: где какие отверстия.
struct Plug: View {
    var kind: Character
    var body: some View {
        Canvas { c, z in
            let s = z.width, ink = GraphicsContext.Shading.color(DS.ink)
            c.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: s, height: s), cornerRadius: s * 0.28), with: .color(DS.fill))
            c.stroke(Path(roundedRect: CGRect(x: 0.5, y: 0.5, width: s - 1, height: s - 1), cornerRadius: s * 0.28), with: .color(DS.line), lineWidth: 1)
            func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat = 0.06) { c.fill(Path(ellipseIn: CGRect(x: (x - r) * s, y: (y - r) * s, width: r * 2 * s, height: r * 2 * s)), with: ink) }
            func slot(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ a: Double = 0) {
                var g = c; g.translateBy(x: x * s, y: y * s); g.rotate(by: .degrees(a))
                g.fill(Path(roundedRect: CGRect(x: -w * s / 2, y: -h * s / 2, width: w * s, height: h * s), cornerRadius: s * 0.015), with: ink)
            }
            switch kind {
            case "A": slot(0.36, 0.5, 0.06, 0.24); slot(0.64, 0.5, 0.06, 0.24)
            case "B": slot(0.36, 0.42, 0.06, 0.22); slot(0.64, 0.42, 0.06, 0.22); dot(0.5, 0.7, 0.07)
            case "C": dot(0.33, 0.5); dot(0.67, 0.5)
            case "D", "M": dot(0.5, 0.3, 0.09); dot(0.32, 0.64, 0.07); dot(0.68, 0.64, 0.07)
            case "E": dot(0.33, 0.55); dot(0.67, 0.55); dot(0.5, 0.28, 0.045)
            case "F": dot(0.33, 0.5); dot(0.67, 0.5); slot(0.5, 0.14, 0.12, 0.06); slot(0.5, 0.86, 0.12, 0.06)
            case "G": slot(0.5, 0.3, 0.09, 0.2); slot(0.31, 0.65, 0.18, 0.08); slot(0.69, 0.65, 0.18, 0.08)
            case "H", "O": dot(0.34, 0.4); dot(0.66, 0.4); dot(0.5, 0.68)
            case "I": slot(0.34, 0.42, 0.065, 0.22, 30); slot(0.66, 0.42, 0.065, 0.22, -30); slot(0.5, 0.72, 0.065, 0.2)
            case "J", "N": dot(0.3, 0.5); dot(0.7, 0.5); dot(0.5, 0.62)
            case "K": dot(0.33, 0.44); dot(0.67, 0.44); c.stroke(Path { $0.addArc(center: CGPoint(x: s * 0.5, y: s * 0.66), radius: s * 0.1, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false) }, with: ink, lineWidth: 2)
            case "L": dot(0.5, 0.26); dot(0.5, 0.5); dot(0.5, 0.74)
            default: dot(0.33, 0.5); dot(0.67, 0.5)
            }
        }
        .accessibilityHidden(true)
    }
}
