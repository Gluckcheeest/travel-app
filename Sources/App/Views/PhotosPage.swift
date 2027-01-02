import MapKit
import AVKit
import SwiftUI

/// Снимок из медиатеки.
struct Thumb: View {
    var id: String
    var size: CGFloat = 260
    var video = false
    @State private var image: UIImage?
    var body: some View {
        DS.fill.overlay { if let image { Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false).transition(.opacity) } }.clipped().contentShape(.rect)
            .overlay(alignment: .bottomTrailing) { if video { Image(systemName: "play.fill").font(.system(size: 10)).foregroundStyle(.white).shadow(radius: 2).padding(6) } }
            .task(id: id) {
                // Копия с телефона сразу, чёткая из iCloud следом.
                if image == nil, let i = await Library.quick(id, size), !Task.isCancelled { withAnimation(.easeOut(duration: 0.18)) { image = i } }
                if let i = await Library.picture(id, size), !Task.isCancelled { withAnimation(.easeOut(duration: 0.18)) { image = i } }
            }
            .accessibilityLabel(video ? L("Видео") : L("Фото"))
    }
}

/// Лучший кадр из списка.
struct Cover: View {
    var ids: [String]
    var size: CGFloat = 600
    @State private var best: String?
    var body: some View {
        Group { if let best { Thumb(id: best, size: size) } else { DS.fill } }
            // Первый кадр виден сразу, лучший сменит его, когда найдётся.
            .task(id: ids.first) { if best == nil { best = ids.first }; best = await Library.shared.cover(ids) }
    }
}

func townName(_ k: String?) -> String? { k.flatMap { Cities.shared.byKey($0)?.name } }

/// «10–13 октября 2025», «28 апреля – 5 мая 2026».
func span(_ a: String, _ b: String) -> String {
    let utc = TimeZone(secondsFromGMT: 0)!, x = DayText.date(a, tz: utc), y = DayText.date(b, tz: utc)
    if a == b { return DocDate.text(a) }
    if a.prefix(7) == b.prefix(7) { return "\(DayText.parts(a).2)–\(DocDate.text(b))" }
    return (a.prefix(4) == b.prefix(4) ? RuDate.long(x, utc) : DocDate.text(a)) + " – " + (a.prefix(4) == b.prefix(4) ? "\(RuDate.long(y, utc)) \(b.prefix(4))" : DocDate.text(b))
}

