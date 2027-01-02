import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

extension DocKind {
    var icon: String {
        switch self {
        case .passport: "person.text.rectangle.fill"
        case .visa: "checkmark.seal.fill"
        case .insurance: "cross.case.fill"
        case .flight: "airplane"
        case .train: "tram.fill"
        case .stay: "bed.double.fill"
        case .ticket: "ticket.fill"
        case .other: "doc.fill"
        }
    }
    var colors: [Color] {
        let c: (UInt32, UInt32) = switch self {
        case .passport: (0x7A1F3D, 0xA83258)
        case .visa: (0x7A4A0C, 0xA86A1C)
        case .insurance: (0x0A5F48, 0x0C7D5E)
        case .flight: (0x155FB3, 0x1F75CC)
        case .train: (0x0F6170, 0x147C8E)
        case .stay: (0x4C2FA3, 0x6A45C8)
        case .ticket: (0x9C2454, 0xC02E6A)
        case .other: (0x39404C, 0x545D6B)
        }
        return [Color(hex: c.0), Color(hex: c.1)]
    }
}

struct DocsView: View {
    @Environment(Store.self) private var store
    @Environment(Vault.self) private var vault
    @Environment(\.scenePhase) private var phase
    @State private var editing: Doc?
    @State private var attach: [Data] = []
    @State private var settled = false
    @Environment(UIState.self) private var ui

    var body: some View {
        ScrollView {
            switch vault.state {
            case .unreadable: unreadable
            default: list
            }
        }
        // После Face ID система ещё полсекунды держит приложение неактивным: шторка ждёт, пока экран хоть раз побыл живым.
        .overlay { if vault.state == .open, phase != .active, settled { Curtain() } }
        .task { if vault.state == .locked, UserDefaults.standard.string(forKey: "shot") == nil { await vault.unlock() } }
        .onChange(of: phase) {
            if phase == .background { vault.wentAway() }
            if phase == .active { vault.cameBack(); settled = vault.state == .open }
        }
        .onChange(of: vault.state, initial: true) {
            settled = vault.state == .open && phase == .active
            if vault.state == .locked { editing = nil }
            if vault.state == .open, let n = ui.newDoc { ui.newDoc = nil; attach = n.1; editing = n.0 }
        }
        .sheet(item: $editing) { DocEditor(doc: $0, attach: attach).fitted("doc").sheetLook().interactiveDismissDisabled() }
    }

