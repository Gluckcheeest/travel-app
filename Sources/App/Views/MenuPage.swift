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

    @State private var big: Phrase?
    @State private var spoken: Phrase?
    @State private var turned = false

    /// Вся карточка это кнопка камеры, а на ней видно, что получится.
    private func shot(_ lang: String) -> some View {
        VStack(spacing: 0) {
            Button { if Scanner.available { scanning = true } } label: {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array([("Pulpo a la gallega", L("Осьминог по-галисийски"), "18,50"), ("Pimientos de Padrón", L("Жареные зелёные перчики"), "7,90"), ("Crema catalana", L("Каталонский крем"), "6,00")].enumerated()), id: \.offset) { i, x in
                        HStack { Text(turned ? x.1 : x.0).font(.system(size: 17, weight: .semibold, design: turned ? .default : .serif)).contentTransition(.opacity); Spacer(); Text(x.2).font(.footnote.monospacedDigit()).opacity(0.7) }.animation(.easeInOut(duration: 0.5).delay(Double(i) * 0.18), value: turned)
                    }
                    HStack { Spacer(); Label(L("Навести на меню"), systemImage: "camera.viewfinder").font(.headline).foregroundStyle(Color(hex: 0x14161B)).padding(.horizontal, 20).frame(height: 46).background(.white, in: .capsule); Spacer() }.padding(.top, 8)
                }
                .foregroundStyle(.white).padding(18).background(LinearGradient(colors: [Color(hex: 0x233A34), Color(hex: 0x14231F)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 22))
                .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Color(hex: 0x9C6B3C), lineWidth: 4) }
            }
            .buttonStyle(Press()).accessibilityLabel(L("Навести на меню"))
            ScreenshotPicker(title: L("Из фото")) { read($0) }.padding(.top, 10)
        }
        .task { try? await Task.sleep(for: .seconds(0.9)); turned = true }
    }

    private func say(_ p: Phrase, _ lang: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .top) { Text(p.text(lang)).font(.subheadline.weight(.semibold)).lineLimit(3).minimumScaleFactor(0.85); Spacer(minLength: 2); Image(systemName: "speaker.wave.2.fill").font(.caption).foregroundStyle(DS.mut).symbolEffect(.bounce, value: spoken == p) }
            Text(p.own).font(.caption).foregroundStyle(DS.mut).lineLimit(2)
            Spacer(minLength: 0)
        }
        .foregroundStyle(DS.ink).padding(12).frame(maxWidth: .infinity, minHeight: 70, maxHeight: .infinity, alignment: .topLeading).card(20).contentShape(.rect)
        .onTapGesture { spoken = nil; spoken = p; Speaker.say(p.text(lang), lang) }
        .onLongPressGesture { big = p }
        .sensoryFeedback(.impact, trigger: big)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }

    var body: some View {
        let lang = Phrase.lang(trip.code)
        VStack(alignment: .leading, spacing: 11) {
            Text(L("Меню и вывески")).title()
            if rows.isEmpty { shot(lang) } else {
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
                            if !tags.isEmpty { HStack(spacing: 5) { ForEach(tags, id: \.self) { Tag(text: $0, bg: Color.soft(0xF08C1B), fg: Color.tint(0x8F3F00)) } } }
                        }
                        .padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
                        Divider()
                    }
                }
                .padding(.horizontal, 16).card()
                Note(text: L("Метки состава ставятся по словам перевода и могут ошибиться. При аллергии всегда спрашивай официанта."), icon: "exclamationmark.triangle.fill", bad: true)
            }
            Head(L("Сказать официанту"))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) { ForEach([Phrase.advise, .bill, .water, .card, .nuts, .mild]) { say($0, lang) } }
            Text(L("Нажми, и телефон скажет. Удержи, чтобы показать крупно.")).font(.caption).foregroundStyle(DS.mut)
        }
        .fullScreenCover(item: $big) { p in
            ZStack(alignment: .topTrailing) {
                DS.sun.ignoresSafeArea()
                VStack(spacing: 18) { Text(p.text(lang)).font(.system(size: 54, weight: .bold)).minimumScaleFactor(0.4).multilineTextAlignment(.center); Text(p.own).font(.headline).opacity(0.7) }.foregroundStyle(Color(hex: 0x14161B)).padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                Image(systemName: "xmark").font(.headline).foregroundStyle(Color(hex: 0x14161B)).frame(width: 44, height: 44).background(.black.opacity(0.1), in: .circle).padding(16)
            }
            .onTapGesture { big = nil }.accessibilityAddTraits(.isButton).accessibilityHint(L("Закрыть"))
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
