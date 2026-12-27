import SwiftUI

/// Высоты страниц листа. Где мало текста, лист открывается ниже, а не пустым экраном.
@Observable
final class PageFit {
    private var high: [String: CGFloat]
    private var docks: [String: CGFloat] = [:]
    init() { high = (UserDefaults.standard.dictionary(forKey: "pages") as? [String: Double] ?? [:]).mapValues { CGFloat($0) } }

    func set(_ k: String, _ h: CGFloat) {
        guard abs((high[k] ?? 0) - h) > 6, h > 40 else { return }
        high[k] = h
        UserDefaults.standard.set(high.mapValues { Double($0) }, forKey: "pages")
    }
    func dock(_ k: String, _ h: CGFloat) { if docks[k] ?? 0 != h { docks[k] = h } }

    @MainActor func detents(_ k: String) -> Set<PresentationDetent> {
        guard let h = high[k] else { return [.large] }
        let all = max(250, h + (docks[k] ?? 0))
        return all > UIScreen.main.bounds.height * 0.82 ? [.large] : [.height(all.rounded(.up))]
    }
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
        content.padding(.top, 24).padding(.bottom, 30).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit?.set(name, $0) }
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
            content.foregroundStyle(DS.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 16)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { high = $0 }
        }
        .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
        .sheetLook(lesson).presentationDetents([.height(min(high, UIScreen.main.bounds.height * 0.86))])
    }
}