    /// Пока Face ID смотрит, экран уже собран: карточки на местах, без содержимого.
    @ViewBuilder private var gate: some View {
        if let m = vault.message { Note(text: m, icon: "lock.fill", bad: true) }
        Button { Task { await vault.unlock() } } label: {
            Row(icon: "faceid", title: vault.checking ? L("Проверяю Face ID") : L("Закрыто"), sub: vault.checking ? L("Документы откроются сами") : L("Нажми, чтобы открыть")) {
                if vault.checking { ProgressView().controlSize(.small) } else { Text(L("Открыть")).font(.footnote.weight(.semibold)).foregroundStyle(DS.onSolid).padding(.horizontal, 14).frame(height: 34).background(DS.solid, in: .capsule) }
            }
            .padding(.horizontal, 12).padding(.vertical, 4).card().contentShape(.rect)
        }
        .buttonStyle(Press()).disabled(vault.checking).accessibilityLabel(vault.checking ? L("Проверяю Face ID") : L("Открыть"))
        ForEach(0..<min(vault.count, 6), id: \.self) { i in
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 9) { Capsule().frame(width: [132, 104, 150][i % 3], height: 12); Capsule().frame(width: 92, height: 9); Capsule().frame(width: 118, height: 11) }.opacity(0.35)
                Spacer(); Image(systemName: "lock.fill").font(.subheadline).opacity(0.6)
            }
            .foregroundStyle(DS.mut).padding(16).frame(height: 90, alignment: .top).card(24).accessibilityHidden(true)
        }
    }

    private func start(_ d: Doc) {
        attach = []
        Task { @MainActor in if vault.state == .locked { await vault.unlock() }; if vault.state == .open { editing = d } }
    }

    private var unreadable: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.trianglebadge.exclamationmark.fill").font(.system(size: 40)).foregroundStyle(DS.bad).padding(.top, 50)
            Text(L("Документы не открываются")).font(.title2.bold()).tracking(-0.5)
            Text(L("Они зашифрованы ключом, которого на этом телефоне нет. Можно начать заново, старые файлы тогда удалятся.")).foregroundStyle(DS.mut).multilineTextAlignment(.center)
            Button(L("Начать заново")) { vault.reset() }.buttonStyle(Pill(wide: true))
        }
        .padding(.horizontal, 28).page()
    }

    private var list: some View {
        let trip = store.trip
        let known = Set(store.trips.map(\.id))
        let docs = vault.docs.filter { d in d.tripID == nil || d.tripID == trip?.id || !known.contains(d.tripID!) }
            .sorted { ($0.kind.personal ? "0" : $0.date ?? "9") < ($1.kind.personal ? "0" : $1.date ?? "9") }
        return VStack(alignment: .leading, spacing: 12) {
            Text(L("Документы")).title(L("Открываются без интернета"))
            if vault.state == .locked { gate }
            ForEach(docs) { d in Button { attach = []; editing = d } label: { DocCard(doc: d, trip: trip, today: DayText.text(store.now, tz: trip?.timeZone ?? .current)) }.buttonStyle(Press()) }
            if vault.state == .locked, vault.count > 0 { EmptyView() } else if docs.isEmpty {
                // Пусто: сразу выбор, что добавить, без второго объяснения.
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                    ForEach(DocKind.allCases) { k in
                        Button { start(Doc(kind: k, tripID: k.personal ? nil : trip?.id)) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: k.icon).font(.body.weight(.semibold)).foregroundStyle(.white).frame(width: 40, height: 40).background(LinearGradient(colors: k.colors, startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 13, style: .continuous))
                                Text(k.title).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Image(systemName: "plus").font(.caption.bold()).foregroundStyle(DS.mut)
                            }
                            .foregroundStyle(DS.ink).padding(10).card(20).contentShape(.rect)
                        }
                        .buttonStyle(Press())
                    }
                }
                Button { ui.page = .screens } label: { Row(icon: "text.viewfinder", title: L("Билеты со скриншотов"), sub: L("Найду сам и заполню номер и дату")) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }.padding(.horizontal, 12).padding(.vertical, 4).card() }.buttonStyle(Press())
            } else {
            Menu {
                ForEach(DocKind.allCases) { k in Button { attach = []; editing = Doc(kind: k, tripID: k.personal ? nil : trip?.id) } label: { Label(k.title, systemImage: k.icon) } }
            } label: { Label(L("Добавить документ"), systemImage: "plus") }
                .menuStyle(.button).buttonStyle(Pill(look: .dark, wide: true)).padding(.top, 6)
            }
            Text(L("На новый телефон документы не переносятся: ключ к ним есть только на этом.")).font(.caption).foregroundStyle(DS.mut)
        }
        .padding(.horizontal, 16).page().animation(.easeOut(duration: 0.25), value: vault.state)
    }
}

/// Закрывает экран в переключателе приложений.
private struct Curtain: View { var body: some View { ZStack(alignment: .top) { DS.page; LockArt().padding(.horizontal, 16).padding(.top, 16) }.ignoresSafeArea() } }
/// Один и тот же рисунок до и во время Face ID: экран не прыгает и не пустеет.
private struct LockArt: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "lock.doc.fill").font(.system(size: 30, weight: .semibold)).foregroundStyle(DS.ink).frame(width: 76, height: 76).background(DS.card, in: .rect(cornerRadius: 26, style: .continuous)).padding(.top, 20)
            Text(L("Документы под Face ID")).font(.title2.bold()).tracking(-0.5)
            Text(L("Хранятся зашифрованными только на этом телефоне.")).font(.subheadline).foregroundStyle(DS.mut).multilineTextAlignment(.center)
        }
        .foregroundStyle(DS.ink).frame(maxWidth: .infinity)
    }
}

