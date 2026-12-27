import Observation
import SwiftUI
import UIKit

/// Один импорт на всё приложение: лист можно закрыть, поиск продолжится, а результат подождёт.
@Observable
final class Importing {
    static let shared = Importing()
    enum Stage: Equatable { case idle, reading, finding, ready, empty }

    private(set) var stage = Stage.idle
    private(set) var origin = Origin(kind: .note)
    private(set) var clip: Clip?
    private(set) var step = 0
    private(set) var total = 0
    private(set) var places: [Place] = []
    private(set) var missing: [String] = []
    /// Почему пусто и что сделать.
    private(set) var why = ""
    var off = Set<UUID>()
    /// Страница Google живёт в окне приложения, поэтому её показывает RootView под картой.
    private(set) var reader: GoogleReader?
    @ObservationIgnored private var task: Task<Void, Never>?

    var busy: Bool { stage == .reading || stage == .finding }
    var part: Double {
        switch stage {
        case .idle: 0
        case .reading: total > 0 ? 0.1 + 0.3 * min(1, Double(step) / Double(total)) : 0.08
        case .finding: 0.4 + 0.6 * min(1, Double(step) / Double(max(1, total)))
        case .ready, .empty: 1
        }
    }
    var chosen: [Place] { places.filter { !off.contains($0.id) } }

    @MainActor func reset() {
        task?.cancel(); task = nil; reader?.stop(); reader = nil
        stage = .idle; clip = nil; step = 0; total = 0; places = []; missing = []; why = ""; off = []; origin = Origin(kind: .note)
    }

    // MARK: входы

