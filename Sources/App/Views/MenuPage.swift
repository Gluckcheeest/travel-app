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

    @State private var turned = false

    /// Карточка показывает, что получится: меню само переводится на глазах.
    private var shot: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array([("Pulpo a la gallega", L("Осьминог по-галисийски"), "18,50"), ("Crema catalana", L("Каталонский крем"), "6,00")].enumerated()), id: \.offset) { i, x in
                    HStack { Text(turned ? x.1 : x.0).font(.system(size: 17, weight: .semibold, design: turned ? .default : .serif)).contentTransition(.opacity); Spacer(); Text(x.2).font(.footnote.monospacedDigit()).opacity(0.7) }.animation(.easeInOut(duration: 0.5).delay(Double(i) * 0.18), value: turned)
                }
            }
            .foregroundStyle(DS.ink).accessibilityHidden(true)
            HStack(spacing: 8) {
                if Scanner.available { Button { scanning = true } label: { Label(L("Навести камеру"), systemImage: "camera.viewfinder") }.buttonStyle(Pill(look: .dark, wide: true)) }
                ScreenshotPicker(title: L("Из фото")) { read($0) }
            }
        }
        .padding(14).card(26)
        .task { try? await Task.sleep(for: .seconds(0.9)); turned = true }
    }

    var body: some View {
        let lang = Phrase.lang(trip.code)
        VStack(alignment: .leading, spacing: 11) {
            Text(L("Разговорник")).title()
            if rows.isEmpty { shot } else {
                HStack(spacing: 8) {
                    if Scanner.available { Button { scanning = true } label: { Label(L("Ещё снимок"), systemImage: "camera.viewfinder") }.buttonStyle(Pill(look: .dark, wide: true)) }
                    ScreenshotPicker(title: L("Из фото")) { read($0) }
                }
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
                            if !tags.isEmpty { HStack(spacing: 5) { ForEach(tags, id: \.self) { Tag(text: $0, bg: DS.accent.opacity(0.13), fg: DS.accent) } } }
                        }
                        .padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
                        Divider()
                    }
                }
                .padding(.horizontal, 16).card()
                Note(text: L("Метки состава ставятся по словам перевода и могут ошибиться. При аллергии всегда спрашивай официанта."), icon: "exclamationmark.triangle.fill", bad: true)
            }
            PhraseBookView(lang: lang)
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
struct Translate: ViewModifier {
    var rows: [String]
    var round: Int
    var from: String?
    var to = Lang.current
    var done: ([String: String]?) -> Void
    func body(content: Content) -> some View {
        if #available(iOS 18, *) { content.modifier(Real(rows: rows, round: round, from: from, to: to, done: done)) } else { content }
    }
    @available(iOS 18, *)
    private struct Real: ViewModifier {
        var rows: [String]
        var round: Int
        var from: String?
        var to: String
        var done: ([String: String]?) -> Void
        @State private var config: TranslationSession.Configuration?
        func body(content: Content) -> some View {
            content
                .onChange(of: round) { let t = Locale.Language(identifier: to); if config?.target != t { config = .init(source: from.map { Locale.Language(identifier: $0) }, target: t) } else { config?.invalidate() } }
                .translationTask(config) { s in
                    guard !rows.isEmpty else { return }
                    let r = try? await s.translations(from: rows.map { .init(sourceText: $0) })
                    await MainActor.run { done(r.map { Dictionary($0.map { ($0.sourceText, $0.targetText) }, uniquingKeysWith: { a, _ in a }) }) }
                }
        }
    }
}

/// Скачан ли язык для перевода без интернета. Пока нет, системное окно загрузки само не всплывает.
enum Languages {
    enum State { case ready, askable, never }
    static func state(_ from: String, _ to: String) async -> State {
        #if targetEnvironment(simulator)
        return .never
        #else
        guard #available(iOS 18, *) else { return .never }
        switch await LanguageAvailability().status(from: Locale.Language(identifier: from), to: Locale.Language(identifier: to)) {
        case .installed: return .ready
        case .supported: return .askable
        default: return .never
        }
        #endif
    }
}
