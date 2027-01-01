import SwiftUI

/// Высоты страниц листа. Где мало текста, лист открывается ниже, а не пустым экраном.
@Observable
final class PageFit {
    static let shared = PageFit()
    private var high: [String: CGFloat]
    private var docks: [String: CGFloat] = [:]
    init() { high = (UserDefaults.standard.dictionary(forKey: "pages2") as? [String: Double] ?? [:]).mapValues { CGFloat($0) } }

    func set(_ k: String, _ h: CGFloat) {
        guard h > 40 else { return }
        waits[k]?.cancel()
        guard high[k] != nil else { apply(k, h); return }
        // Пока лист выезжает, система пропускает смену высоты: ждём, пока он встанет и содержимое уляжется.
        let pause = Date().timeIntervalSince(opened) < 0.7 ? 0.75 : 0.25
        waits[k] = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(pause))
            if !Task.isCancelled { withAnimation(.spring(duration: 0.35, bounce: 0)) { self?.apply(k, h) } }
        }
    }
    @ObservationIgnored private var waits: [String: Task<Void, Never>] = [:]
    @ObservationIgnored var opened = Date()
    private func apply(_ k: String, _ h: CGFloat) {
        guard abs((high[k] ?? 0) - h) > 6 else { return }
        high[k] = h
        UserDefaults.standard.set(high.mapValues { Double($0) }, forKey: "pages2")
    }
    func dock(_ k: String, _ h: CGFloat) { if docks[k] ?? 0 != h { docks[k] = h } }

    /// Страницы, которым нужен весь экран: поиск с клавиатурой, съёмка, мастер новой поездки.
    private static let wide: Set<String> = ["add", "find", "newTrip", "welcome", "entry", "film", "card", "year", "passport", "tool-guide", "tool-importer"]
    /// Длинная страница открывается на две трети и тянется вверх до конца.
    @MainActor private static var part: PresentationDetent { .height((UIScreen.main.bounds.height * 0.66).rounded()) }
    @MainActor private func whole(_ k: String) -> CGFloat? {
        guard let h = high[k] else { return nil }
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
        content.padding(.top, 24).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit?.set(name, $0) }.padding(.bottom, fit?.tail(name) ?? 30).onAppear { fit?.opened = Date() }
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
        content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit?.dock(name, $0) }.onDisappear { fit?.dock(name, 0) }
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
            content.foregroundStyle(DS.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, Floor.dip)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { high = $0 }
        }
        .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
        .sheetLook(lesson).presentationDetents([.height(min(high, UIScreen.main.bounds.height * 0.86))])
    }
}