private struct DocCard: View {
    var doc: Doc
    var trip: Trip?
    var today: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(doc.name).font(.headline).multilineTextAlignment(.leading)
                    if let d = doc.date { Text(doc.kind.expires ? L("Действует до \(day(d))") : day(d)).font(.footnote) }
                }
                Spacer()
                Image(systemName: doc.kind.icon).font(.title3)
            }
            if !doc.number.isEmpty { Text(doc.number).font(.system(.body, design: .monospaced).weight(.medium)).privacySensitive() }
            let w = trip.flatMap { doc.warning(tripEnd: $0.undated ? today : $0.dateText(ofDay: $0.days.count - 1), today: today) }
            if !doc.files.isEmpty || w != nil { HStack(spacing: 6) {
                if !doc.files.isEmpty { Tag(text: Fmt.plural(doc.files.count, L("файл"), L("файла"), L("файлов")), icon: "paperclip", bg: .white.opacity(0.2), fg: .white) }
                if let w {
                    Tag(text: w == .expired ? L("Срок вышел") : w == .beforeTripEnds ? L("Кончится до конца поездки") : L("Меньше 3 месяцев после поездки"), icon: "exclamationmark.triangle.fill", bg: .white.opacity(0.92), fg: Color(hex: 0xB3213A))
                }
            } }
        }
        .foregroundStyle(.white).padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(doc.kind.colors.last ?? DS.night, in: .rect(cornerRadius: 24, style: .continuous))
        .contentShape(.rect)
    }
    private func day(_ s: String) -> String { DocDate.text(s) }
}

enum DocDate {
    static func text(_ s: String) -> String {
        if s.hasPrefix("2099") { return L("День \(DayText.days(from: Trip.someday, to: s) + 1)") }
        let (y, m, d) = DayText.parts(s)
        let months = [L("января"), L("февраля"), L("марта"), L("апреля"), L("мая"), L("июня"), L("июля"), L("августа"), L("сентября"), L("октября"), L("ноября"), L("декабря")]
        return "\(d) \(months[max(0, min(11, m - 1))]) \(y)"
    }
}

struct DocEditor: View {
    @State var doc: Doc
    var attach: [Data] = []
    @Environment(Store.self) private var store
    @Environment(Vault.self) private var vault
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @State private var new: [UUID: Data] = [:]
    @State private var scanning = false
    @State private var picking = false
    @State private var importing = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var viewing: DocFile?
    @State private var asking = false
    @State private var problem: String?
    @State private var dating = false
    @State private var copied = 0
    /// Снимок читается, и что-то из него уже подставлено.
    @State private var reading = false
    @State private var filled = false
    private static let utc = TimeZone(secondsFromGMT: 0)!
    /// Несохранённый документ держим только в памяти: на диск без шифра личное не пишем.
    private struct Left { var doc: Doc; var new: [UUID: Data] }
    private static var kept: Left?
    @State private var was: Doc?
    @State private var done = false
    @State private var back = false

