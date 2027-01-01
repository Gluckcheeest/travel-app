import SwiftUI

/// Название поездки: впереди флаг, который сам находится по словам «Таиланд», «в Италии», «Рим».
struct NameField: View {
    @Binding var text: String
    var hint = L("Название")
    /// Флаг, пока по названию страну не видно.
    var code: String?
    @State private var found: String?
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                if let c = found ?? code { Text(Atlas.flag(c)).font(.title3).id(c).transition(.scale(scale: 0.3).combined(with: .opacity)).accessibilityLabel(Atlas.name(c)) } else { Image(systemName: "pencil").font(.subheadline.weight(.semibold)).foregroundStyle(DS.mut).transition(.opacity) }
            }
            .frame(width: 28, height: 24)
            TextField(hint, text: $text).submitLabel(.done)
        }
        .field()
        .task(id: text) {
            if found != nil || !text.isEmpty { try? await Task.sleep(for: .milliseconds(220)) }
            guard !Task.isCancelled else { return }
            let t = text, c = await Task.detached(priority: .userInitiated) { FlagGuess.code(t) }.value
            if !Task.isCancelled, c != found { withAnimation(.spring(duration: 0.35, bounce: 0.35)) { found = c } }
        }
        .sensoryFeedback(.selection, trigger: found)
    }
}