struct PhotosPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var text = ""
    @State private var found: [Snap]?
    @State private var query = PhotoWords.Query()
    @State private var albums: [Library.Album] = []
    private let lib = Library.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L("Фото")).title()
                    Spacer()
                    if !lib.snaps.isEmpty { more }
                }.headRow()
                if lib.progress != nil { reading } else if lib.snaps.isEmpty { start } else { search; if let found { results(found) } else { main } }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .scrollDismissesKeyboard(.interactively)
        .task { await lib.open(home: store.world.home?.coord) }
        .task(id: "\(text)\(lib.labels.count / 200)") {
            guard text.trimmingCharacters(in: .whitespaces).count > 1 else { found = nil; return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let t = text, s = lib.snaps, l = lib.labels
            let codes = Dictionary(uniqueKeysWithValues: Set(s.compactMap(\.code)).map { ($0, Atlas.name($0)) })
            let towns = Dictionary(uniqueKeysWithValues: lib.towns.compactMap { x in townName(x.id).map { (x.id, $0) } })
            let r = await Task.detached { () -> (PhotoWords.Query, [Snap]) in
                let q = PhotoWords.parse(t, countries: codes, towns: towns)
                return (q, s.filter { !$0.screen && PhotoWords.match(q, $0, labels: l[$0.id]) }.reversed())
            }.value
            if !Task.isCancelled { query = r.0; found = r.1 }
        }
    }

    private var start: some View {
        Blank(icons: [("photo.fill", 0x9A2C8F), ("mappin", 0xE8501F), ("globe.europe.africa.fill", 0x1669C0)], hex: 0x9A2C8F, title: L("Твоя карта уже в телефоне"), text: L("Телефон прочитает даты и геометки снимков, сам соберёт поездки, города и карту. Ничего не отправляется: ни фото, ни места.")) {
            if lib.access == .denied {
                Text(L("Нет доступа к фото. Разреши его в Настройках iPhone: Приложения, Daleko, Фото.")).foregroundStyle(DS.bad)
                Button(L("Открыть Настройки")) { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.buttonStyle(Pill(look: .dark, wide: true))
            } else {
                Button { read() } label: { Label(L("Собрать из фото"), systemImage: "photo.stack.fill") }.buttonStyle(Pill(look: .dark, wide: true))
            }
        }
    }
    private var reading: some View {
        VStack(spacing: 10) {
            Voyage(icons: [("photo.fill", 0x9A2C8F), ("mappin", 0xE8501F), ("flag.fill", 0xC76A00)], hex: 0x9A2C8F)
            Text("\(Int((lib.progress ?? 0) * 100))%").font(.face(40, .bold)).contentTransition(.numericText()).monospacedDigit()
            Bar(part: lib.progress ?? 0, color: DS.ink)
            Text(L("Читаю геометки")).foregroundStyle(DS.mut)
        }
        .padding(12).padding(.bottom, 6).card(28)
    }
    private func read() { Task { @MainActor in if await lib.ask() { await lib.scan() } } }

    private var more: some View {
        Menu {
            Button { read() } label: { Label(L("Прочитать заново"), systemImage: "arrow.clockwise") }
            Button { ui.page = .albums } label: { Label(lib.scope.isEmpty ? L("Выбрать альбомы") : L("Альбомы: \(lib.scope.count)"), systemImage: "rectangle.stack") }
            Button { ui.page = .strange } label: { Label(L("Странные даты"), systemImage: "calendar.badge.exclamationmark") }
            if lib.access == .limited { Button { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } label: { Label(L("Открыть доступ ко всем фото"), systemImage: "lock.open") } }
            Button(role: .destructive) { lib.forget() } label: { Label(L("Забыть список"), systemImage: "trash") }
        } label: { RoundFace(icon: "ellipsis").glass(.circle) }.accessibilityLabel(L("Ещё"))
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(DS.mut)
                TextField(L("Закат на море, Испания 2025"), text: $text).autocorrectionDisabled().submitLabel(.search)
                if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(DS.mut) }.accessibilityLabel(L("Очистить")) }
            }
            .padding(.horizontal, 13).frame(minHeight: 46).background(DS.card, in: .rect(cornerRadius: 16, style: .continuous))
            if let p = lib.seeing {
                HStack(spacing: 10) { Bar(part: p, color: DS.ink); Text("\(Int(p * 100))%").font(.caption.monospacedDigit()); Button(L("Пауза")) { lib.pause() }.font(.caption.weight(.semibold)) }
                Text(L("Телефон учится узнавать, что на снимках. Можно пользоваться дальше.")).font(.caption).foregroundStyle(DS.mut)
            } else if !text.isEmpty, !query.labels.isEmpty, lib.labels.count < lib.snaps.filter({ !$0.screen }).count * 9 / 10 {
                Button { Task { await lib.see() } } label: { Label(L("Разобрать, что на снимках"), systemImage: "sparkle.magnifyingglass") }.buttonStyle(Pill(look: .dark, wide: true))
                Text(L("Места и даты ищутся сразу. Чтобы искать «закат» или «собака», телефон один раз просмотрит снимки. Это идёт без интернета.")).font(.caption).foregroundStyle(DS.mut)
            }
        }
    }
    @ViewBuilder private func results(_ r: [Snap]) -> some View {
        if !query.unknown.isEmpty { Text(L("Не понял: \(query.unknown.joined(separator: ", "))")).font(.caption).foregroundStyle(DS.mut) }
        Text(r.isEmpty ? L("Ничего не нашлось") : Fmt.plural(r.count, L("снимок"), L("снимка"), L("снимков"))).font(.subheadline.bold())
        Grid3(snaps: Array(r.prefix(600)))
    }

    @ViewBuilder private var main: some View {
        let s = lib.snaps.filter { !$0.screen }, video = s.filter(\.video).count, tagged = s.filter { $0.a != nil }.count
        HStack(spacing: 8) {
            cell(Fmt.whole(Double(s.count - video)), L("фото")); cell(Fmt.whole(Double(video)), L("видео")); cell(Fmt.whole(Double(tagged)), L("с местом")); cell("\(lib.towns.filter { !$0.passing }.count)", Fmt.word(lib.towns.filter { !$0.passing }.count, L("город"), L("города"), L("городов")))
        }
        .padding(.vertical, 12).card()
        let new = fresh
        if !new.isEmpty {
            Button { add(new) } label: { Label(L("Добавить на карту: \(Fmt.plural(new.count, L("поездка"), L("поездки"), L("поездок")))"), systemImage: "plus") }.buttonStyle(Pill(look: .dark, wide: true))
        }
        let m = Snaps.memories(lib.snaps, today: store.today, span: 3)
        if !m.isEmpty {
            Head(L("На этой неделе"), link: L("Все")) { ui.page = .memories }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(m, id: \.year) { y, list in
                        Button { ui.page = .memories } label: {
                            Cover(ids: covers(list), size: 360).frame(width: 118, height: 150).overlay(alignment: .bottomLeading) { label(y, Fmt.plural(list.count, L("снимок"), L("снимка"), L("снимков"))) }.clipShape(.rect(cornerRadius: 16))
                        }
                        .buttonStyle(Press())
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
        if !lib.outings.isEmpty {
            Head(L("Поездки"))
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(lib.outings) { o in
                        Button { ui.page = .outing(o.id) } label: {
                            Cover(ids: o.covers).frame(width: 214, height: 140).overlay(alignment: .bottomLeading) { label("\(o.lands { Cities.shared.byKey($0)?.code }.prefix(3).map(Atlas.flag).joined()) \(o.title { townName($0) })", "\(span(o.from, o.to)), \(Fmt.plural(o.ids.count, L("снимок"), L("снимка"), L("снимков")))") }.clipShape(.rect(cornerRadius: 18))
                        }
                        .buttonStyle(Press())
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 140).scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
        Head(L("Страны и города"))
        let groups = Dictionary(grouping: lib.towns, by: \.code).map { (code: $0.key, towns: $0.value, n: $0.value.reduce(0) { $0 + $1.count }) }.sorted { $0.n > $1.n }
        ForEach(groups, id: \.code) { g in
            VStack(alignment: .leading, spacing: 8) {
                Button { ui.page = .photoCountry(g.code, nil) } label: {
                    HStack(spacing: 8) { Text(Atlas.flag(g.code)).font(.body); Text(Atlas.name(g.code)).font(.subheadline.weight(.semibold)); Spacer(); Text(Fmt.whole(Double(g.n))).font(.footnote).foregroundStyle(DS.mut).monospacedDigit(); Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }.contentShape(.rect)
                }
                .buttonStyle(Press())
                let stay = g.towns.filter { !$0.passing }, pass = g.towns.filter(\.passing)
                if !g.towns.isEmpty {
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 8) {
                            ForEach((stay + pass).prefix(40)) { t in
                                Button { ui.page = .photoCountry(g.code, t.id) } label: {
                                    Cover(ids: t.covers, size: 300).frame(width: 104, height: 104).overlay(alignment: .bottomLeading) { label(townName(t.id) ?? "", t.passing ? L("\(t.count), проездом") : Fmt.whole(Double(t.count))) }.clipShape(.rect(cornerRadius: 14))
                                }
                                .buttonStyle(Press())
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                    .frame(height: 104).scrollIndicators(.hidden).padding(.horizontal, -12)
                }
            }
            .padding(12).card()
        }
    }

    private func cell(_ a: String, _ b: String) -> some View { VStack(spacing: 1) { Text(a).font(.subheadline.bold()).monospacedDigit(); Text(b).font(.caption2).foregroundStyle(DS.mut) }.frame(maxWidth: .infinity) }
    private func label(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 0) { Text(a).font(.footnote.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading); Text(b).font(.caption2).opacity(0.85).lineLimit(1) }
            .foregroundStyle(.white).padding(9).frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom))
    }
    private func covers(_ l: [Snap]) -> [String] { (l.filter(\.fav) + l.filter { !$0.video }).map(\.id) + l.prefix(1).map(\.id) }

    /// Поездки, которых ещё нет ни в хронике, ни среди найденных раньше.
    private var fresh: [PastTrip] {
        let home = store.world.home?.code ?? lib.homeTown.map { String($0.prefix(2)) }
        var r: [PastTrip] = []
        for s in lib.snaps where !s.air && !s.screen {
            guard let c = s.code, c != home else { continue }
            if let i = r.lastIndex(where: { $0.code == c }), DayText.days(from: r[i].to, to: s.d) <= 4 { r[i].to = max(r[i].to, s.d); r[i].photos += 1 } else { r.append(PastTrip(code: c, from: s.d, to: s.d, photos: 1)) }
        }
        return r.filter { p in !store.world.past.contains { $0.code == p.code && $0.from <= p.to && p.from <= $0.to } && !store.world.visits.contains { $0.code == p.code && $0.from <= p.to && p.from <= $0.to } && !store.trips.contains { !$0.isSample && $0.code == p.code && $0.start <= p.to && p.from <= $0.dateText(ofDay: $0.days.count - 1) } }
    }
    private func add(_ new: [PastTrip]) {
        store.changeWorld(L("Добавлено: \(Fmt.plural(new.count, L("поездка"), L("поездки"), L("поездок")))")) { w in
            w.past += new
            // Дом берём из фото, только если он ещё не указан.
            if w.home == nil, let t = lib.homeTown.flatMap({ Cities.shared.byKey($0) }) { w.home = Home(name: t.name, code: t.code, coord: t.coord) }
        }
    }
}

