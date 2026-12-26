import SwiftUI
import Translation

struct MenuPage: View {
    var trip: Trip
    @State private var rows: [String] = []
    @State private var ru: [String: String] = [:]
    @State private var scanning = false
    @State private var busy = false
    @State private var problem: String?
    @State private var original = false
    @State private var round = 0

    var body: some View {
        let lang = Phrase.lang(trip.code)
        VStack(alignment: .leading, spacing: 11) {
            Text(L("Меню и вывески")).title()
            Text(L("Сними меню или выбери фото. Телефон прочитает текст и переведёт его.")).foregroundStyle(DS.mut)
            HStack(spacing: 8) {
                if Scanner.available { Button { scanning = true } label: { Label(L("Снять"), systemImage: "camera.viewfinder") }.buttonStyle(Pill(look: .dark, wide: true)) }
                ScreenshotPicker(title: L("Из фото")) { read($0) }
            }
            if busy { ProgressView(L("Читаю и перевожу")).frame(maxWidth: .infinity) }
            if let problem { Note(text: problem, icon: "exclamationmark.triangle.fill", bad: true) }
            if !rows.isEmpty {
                if !ru.isEmpty { HStack(spacing: 8) { Chip(title: L("Перевод"), on: !original) { original = false }; Chip(title: L("Оригинал"), on: original) { original = true } } }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                        let t = ru[r]
                        VStack(alignment: .leading, spacing: 5) {
                            Text(original ? r : t ?? r).font(.subheadline.weight(.semibold)).textSelection(.enabled)
                            if !original, let t, t != r { Text(r).font(.caption).foregroundStyle(DS.mut) }
                            let tags = Allergens.find(t ?? "")
                            if !tags.isEmpty { HStack(spacing: 5) { ForEach(tags, id: \.self) { Tag(text: $0, bg: Color.soft(0xF08C1B), fg: Color.tint(0x8F3F00)) } } }
                        }
                        .padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
                        Divider()
                    }
                }
                .padding(.horizontal, 16).card()
                Note(text: L("Метки состава ставятся по словам перевода и могут ошибиться. При аллергии всегда спрашивай официанта."), icon: "exclamationmark.triangle.fill", bad: true)
            }
            Text(L("Сказать официанту")).font(.subheadline.bold()).padding(.top, 6)
            ForEach([Phrase.nuts, .dog, .bill]) { PhraseRow(phrase: $0, lang: lang) }
        }
        .fullScreenCover(isPresented: $scanning) { Scanner { read($0) }.ignoresSafeArea() }
        .modifier(Translate(rows: rows, round: round) { r in
            busy = false
            if let r { ru = r } else { problem = L("Перевод не сработал. Скачай русский язык и язык меню в приложении «Перевод» на iPhone и попробуй снова.") }
        })
    }

    private func read(_ i: [UIImage]) {
        busy = true; problem = nil; ru = [:]
        Task { @MainActor in
            var all: [String] = []
            for x in i { all += await TextReader.rows(x) }
            var seen = Set<String>()
            rows = all.filter { $0.filter(\.isLetter).count >= 3 && seen.insert($0).inserted }
            if rows.isEmpty { busy = false; problem = L("Текста на снимке не видно. Сними ближе и при хорошем свете."); return }
            if #available(iOS 18, *) { round += 1 } else { busy = false; problem = L("Перевод работает с iOS 18. Пока показываю текст как есть.") }
        }
    }
}

enum Allergens {
    private static let words: [(String, [String])] = [("орехи", ["орех", "миндал", "фундук", "арахис", "фисташ", "кешью"]), ("рыба и морепродукты", ["рыб", "кревет", "осьмин", "мид", "кальмар", "лосос", "тунец", "тунц", "краб", "устриц", "треск", "анчоус"]), ("свинина", ["свин", "бекон", "ветчин", "хамон", "чоризо", "колбас"]), ("мясо", ["говя", "телят", "баран", "ягнен", "ягнён", "стейк"]), ("молоко", ["сыр", "молок", "сливк", "сливоч", "йогурт", "моцарел"]), ("яйца", ["яйц", "омлет", "майонез"]), ("острое", ["остр", "чили", "перец чили"])]
    private static let english: [(String, [String])] = [("орехи", ["nut", "almond", "pistach", "cashew"]), ("рыба и морепродукты", ["fish", "shrimp", "prawn", "octopus", "mussel", "squid", "salmon", "tuna", "crab", "oyster", "cod", "anchov", "clam"]), ("свинина", ["pork", "bacon", "ham", "chorizo", "sausage"]), ("мясо", ["beef", "veal", "lamb", "steak"]), ("молоко", ["cheese", "milk", "cream", "yogurt", "butter", "mozzarella"]), ("яйца", ["egg", "omelet", "mayonnaise"]), ("острое", ["spicy", "chili", "hot sauce"])]
    static func find(_ s: String) -> [String] { let l = s.lowercased(); return (Lang.en ? english : words).filter { $0.1.contains(where: l.contains) }.map { Lang.word($0.0) } }
}

/// Перевод на телефоне, системный. Работает с iOS 18.
private struct Translate: ViewModifier {
    var rows: [String]
    var round: Int
    var done: ([String: String]?) -> Void
    func body(content: Content) -> some View {
        if #available(iOS 18, *) { content.modifier(Real(rows: rows, round: round, done: done)) } else { content }
    }
    @available(iOS 18, *)
    private struct Real: ViewModifier {
        var rows: [String]
        var round: Int
        var done: ([String: String]?) -> Void
        @State private var config: TranslationSession.Configuration?
        func body(content: Content) -> some View {
            content
                .onChange(of: round) { if config == nil { config = .init(target: Locale.Language(identifier: Lang.current)) } else { config?.invalidate() } }
                .translationTask(config) { s in
                    guard !rows.isEmpty else { return }
                    let r = try? await s.translations(from: rows.map { .init(sourceText: $0) })
                    await MainActor.run { done(r.map { Dictionary($0.map { ($0.sourceText, $0.targetText) }, uniquingKeysWith: { a, _ in a }) }) }
                }
        }
    }
}
