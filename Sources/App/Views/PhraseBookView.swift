import SwiftUI

/// Строка разговорника: готовая фраза или своя.
struct Saying: Identifiable, Hashable {
    var id: String
    var said: String
    var own: String
    var item: PhraseBook.Own?
}

/// Разговорник по разделам: готовые фразы без интернета, свои фразы и свои разделы.
struct PhraseBookView: View {
    var lang: String
    @Environment(Store.self) private var store
    @AppStorage("talk") private var open = Talk.basic.rawValue
    @State private var spoken: String?
    @State private var big: Saying?
    @State private var editing: PhraseBook.Own?
    @State private var making = false
    @State private var dropping = false
    @State private var round = 0

    private var book: PhraseBook { store.world.phrases }
    private var language: String { LocalWord.upper(Lang.locale.localizedString(forLanguageCode: lang) ?? lang) }
    private var section: String { open == "stars" && book.stars.isEmpty || Talk(rawValue: open) == nil && open != "stars" && !book.sections.contains { $0.id == open } ? Talk.basic.rawValue : open }
    /// Свои фразы, которых ещё нет на языке этой страны.
    private var missing: [String] { lang == Lang.current ? [] : book.items.filter { $0.said[lang] == nil }.map(\.text) }

    private func line(_ p: Phrase) -> Saying { Saying(id: "\(p)", said: p.text(lang), own: p.own) }
    private func line(_ o: PhraseBook.Own) -> Saying { Saying(id: o.id, said: o.said[lang] ?? o.text, own: o.said[lang] == nil ? L("Без перевода") : o.text, item: o) }
    private var lines: [Saying] {
        if section == "stars" { return book.stars.compactMap { k in Phrase.allCases.first { "\($0)" == k }.map(line) ?? book.items.first { $0.id == k }.map(line) } }
        return book.items.filter { $0.section == section }.reversed().map(line) + (Talk(rawValue: section)?.phrases ?? []).map(line)
    }

    var body: some View {
        let list = lines
        VStack(alignment: .leading, spacing: 11) {
            HStack { Text(L("Фразы")).font(.headline).tracking(-0.2); Spacer(); Text(language).font(.footnote).foregroundStyle(DS.mut) }.padding(.top, 4)
            ScrollViewReader { r in ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    if !book.stars.isEmpty { tab("stars", L("Избранное"), "star.fill") }
                    ForEach(Talk.allCases) { tab($0.rawValue, $0.title, $0.icon) }
                    ForEach(book.sections) { tab($0.id, $0.title, $0.icon) }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled()
            .onChange(of: open, initial: true) { withAnimation(DS.quick) { r.scrollTo(section, anchor: .center) } } }.padding(.horizontal, -16)
            if list.isEmpty {
                Text(L("Здесь пока пусто. Добавь первую фразу, а я переведу.")).font(.subheadline).foregroundStyle(DS.mut).padding(14).frame(maxWidth: .infinity, alignment: .leading).card()
            } else {
                VStack(spacing: 0) { ForEach(Array(list.enumerated()), id: \.element.id) { i, s in if i > 0 { Divider().padding(.leading, 14) }; row(s) } }.card().animation(DS.move, value: list)
            }
            HStack(spacing: 8) {
                Button { editing = PhraseBook.Own(section: section == "stars" ? Talk.basic.rawValue : section, text: "") } label: { Label(L("Своя фраза"), systemImage: "plus") }.buttonStyle(Pill(wide: true))
                Button { making = true } label: { Label(L("Свой раздел"), systemImage: "folder.badge.plus") }.buttonStyle(Pill(wide: true))
                if book.sections.contains(where: { $0.id == section }) { Button { dropping = true } label: { Image(systemName: "trash").foregroundStyle(DS.bad) }.buttonStyle(Pill()).accessibilityLabel(L("Удалить раздел")) }
            }
            .labelStyle(.titleAndIcon)
        }
        .sheet(item: $editing) { PhraseEdit(item: $0, lang: lang, language: language) { open = $0 } }
        .sheet(isPresented: $making) { SectionEdit { s in store.changeWorld(nil) { $0.phrases.sections.append(s) }; open = s.id } }
        .fullScreenCover(item: $big) { s in BigSaying(saying: s, lang: lang) }
        .confirmationDialog(L("Удалить раздел вместе с фразами?"), isPresented: $dropping, titleVisibility: .visible) { Button(L("Удалить раздел"), role: .destructive) { let s = section; open = Talk.basic.rawValue; store.changeWorld(L("Раздел удалён")) { $0.phrases.drop(section: s) } } }
        .modifier(Translate(rows: missing, round: round, from: Lang.current, to: lang) { r in
            guard let r else { return }
            store.changeWorld(nil) { w in for i in w.phrases.items.indices where w.phrases.items[i].said[lang] == nil { w.phrases.items[i].said[lang] = r[w.phrases.items[i].text] } }
        })
        .task { if !missing.isEmpty, await Languages.state(Lang.current, lang) == .ready { round += 1 } }
        .sensoryFeedback(.selection, trigger: open)
    }