/// Сетка снимков с просмотром и выбором.
struct Grid3: View {
    var snaps: [Snap]
    var picking = false
    var chosen: Binding<Set<String>> = .constant([])
    @State private var open: Snap?
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 4), spacing: 3) {
            ForEach(snaps) { s in
                let on = chosen.wrappedValue.contains(s.id)
                Button { if picking { if on { chosen.wrappedValue.remove(s.id) } else { chosen.wrappedValue.insert(s.id) } } else { open = s } } label: {
                    Thumb(id: s.id, size: 220, video: s.video).aspectRatio(1, contentMode: .fit)
                        .overlay(alignment: .topTrailing) { if picking { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.body).foregroundStyle(.white, on ? Color(hex: 0x1669C0) : .clear).shadow(radius: 2).padding(5) } }
                        .overlay { if on { Color.white.opacity(0.25) } }.clipShape(.rect(cornerRadius: 6)).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .fullScreenCover(item: $open) { SnapViewer(list: snaps, at: $0.id) }
    }
}

struct SnapViewer: View {
    var list: [Snap]
    @State var at: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let s = list.first { $0.id == at }
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            TabView(selection: $at) { ForEach(list) { x in Big(snap: x, on: x.id == at).tag(x.id) } }.tabViewStyle(.page(indexDisplayMode: .never)).ignoresSafeArea()
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    if let n = townName(s?.town) { Text(s?.near == true ? L("Рядом: \(n)") : n).font(.subheadline.weight(.semibold)) }
                    if let s { Text("\(DocDate.text(s.d)), \(Fmt.time(s.m))").font(.caption).opacity(0.8) }
                }
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").font(.subheadline.bold()).frame(width: 40, height: 40).background(.white.opacity(0.16), in: .circle) }.accessibilityLabel(L("Закрыть"))
            }
            .foregroundStyle(.white).padding(.horizontal, 16).padding(.top, 6)
        }
        .environment(\.colorScheme, .dark)
    }
    private struct Big: View {
        var snap: Snap
        var on: Bool
        @State private var image: UIImage?
        @State private var player: AVPlayer?
        var body: some View {
            ZStack {
                if let player { VideoPlayer(player: player) } else if let image { ZoomImage(image: image) } else { ProgressView().tint(.white) }
            }
            .task(id: on) {
                guard on else { player?.pause(); player = nil; return }
                if snap.video, let i = await Library.film(snap.id) { let p = AVPlayer(playerItem: i); player = p; p.play() } else { image = await Library.picture(snap.id, 2000) }
            }
        }
    }
}

