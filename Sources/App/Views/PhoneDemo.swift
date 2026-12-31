import SwiftUI

/// Маленький телефон показывает, как перенести список: поделиться, скопировать, вставить. Проигрывается один раз, нажатие повторяет.
struct PhoneDemo: View {
    @State private var step = 0
    @State private var run = 0
    @Environment(\.accessibilityReduceMotion) private var calm
    private var words: [(String, String)] { [
        (L("Открой список в Google Картах"), L("Нажми «Поделиться»")),
        (L("Выбери «Копировать ссылку»"), L("Подойдёт и ссылка на одно место")),
        (L("Вернись сюда и нажми «Вставить»"), L("Все места встанут на карту с фото"))
    ] }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(DS.ink.opacity(0.12)).overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(DS.solid).frame(width: i <= step ? g.size.width : 0) } }.frame(height: 4)
                }
            }
            .frame(width: 120)
            ZStack {
                switch step {
                case 0: list.transition(scene)
                case 1: share.transition(scene)
                default: map.transition(scene)
                }
            }
            .frame(width: 168, height: 204)
            .background(DS.page).clipShape(.rect(cornerRadius: 26, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(DS.ink.opacity(0.75), lineWidth: 4) }
            .overlay(alignment: .top) { Capsule().fill(DS.ink.opacity(0.75)).frame(width: 44, height: 10).padding(.top, 9) }
            VStack(spacing: 1) { Text(words[step].0).font(.headline).multilineTextAlignment(.center); Text(words[step].1).font(.footnote).foregroundStyle(DS.mut) }.id(step).transition(.opacity)
        }
        .frame(maxWidth: .infinity).contentShape(.rect)
        .onTapGesture { if step == 2 { withAnimation(DS.move) { step = 0 }; run += 1 } else { withAnimation(DS.move) { step += 1 } } }
        .task(id: run) {
            guard !calm else { return }
            while step < 2 { try? await Task.sleep(for: .seconds(2.4)); if Task.isCancelled { return }; withAnimation(.spring(duration: 0.5, bounce: 0.12)) { step = min(2, step + 1) } }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(words.map { $0.0 }.joined(separator: ". "))
    }
    private var scene: AnyTransition { .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)) }

    private func bar(_ w: CGFloat, _ o: Double = 0.14) -> some View { Capsule().fill(DS.ink.opacity(o)).frame(width: w, height: 7) }
    private func line(_ i: Int, _ hex: UInt32) -> some View {
        HStack(spacing: 8) { RoundedRectangle(cornerRadius: 7).fill(Color(hex: hex).gradient).frame(width: 26, height: 26); VStack(alignment: .leading, spacing: 5) { bar([64, 48, 72][i % 3], 0.3); bar(40) }; Spacer(minLength: 0) }
    }
    private var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { bar(70, 0.45); Spacer(); Tap { Image(systemName: "square.and.arrow.up").font(.footnote.bold()).foregroundStyle(DS.onSolid).frame(width: 28, height: 28).background(DS.solid, in: .circle) } }
            line(0, 0xE8501F); line(1, 0x0E8A66); line(2, 0x1669C0)
        }
        .padding(14).padding(.top, 14)
    }
    private var share: some View {
        VStack(spacing: 9) {
            Spacer()
            HStack(spacing: 12) { ForEach([0x16834F, 0x1669C0, 0xC02860] as [UInt32], id: \.self) { Circle().fill(Color(hex: $0).gradient).frame(width: 30, height: 30) } }
            Tap { HStack(spacing: 6) { Image(systemName: "link"); Text(L("Копировать")) }.font(.caption.bold()).foregroundStyle(DS.onSolid).frame(maxWidth: .infinity).frame(height: 34).background(DS.solid, in: .capsule) }
            RoundedRectangle(cornerRadius: 10).fill(DS.ink.opacity(0.07)).frame(height: 26)
        }
        .padding(14)
    }
    private var map: some View { mapScene.environment(\.explained, false) }
    private var mapScene: some View { Voyage(icons: [("fork.knife", 0xA34A06), ("camera.fill", 0xB91C47), ("tree.fill", 0x187A3B)], hex: 0x1669C0, height: 204) }

    /// Кольцо вокруг того, куда нажать.
    private struct Tap<V: View>: View {
        @ViewBuilder var content: V
        @State private var on = false
        var body: some View {
            content.scaleEffect(on ? 0.92 : 1).background { Capsule().stroke(DS.ink.opacity(on ? 0 : 0.5), lineWidth: 2).scaleEffect(on ? 1.5 : 1) }
                .onAppear { withAnimation(.easeOut(duration: 0.8).repeatCount(2, autoreverses: false).delay(0.6)) { on = true } }
        }
    }
}

/// Плитка способа: значок, название и что получится.
struct WayTile: View {
    var icon: String
    var hex: UInt32
    var title: String
    var sub: String
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Plate(icon: icon, hex: hex, size: 40)
            VStack(alignment: .leading, spacing: 0) { Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.8); Text(sub).font(.caption).foregroundStyle(DS.mut).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading) }
        }
        .foregroundStyle(DS.ink).padding(13).frame(maxWidth: .infinity, alignment: .leading).card().contentShape(.rect)
    }
}