    /// Ссылка, несколько ссылок, список или заметка: разбираемся сами.
    @MainActor func start(text raw: String, kind: Origin.Kind = .note, near: Coord?) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let links = ClipLink.links(in: text).filter { ["http", "https"].contains($0.scheme ?? "") }
        run(kind) { me in
            // Только ссылки: у каждой свой источник. Текст с адресами карт разбираем построчно.
            let video = links.filter { ClipLink.parse($0) != nil }
            if !video.isEmpty { for u in video.prefix(8) { await me.video(u, near) }; return }
            if links.count == 1, let u = links.first, !Self.isMap(u), text.count < u.absoluteString.count + 160 { await me.page(u, near); return }
            await me.lines(Importer.parse(text), near)
        }
    }
    @MainActor func start(images: [UIImage], near: Coord?) {
        run(.photo) { me in
            me.total = images.count
            var rows: [String] = []
            for i in images { rows += (await TextReader.rows(i)).filter { $0.filter(\.isLetter).count >= 4 }; me.tick() }
            await me.lines(Importer.parse(rows.joined(separator: "\n")), near)
        }
    }
    @MainActor func start(file u: URL, near: Coord?) {
        let ok = u.startAccessingSecurityScopedResource()
        let d = try? Data(contentsOf: u)
        if ok { u.stopAccessingSecurityScopedResource() }
        run(.file) { me in
            me.origin.title = u.deletingPathExtension().lastPathComponent
            let f = d.map(GeoFile.parse) ?? []
            if f.isEmpty { me.why = L("В файле не нашлось мест. Подойдут KML, GPX, GeoJSON и таблица CSV.") }
            await me.lines(f, near)
        }
    }

    @MainActor private func run(_ k: Origin.Kind, _ body: @escaping @MainActor (Importing) async -> Void) {
        reset()
        origin = Origin(kind: k, date: DayText.text(Date(), tz: .current))
        withAnimation(DS.move) { stage = .reading }
        // Свернули приложение: система даёт ещё немного времени закончить.
        var bg = UIBackgroundTaskIdentifier.invalid
        bg = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(bg); bg = .invalid }
        task = Task { @MainActor [weak self] in
            if let self { await body(self); if !Task.isCancelled { withAnimation(DS.move) { self.finish() } } }
            if bg != .invalid { UIApplication.shared.endBackgroundTask(bg); bg = .invalid }
        }
    }
    @MainActor private func finish() {
        reader?.stop(); reader = nil
        if !places.isEmpty { stage = .ready; return }
        if why.isEmpty { why = origin.kind == .photo ? L("На снимках не нашлось названий мест. Попробуй кадр, где название крупно.") : L("Названий мест не видно. Впиши их списком или добавь поиском.") }
        stage = .empty
    }

    // MARK: шаги

    @MainActor private func tick() { withAnimation(DS.quick) { step += 1 } }
    @MainActor private func search(_ n: Int) { withAnimation(DS.move) { stage = .finding; step = 0; total = n } }
    @MainActor func add(_ p: Place) {
        guard !places.contains(where: { Shelf.same($0, p) || $0.name == p.name && Planner.distance($0.coord, p.coord) < 1 }) else { return }
        withAnimation(.spring(duration: 0.45, bounce: 0.25)) { places.append(p) }
        if stage == .empty { withAnimation(DS.move) { stage = .ready } }
    }
    @MainActor func found(_ n: String) { withAnimation(DS.quick) { missing.removeAll { $0 == n } } }

    /// Ищем рядом с понятным центром, иначе по всему миру. Из похожих берём самое похожее, чужое совпадение не берём.
    @MainActor private func find(_ n: String, _ c: Coord?) async -> Place? {
        let cut = n.components(separatedBy: ","), head = cut[0].trimmingCharacters(in: .whitespaces)
        // «Casa Batlló, Барселона»: город после запятой важнее города поездки.
        let town = cut.count > 1 ? Article.town(LocalWord.upper(cut.dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespaces))) : nil
        let hint = town?.coord ?? c ?? (places.isEmpty ? nil : TripBuilder.center(places))
        var best: (Place, Double)?
        func look(_ l: [Place], trust: Bool = false) {
            for (i, p) in l.prefix(15).enumerated() {
                let s = Fit.foreign(head, p.name) ? (trust && i == 0 ? 0.6 : 0) : Fit.rank(head, p.name, kind: p.kind)
                if s >= 0.5, s > best?.1 ?? 0 { best = (p, s) }
            }
        }
        if let hint {
            look((try? await PlaceSearch.places(head, near: hint)) ?? [])
            if best?.1 ?? 0 < 0.85 { look((try? await PlaceSearch.smart(head, near: hint) { _ in }) ?? [], trust: true) }
        }
        if best == nil { look(((try? await PlaceSearch.anywhere(n)) ?? []).filter { p in town == nil && c == nil || hint.map { Planner.distance($0, p.coord) < 600 } ?? true }, trust: hint == nil) }
        return best?.0
    }
    /// По три сразу: быстрее в разы, и Apple ещё не просит подождать. Без города первое место ищем одно, оно подскажет, где остальные.
    @MainActor private func names(_ l: [String], _ c: Coord?) async {
        search(l.count)
        var i = 0
        while i < l.count, !Task.isCancelled {
            let n = c == nil && places.isEmpty ? 1 : 3, part = Array(l[i..<min(i + n, l.count)])
            i += n
            async let a = find(part[0], c)
            async let b: Place? = part.count > 1 ? find(part[1], c) : nil
            async let d: Place? = part.count > 2 ? find(part[2], c) : nil
            for (n, p) in zip(part, await [a, b, d]) { if let p { add(p) } else { missing.append(n) }; tick() }
        }
    }

    @MainActor private func video(_ u: URL, _ near: Coord?) async {
        guard var c = await ClipLoader.load(u) else { missing.append(u.absoluteString); return }
        c.date = origin.date
        if clip == nil { withAnimation(DS.move) { clip = c; origin = Origin(kind: .init(c.source), title: c.title, link: c.page?.absoluteString ?? u.absoluteString, thumb: c.thumb, date: origin.date) } }
        let l = ClipLink.names(in: c.title), town = Article.town(c.title)
        // Названий в подписи нет, но город понятен: это уже место.
        if l.isEmpty {
            why = L("В подписи ролика нет названий мест. Скопируй их из описания или сделай скриншот кадра с названием.")
            if let town, places.isEmpty { add(Place(name: town.name, kind: .sight, coord: town.coord)) }
            return
        }
        await names(l, town?.coord ?? near)
        clip?.places = places; clip?.code = places.first.flatMap { Atlas.country(at: $0.coord) }
    }

    @MainActor private func page(_ u: URL, _ near: Coord?) async {
        var q = URLRequest(url: u, timeoutInterval: 20)
        q.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        guard let (d, a) = try? await URLSession.shared.data(for: q) else { why = L("Страница не открылась. Проверь интернет или вставь текст статьи."); return }
        // Короткая ссылка могла вести на карту или ролик.
        if let real = a.url, real != u {
            if ClipLink.parse(real) != nil { await video(real, near); return }
            if Self.isMap(real) { await lines(Importer.parse(real.absoluteString), near); return }
        }
        let html = String(decoding: d.prefix(4_000_000), as: UTF8.self)
        let r = await Task.detached(priority: .userInitiated) { Article.read(html) }.value
        let town = await Task.detached(priority: .userInitiated) { Article.town(r.title) }.value
        withAnimation(DS.move) { origin = Origin(kind: .article, title: String(r.title.prefix(120)), link: u.absoluteString, thumb: r.image, date: origin.date) }
        if r.maps.count > 2 { await lines(r.maps, town?.coord); return }
        if r.names.isEmpty { why = L("На странице не видно списка мест. Скопируй нужный кусок текста и вставь сюда."); return }
        await names(r.names, town?.coord)
        // В статье много разделов, не похожих на места: их не показываем как потерянные.
        if places.count > 2 { missing = [] }
    }

    @MainActor private func lines(_ l: [Importer.Found], _ near: Coord?) async {
        let l = Array(l.prefix(300))
        guard !l.isEmpty else { return }
        let plain = l.compactMap { x -> String? in if case .name(let n) = x { n } else { nil } }
        if plain.count == l.count { await names(plain, near); return }
        search(l.count)
        for x in l {
            if Task.isCancelled { return }
            var item = x
            if case .short(let u) = x, !Importer.isList(u), let (_, r) = try? await URLSession.shared.data(from: u), let real = r.url { item = Importer.isList(real) ? .short(real) : Importer.link(real) ?? x }
            switch item {
            case .place(let n, let c):
                // Точка уже известна. Вид места уточняем только в коротких списках: у Apple есть лимит запросов.
                let twin = l.count > 40 ? nil : ((try? await PlaceSearch.places(n, near: c)) ?? []).first { Planner.distance($0.coord, c) < 0.2 }
                add(Place(name: n, kind: twin?.kind ?? .other, coord: c, address: twin?.address ?? "", phone: twin?.phone, url: twin?.url))
            case .name(let n): if let p = await find(n, near) { add(p) } else { missing.append(n) }
            case .short(let u): if Self.isMap(u) { await google(u); if l.count == 1 { return }; search(l.count) } else { missing.append(u.absoluteString) }
            }
            tick()
        }
    }

    /// Список Google читает невидимая страница, сюда переносим её ход.
    @MainActor private func google(_ u: URL) async {
        origin.kind = .google; origin.link = u.absoluteString
        let r = GoogleReader()
        reader = r
        withAnimation(DS.move) { stage = .reading; step = 0; total = 0 }
        try? await Task.sleep(for: .milliseconds(300))
        r.start(u)
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(250))
            if !r.title.isEmpty, origin.title != r.title { withAnimation(DS.quick) { origin.title = r.title } }
            for p in r.places.dropFirst(places.count) { add(p) }
            withAnimation(DS.quick) {
                switch r.stage {
                case .reading: step = r.names.count; total = r.total
                case .finding: stage = .finding; step = r.done; total = r.names.count
                default: break
                }
            }
            if r.stage == .ready || r.stage == .empty { break }
        }
        for p in r.places { add(p) }
        missing += r.missing
        if r.stage == .empty { why = L("Список не прочитался. Проверь, что он открыт по ссылке, и попробуй ещё раз.") }
        reader = nil
    }

    static func isMap(_ u: URL) -> Bool {
        let h = u.host()?.lowercased() ?? ""
        return h.contains("goo.gl") || h.contains("maps.apple") || h.contains("google.") && (u.path.hasPrefix("/maps") || h.hasPrefix("maps."))
    }

    #if DEBUG
    /// Готовый результат для снимков экранов.
    @MainActor func demo(_ l: [Place], stage s: Stage) {
        reset()
        clip = Clip(source: .tiktok, ref: "6718335390845095173", title: "Barcelona: 📍Sagrada Família 📍Park Güell 📍Casa Batlló", author: "scout2015")
        origin = Origin(kind: .tiktok, title: L("Барселона и Рим за четыре дня"), link: "https://www.tiktok.com", date: "2027-01-15")
        places = s == .finding ? Array(l.prefix(6)) : l; total = l.count; step = 6; stage = s
    }
    #endif
}
