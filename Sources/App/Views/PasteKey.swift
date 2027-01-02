import SwiftUI

/// «Вставить» в стиле приложения. Системная кнопка серела и не нажималась, если Google Карты кладут в буфер не обычный текст.
struct PasteKey: View {
    var look: Pill.Look = .dark
    var wide = false
    /// Внутри строки ввода.
    var tight = false
    var pictures: (([UIImage]) -> Void)?
    var done: (String) -> Void
    @State private var problem: String?
    var body: some View {
        Group { if tight { Button(action: take) { Text(L("Вставить")).font(.footnote.weight(.semibold)).foregroundStyle(DS.onSolid).padding(.horizontal, 13).frame(height: 30).background(DS.solid, in: .capsule).contentShape(Rectangle().inset(by: -6)) }.buttonStyle(Press()) } else { Button(action: take) { Label(L("Вставить"), systemImage: "doc.on.clipboard") }.buttonStyle(Pill(look: look, wide: wide)) } }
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
        // Прямое чтение останавливает приложение, пока открыт вопрос системы. Через поставщиков оно ждёт в стороне.
        let l = b.itemProviders
        Task { @MainActor in
            if text {
                var s: String?
                for p in l where s == nil && p.canLoadObject(ofClass: NSString.self) { s = await Self.load(p, NSString.self) as String? }
                for p in l where s == nil && p.canLoadObject(ofClass: NSURL.self) { s = (await Self.load(p, NSURL.self))?.absoluteString }
                let t = s?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if t.isEmpty { problem = Self.closed } else { done(t) }
            } else {
                var r: [UIImage] = []
                for p in l where p.canLoadObject(ofClass: UIImage.self) { if let i = await Self.load(p, UIImage.self) { r.append(i) } }
                if r.isEmpty { problem = Self.closed } else { pictures?(r) }
            }
        }
    }
    private static func load<T: NSItemProviderReading>(_ p: NSItemProvider, _ t: T.Type) async -> T? {
        await withCheckedContinuation { c in _ = p.loadObject(ofClass: t) { o, _ in c.resume(returning: o as? T) } }
    }
}
