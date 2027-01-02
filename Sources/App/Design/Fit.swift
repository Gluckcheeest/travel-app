import SwiftUI

/// Высоты страниц листа. Где мало текста, лист открывается ниже, а не пустым экраном.
@Observable
final class PageFit {
    static let shared = PageFit()
    private var high: [String: CGFloat]
    private var docks: [String: CGFloat]
    init() {
        let kept = (UserDefaults.standard.dictionary(forKey: "pages2") as? [String: Double] ?? [:]).mapValues { CGFloat($0) }
        high = kept
        docks = Self.first.merging(kept) { $1 }.reduce(into: [String: CGFloat]()) { if $1.key.hasPrefix("#") { $0[String($1.key.dropFirst())] = $1.value } }
    }

    func set(_ name: String, _ h: CGFloat) {
        let k = at(name)
        guard h > 40 else { return }
        waits[k]?.cancel(); last[k] = h
        // Первая мера бывает до укладки текста: поправки сразу за ней берём без паузы, лист ещё не выехал.
        if height(k) == nil { born[k] = Date() }
        if let b = born[k], Date().timeIntervalSince(b) < 0.3 { apply(k, h, exact: true); return }
        // Пока лист выезжает, система пропускает смену высоты: ждём, пока он встанет и содержимое уляжется.
        let pause = Date().timeIntervalSince(opened) < 0.7 ? 0.75 : 0.25
        waits[k] = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(pause))
            if !Task.isCancelled { withAnimation(.spring(duration: 0.35, bounce: 0)) { self?.apply(k, h) } }
        }
    }
    @ObservationIgnored private var born: [String: Date] = [:]
    /// Последняя мера страницы, пока она ждёт своей очереди.
    @ObservationIgnored private var last: [String: CGFloat] = [:]
    /// Страницы сменились в открытом листе: новая уже измерена, берём точную высоту сразу, чтобы лист ехал один раз.
    func flush(_ name: String) {
        let k = at(name)
        waits[k]?.cancel()
        if let h = last[k] { apply(k, h, exact: true) }
        if alive.contains(name), !told.contains(name), docks[name] ?? 0 > 0 { dock(name, 0) }
    }
    /// Где стоял список каждой открытой страницы и куда вернуться по кнопке «Назад».
    @ObservationIgnored var live: [String: CGFloat] = [:]
    @ObservationIgnored private var spots: [String: CGFloat] = [:]
    @ObservationIgnored private(set) var returning: String?
    func keep(_ key: String) { spots[key] = live[key] }
    func comeBack(_ key: String?) { returning = key }
    func spot(_ key: String) -> CGFloat? { guard returning == key else { return nil }; return spots[key] }
    @ObservationIgnored private var waits: [String: Task<Void, Never>] = [:]
    @ObservationIgnored var opened = Date()
    /// Открытая поездка: у разных поездок одни и те же страницы разной длины.
    @ObservationIgnored var trip = ""
    @ObservationIgnored private var stash: [String: CGFloat] = [:]
    /// Страница из шагов: у каждого шага своя высота.
    private var faces: [String: String] = [:]
    func face(_ k: String, _ s: String?) { if faces[k] != s { withAnimation(.spring(duration: 0.38, bounce: 0)) { faces[k] = s } } }
    private func at(_ k: String) -> String { faces[k].map { k + "." + $0 } ?? k }
    private func height(_ k: String) -> CGFloat? { high[k + "|" + trip] ?? high[k] ?? Self.first[k] }
    /// Лист закрыли: можно поправить запомненное незаметно.
    func closed() { live = [:]; spots = [:]; returning = nil; for (k, h) in stash { high[k + "|" + trip] = h; high[k] = h }; if !stash.isEmpty { save() }; stash = [:] }
    /// Высоты с первого запуска: сняты с симулятора, чтобы лист сразу вставал на место.
    private static let first: [String: CGFloat] = (Bundle.main.url(forResource: UIScreen.main.bounds.width > 425 ? "heights-max" : "heights", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([String: Double].self, from: $0) } ?? [:]).mapValues { CGFloat($0) }
    private func save() {
        if high.count > 400 { high = high.filter { !$0.key.contains("|") || $0.key.hasSuffix(trip) } }
        UserDefaults.standard.set(high.mapValues { Double($0) }, forKey: "pages2")
    }
    private func apply(_ k: String, _ h: CGFloat, exact: Bool = false) {
        last[k] = nil
        // Пара строк разницы не стоит прыжка: новую высоту запомним, а лист поправим в следующий раз.
        let was = height(k) ?? 0, here = k + "|" + trip, fresh = Date().timeIntervalSince(opened) < 1.6
        if !exact, was > 0, abs(was - h) < (fresh ? 44 : 14) { if abs(was - h) > 2 { stash[k] = h }; return }
        high[here] = h; high[k] = h
        save()
    }
    /// Страницы, которые сейчас растут сами: чат. Их лист стоит на двух третях.
    private var talks = Set<String>()
    func talk(_ k: String, _ on: Bool) { if on != talks.contains(k) { withAnimation(.spring(duration: 0.35, bounce: 0)) { if on { talks.insert(k) } else { talks.remove(k) } } } }
    /// Высота кнопки внизу тоже помнится: без неё лист открывался ниже и подпрыгивал, когда кнопка появлялась.
    @ObservationIgnored private var alive = Set<String>()
    @ObservationIgnored private var told = Set<String>()
    func dock(_ k: String, _ h: CGFloat) { told.insert(k); if docks[k] ?? 0 != h { docks[k] = h; high["#" + k] = h; save() } }
    @MainActor func appear(_ k: String) {
        opened = Date(); alive.insert(k)
        Task { @MainActor in try? await Task.sleep(for: .seconds(0.9)); if alive.contains(k), !told.contains(k), docks[k] ?? 0 > 0 { withAnimation(.spring(duration: 0.35, bounce: 0)) { dock(k, 0) } } }
    }
    func vanish(_ k: String) { alive.remove(k); told.remove(k) }
    /// Кнопка исчезла, а страница осталась. Если закрыли весь лист, высоту не трогаем.
    @MainActor func undock(_ k: String) { Task { @MainActor in try? await Task.sleep(for: .milliseconds(120)); if alive.contains(k) { withAnimation(.spring(duration: 0.35, bounce: 0)) { dock(k, 0) } } } }

    /// Страницы, которым нужен весь экран: поиск с клавиатурой, съёмка, мастер новой поездки.
    private static let wide: Set<String> = ["welcome", "film", "card", "year", "passport", "tool-importer"]
    /// Длинная страница открывается на две трети и тянется вверх до конца.
    @MainActor private static var part: PresentationDetent { .height((UIScreen.main.bounds.height * 0.66).rounded()) }
    /// Во всю высоту, но с полями: полный системный лист прилипает к краям, и низ выглядит обрезанным.
    @MainActor static var tall: PresentationDetent { if #available(iOS 26, *), Floor.home > 0 { .height((UIScreen.main.bounds.height * 0.9).rounded()) } else { .large } }
    @MainActor private func whole(_ k: String) -> CGFloat? {
        guard !talks.contains(k), let h = height(at(k)) else { return nil }
        let d = docks[k] ?? 0, all = h + (d > 0 ? 4 + d : Floor.dip)
        return all > UIScreen.main.bounds.height * 0.82 ? nil : max(240, all.rounded(.up))
    }
    @MainActor func detents(_ k: String) -> Set<PresentationDetent> {
        if let a = whole(k) { return [.height(a)] }
        return Self.wide.contains(k) ? [Self.tall] : [Self.part, Self.tall]
    }
    @MainActor func first(_ k: String) -> PresentationDetent { whole(k).map { .height($0) } ?? (Self.wide.contains(k) ? Self.tall : Self.part) }
    /// Высота, с которой страница открывается, числом. long: не помещается и листается.
    @MainActor func size(_ k: String) -> CGFloat { whole(k) ?? UIScreen.main.bounds.height * (Self.wide.contains(k) ? 0.9 : 0.66) }
    @MainActor func long(_ k: String) -> Bool { whole(k) == nil }
    /// Отступ под последней строкой: над кнопкой маленький, у низкого листа как по бокам.
    @MainActor func tail(_ k: String) -> CGFloat { docks[k] ?? 0 > 0 ? 4 : whole(k) != nil ? Floor.dip : 30 }
}

