import SwiftUI
import WebKit

/// Список мест Google по ссылке: названия читает невидимая страница, места и фото показываем сами.
struct GoogleListPage: View {
    var url: URL
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var reader = GoogleReader()
    @State private var off = Set<UUID>()
    @State private var toTrip = false
    @State private var finding: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(reader.title.isEmpty ? L("Список Google") : reader.title).title().lineLimit(2)
                switch reader.stage {
                case .reading: status(reader.total > 0 ? L("Читаю список: \(reader.names.count) из \(reader.total)") : L("Открываю список"), reader.total > 0 ? Double(reader.names.count) / Double(reader.total) : 0.04)
                case .finding: status(L("Ставлю на карту: \(reader.done) из \(reader.names.count)"), Double(reader.done) / Double(max(1, reader.names.count)))
                case .ready: EmptyView()
                case .empty:
                    Text(L("Список не прочитался. Проверь, что он открыт по ссылке, и попробуй ещё раз.")).foregroundStyle(DS.bad)
                    Button { reader.again(url) } label: { Label(L("Ещё раз"), systemImage: "arrow.clockwise") }.buttonStyle(Pill(look: .dark, wide: true))
                }
                if reader.stage == .reading, reader.places.isEmpty {
                    VStack(spacing: 14) { ForEach(0..<6, id: \.self) { i in HStack(spacing: 12) { RoundedRectangle(cornerRadius: 12).fill(DS.fill).frame(width: 46, height: 46); VStack(alignment: .leading, spacing: 7) { Capsule().fill(DS.fill).frame(width: CGFloat(180 - i % 3 * 34), height: 11); Capsule().fill(DS.fill).frame(width: 100, height: 9) }; Spacer() } } }
                        .phaseAnimator([1, 0.45]) { v, o in v.opacity(o) } animation: { _ in .easeInOut(duration: 0.7) }.accessibilityHidden(true)
                }
                if !reader.places.isEmpty {
                    let near = store.trip.map { t in reader.places.contains { Planner.distance($0.coord, t.center) < 150 } } ?? false
                    if near, let t = store.trip { HStack(spacing: 6) { Chip(title: L("В коллекцию"), icon: "books.vertical.fill", on: !toTrip) { toTrip = false }; Chip(title: L("В «\(t.title)»"), icon: "suitcase.rolling.fill", on: toTrip) { toTrip = true } } }
                    if reader.stage == .ready, !reader.missing.isEmpty { lost }
                    LazyVStack(spacing: 0) {
                        ForEach(Array(reader.places.enumerated()), id: \.element.id) { i, p in
                            if i > 0 { Divider().padding(.leading, 62) }
                            let on = !off.contains(p.id)
                            Button { if on { off.insert(p.id) } else { off.remove(p.id) } } label: { PlaceLine(place: p, sub: p.address.isEmpty ? p.kind.title : p.address, fetch: false) { Check(on: on) } }
                                .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 4).card(24)
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 90)
        }
        .safeAreaInset(edge: .bottom) {
            let use = reader.places.filter { !off.contains($0.id) }
            if reader.stage == .ready, !use.isEmpty { Button(L("Сохранить: \(Fmt.plural(use.count, L("место"), L("места"), L("мест")))")) { save(use) }.buttonStyle(Pill(look: .dark, wide: true)).dock() }
        }
        // Страница работает за экраном: Google отдаёт список только открытому окну.
        .background { ZStack { GoogleWeb(reader: reader).frame(width: 390, height: 640).allowsHitTesting(false).accessibilityHidden(true); DS.page.overlay { SheetGlow(hex: 0x16834F) }.ignoresSafeArea() } }
        .onAppear { reader.start(url) }
        .onDisappear { reader.stop() }
    }
    /// Чего не нашлось: видно сразу, и тут же можно найти самому.
    private var lost: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Не нашлось на карте: \(reader.missing.count)")).font(.subheadline.weight(.semibold))
            ForEach(reader.missing, id: \.self) { n in
                HStack { Text(n).foregroundStyle(DS.mut).lineLimit(1); Spacer(); Button(L("Найти")) { finding = n }.font(.footnote.weight(.semibold)).padding(.horizontal, 13).frame(height: 32).track(.capsule).buttonStyle(Press()) }
            }
        }
        .padding(13).card(22)
        .sheet(isPresented: Binding(get: { finding != nil }, set: { if !$0 { finding = nil } })) { FindPage(start: finding ?? "").sheetLook(Page.find.lesson) }
    }
    private func status(_ t: String, _ p: Double) -> some View { VStack(alignment: .leading, spacing: 6) { Text(t).font(.footnote).foregroundStyle(DS.mut).contentTransition(.numericText()); Bar(part: p, color: DS.ink) } }
    private func save(_ use: [Place]) {
        if toTrip { store.savePlaces(use); dismiss(); return }
        let id = store.newList(String((reader.title.isEmpty ? L("Список Google") : reader.title).prefix(40)))
        store.keep(use, list: id)
        dismiss()
        ui.shown = .shelf; ui.tab = .places
    }
}

