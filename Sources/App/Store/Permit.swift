import ActivityKit
import SwiftUI
import UserNotifications

/// Разрешения, в которых раньше отказали. iPhone второй раз окно не показывает, поэтому ведём прямо в нужные настройки и включаем сами, когда человек вернулся.
enum Permit: String, Identifiable {
    case notes, live
    var id: String { rawValue }
    var title: String { self == .notes ? L("Уведомления выключены") : L("Показ на экране блокировки выключен") }
    var text: String { self == .notes ? L("Раньше ты отказал, и iPhone больше не спрашивает сам. Включи «Допуск уведомлений» и вернись, остальное сделаю я.") : L("Раньше ты отказал, и iPhone больше не спрашивает сам. Включи «Эфир активности» и вернись, остальное сделаю я.") }
    func given() async -> Bool {
        switch self {
        case .notes: await Reminders.ask()
        case .live: ActivityAuthorizationInfo().areActivitiesEnabled
        }
    }
    @MainActor func open() {
        let s = self == .notes ? UIApplication.openNotificationSettingsURLString : UIApplication.openSettingsURLString
        if let u = URL(string: s) { UIApplication.shared.open(u) }
    }
}

private struct Asking: ViewModifier {
    @Binding var need: Permit?
    var then: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var gone: Permit?
    func body(content: Content) -> some View {
        content
            .alert(need?.title ?? "", isPresented: Binding(get: { need != nil }, set: { if !$0 { need = nil } }), presenting: need) { p in
                Button(L("Открыть настройки")) { gone = p; p.open() }
                Button(L("Не сейчас"), role: .cancel) {}
            } message: { Text($0.text) }
            .onChange(of: phase) {
                guard phase == .active, let p = gone else { return }
                gone = nil
                Task { @MainActor in if await p.given() { then() } }
            }
    }
}
extension View {
    /// then: что включить, когда разрешение появилось.
    func asking(_ need: Binding<Permit?>, then: @escaping () -> Void) -> some View { modifier(Asking(need: need, then: then)) }
}