/// Низ листа. Система добавляет под содержимым место для полоски «домой», из-за него снизу пусто, а по бокам узко. Забираем лишнее: отступ снизу такой же, как по бокам.
@MainActor enum Floor {
    static var home: CGFloat { (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.windows.first?.safeAreaInsets.bottom ?? 34 }
    static var dip: CGFloat { guard home > 0 else { return 16 }; if #available(iOS 26, *) { return -18 }; return -10 }
    /// Скругление экрана телефона: нижние углы панели повторяют его.
    static var round: CGFloat {
        let top = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.windows.first?.safeAreaInsets.top ?? 59
        return home == 0 ? 24 : top >= 62 ? 62 : top >= 59 ? 55 : top >= 47 ? 46 : 40
    }
}

private struct FitKey: EnvironmentKey { static let defaultValue: PageFit? = nil }
private struct NameKey: EnvironmentKey { static let defaultValue = "" }
private struct IdKey: EnvironmentKey { static let defaultValue = "" }
private struct LeaveKey: EnvironmentKey { static let defaultValue: (@MainActor () -> Void)? = nil }
extension EnvironmentValues {
    var pageFit: PageFit? { get { self[FitKey.self] } set { self[FitKey.self] = newValue } }
    var pageKey: String { get { self[IdKey.self] } set { self[IdKey.self] = newValue } }
    /// На шаг назад в том же листе.
    var leave: (@MainActor () -> Void)? { get { self[LeaveKey.self] } set { self[LeaveKey.self] = newValue } }
    var pageName: String { get { self[NameKey.self] } set { self[NameKey.self] = newValue } }
}

private struct PageEdge: ViewModifier {
    @Environment(\.pageFit) private var fit
    @Environment(\.pageName) private var name
    @Environment(\.pageKey) private var key
    /// Имя на момент открытия. Уходящая страница ещё полсекунды видит имя новой и записала бы ей свою высоту.
    @State private var own: String?
    func body(content: Content) -> some View {
        let name = own ?? name
        content.padding(.top, 16).background { TopStop(key: fit == nil ? "" : key) }.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit?.set(name, $0) }.padding(.bottom, fit?.tail(name) ?? 30).onAppear { own = name; fit?.appear(name) }.onDisappear { fit?.vanish(name) }
    }
}
private struct Fitted: ViewModifier {
    var name: String
    /// Какая именно страница открыта: у двух мест имя одно, а ключи разные.
    var key: String
    /// Где лист стоит сейчас. Меняется отдельно от набора высот: вместе система переставляет лист рывком.
    @State private var now: PresentationDetent?
    /// Прежние высоты остаются в наборе, пока лист едет к новой.
    @State private var held: Set<PresentationDetent> = []
    @State private var pulled = false
    @State private var swapping = false
    @State private var rested: [String: PresentationDetent] = [:]
    /// Высота, на которой лист встал в последний раз.
    @State private var high: CGFloat = 0
    func body(content: Content) -> some View {
        let fit = PageFit.shared, all = fit.detents(name), first = fit.first(name), cur = now ?? first
        content.environment(\.pageFit, fit).environment(\.pageName, name).environment(\.pageKey, key)
            .presentationDetents(all.union(held).union([cur]), selection: Binding(get: { cur }, set: { if $0 != cur { now = $0; pulled = true } }))
            .onAppear { if now == nil { now = first; high = fit.size(name) } }
            .onChange(of: first) {
                // Раскрыли строку, и страница стала длиннее экрана: лист остаётся как был, а не садится на две трети.
                if swapping || pulled && all.contains(cur) || fit.long(name) && fit.size(name) < high { return }
                go(first)
            }
            .onChange(of: key) { old, _ in
                rested[old] = pulled ? cur : nil
                let back = fit.returning == key ? rested[key] : nil
                swapping = true; held.insert(cur)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(40))
                    fit.flush(name)
                    let want = back.flatMap { fit.detents(name).contains($0) ? $0 : nil }
                    pulled = want != nil; go(want ?? fit.first(name)); swapping = false
                }
            }
    }
    private func go(_ d: PresentationDetent) {
        if let now { held.insert(now) }
        high = PageFit.shared.size(name)
        withAnimation(.spring(duration: 0.38, bounce: 0)) { now = d }
        Task { @MainActor in try? await Task.sleep(for: .seconds(0.7)); if now == d { held = [] } }
    }
}
private struct DockEdge: ViewModifier {
    @Environment(\.pageFit) private var fit
    @Environment(\.pageName) private var name
    @State private var own: String?
    func body(content: Content) -> some View {
        let name = own ?? name
        content.onAppear { own = name }.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit?.dock(name, $0) }.onDisappear { fit?.undock(name) }
    }
}
extension View {
    /// Поля страницы листа. По ним лист узнаёт, какой высоты ему быть.
    func page() -> some View { modifier(PageEdge()) }
    func docked() -> some View { modifier(DockEdge()) }
    /// Лист под своё содержимое: короткий встаёт низко, длинный открывается на две трети и тянется вверх.
    func fitted(_ name: String, key: String? = nil) -> some View { modifier(Fitted(name: name, key: key ?? name)) }
}

