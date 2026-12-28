import SwiftUI

/// Поездки файлом: PDF для анкеты или таблица.
struct ExportPage: View {
    @Environment(Store.self) private var store
    @State private var years = 5
    @State private var land: String?
    @State private var en = true
    @State private var off: Set<String> = []
    @State private var files: (pdf: URL, csv: URL)?

    private var from: String { years == 0 ? "1900-01-01" : DayText.text(Calendar(identifier: .gregorian).date(byAdding: .year, value: -years, to: DayText.date(store.today, tz: .current)) ?? .now, tz: .current) }

    var body: some View {
        let home = store.world.home?.code, all = Ledger.rows(store.journeys(), from: from, to: store.today) { $0 != home }
        let codes = Ledger.totals(all).map(\.code), zone = codes.contains { Schengen.zone.contains($0) }
        let list = all.filter { r in land.map { $0 == StayRule.schengen ? Schengen.zone.contains(r.code) : r.code == $0 } ?? true }
        let rows = list.filter { !off.contains($0.id) }, sum = Ledger.totals(rows)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Выгрузить поездки")).title()
                Segments([(1, L("Год")), (5, L("5 лет")), (10, L("10 лет")), (0, L("Всё"))], $years.animation(DS.quick))
                if codes.count > 1 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            Chip(title: L("Все страны"), on: land == nil) { withAnimation(DS.quick) { land = nil } }
                            if zone { Chip(title: "🇪🇺 " + L("Шенген"), on: land == StayRule.schengen) { withAnimation(DS.quick) { land = StayRule.schengen } } }
                            ForEach(codes, id: \.self) { c in Chip(title: "\(Atlas.flag(c)) \(Atlas.name(c))", on: land == c) { withAnimation(DS.quick) { land = c } } }
                        }
                        .padding(.horizontal, 16)
                    }
                    .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
                }
                if list.isEmpty {
                    Blank(icons: [("tablecells", 0x0F6170), ("airplane", 0x1669C0), ("calendar", 0xB4470B)], hex: 0x0F6170, title: L("Поездок за это время нет"), text: L("Запиши визит на странице страны или собери поездки из фото."))
                } else {
                    HStack(spacing: 8) {
                        number(rows.count, Fmt.word(rows.count, L("поездка"), L("поездки"), L("поездок")))
                        number(sum.count, Fmt.word(sum.count, L("страна"), L("страны"), L("стран")))
                        let d = sum.reduce(0) { $0 + $1.days }
                        number(d, Fmt.word(d, L("день"), L("дня"), L("дней")))
                    }
                    VStack(spacing: 0) {
                        ForEach(Array(list.reversed().enumerated()), id: \.element.id) { i, r in
                            let on = !off.contains(r.id)
                            Button { withAnimation(DS.quick) { if on { off.insert(r.id) } else { off.remove(r.id) } } } label: {
                                HStack(spacing: 11) {
                                    Text(Atlas.flag(r.code)).font(.title3)
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(Atlas.name(r.code)).font(.subheadline.weight(.semibold)).strikethrough(!on)
                                        Text("\(DocDate.text(r.from)) – \(DocDate.text(r.to)), \(Fmt.plural(r.days, L("день"), L("дня"), L("дней")))").font(.caption).foregroundStyle(DS.mut).lineLimit(1).minimumScaleFactor(0.8)
                                    }
                                    Spacer(minLength: 0)
                                    Check(on: on)
                                }
                                .frame(minHeight: 52).opacity(on ? 1 : 0.5).contentShape(.rect)
                            }
                            .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                            if i < list.count - 1 { Divider().padding(.leading, 38) }
                        }
                    }
                    .padding(.horizontal, 14).card()
                    Segments([(true, L("Файл на английском")), (false, L("На русском"))], $en)
                    Text(L("Даты по снимкам могут не совпасть с датой на границе. Сверь их со штампами.")).font(.caption).foregroundStyle(DS.mut).padding(.horizontal, 4)
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !rows.isEmpty {
                HStack(spacing: 8) {
                    if let files {
                        ShareLink(item: files.csv) { Label(L("Таблица"), systemImage: "tablecells") }.buttonStyle(Pill(look: .soft, wide: true)).background(DS.card, in: .capsule)
                        ShareLink(item: files.pdf) { Label("PDF", systemImage: "doc.richtext.fill") }.buttonStyle(Pill(look: .dark, wide: true))
                    } else { ProgressView().frame(maxWidth: .infinity, minHeight: 48) }
                }
                .dock()
            }
        }
        .task(id: "\(rows.map(\.id))\(en)\(store.world.name)") {
            guard !rows.isEmpty else { files = nil; return }
            files = Self.write(rows, name: store.world.name, en: en, from: years == 0 ? nil : from, to: store.today)
        }
        .sensoryFeedback(.selection, trigger: off)
    }

    private func number(_ n: Int, _ t: String) -> some View {
        VStack(alignment: .leading, spacing: 0) { Text("\(n)").font(.title2.weight(.bold)).monospacedDigit().contentTransition(.numericText()); Text(t).font(.caption).foregroundStyle(DS.mut) }
            .padding(.horizontal, 13).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).card(18)
    }

    // MARK: файлы

    @MainActor static func write(_ rows: [Ledger.Row], name: String, en: Bool, from: String?, to: String) -> (pdf: URL, csv: URL)? {
        let base = URL.temporaryDirectory.appending(path: en ? "Travel history" : "История поездок")
        let p = base.appendingPathExtension("pdf"), c = base.appendingPathExtension("csv")
        do { try pdf(rows, name: name, en: en, from: from, to: to).write(to: p, options: .atomic); try Data(Ledger.csv(rows, en: en).utf8).write(to: c, options: .atomic) } catch { return nil }
        return (p, c)
    }
    private static func date(_ s: String) -> String { let p = DayText.parts(s); return String(format: "%02d.%02d.%04d", p.2, p.1, p.0) }

    /// A4 с таблицей. Длинный список переходит на следующие листы, шапка повторяется.
    @MainActor static func pdf(_ rows: [Ledger.Row], name: String, en: Bool, from: String?, to: String) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842), left = 48.0, right = 547.0
        let cols: [Double] = [48, 128, 208, 254, 392]
        let ink = UIColor(red: 0.09, green: 0.09, blue: 0.1, alpha: 1), mut = UIColor(red: 0.42, green: 0.42, blue: 0.44, alpha: 1)
        func font(_ s: Double, _ w: UIFont.Weight = .regular) -> UIFont { .systemFont(ofSize: s, weight: w) }
        func put(_ s: String, _ x: Double, _ y: Double, _ f: UIFont, _ c: UIColor, width: Double = 480) {
            let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingTail
            (s as NSString).draw(in: CGRect(x: x, y: y, width: width, height: f.lineHeight + 2), withAttributes: [.font: f, .foregroundColor: c, .paragraphStyle: p])
        }
        return UIGraphicsPDFRenderer(bounds: page).pdfData { c in
            var y = 0.0, sheet = 0
            func line(_ y: Double, _ a: CGFloat) { ink.withAlphaComponent(a).setFill(); UIBezierPath(rect: CGRect(x: left, y: y, width: right - left, height: a > 0.5 ? 1 : 0.5)).fill() }
            func open() {
                c.beginPage(); sheet += 1; y = 48
                if sheet == 1 {
                    put(en ? "Travel history" : "История поездок", left, y, font(26, .bold), ink); y += 36
                    if !name.isEmpty { put(name, left, y, font(13, .semibold), ink); y += 18 }
                    put(from.map { "\(date($0)) – \(date(to))" } ?? (en ? "All trips up to \(date(to))" : "Все поездки до \(date(to))"), left, y, font(11), mut); y += 30
                }
                for (i, h) in Ledger.heads(en).enumerated() { put(h, cols[i], y, font(9, .semibold), mut, width: 130) }
                y += 15; line(y, 1); y += 7
                put("Daleko", left, 806, font(8), mut); put("\(sheet)", right - 20, 806, font(8), mut, width: 20)
            }
            open()
            for r in rows {
                if y > 770 { open() }
                put(date(r.from), cols[0], y, font(10.5), ink, width: 76); put(date(r.to), cols[1], y, font(10.5), ink, width: 76)
                put("\(r.days)", cols[2], y, font(10.5), ink, width: 42); put(Ledger.land(r.code, en), cols[3], y, font(10.5, .semibold), ink, width: 132)
                // Название страны вместо имени поездки повторять незачем.
                if r.name != Atlas.name(r.code) { put(r.name, cols[4], y, font(10.5), mut, width: right - cols[4]) }
                y += 19; line(y - 4, 0.14)
            }
            let sum = Ledger.totals(rows)
            if y + 50 > 770 { open() }
            y += 18; put(en ? "Days by country" : "Дни по странам", left, y, font(13, .bold), ink); y += 22
            for x in sum {
                if y > 780 { open() }
                put(Ledger.land(x.code, en), left, y, font(10.5), ink, width: 200); put("\(x.days)", cols[3], y, font(10.5, .semibold), ink, width: 60); y += 16
            }
        }
    }
}
