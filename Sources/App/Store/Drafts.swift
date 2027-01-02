import SwiftUI

/// Несохранённое на страницах: ушёл в соседний раздел, закрыл лист или приложение, а написанное ждёт на месте.
enum Drafts {
    private static let box = "drafts"
    /// Только что сохранённое не кладём обратно, пока страница уезжает.
    private static var done: [String: Date] = [:]
    private static var all: [String: Data] {
        get { UserDefaults.standard.dictionary(forKey: box) as? [String: Data] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: box) }
    }
    static func keep<T: Codable>(_ key: String, _ v: T?) {
        guard let v, Date().timeIntervalSince(done[key] ?? .distantPast) > 2 else { drop(key); return }
        guard let d = try? JSONEncoder().encode(v) else { return }
        var a = all
        if a[key] == nil, a.count >= 40, let old = a.keys.sorted().first { a[old] = nil }
        a[key] = d; all = a
    }
    static func take<T: Codable>(_ key: String, as: T.Type) -> T? { all[key].flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    static func drop(_ key: String) { if all[key] != nil { all[key] = nil } }
    /// Сохранено или удалено: черновик больше не нужен.
    static func finish(_ key: String) { done[key] = Date(); drop(key) }
    /// Файлы из черновиков: чистка при запуске их не трогает.
    static var files: Set<String> {
        Set(all.values.flatMap { d -> [String] in String(decoding: d, as: UTF8.self).split(whereSeparator: { "\"\\/".contains($0) }).map(String.init).filter { $0.contains(".") && $0.count > 20 } })
    }
}

private struct Keeping<T: Codable>: ViewModifier {
    var key: String
    /// nil: менять было нечего.
    var value: T?
    @Environment(\.scenePhase) private var phase
    func body(content: Content) -> some View {
        content.onDisappear { Drafts.keep(key, value) }.onChange(of: phase) { if phase == .background { Drafts.keep(key, value) } }
    }
}
extension View { func keeping<T: Codable>(_ key: String, _ value: T?) -> some View { modifier(Keeping(key: key, value: value)) } }

/// «Вернул несохранённое», если страницу открыли заново, а не вернулись кнопкой «Назад».
struct DraftNote: View {
    var reset: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.uturn.backward").font(.caption.weight(.bold))
            Text(L("Вернул несохранённое")).font(.footnote.weight(.medium))
            Spacer(minLength: 4)
            Button(L("Сбросить"), action: reset).font(.footnote.weight(.semibold)).frame(minHeight: 36)
        }
        .foregroundStyle(DS.ink).padding(.leading, 14).padding(.trailing, 12).track(.capsule).transition(.opacity)
    }
}