@Observable
final class GoogleReader: NSObject, WKNavigationDelegate {
    enum Stage { case reading, finding, ready, empty }
    struct Name: Equatable { var name: String; var kind: String }
    private(set) var stage = Stage.reading
    private(set) var title = ""
    private(set) var total = 0
    private(set) var names: [Name] = []
    private(set) var places: [Place] = []
    private(set) var missing: [String] = []
    private(set) var done = 0
    @ObservationIgnored let web: WKWebView = {
        let c = WKWebViewConfiguration()
        c.defaultWebpagePreferences.preferredContentMode = .desktop
        c.websiteDataStore = .default()
        return WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 640), configuration: c)
    }()
    @ObservationIgnored private var task: Task<Void, Never>?

    struct Reply: Decodable { var u: String; var t: String?; var n: String?; var l: [[String]]? }
    /// Берёт название списка, счётчик и видимые места, потом прокручивает дальше.
    private static let script = """
    (function(){
      var m=document.querySelector('[role=main]'), r={u:location.href};
      if(!m) return JSON.stringify(r);
      var h=m.querySelector('h1'), k=m.querySelector('h2');
      r.t=h?h.innerText:''; r.n=k?k.innerText:''; r.l=[];
      var last=null;
      m.querySelectorAll('button').forEach(function(b){
        if(!b.querySelector('img')) return;
        var t=(b.innerText||'').split('\\n').map(function(s){return s.trim()}).filter(function(s){return s.length>1 && !/^[\\uE000-\\uF8FF]+$/.test(s)});
        if(t.length<2) return;
        r.l.push([t[0],t[t.length-1]]); last=b;
      });
      var p=last; while(p && p.scrollHeight<=p.clientHeight+8) p=p.parentElement;
      if(p) p.scrollTop=p.scrollHeight;
      return JSON.stringify(r);
    })()
    """

    @MainActor func start(_ u: URL) {
        guard task == nil else { return }
        web.load(URLRequest(url: u))
        task = Task { @MainActor [weak self] in await self?.run() }
    }
    @MainActor func again(_ u: URL) { task?.cancel(); task = nil; names = []; places = []; missing = []; total = 0; done = 0; title = ""; stage = .reading; start(u) }

    /// Вопрос Google о cookies: отказываемся от необязательных, как просил владелец, и страница идёт дальше к списку.
    private static let decline = """
    (function(){
      if(location.hostname.indexOf('consent.')!==0) return 'no';
      var f=[].slice.call(document.querySelectorAll('form')).filter(function(x){var i=x.querySelector('input[name=set_eom]'); return i && i.value==='true'})[0];
      if(!f) return 'wait';
      var b=f.querySelector('button,input[type=submit]'); if(b) b.click(); else f.submit();
      return 'done';
    })()
    """
    @MainActor private func passed() async -> Bool { (try? await web.evaluateJavaScript(Self.decline) as? String) == "no" }

    @MainActor func stop() { task?.cancel(); web.stopLoading() }

    @MainActor func look() async -> Reply? {
        guard let s = try? await web.evaluateJavaScript(Self.script) as? String else { return nil }
        return try? JSONDecoder().decode(Reply.self, from: Data(s.utf8))
    }
    static func point(_ u: String) -> (Coord, exact: Bool)? {
        if let g = TextDate.find(#"!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)"#, u).last, let a = Double(g[1]), let o = Double(g[2]) { return (Coord(lat: a, lon: o), true) }
        if let g = TextDate.find(#"/@(-?\d+\.\d+),(-?\d+\.\d+)"#, u).first, let a = Double(g[1]), let o = Double(g[2]) { return (Coord(lat: a, lon: o), false) }
        return nil
    }

    @MainActor private func run() async {
        var still = 0, center: Coord?, wait = 0
        // Страница отдаёт места порциями по двадцать. Пока их нет, ждём до минуты.
        while !Task.isCancelled, still < 9, wait < 80 {
            try? await Task.sleep(for: .milliseconds(750))
            guard await passed() else { wait += 1; continue }
            guard let r = await look() else { wait += 1; continue }
            if let c = Self.point(r.u) { center = c.0 }
            if let t = r.t, !t.isEmpty { title = t.trimmingCharacters(in: .whitespacesAndNewlines) }
            let list = (r.l ?? []).filter { $0.count > 1 }.map { Name(name: $0[0], kind: $0[1]) }
            // Ссылка на одно место: точка уже в адресе.
            if list.isEmpty, let c = Self.point(r.u), c.exact, !title.isEmpty { places = [Place(name: title, kind: .sight, coord: c.0)]; stage = .ready; return }
            if let n = r.n.flatMap({ TextDate.find(#"(\d+)"#, $0).last }).flatMap({ Int($0[1]) }) { total = n }
            if list.count > names.count { withAnimation(DS.quick) { names = list }; still = 0 } else if names.isEmpty { wait += 1 } else { still += 1 }
            if total > 0, names.count >= total { break }
        }
        guard !Task.isCancelled else { return }
        guard !names.isEmpty else { stage = .empty; return }
        stage = .finding
        let word = title.split { !$0.isLetter }.map(String.init).filter { $0.count > 3 }
        if center == nil { center = word.lazy.compactMap { Cities.shared.find($0, limit: 1).first?.coord }.first }
        var later: [Name] = []
        for x in names {
            if Task.isCancelled { return }
            var hit: Place?
            if let c = center { hit = ((try? await PlaceSearch.places(x.name, near: c)) ?? []).first { Planner.distance($0.coord, c) < 160 && Self.alike($0.name, x.name) } }
            if let hit { withAnimation(DS.quick) { places.append(hit) }; done += 1 } else { later.append(x) }
        }
        // Чего нет в Apple Картах, уточняем на карте Google: точка стоит в адресе страницы.
        for x in later {
            if Task.isCancelled { return }
            if let c = await locate(x.name + " " + (word.first ?? "")) { let a = await PlaceSearch.street(c); withAnimation(DS.quick) { places.append(Place(name: x.name, kind: Self.kind(x.kind), coord: c, address: a)) } } else { missing.append(x.name) }
            done += 1
        }
        withAnimation(DS.move) { stage = places.isEmpty ? .empty : .ready }
    }
    @MainActor private func locate(_ q: String) async -> Coord? {
        var c = URLComponents(string: "https://www.google.com/maps/search/")!
        c.queryItems = [URLQueryItem(name: "api", value: "1"), URLQueryItem(name: "query", value: q)]
        let old = web.url?.absoluteString
        web.load(URLRequest(url: c.url!))
        for _ in 0..<14 {
            try? await Task.sleep(for: .milliseconds(600))
            guard let u = web.url?.absoluteString, u != old else { continue }
            if let p = Self.point(u), p.exact { return p.0 }
        }
        return nil
    }
    /// Хотя бы одно заметное слово общее: «Mala Restaurant» и «Mala».
    static func alike(_ a: String, _ b: String) -> Bool {
        func w(_ s: String) -> Set<String> { Set(s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 && !["the", "and", "restaurant", "cafe", "phuket", "beach", "club", "hotel", "bar", "shop", "store"].contains($0) }) }
        let x = w(a), y = w(b)
        return x.isEmpty || y.isEmpty ? a.lowercased() == b.lowercased() : !x.isDisjoint(with: y)
    }
    static func kind(_ s: String) -> PlaceKind {
        let t = s.lowercased()
        func has(_ w: String...) -> Bool { w.contains { t.contains($0) } }
        if has("cafe", "coffee", "bakery", "кафе", "кофе", "пекарн") { return .cafe }
        if has("restaurant", "bar", "club", "food", "diner", "ресторан", "бар", "клуб") { return .food }
        if has("store", "shop", "mall", "market", "outlet", "магазин", "рынок", "центр") { return .shop }
        if has("hotel", "resort", "hostel", "villa", "отель", "курорт") { return .stay }
        if has("view", "scenic", "смотров") { return .view }
        if has("beach", "park", "garden", "waterfall", "пляж", "парк", "сад") { return .nature }
        if has("museum", "gallery", "музей", "галере") { return .museum }
        if has("temple", "attraction", "landmark", "church", "храм", "достоприм") { return .sight }
        return .other
    }
}

private struct GoogleWeb: UIViewRepresentable {
    var reader: GoogleReader
    func makeUIView(context: Context) -> WKWebView { reader.web }
    func updateUIView(_ v: WKWebView, context: Context) {}
}
