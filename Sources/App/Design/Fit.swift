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
        waits[k]?.cancel()
        guard height(k) != nil else { apply(k, h); return }
        // Пока лист выезжает, система пропускает смену высоты: ждём, пока он встанет и содержимое уляжется.
        let pause = Date().timeIntervalSince(opened) < 0.7 ? 0.75 : 0.25
        waits[k] = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(pause))
            if !Task.isCancelled { withAnimation(.spring(duration: 0.35, bounce: 0)) { self?.apply(k, h) } }
        }
    }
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
    func closed() { for (k, h) in stash { high[k + "|" + trip] = h; high[k] = h }; if !stash.isEmpty { save() }; stash = [:] }
    /// Высоты с первого запуска: сняты с симулятора, чтобы лист сразу вставал на место.
    private static let first: [String: CGFloat] = (Bundle.main.url(forResource: "heights", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([String: Double].self, from: $0) } ?? [:]).mapValues { CGFloat($0) }
    private func save() {
        if high.count > 400 { high = high.filter { !$0.key.contains("|") || $0.key.hasSuffix(trip) } }
        UserDefaults.standard.set(high.mapValues { Double($0) }, forKey: "pages2")
    }
    private func apply(_ k: String, _ h: CGFloat) {
        // Пара строк разницы не стоит прыжка: новую высоту запомним, а лист поправим в следующий раз.
        let was = height(k) ?? 0, here = k + "|" + trip
        if was > 0, abs(was - h) < 14 { if abs(was - h) > 2 { stash[k] = h }; return }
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
    @MainActor private func whole(_ k: String) -> CGFloat? {
        guard !talks.contains(k), let h = height(at(k)) else { return nil }
        let d = docks[k] ?? 0, all = h + (d > 0 ? 8 + d : Floor.dip)
        return all > UIScreen.main.bounds.height * 0.82 ? nil : max(240, all.rounded(.up))
    }
    @MainActor func detents(_ k: String) -> Set<PresentationDetent> {
        if let a = whole(k) { return [.height(a)] }
        return Self.wide.contains(k) ? [.large] : [Self.part, .large]
    }
    @MainActor func first(_ k: String) -> PresentationDetent { whole(k).map { .height($0) } ?? (Self.wide.contains(k) ? .large : Self.part) }
    /// Отступ под последней строкой: над кнопкой маленький, у низкого листа как по бокам.
    @MainActor func tail(_ k: String) -> CGFloat { docks[k] ?? 0 > 0 ? 8 : whole(k) != nil ? Floor.dip : 30 }
}

/// Низ листа. Система добавляет под содержимым место для полоски «домой», из-за него снизу пусто, а по бокам узко. Забираем лишнее: отступ снизу такой же, как по бокам.
@MainActor enum Floor {
    static var home: CGFloat { (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.windows.first?.safeAreaInsets.bottom ?? 34 }
    static var dip: CGFloat { home > 0 ? -10 : 16 }
}

private struct FitKey: EnvironmentKey { static let defaultValue: PageFit? = nil }
private struct NameKey: EnvironmentKey { static let defaultValue = "" }
extension EnvironmentValues {
    var pageFit: PageFit? { get { self[FitKey.self] } set { self[FitKey.self] = newValue } }
    var pageName: String { get { self[NameKey.self] } set { self[NameKey.self] = newValue } }
}

private struct PageEdge: ViewModifier {
    @Environment(\.pageFit) private var fit
    @Environment(\.pageName) private var name
    func body(content: Content) -> some View {
        content.padding(.top, 16).background { TopStop() }.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit?.set(name, $0) }.padding(.bottom, fit?.tail(name) ?? 30).onAppear { fit?.appear(name) }.onDisappear { fit?.vanish(name) }
    }
}
private struct Fitted: ViewModifier {
    var name: String
    /// Куда лист потянули рукой. nil: стоит там, где открылся.
    @State private var pick: PresentationDetent?
    func body(content: Content) -> some View {
        let fit = PageFit.shared, all = fit.detents(name)
        content.environment(\.pageFit, fit).environment(\.pageName, name)
            .presentationDetents(all, selection: Binding(get: { pick.flatMap { all.contains($0) ? $0 : nil } ?? fit.first(name) }, set: { pick = $0 }))
            .onChange(of: name) { pick = nil }
    }
}
private struct DockEdge: ViewModifier {
    @Environment(\.pageFit) private var fit
    @Environment(\.pageName) private var name
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit?.dock(name, $0) }.onDisappear { fit?.undock(name) }
    }
}
extension View {
    /// Поля страницы листа. По ним лист узнаёт, какой высоты ему быть.
    func page() -> some View { modifier(PageEdge()) }
    func docked() -> some View { modifier(DockEdge()) }
    /// Лист под своё содержимое: короткий встаёт низко, длинный открывается на две трети и тянется вверх.
    func fitted(_ name: String) -> some View { modifier(Fitted(name: name)) }
}

extension Page {
    /// Одно имя на вид страницы, без данных внутри.
    var name: String {
        switch self {
        case .tool(let t): "tool-" + t.rawValue
        case .kit(let k): "kit-" + k.rawValue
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
            content.foregroundStyle(DS.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 16).padding(.bottom, Floor.dip)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { high = $0 }
        }
        .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
        .sheetLook(lesson).presentationDetents([.height(min(high, UIScreen.main.bounds.height * 0.86))])
    }
}
