import MapKit
import SwiftUI

/// Где я: одна отметка для всех карт.
struct MeMark: MapContent {
    var body: some MapContent {
        if let c = Whereabouts.shared.demo {
            Annotation(L("Ты здесь"), coordinate: c.cl) { MeDot() }.annotationTitles(.hidden)
        } else { UserAnnotation() }
    }
}
struct MeDot: View {
    @State private var wide = false
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        ZStack {
            Circle().fill(Color(hex: 0x1B7FE6).opacity(0.22)).frame(width: 44, height: 44).scaleEffect(wide ? 1 : 0.5).opacity(wide ? 0.4 : 1)
            Circle().fill(Color(hex: 0x1B7FE6)).frame(width: 18, height: 18).overlay { Circle().strokeBorder(.white, lineWidth: 3) }.shadow(color: .black.opacity(0.3), radius: 4, y: 1)
        }
        .onAppear { if !calm { withAnimation(.easeOut(duration: 1.2).repeatCount(3, autoreverses: true)) { wide = true } } }
        .accessibilityLabel(L("Ты здесь"))
    }
}

/// Кнопка «где я» на карте. Первый раз спрашивает доступ, потом сразу везёт карту к человеку.
struct LocateButton: View {
    var size: CGFloat = 40
    /// Карта уже стоит на человеке: второе нажатие возвращает прежний вид.
    var on = false
    var go: (Coord) -> Void
    @State private var waiting = false
    @State private var refused = false
    private var me: Whereabouts { .shared }
    var body: some View {
        Button {
            if let c = me.coord { me.refresh(); go(c) } else { waiting = true; me.ask(); check() }
        } label: {
            Group { if waiting { ProgressView().controlSize(.small) } else { Image(systemName: on ? "location.fill" : "location").font(.subheadline.weight(.semibold)).contentTransition(.symbolEffect(.replace)) } }
                .frame(width: size, height: size).contentShape(.circle)
        }
        .buttonStyle(.plain).glass(.circle).accessibilityLabel(L("Где я"))
        .onChange(of: me.coord) { if waiting, let c = me.coord { waiting = false; go(c) } }
        .onChange(of: me.denied) { check() }
        .task(id: waiting) { if waiting { try? await Task.sleep(for: .seconds(12)); waiting = false } }
        .alert(L("Нет доступа к геопозиции"), isPresented: $refused) {
            Button(L("Открыть Настройки")) { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
            Button(L("Не сейчас"), role: .cancel) {}
        } message: { Text(L("Разреши Daleko видеть, где ты, и карта покажет тебя и путь от тебя.")) }
        .sensoryFeedback(.selection, trigger: on)
    }
    private func check() { if waiting, me.denied { waiting = false; refused = true } }
}