/// Дело на странице закончено: вернуться туда, откуда пришёл, а не закрыть весь лист. all: закрыть совсем, показать карту.
struct Leave { var back: @MainActor () -> Void; var all: @MainActor () -> Void; @MainActor func callAsFunction() { back() } }
@propertyWrapper struct Leaving: DynamicProperty {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.leave) private var leave
    var wrappedValue: Leave { let d = dismiss; return Leave(back: leave ?? { d() }, all: { d() }) }
}

extension Page {
    /// Одно имя на вид страницы, без данных внутри.
    var name: String {
        switch self {
        case .tool(let t): "tool-" + t.rawValue
        case .kit(let k): "kit-" + k.rawValue
        // У готового есть «Удалить», у нового нет: это две разные высоты.
        case .memo(.some, _, _): "memo+"
        case .entry(.some): "entry+"
        case .expense(.some, _): "expense+"
        case .hotel(.some): "hotel+"
        default: String("\(self)".prefix { $0 != "(" })
        }
    }
}

/// Невысокий лист ровно под своё содержимое.
struct LowSheet<V: View>: View {
    var lesson: Lesson?
    @ViewBuilder var content: V
    @State private var high: CGFloat = 320
    var body: some View {
        ScrollView {
            content.foregroundStyle(DS.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 16).background { TopStop() }.padding(.bottom, Floor.dip)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { high = $0 }
        }
        .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
        .sheetLook(lesson).presentationDetents([.height(min(high, UIScreen.main.bounds.height * 0.86))])
    }
}