/// Снимки страны или города по месяцам. Выбранное уходит в дневник или в визит.
struct PhotoCountryPage: View {
    var code: String
    var town: String?
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var picking = false
    @State private var chosen = Set<String>()
    @State private var kind = Kind.all
    private enum Kind: CaseIterable { case all, fav, video }
    var body: some View {
        let every = Library.shared.snaps.filter { !$0.screen && $0.code == code && (town == nil || $0.town == town) }
        let s = every.filter { kind == .all || (kind == .fav ? $0.fav : $0.video) }
        let months = Dictionary(grouping: s, by: \.month).sorted { $0.key > $1.key }
        ScrollViewReader { roll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    Hero(height: 250, waits: false) { Cover(ids: (every.filter(\.fav) + every.filter { !$0.video }.reversed()).prefix(24).map(\.id), size: 1000) } over: {
                        HStack(alignment: .bottom) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(Atlas.flag(code)) \(townName(town) ?? Atlas.name(code))").font(.face(27, .bold)).tracking(-0.6).lineLimit(2).minimumScaleFactor(0.7)
                                Text(line(every)).font(.footnote.weight(.medium)).opacity(0.9)
                            }
                            Spacer(minLength: 10)
                            Button { withAnimation(DS.quick) { picking.toggle(); chosen = [] } } label: { Text(picking ? L("Отменить") : L("Выбрать")).font(.footnote.weight(.semibold)).padding(.horizontal, 14).frame(height: 36).background(.ultraThinMaterial, in: .capsule).environment(\.colorScheme, .dark).contentShape(.capsule) }.buttonStyle(Press())
                        }
                    }
                    if town == nil { towns(every) }
                    if kinds(every).count > 1 { HStack(spacing: 7) { ForEach(kinds(every), id: \.0) { k, t in Chip(title: t, on: kind == k) { withAnimation(DS.quick) { kind = k; chosen = [] } } } }.padding(.top, 2) }
                    if months.count > 2 { Bars(months: months.map { ($0.key, $0.value.count) }) { m in withAnimation(DS.move) { roll.scrollTo(m, anchor: .top) } } }
                    ForEach(months, id: \.key) { m, list in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(MonthText.title(m)).font(.headline).tracking(-0.2)
                                if town == nil { let n = names(list); if !n.isEmpty { Text(n).font(.caption).foregroundStyle(DS.mut).lineLimit(1) } }
                            }
                            Spacer()
                            if picking { let ids = Set(list.map(\.id)), all = ids.isSubset(of: chosen); Button(all ? L("Снять") : L("Все")) { if all { chosen.subtract(ids) } else { chosen.formUnion(ids) } }.font(.footnote.weight(.semibold)) } else { Text("\(list.count)").font(.footnote).monospacedDigit().foregroundStyle(DS.mut) }
                        }
                        .padding(.top, 10).id(m)
                        Mosaic(snaps: list.reversed(), picking: picking, chosen: $chosen)
                    }
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
            }
        }
        .safeAreaInset(edge: .bottom) { if !chosen.isEmpty { SendBar(ids: s.filter { chosen.contains($0.id) }, code: code) { chosen = []; picking = false } } }
        .sensoryFeedback(.selection, trigger: chosen.count)
    }
    private func line(_ s: [Snap]) -> String {
        let v = s.filter(\.video).count, d = Set(s.map(\.d)).count
        return [L("\(s.count - v) фото"), v > 0 ? L("\(v) видео") : nil, Fmt.plural(d, L("день"), L("дня"), L("дней"))].compactMap { $0 }.joined(separator: ", ")
    }
    private func kinds(_ s: [Snap]) -> [(Kind, String)] {
        [(.all, L("Все"))] + (s.contains(where: \.fav) ? [(.fav, L("Любимые"))] : []) + (s.contains(where: \.video) ? [(.video, L("Видео"))] : [])
    }
    private func names(_ l: [Snap]) -> String { Snaps.towns(l).prefix(3).compactMap { townName($0.id) }.joined(separator: ", ") }
    /// Города этой страны: лицо города, имя и сколько снято.
    @ViewBuilder private func towns(_ s: [Snap]) -> some View {
        let l = Snaps.towns(s).filter { $0.code == code }.prefix(12)
        if l.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Array(l)) { x in
                        Button { ui.page = .photoCountry(code, x.id) } label: {
                            HStack(spacing: 9) {
                                Cover(ids: x.covers, size: 160).frame(width: 40, height: 40).clipShape(.rect(cornerRadius: 13, style: .continuous))
                                VStack(alignment: .leading, spacing: 0) { Text(townName(x.id) ?? "").font(.footnote.weight(.semibold)).lineLimit(1); Text("\(x.count)").font(.caption).monospacedDigit().foregroundStyle(DS.mut) }
                            }
                            .padding(5).padding(.trailing, 10).card(18).contentShape(.rect)
                        }
                        .buttonStyle(Press())
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16).padding(.top, 4)
        }
    }
}

/// Сколько снято по месяцам. Палец ведёт по столбикам, снимки едут следом.
private struct Bars: View {
    /// Свежие месяцы первыми.
    var months: [(String, Int)]
    var go: (String) -> Void
    @State private var at: Int?
    @State private var wide: CGFloat = 1
    var body: some View {
        let l = Array(months.reversed()), top = Double(max(1, l.map(\.1).max() ?? 1)).squareRoot()
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: l.count > 40 ? 1 : 3) {
                ForEach(l.indices, id: \.self) { i in
                    Capsule().fill(at == i ? DS.accent : DS.ink.opacity(0.22)).frame(maxWidth: .infinity).frame(height: 5 + 31 * Double(l[i].1).squareRoot() / top)
                }
            }
            .frame(height: 36, alignment: .bottom)
            HStack { Text(at.map { MonthText.title(l[$0].0) } ?? MonthText.title(l[0].0)); Spacer(); Text(at.map { "\(l[$0].1)" } ?? MonthText.title(l[l.count - 1].0)) }.font(.caption2).monospacedDigit().foregroundStyle(at == nil ? DS.mut : DS.ink)
        }
        .padding(.horizontal, 13).padding(.vertical, 11).card(20).contentShape(.rect)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { wide = max(1, $0) }
        .gesture(DragGesture(minimumDistance: 6).onChanged { g in if abs(g.translation.width) > abs(g.translation.height) || at != nil { pick(g.location.x, l) } }.onEnded { _ in withAnimation(.easeOut(duration: 0.3).delay(0.8)) { at = nil } })
        .onTapGesture { p in pick(p.x, l); withAnimation(.easeOut(duration: 0.3).delay(0.8)) { at = nil } }
        .sensoryFeedback(.selection, trigger: at).accessibilityHidden(true)
    }
    private func pick(_ x: CGFloat, _ l: [(String, Int)]) {
        let i = min(l.count - 1, max(0, Int((x - 13) / max(1, wide - 26) * CGFloat(l.count))))
        if at != i { at = i; go(l[i].0) }
    }
}