    private func tab(_ id: String, _ t: String, _ i: String) -> some View { Chip(title: t, icon: i, on: section == id) { withAnimation(DS.quick) { open = id } }.id(id) }

    private func row(_ s: Saying) -> some View {
        HStack(spacing: 6) {
            Button { spoken = nil; spoken = s.id; Speaker.say(s.said, lang) } label: {
                HStack(spacing: 12) {
                    Image(systemName: "speaker.wave.2.fill").font(.footnote.weight(.semibold)).symbolEffect(.bounce, value: spoken == s.id).foregroundStyle(DS.ink).frame(width: 38, height: 38).background(DS.fill, in: .circle)
                    VStack(alignment: .leading, spacing: 2) { Text(s.said).font(.subheadline.weight(.semibold)); Text(s.own).font(.caption).foregroundStyle(DS.mut) }.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(DS.ink).contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityHint(L("Произнести"))
            Button { big = s } label: { Image(systemName: "arrow.up.left.and.arrow.down.right").font(.caption.bold()).foregroundStyle(DS.mut).frame(width: 34, height: 44).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel(L("Крупно"))
            Menu {
                let on = book.stars.contains(s.id)
                Button { store.changeWorld(nil) { $0.phrases.star(s.id) } } label: { Label(on ? L("Убрать из избранного") : L("В избранное"), systemImage: on ? "star.slash" : "star") }
                Button { UIPasteboard.general.string = s.said } label: { Label(L("Скопировать"), systemImage: "doc.on.doc") }
                if let o = s.item {
                    Button { editing = o } label: { Label(L("Изменить"), systemImage: "pencil") }
                    Button(role: .destructive) { store.changeWorld(L("Фраза удалена")) { $0.phrases.remove(o.id) } } label: { Label(L("Удалить"), systemImage: "trash") }
                }
            } label: { Image(systemName: "ellipsis").font(.footnote.bold()).foregroundStyle(DS.mut).frame(width: 34, height: 44).contentShape(.rect) }.accessibilityLabel(L("Действия с фразой"))
        }
        .padding(.leading, 12).padding(.trailing, 4).padding(.vertical, 8)
    }
}

/// Фраза во весь экран: показать человеку напротив.
private struct BigSaying: View {
    var saying: Saying
    var lang: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack(alignment: .topTrailing) {
            DS.sun.ignoresSafeArea().onTapGesture { dismiss() }
            VStack(spacing: 18) {
                Spacer()
                Text(saying.said).font(.face(54, .bold)).minimumScaleFactor(0.4).multilineTextAlignment(.center)
                if saying.own != L("Без перевода") { Text(saying.own).font(.headline).opacity(0.7).multilineTextAlignment(.center) }
                Spacer()
                Button { Speaker.say(saying.said, lang) } label: { Label(L("Произнести"), systemImage: "speaker.wave.2.fill").font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 54).background(Color(hex: 0x14161B), in: .capsule) }.buttonStyle(Press())
            }
            .foregroundStyle(Color(hex: 0x14161B)).padding(24)
            Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).foregroundStyle(Color(hex: 0x14161B)).frame(width: 44, height: 44).background(.black.opacity(0.1), in: .circle) }.buttonStyle(Press()).padding(16).accessibilityLabel(L("Закрыть"))
        }
    }
}

/// Новая фраза: пишешь по-своему, перевод появляется сам, его можно поправить.
private struct PhraseEdit: View {
    @State var item: PhraseBook.Own
    var lang: String
    var language: String
    var done: (String) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var said = ""
    @State private var round = 0
    @State private var busy = false
    @State private var failed = false
    /// Перевод правили руками: автоматический его больше не заменяет.
    @State private var mine = false
    private var text: String { item.text.trimmingCharacters(in: .whitespacesAndNewlines) }
    @State private var help = Languages.State.never