    var body: some View {
        let old = vault.docs.contains { $0.id == doc.id }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(old ? doc.kind.title : L("Новый документ")).title(L("Хранится только на этом телефоне"))
                if back { DraftNote { withAnimation(DS.move) { back = false; if let was { doc = was }; new = [:] } } }
                paper
                if dating, let d = doc.date {
                    DatePicker(L("День"), selection: Binding(get: { DayText.date(d, tz: Self.utc) }, set: { doc.date = DayText.text($0, tz: Self.utc) }), displayedComponents: .date)
                        .datePickerStyle(.graphical).labelsHidden().environment(\.timeZone, Self.utc).padding(.horizontal, 8).card(24).transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                }
                HStack(spacing: 8) {
                    if Scanner.available { add(L("Сканер"), "doc.viewfinder") { scanning = true } }
                    add(L("Фото"), "photo.fill") { picking = true }
                    add(L("Файл"), "folder.fill") { importing = true }
                }
                if !doc.files.isEmpty {
                    ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(doc.files) { page($0) } }.padding(.horizontal, 16) }.scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16).transition(.opacity)
                }
                if filled { Label(L("Заполнил со снимка. Проверь номер и дату."), systemImage: "sparkles").font(.footnote.weight(.medium)).foregroundStyle(DS.mut).transition(.opacity) }
                TextField(hint, text: $doc.note, axis: .vertical).lineLimit(1...6).field("note.text", tall: true)
                if let problem { Text(problem).font(.footnote).foregroundStyle(DS.bad) }
                if old {
                    Button { asking = true } label: { Text(L("Удалить документ")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 40) }
                        .confirmationDialog(L("Удалить «\(doc.name)»?"), isPresented: $asking, titleVisibility: .visible) {
                            Button(L("Удалить"), role: .destructive) { if vault.delete(doc) { done = true; dismiss() } else { problem = L("Не удалось удалить. Попробуй ещё раз.") } }
                        } message: { Text(L("Вернуть документ будет нельзя.")) }
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .safeAreaInset(edge: .bottom) { Button(L("Сохранить")) { save() }.buttonStyle(Pill(look: .dark, wide: true)).disabled(blank).dock() }
        .onAppear {
            guard was == nil else { return }
            was = doc
            if attach.isEmpty, let x = Self.kept, x.doc.id == doc.id || !old && !vault.docs.contains { $0.id == x.doc.id } && x.doc.kind == doc.kind { doc = x.doc; new = x.new; back = true }
            Self.kept = nil
        }
        .onDisappear { if !done, let was, doc != was || !new.isEmpty { Self.kept = Left(doc: doc, new: new) } }
        .onAppear { if doc.files.isEmpty, new.isEmpty { for d in attach { add(d, pdf: false) } } }
        .scrollDismissesKeyboard(.interactively)
        .overlay { if phase != .active { Curtain() } }
        .fullScreenCover(isPresented: $scanning) { Scanner { $0.forEach { add($0.jpegData(compressionQuality: 0.85), pdf: false) } }.ignoresSafeArea() }
        .photosPicker(isPresented: $picking, selection: $picked, maxSelectionCount: 10, matching: .images)
        .onChange(of: picked) {
            let items = picked
            guard !items.isEmpty else { return }
            picked = []
            Task { @MainActor in for p in items { add((try? await p.loadTransferable(type: Data.self)).flatMap { Media.shrink($0, to: 2600)?.jpegData(compressionQuality: 0.85) }, pdf: false) } }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { r in
            for u in (try? r.get()) ?? [] {
                let ok = u.startAccessingSecurityScopedResource()
                defer { if ok { u.stopAccessingSecurityScopedResource() } }
                guard let d = try? Data(contentsOf: u) else { add(nil, pdf: false); continue }
                if PDFDocument(data: d) != nil { add(d, pdf: true) } else { add(Media.shrink(d, to: 2600)?.jpegData(compressionQuality: 0.85), pdf: false) }
            }
        }
        .fullScreenCover(item: $viewing) { f in DocViewer(data: new[f.id] ?? vault.data(f), pdf: f.pdf) }
    }

    private var blank: Bool { doc.title.isEmpty && doc.number.isEmpty && doc.date == nil && doc.note.isEmpty && doc.files.isEmpty }
    private var hint: String { switch doc.kind { case .passport, .visa: L("Заметка: где лежит, что взять"); case .insurance: L("Заметка: телефон страховой"); case .stay: L("Заметка: код двери, этаж"); default: L("Заметка: место, выход, вагон") } }
    private var sample: String { switch doc.kind { case .passport: L("Чей паспорт"); case .visa: L("Какая страна"); case .insurance: L("Страховая"); case .flight, .train: L("Откуда и куда"); case .stay: L("Отель или адрес"); case .ticket: L("Куда билет"); case .other: L("Название") } }

    /// Сам документ: пишешь прямо на нём, таким он и ляжет в список.
    private var paper: some View {
        let pale = Color.white.opacity(0.62)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Menu { Picker(L("Вид"), selection: $doc.kind.animation(DS.move)) { ForEach(DocKind.allCases) { Label($0.title, systemImage: $0.icon).tag($0) } } } label: {
                    HStack(spacing: 7) { Image(systemName: doc.kind.icon).contentTransition(.symbolEffect(.replace)); Text(doc.kind.title); Image(systemName: "chevron.down").font(.system(size: 9, weight: .heavy)).opacity(0.7) }
                        .font(.footnote.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 12).frame(height: 34).background(.white.opacity(0.18), in: .capsule).contentShape(.capsule)
                }
                .accessibilityLabel(L("Вид"))
                Spacer()
                if !doc.number.isEmpty { Button { UIPasteboard.general.setItems([[UTType.plainText.identifier: doc.number]], options: [.expirationDate: Date().addingTimeInterval(120), .localOnly: true]); copied += 1 } label: { Image(systemName: "doc.on.doc").font(.footnote.weight(.semibold)).symbolEffect(.bounce, value: copied).frame(width: 34, height: 34).background(.white.opacity(0.18), in: .circle).contentShape(Rectangle().inset(by: -5)) }.buttonStyle(Press()).accessibilityLabel(L("Скопировать номер на 2 минуты")) }
            }
            VStack(alignment: .leading, spacing: 4) {
                TextField("", text: $doc.title, prompt: Text(sample).foregroundStyle(pale)).font(.title3.weight(.semibold)).submitLabel(.done).accessibilityLabel(L("Название"))
                TextField("", text: $doc.number, prompt: Text(doc.kind.numberTitle).foregroundStyle(pale)).font(.body.weight(.medium)).monospacedDigit().tracking(doc.number.isEmpty ? 0 : 1).autocorrectionDisabled().textInputAutocapitalization(.characters).submitLabel(.done).privacySensitive().accessibilityLabel(doc.kind.numberTitle)
            }
            HStack(spacing: 8) {
                Button { withAnimation(DS.move) { if doc.date == nil { doc.date = doc.kind.expires ? DayText.text(store.now, tz: Self.utc) : store.trip.flatMap { $0.undated ? nil : $0.start } ?? DayText.text(store.now, tz: Self.utc); dating = true } else { dating.toggle() } } } label: {
                    tag(doc.date.map { doc.kind.expires ? L("До \(DocDate.text($0))") : DocDate.text($0) } ?? (doc.kind.expires ? L("Срок действия") : L("Дата")), "calendar", on: doc.date != nil)
                }
                .buttonStyle(Press())
                if doc.date != nil { Button { withAnimation(DS.move) { doc.date = nil; dating = false } } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).frame(width: 24, height: 34).contentShape(Rectangle().inset(by: -6)) }.buttonStyle(Press()).accessibilityLabel(L("Убрать дату")) }
                Spacer(minLength: 0)
                if let id = store.trip?.id { Button { withAnimation(DS.quick) { doc.tripID = doc.tripID == nil ? id : nil } } label: { tag(doc.tripID == nil ? L("Все поездки") : L("Эта поездка"), doc.tripID == nil ? "globe" : "suitcase.rolling.fill", on: true) }.buttonStyle(Press()).accessibilityHint(L("Для каких поездок документ")) }
            }
        }
        .foregroundStyle(.white).tint(.white).padding(14).background(doc.kind.colors.last ?? DS.night, in: .rect(cornerRadius: 26, style: .continuous))
        .overlay { if reading { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.7), lineWidth: 2).phaseAnimator([0.2, 1]) { c, p in c.opacity(p) } animation: { _ in .easeInOut(duration: 0.5) } } }
        .sensoryFeedback(.selection, trigger: doc.tripID).sensoryFeedback(.success, trigger: copied).sensoryFeedback(.success, trigger: filled)
    }
    private func tag(_ s: String, _ i: String, on: Bool) -> some View {
        HStack(spacing: 6) { Image(systemName: i).contentTransition(.symbolEffect(.replace)); Text(s).lineLimit(1).minimumScaleFactor(0.8).contentTransition(.numericText()) }.font(.footnote.weight(.semibold)).padding(.horizontal, 12).frame(height: 34).background(.white.opacity(on ? 0.2 : 0), in: .capsule).overlay { Capsule().strokeBorder(.white.opacity(on ? 0 : 0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3])) }.contentShape(.capsule)
    }
    private func add(_ t: String, _ i: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { HStack(spacing: 7) { Image(systemName: i); Text(t).lineLimit(1).minimumScaleFactor(0.8) }.font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).frame(maxWidth: .infinity, minHeight: 44).background(DS.card, in: .capsule).contentShape(.capsule) }.buttonStyle(Press())
    }
    private func page(_ f: DocFile) -> some View {
        Button { viewing = f } label: {
            ZStack {
                DS.card
                if f.pdf { VStack(spacing: 4) { Image(systemName: "doc.richtext.fill").font(.title3); Text("PDF").font(.caption2.weight(.semibold)) }.foregroundStyle(DS.ink) } else if let i = (new[f.id] ?? vault.data(f)).flatMap({ Media.shrink($0, to: 300) }) { Image(uiImage: i).resizable().scaledToFill().allowsHitTesting(false) } else { Image(systemName: "photo.fill").foregroundStyle(DS.mut) }
            }
            .frame(width: 74, height: 96).clipShape(.rect(cornerRadius: 14, style: .continuous)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityLabel(f.pdf ? "PDF" : L("Снимок"))
        .overlay(alignment: .topTrailing) { Button { withAnimation(DS.quick) { doc.files.removeAll { $0 == f }; new[f.id] = nil } } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white).frame(width: 22, height: 22).background(.black.opacity(0.55), in: .circle).contentShape(Rectangle().inset(by: -6)) }.buttonStyle(Press()).padding(4).accessibilityLabel(L("Убрать файл")) }
    }

    /// Читает снимок на телефоне и заполняет только пустое: написанное руками не трогает.
    private func look(_ d: Data) {
        guard doc.number.isEmpty || doc.date == nil || doc.title.isEmpty, let i = Media.shrink(d, to: 1800) else { return }
        reading = true
        Task { @MainActor in
            defer { withAnimation(DS.quick) { reading = false } }
            let rows = await TextReader.rows(i), was = doc
            withAnimation(DS.move) {
                if let m = MRZ.parse(rows) {
                    if doc.kind == .other { doc.kind = .passport }
                    if doc.number.isEmpty { doc.number = m.number.replacingOccurrences(of: "<", with: "") }
                    if doc.date == nil, doc.kind.expires { doc.date = m.expiresText }
                    if doc.title.isEmpty { doc.title = m.name.capitalized }
                } else if !doc.kind.personal, let t = TicketText.read(rows, airports: Set(Heritage.all(.air).compactMap(\.w)), today: store.today) {
                    if doc.number.isEmpty { doc.number = t.number }
                    if doc.date == nil { doc.date = t.date }
                    if doc.title.isEmpty { doc.title = t.title }
                    if doc.kind == .other { doc.kind = t.kind }
                }
                if doc != was { filled = true }
            }
        }
    }

    private func add(_ d: Data?, pdf: Bool) {
        guard let d else { problem = L("Файл не открылся. Попробуй другой."); return }
        let f = DocFile(pdf: pdf)
        problem = nil
        new[f.id] = d
        withAnimation(DS.quick) { doc.files.append(f) }
        if !pdf { look(d) }
    }
    private func save() {
        if vault.save(doc, adding: new) { done = true; dismiss() } else { problem = L("Не удалось сохранить. Проверь свободное место на телефоне.") }
    }
}

private struct DocViewer: View {
    var data: Data?
    var pdf: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    var body: some View {
        ZStack {
            Color.black
            if let data, pdf { PDFPages(data: data) } else if let i = data.flatMap(UIImage.init(data:)) { ZoomImage(image: i) } else { Text(L("Файл не открывается")).foregroundStyle(.white) }
        }
        .ignoresSafeArea()
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: { Image(systemName: "xmark").font(.subheadline.bold()).foregroundStyle(.white).frame(width: 40, height: 40).background(.black.opacity(0.6), in: .circle) }.padding(13).accessibilityLabel(L("Закрыть"))
        }
        .overlay { if phase != .active { Curtain() } }
    }
}