/// Сетка, где любимый или первый кадр крупнее остальных: взгляду есть за что зацепиться.
struct Mosaic: View {
    var snaps: [Snap]
    var picking = false
    var chosen: Binding<Set<String>> = .constant([])
    @State private var open: Snap?
    var body: some View {
        let big = snaps.count > 4 ? snaps.first { $0.fav && !$0.video } ?? snaps.first { !$0.video } : nil
        let rest = snaps.filter { $0.id != big?.id }
        VStack(spacing: 3) {
            if let big {
                HStack(spacing: 3) {
                    tile(big, 700).aspectRatio(1, contentMode: .fit)
                    VStack(spacing: 3) { ForEach(0..<2, id: \.self) { r in HStack(spacing: 3) { ForEach(0..<2, id: \.self) { c in tile(rest[r * 2 + c], 220).aspectRatio(1, contentMode: .fit) } } } }
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 4), spacing: 3) {
                ForEach(big == nil ? rest : Array(rest.dropFirst(4))) { tile($0, 220).aspectRatio(1, contentMode: .fit) }
            }
        }
        .clipShape(.rect(cornerRadius: 18, style: .continuous))
        .fullScreenCover(item: $open) { SnapViewer(list: snaps, at: $0.id) }
    }
    private func tile(_ s: Snap, _ size: CGFloat) -> some View {
        let on = chosen.wrappedValue.contains(s.id)
        return Button { if picking { if on { chosen.wrappedValue.remove(s.id) } else { chosen.wrappedValue.insert(s.id) } } else { open = s } } label: {
            Thumb(id: s.id, size: size, video: s.video)
                .overlay { if on { Color.white.opacity(0.28) } }
                .overlay(alignment: .topTrailing) { if picking { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.body).foregroundStyle(on ? DS.onSolid : .white, on ? DS.solid : .clear).shadow(radius: 2).padding(5) } }
                .overlay(alignment: .topLeading) { if s.fav, !picking { Image(systemName: "heart.fill").font(.system(size: 10)).foregroundStyle(.white).shadow(radius: 2).padding(6) } }
                .contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

enum MonthText {
    static func title(_ m: String) -> String {
        let f = DateFormatter(); f.locale = Lang.locale; f.timeZone = TimeZone(secondsFromGMT: 0); f.dateFormat = "LLLL yyyy"
        let s = f.string(from: DayText.date(m + "-01", tz: f.timeZone))
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}

/// Куда отправить выбранные снимки.
private struct SendBar: View {
    var ids: [Snap]
    var code: String
    var done: () -> Void
    @Environment(Store.self) private var store
    @State private var busy: Double?
    var body: some View {
        VStack(spacing: 8) {
            if let busy { ProgressView(value: busy) { Text(L("Копирую снимки")).font(.caption) } } else {
                let still = ids.filter { !$0.video }
                HStack(spacing: 8) {
                    if let t = store.trip { Button { send(still, diary: true) } label: { Label(L("В дневник «\(t.title)»"), systemImage: "book.fill") }.buttonStyle(Pill(look: .dark, wide: true)) }
                    Button { send(still, diary: false) } label: { Label(L("В новый визит"), systemImage: "plus") }.buttonStyle(Pill(wide: true))
                }
                Text(ids.count > still.count ? L("Выбрано \(ids.count). Видео не копируются, они остаются в «Фото».") : L("Выбрано: \(ids.count)")).font(.caption).foregroundStyle(DS.mut)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10).background(.ultraThinMaterial)
    }
    private func send(_ list: [Snap], diary: Bool) {
        guard !list.isEmpty else { store.toast = Toast(text: L("Выбери хотя бы одно фото"), undo: false); return }
        busy = 0
        Task { @MainActor in
            var infos: [PhotoInfo] = []
            for (i, s) in list.prefix(100).enumerated() {
                if let d = await Library.data(s.id), let f = await Task.detached(operation: { Media.save(d) }).value { infos.append(PhotoInfo(file: f, date: s.d, minute: s.m, coord: s.coord)) }
                busy = Double(i + 1) / Double(min(100, list.count))
            }
            busy = nil
            if diary, let t = store.trip {
                let r = DiarySorter.sort(infos, trip: t)
                // Снимки не из дней поездки не теряем: они лягут записями под своей датой.
                let left = Dictionary(grouping: infos.filter { r.rest.contains($0.file) }, by: { $0.date ?? "" }).map { d, l in Entry(date: d, minute: l.first?.minute, title: "", photos: l.map(\.file)) }
                store.addEntries(r.entries + left, message: L("В дневнике: \(infos.count) фото"))
            } else {
                store.changeWorld(L("Визит записан: \(Atlas.name(code))")) { w in w.visits.append(Visit(code: code, title: "", from: list.map(\.d).min() ?? "", to: list.map(\.d).max() ?? "", photos: infos.map(\.file))) }
            }
            done()
        }
    }
}

/// Поездка, собранная из снимков: города по порядку и лучшие кадры.
/// Путь поездки по карте: города по порядку, где был проездом, точка поменьше.
private struct Trail: View {
    var halts: [Snaps.Halt]
    var body: some View {
        let l = halts.compactMap { h in Cities.shared.byKey(h.town).map { (h, $0.coord) } }
        if l.count > 1 {
            let n = l.indices.map { i in l[...i].filter { !$0.0.passing }.count }
            Map(initialPosition: .rect(frame(l.map(\.1))), interactionModes: []) {
                MapPolyline(coordinates: l.map(\.1.cl)).stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                MapPolyline(coordinates: l.map(\.1.cl)).stroke(DS.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [2, 7]))
                ForEach(l.indices, id: \.self) { i in
                    Annotation(l[i].0.passing ? "" : townName(l[i].0.town) ?? "", coordinate: l[i].1.cl) {
                        if l[i].0.passing { Circle().fill(.white).frame(width: 9, height: 9).overlay { Circle().strokeBorder(DS.accent, lineWidth: 2) } } else { Text("\(n[i])").font(.face(12, .bold)).foregroundStyle(.white).frame(width: 26, height: 26).background(DS.accent, in: .circle).overlay { Circle().strokeBorder(.white, lineWidth: 2) } }
                    }
                }
            }
            .mapStyle(.mine()).frame(height: 168).allowsHitTesting(false).clipShape(.rect(cornerRadius: 24, style: .continuous)).accessibilityHidden(true)
        }
    }
    private func frame(_ c: [Coord]) -> MKMapRect {
        var r = MKMapRect.null
        for x in c { let m = MKMapPoint(x.cl); r = r.union(MKMapRect(x: m.x, y: m.y, width: 1, height: 1)) }
        let least = 40_000 * MKMapPointsPerMeterAtLatitude(c[0].lat)
        return r.insetBy(dx: -max(r.width * 0.22, (least - r.width) / 2), dy: -max(r.height * 0.3, (least - r.height) / 2))
    }
}

struct OutingPage: View {
    var id: String
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var saving = false
    var body: some View {
        if let o = Library.shared.outings.first(where: { $0.id == id }) {
            let title = o.title { townName($0) }
            let set = Set(o.ids), list = Library.shared.snaps.filter { set.contains($0.id) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    Hero(height: 290, waits: false) { Cover(ids: o.covers, size: 1100) } over: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title).font(.face(27, .bold)).tracking(-0.6).lineLimit(3).minimumScaleFactor(0.7)
                            Text("\(o.codes.map(Atlas.flag).joined(separator: " "))  \(span(o.from, o.to)), \(Fmt.plural(o.days, L("день"), L("дня"), L("дней")))").font(.footnote.weight(.medium)).opacity(0.92)
                        }
                    }
                    Trail(halts: o.halts)
                    stops(o, list)
                    let codes = o.codes.filter { $0 != store.world.home?.code }
                    if let c = codes.first, !store.world.visits.contains(where: { $0.code == c && $0.from <= o.to && o.from <= $0.to }) {
                        Button { save(o, title, codes) } label: { if saving { ProgressView() } else { Label(L("Сохранить в хронику"), systemImage: "bookmark.fill") } }.buttonStyle(Pill(look: .dark, wide: true)).disabled(saving)
                    }
                    // День за днём: число, города и снимки этого дня.
                    let days = Dictionary(grouping: list, by: \.d).sorted { $0.key < $1.key }
                    ForEach(days, id: \.key) { d, l in
                        HStack(spacing: 11) {
                            Text("\(DayText.days(from: o.from, to: d) + 1)").font(.headline).monospacedDigit().foregroundStyle(.white).frame(width: 36, height: 36).background(DS.day(DayText.days(from: o.from, to: d)), in: .circle)
                            VStack(alignment: .leading, spacing: 0) { Text(names(l)).font(.headline).tracking(-0.2).lineLimit(1); Text(RuDate.long(DayText.date(d, tz: TimeZone(secondsFromGMT: 0)!), TimeZone(secondsFromGMT: 0)!)).font(.caption).foregroundStyle(DS.mut) }
                            Spacer()
                            Text("\(l.count)").font(.footnote).monospacedDigit().foregroundStyle(DS.mut)
                        }
                        .padding(.top, 8)
                        Mosaic(snaps: l)
                    }
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
            }
        }
    }
    private func names(_ l: [Snap]) -> String {
        var n: [String] = []
        for x in l { if let t = townName(x.town), !n.contains(t) { n.append(t) } }
        return n.isEmpty ? L("В дороге") : n.prefix(3).joined(separator: ", ")
    }
    /// Города, где останавливался, карточками с лицом города. Что проехал мимо, одной строкой.
    @ViewBuilder private func stops(_ o: Snaps.Outing, _ list: [Snap]) -> some View {
        let stays = o.halts.filter { !$0.passing }, past = o.halts.filter(\.passing), by = Dictionary(grouping: list.filter { !$0.video }, by: { $0.town ?? "" })
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Array((stays.isEmpty ? past : stays).enumerated()), id: \.element) { i, h in
                    Button { ui.page = .photoCountry(String(h.town.prefix(2)), h.town) } label: {
                        Cover(ids: (by[h.town] ?? []).prefix(12).map(\.id), size: 400).frame(width: 132, height: 158)
                            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom) }
                            .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 1) { Text(townName(h.town) ?? "").font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading); Text("\(Fmt.plural(h.days, L("день"), L("дня"), L("дней"))), \(h.count) фото").font(.caption2).opacity(0.9) }.foregroundStyle(.white).padding(11) }
                            .clipShape(.rect(cornerRadius: 22, style: .continuous)).contentShape(.rect)
                    }
                    .buttonStyle(Press())
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        if !stays.isEmpty, !past.isEmpty { Label(L("Проездом: \(past.compactMap { townName($0.town) }.joined(separator: ", "))"), systemImage: "car.fill").font(.footnote).foregroundStyle(DS.mut).fixedSize(horizontal: false, vertical: true) }
    }
    private func save(_ o: Snaps.Outing, _ title: String, _ codes: [String]) {
        saving = true
        Task { @MainActor in
            var file: String?
            if let c = await Library.shared.cover(o.covers), let d = await Library.data(c) { file = await Task.detached { Media.save(d) }.value }
            store.changeWorld(L("Поездка в хронике")) { w in
                for (i, c) in codes.enumerated() {
                    let d = Library.shared.snaps.filter { $0.code == c && $0.d >= o.from && $0.d <= o.to }.map(\.d)
                    w.visits.append(Visit(code: c, title: title, from: d.min() ?? o.from, to: d.max() ?? o.to, photos: i == 0 ? [file].compactMap { $0 } : []))
                }
            }
            saving = false
        }
    }
}