    var body: some View {
        LowSheet {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Своя фраза")).title()
                TextField(L("Напиши по-русски, например «Без сахара»"), text: $item.text, axis: .vertical).lineLimit(1...4).field("text.bubble.fill", tall: true)
                if lang != Lang.current {
                    HStack(spacing: 6) {
                        TextField(L("Перевод: \(language)"), text: Binding(get: { said }, set: { if $0 != said { said = $0; mine = !$0.isEmpty } }), axis: .vertical).lineLimit(1...4)
                        if busy { ProgressView().controlSize(.small) } else if !said.isEmpty { Button { Speaker.say(said, lang) } label: { Image(systemName: "speaker.wave.2.fill").font(.footnote).frame(width: 34, height: 30) }.accessibilityLabel(L("Произнести")) }
                    }
                    .field("character.bubble.fill")
                    if help == .askable, !text.isEmpty, said.isEmpty, !busy { Button { busy = true; failed = false; round += 1 } label: { Label(L("Перевести"), systemImage: "character.bubble.fill") }.buttonStyle(Pill(wide: true)) }
                    if failed { Text(L("Перевод не сработал. Впиши его сам или скачай язык в приложении «Перевод» на iPhone.")).font(.caption).foregroundStyle(DS.mut) } else if help == .never { Text(L("Перевод впиши сам или сохрани без него: фразу можно показать на экране.")).font(.caption).foregroundStyle(DS.mut) }
                }
                Head(L("Раздел"))
                Wrap(gap: 8, line: 8) {
                    ForEach(Talk.allCases) { t in Chip(title: t.title, icon: t.icon, on: item.section == t.rawValue) { item.section = t.rawValue } }
                    ForEach(store.world.phrases.sections) { s in Chip(title: s.title, icon: s.icon, on: item.section == s.id) { item.section = s.id } }
                }
                Button(L("Сохранить")) {
                    var x = item; x.text = text
                    // Исходный текст поменялся: старые переводы на другие языки больше не подходят.
                    if store.world.phrases.items.first(where: { $0.id == x.id })?.text != x.text { x.said = [:] }
                    let s = said.trimmingCharacters(in: .whitespacesAndNewlines); x.said[lang] = lang == Lang.current ? x.text : s.isEmpty ? nil : s
                    store.changeWorld(nil) { $0.phrases.save(x) }; done(x.section); dismiss()
                }
                .buttonStyle(Pill(look: .dark, wide: true)).disabled(text.isEmpty)
            }
        }
        .onAppear { said = item.said[lang] ?? "" }
        .task { help = await Languages.state(Lang.current, lang) }
        .task(id: text) {
            guard help == .ready, lang != Lang.current, text.count > 1, !mine, item.said[lang] == nil || item.said[lang] != said || said.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { busy = true; failed = false; round += 1 }
        }
        .task(id: round) { if busy { try? await Task.sleep(for: .seconds(15)); if !Task.isCancelled, busy { busy = false; failed = said.isEmpty } } }
        .modifier(Translate(rows: [text], round: round, from: Lang.current, to: lang) { r in
            busy = false
            if r != nil { help = .ready }
            if let t = r?[text] { if !mine { withAnimation(DS.quick) { said = t } } } else if r == nil { failed = true }
        })
    }
}

private struct SectionEdit: View {
    var done: (PhraseBook.Section) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var s = PhraseBook.Section(title: "")
    private static let icons = ["text.bubble.fill", "basket.fill", "figure.walk", "pawprint.fill", "camera.fill", "beach.umbrella.fill", "figure.child", "wrench.and.screwdriver.fill", "fuelpump.fill", "wineglass.fill", "heart.fill", "briefcase.fill"]
    var body: some View {
        LowSheet {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Свой раздел")).title(L("Например, рынок, прокат или соседи"))
                TextField(L("Название"), text: $s.title).submitLabel(.done).field(s.icon)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                    ForEach(Self.icons, id: \.self) { i in
                        Button { s.icon = i } label: { Image(systemName: i).font(.body.weight(.semibold)).foregroundStyle(s.icon == i ? DS.onSolid : DS.ink).frame(maxWidth: .infinity, minHeight: 48).background(s.icon == i ? DS.solid : DS.card, in: .rect(cornerRadius: 16, style: .continuous)) }.buttonStyle(Press())
                    }
                }
                .sensoryFeedback(.selection, trigger: s.icon)
                Button(L("Создать раздел")) { s.title = s.title.trimmingCharacters(in: .whitespaces); done(s); dismiss() }.buttonStyle(Pill(look: .dark, wide: true)).disabled(s.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }
}
