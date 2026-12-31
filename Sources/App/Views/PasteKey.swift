import SwiftUI

/// «Вставить» в стиле приложения. Системная кнопка серела и не нажималась, если Google Карты кладут в буфер не обычный текст.
struct PasteKey: View {
    var look: Pill.Look = .dark
    var wide = false
    var pictures: (([UIImage]) -> Void)?
    var done: (String) -> Void
    @State private var problem: String?
    var body: some View {
        Button(action: take) { Label(L("Вставить"), systemImage: "doc.on.clipboard") }.buttonStyle(Pill(look: look, wide: wide))
            .alert(L("Нечего вставить"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                if problem == Self.closed, let u = URL(string: UIApplication.openSettingsURLString) { Button(L("Настройки")) { UIApplication.shared.open(u) } }
                Button(L("Понятно"), role: .cancel) {}
            } message: { Text(problem ?? "") }
    }
    private static var closed: String { L("Разреши вставку: Настройки, Приложения, Daleko, «Вставка из других приложений».") }
    private func take() {
        let b = UIPasteboard.general
        // Спрашиваем, что лежит, до чтения: так «пусто» не путается с запретом.
        let text = b.hasStrings || b.hasURLs, pics = b.hasImages && pictures != nil
        guard text || pics else { problem = L("Скопируй ссылку или текст и вернись сюда."); return }
        if text {
            let s = [b.string, b.url?.absoluteString].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
            if let s { done(s) } else { problem = Self.closed }
        } else if let l = b.images, !l.isEmpty { pictures?(l) } else { problem = Self.closed }
    }
}