struct MemoriesPage: View {
    @Environment(Store.self) private var store
    @State private var day = Date()
    @State private var wide = false
    @State private var lucky: [Snap] = []
    private let lib = Library.shared
    var body: some View {
        let today = DayText.text(day, tz: .current)
        let m = Snaps.memories(lib.snaps, today: today, span: wide ? 3 : 0)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L("В прошлые годы")).title()
                    Spacer()
                    DatePicker(L("День"), selection: $day, displayedComponents: .date).labelsHidden()
                }.headRow()
                HStack(spacing: 6) {
                    Chip(title: L("Этот день"), on: !wide) { withAnimation(DS.quick) { wide = false } }
                    Chip(title: L("Эта неделя"), on: wide) { withAnimation(DS.quick) { wide = true } }
                    Spacer()
                    Button { luck() } label: { Label(L("Случайный день"), systemImage: "dice.fill").font(.footnote.weight(.semibold)).foregroundStyle(DS.ink) }.buttonStyle(Press())
                }
                if let f = lucky.first {
                    VStack(alignment: .leading, spacing: 8) {
                        Text([townName(f.town), DocDate.text(f.d)].compactMap { $0 }.joined(separator: ", ")).font(.subheadline.bold())
                        Grid3(snaps: Array(lucky.prefix(12)))
                    }
                    .padding(12).card()
                }
                if m.isEmpty { Text(lib.snaps.isEmpty ? L("Сначала собери карту из фото: Мир, Фото.") : L("В эти дни снимков за прошлые годы нет.")).foregroundStyle(DS.mut) }
                ForEach(m, id: \.year) { y, list in
                    HStack(alignment: .firstTextBaseline) {
                        Text(y).font(.title3.bold())
                        Text(ago(y)).font(.footnote).foregroundStyle(DS.mut)
                        Spacer()
                        Text(Set(list.compactMap(\.town)).compactMap(townName).prefix(2).joined(separator: ", ")).font(.footnote).foregroundStyle(DS.mut).lineLimit(1)
                    }
                    .padding(.top, 4)
                    Grid3(snaps: Array(list.prefix(24)))
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .onAppear {
            day = store.now
            // Сначала сегодняшний день. Неделя только если в этот день снимков не было.
            wide = Snaps.memories(lib.snaps, today: DayText.text(store.now, tz: .current), span: 0).isEmpty
        }
    }
    private func ago(_ y: String) -> String { let n = (Int(DayText.text(day, tz: .current).prefix(4)) ?? 0) - (Int(y) ?? 0); return L("\(Fmt.plural(n, L("год"), L("года"), L("лет"))) назад") }
    private func luck() {
        let away = lib.snaps.filter { !$0.screen && $0.town != nil && $0.town != lib.homeTown }
        guard let s = (away.isEmpty ? lib.snaps : away).randomElement() else { return }
        withAnimation(DS.move) { lucky = lib.snaps.filter { $0.d == s.d && !$0.screen } }
    }
}

struct AlbumsPage: View {
    @State private var albums: [Library.Album]?
    private let lib = Library.shared
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                Text(L("Откуда брать снимки")).title()
                Button { lib.scope = [] } label: { line(L("Вся медиатека"), nil, lib.scope.isEmpty) }.buttonStyle(Press())
                if let albums { ForEach(albums) { a in
                    let on = lib.scope.contains(a.id)
                    Button { if on { lib.scope.remove(a.id) } else { lib.scope.insert(a.id) } } label: { line(a.title, a.count, on) }.buttonStyle(Press())
                } } else { ProgressView().frame(maxWidth: .infinity) }
                Text(L("Список обновится, когда закроешь эту страницу.")).font(.caption).foregroundStyle(DS.mut)
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .task { albums = lib.demo ? [] : await Library.albums() }
        .onDisappear { Task { await lib.scan() } }
    }
    private func line(_ t: String, _ n: Int?, _ on: Bool) -> some View {
        HStack { Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? DS.ink : DS.mut); Text(t); Spacer(); if let n { Text("\(n)").font(.footnote).foregroundStyle(DS.mut) } }.frame(minHeight: 40).contentShape(.rect)
    }
}

struct StrangePage: View {
    @Environment(Store.self) private var store
    var body: some View {
        let s = Snaps.strange(Library.shared.snaps, today: store.today)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Странные даты")).title()
                Text(s.isEmpty ? L("Всё в порядке: снимков из невозможных лет нет.") : L("Эти снимки помечены датой, которой не могло быть. Исправить её можно в «Фото»: открой снимок, смахни вверх, «Скорректировать».")).foregroundStyle(DS.mut)
                ForEach(Dictionary(grouping: s, by: \.year).sorted { $0.key < $1.key }, id: \.key) { y, l in Text("\(y), \(l.count)").font(.subheadline.bold()); Grid3(snaps: Array(l.prefix(200))) }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
    }
}

/// Билеты и брони, которые нашлись на скриншотах.
struct ScreensPage: View {
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var found: [(id: String, ticket: TicketText)] = []
    @State private var progress: Double?
    @State private var done = false
    /// Что ищем: плитки сверху включают и выключают виды.
    @State private var want: Set<DocKind> = [.flight, .stay, .train, .ticket]
    private static var kinds: [(DocKind, String, String)] { [(.flight, L("Посадочный"), L("Рейс и дата")), (.stay, L("Отель"), L("Название и бронь")), (.train, L("Поезд, автобус"), L("Маршрут и день")), (.ticket, L("Вход, концерт"), L("Дата и номер"))] }

    private func kind(_ k: (DocKind, String, String)) -> some View {
        let on = want.contains(k.0)
        return Button { withAnimation(DS.quick) { if on { if want.count > 1 { want.remove(k.0) } } else { want.insert(k.0) } } } label: {
            HStack(spacing: 10) {
                Image(systemName: k.0.icon).font(.body.weight(.semibold)).foregroundStyle(on ? DS.onSolid : DS.mut).frame(width: 38, height: 38).background(on ? DS.solid : DS.fill, in: .rect(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 0) { Text(k.1).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75); Text(k.2).font(.caption2).foregroundStyle(DS.mut).lineLimit(1).minimumScaleFactor(0.75) }
                Spacer(minLength: 0)
            }
            .foregroundStyle(DS.ink).padding(9).card(20).opacity(on ? 1 : 0.6).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text(L("Билеты со скриншотов")).title()
                if progress == nil {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) { ForEach(Self.kinds, id: \.0) { kind($0) } }.sensoryFeedback(.selection, trigger: want)
                    Button { start() } label: { Label(done ? L("Искать ещё раз") : L("Найти билеты"), systemImage: "sparkle.magnifyingglass") }.buttonStyle(Pill(look: .dark, wide: true))
                }
                if let progress {
                    VStack(spacing: 12) {
                        Voyage(icons: [("text.viewfinder", 0x4338B8), ("ticket.fill", 0x9A2C8F), ("lock.doc.fill", 0x0F6170)], hex: 0x9A2C8F, height: 118)
                        HStack { Text(L("Читаю скриншоты")).font(.headline); Spacer(); Text("\(Int(progress * 100))%").font(.headline).monospacedDigit().contentTransition(.numericText()) }
                        Bar(part: progress, color: DS.solid)
                        Text(found.isEmpty ? L("Всё остаётся на телефоне") : L("Уже нашлось: \(found.count)")).font(.caption).foregroundStyle(DS.mut).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(13).card(28)
                } else if found.isEmpty {
                    Text(done ? L("Билетов и броней не нашлось. Сделай скриншот и загляни сюда ещё раз.") : L("Прочитаю последние скриншоты на телефоне. Найденное сохранишь в документы под Face ID.")).font(.footnote).foregroundStyle(DS.mut).fixedSize(horizontal: false, vertical: true)
                    let shots = Library.shared.snaps.filter(\.screen).suffix(12).reversed().map(\.id)
                    if !shots.isEmpty {
                        Head(L("Или выбери сам"))
                        ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(shots, id: \.self) { s in Button { go([s]) } label: { Thumb(id: s, size: 300).frame(width: 92, height: 172).clipShape(.rect(cornerRadius: 16, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DS.line, lineWidth: 1) }.contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel(L("Прочитать этот скриншот")) } }.padding(.horizontal, 16) }.scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
                    }
                } else {
                    Text(L("Проверь дату и номер перед сохранением.")).foregroundStyle(DS.mut)
                }
                ForEach(found, id: \.id) { x in
                    HStack(spacing: 12) {
                        Thumb(id: x.id, size: 260).frame(width: 54, height: 78).clipShape(.rect(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Label(x.ticket.kind.title, systemImage: x.ticket.kind.icon).font(.caption.weight(.semibold)).foregroundStyle(DS.mut)
                            Text(x.ticket.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                            Text([x.ticket.date.map(DocDate.text), x.ticket.number.isEmpty ? nil : x.ticket.number].compactMap { $0 }.joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut)
                        }
                        Spacer(minLength: 0)
                        Button { save(x.id, x.ticket) } label: { Image(systemName: "plus").font(.subheadline.bold()).foregroundStyle(DS.onSolid).frame(width: 36, height: 36).background(DS.solid, in: .circle) }.accessibilityLabel(L("Сохранить"))
                    }
                    .padding(10).card()
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .task { if Library.shared.demo { found = [("demo-4", TicketText(kind: .flight, title: "OTP – BCN, W43151", number: "K7QP2M", date: "2027-01-14")), ("demo-6", TicketText(kind: .stay, title: "Hotel Jazz Barcelona", number: "4820116", date: "2027-01-14"))]; done = true } }
    }
    /// Список снимков мог ещё не загрузиться: сначала доступ и чтение, потом поиск.
    private func start() {
        Task { @MainActor in
            if Library.shared.snaps.isEmpty { guard await Library.shared.ask() else { store.toast = Toast(text: L("Нет доступа к фото"), undo: false); return }; await Library.shared.scan() }
            go()
        }
    }
    private func go(_ one: [String]? = nil) {
        let ids = one ?? Library.shared.snaps.filter(\.screen).suffix(250).reversed().map(\.id), today = store.today, all = one != nil || want.count == Self.kinds.count
        progress = 0; found = []
        Task { @MainActor in
            let air = Set(Heritage.all(.air).compactMap(\.w))
            for (i, id) in ids.enumerated() {
                if let img = await Library.picture(id, 1400, net: false), let t = TicketText.read(await TextReader.rows(img), airports: air, today: today), all || want.contains(t.kind) { withAnimation(DS.move) { found.append((id, t)) } }
                progress = Double(i + 1) / Double(max(1, ids.count))
            }
            progress = nil; done = true
            if one != nil, found.isEmpty { store.toast = Toast(text: L("Билета на этом снимке не видно"), undo: false) }
        }
    }
    private func save(_ id: String, _ t: TicketText) {
        Task { @MainActor in
            let d = await Library.data(id).flatMap { Media.shrink($0, to: 2600)?.jpegData(compressionQuality: 0.85) }
            ui.newDoc = (Doc(kind: t.kind, title: t.title, number: t.number, date: t.date, tripID: store.trip?.id), [d].compactMap { $0 })
            ui.page = .docs
        }
    }
}
