import SwiftUI
import UniformTypeIdentifiers

extension UTType { static let backup = UTType(exportedAs: "com.stanislav.travelapp.backup") }

struct BackupPage: View {
    @Environment(Store.self) private var store
    @Environment(Vault.self) private var vault
    @Environment(UIState.self) private var ui
    @State private var withDocs = false
    @State private var locked = false
    @State private var password = ""
    @State private var again = ""
    @State private var file: URL?
    @State private var moving = false
    @State private var picking = false
    @State private var foldering = false
    @State private var busy: String?
    @State private var problem: String?
    @State private var done: String?
    @State private var size: Int64 = 0
    @State private var auto = AutoCopy.on
    @State private var stamp = 0
    // Восстановление
    @State private var source: URL?
    @State private var head: Backup.Head?
    @State private var key = ""
    @State private var replacing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                Text(L("Резервная копия")).title()
                if let busy { HStack(spacing: 12) { ProgressView(); Text(busy) }.frame(maxWidth: .infinity, minHeight: 60).background(DS.card, in: .rect(cornerRadius: 16, style: .continuous)) }
                if let problem { Note(text: problem, icon: "exclamationmark.triangle.fill", bad: true) }
                if let done { Note(text: done, icon: "checkmark.circle.fill") }
                if let head, let source { restore(head, source) } else { make }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page().disabled(busy != nil)
        }
        .scrollDismissesKeyboard(.interactively)
        .interactiveDismissDisabled(busy != nil)
        .onAppear { size = store.backupSize; if let u = store.incomingBackup { store.incomingBackup = nil; open(u) } }
        .onDisappear { if let file { try? FileManager.default.removeItem(at: file) } }
        .fileMover(isPresented: $moving, file: file) { r in if case .success = r { file = nil; done = L("Копия сохранена.") } }
        .background { Color.clear.fileImporter(isPresented: $picking, allowedContentTypes: [.backup, .data]) { if case .success(let u) = $0 { take(u) } } }
        .background { Color.clear.fileImporter(isPresented: $foldering, allowedContentTypes: [.folder]) { r in
            guard case .success(let u) = r else { return }
            guard AutoCopy.choose(u) else { problem = L("К этой папке нет доступа. Выбери другую."); return }
            auto = true
            work(L("Делаю первую копию")) { await AutoCopy.run(store, force: true); stamp += 1; if AutoCopy.failed { problem = L("Копия в папку не записалась. Выбери другую.") } }
        } }
    }

    // MARK: создание

    @ViewBuilder private var make: some View {
        VStack(alignment: .leading, spacing: 12) {
            Row(icon: file == nil ? "iphone" : "checkmark", title: file == nil ? L("Всё, что в приложении") : L("Копия готова"), sub: L("Поездки, дневник, траты, фото. Около \(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))"))
            if let file {
                HStack(spacing: 8) {
                    Button { moving = true } label: { Label(L("В Файлы"), systemImage: "folder.fill") }.buttonStyle(Pill(look: .dark, wide: true))
                    ShareLink(item: file) { Label(L("Отправить"), systemImage: "square.and.arrow.up") }.buttonStyle(Pill(wide: true))
                }
            } else {
                Button { create() } label: { Label(L("Создать копию"), systemImage: "externaldrive.fill.badge.plus") }.buttonStyle(Pill(look: .dark, wide: true)).disabled(!ready)
            }
        }
        .padding(13).card(26)
        if file == nil {
            VStack(spacing: 0) {
                Toggle(isOn: $withDocs.animation(DS.move)) { Row(icon: "lock.doc.fill", title: L("Добавить документы"), sub: L("Только с паролем")) }.padding(.vertical, 2)
                Divider().padding(.leading, 45)
                Toggle(isOn: Binding(get: { locked || withDocs }, set: { on in withAnimation(DS.move) { locked = on; if !on { withDocs = false; password = ""; again = "" } } })) { Row(icon: "key.fill", title: L("Пароль"), sub: locked || withDocs ? L("Забытый пароль не восстановить") : L("Без него файл откроет любой")) }.padding(.vertical, 2)
                if locked || withDocs {
                    VStack(spacing: 0) {
                        SecureField(withDocs ? L("Не короче 8 знаков") : L("Придумай пароль"), text: $password).textContentType(.newPassword).frame(minHeight: 44)
                        if !password.isEmpty { Divider(); SecureField(L("Пароль ещё раз"), text: $again).textContentType(.newPassword).frame(minHeight: 44) }
                    }
                    .padding(.leading, 45).transition(.opacity)
                }
            }
            .padding(.horizontal, 13).padding(.vertical, 3).card(24)
        }
        VStack(spacing: 0) {
            Toggle(isOn: Binding(get: { auto }, set: { on in if on { foldering = true } else { AutoCopy.off(); withAnimation(DS.move) { auto = false } } })) {
                Row(icon: "arrow.triangle.2.circlepath.icloud.fill", title: L("Сама раз в неделю"), sub: auto ? AutoCopy.last.map { L("Последняя: \(DocDate.text(DayText.text($0, tz: .current)))") } ?? L("Копии пока не было") : L("Выбери папку в iCloud Drive")).id(stamp)
            }
            .padding(.vertical, 2)
            if auto {
                if AutoCopy.failed { Text(L("В прошлый раз папка не ответила. Попробую снова при следующем запуске.")).font(.caption).foregroundStyle(DS.bad).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 45).padding(.bottom, 8) }
                Divider().padding(.leading, 45)
                Button { work(L("Делаю копию")) { await AutoCopy.run(store, force: true); stamp += 1; if AutoCopy.failed { problem = L("Копия в папку не записалась. Выбери другую.") } else { done = L("Копия сохранена.") } } } label: { Row(icon: "bolt.fill", title: L("Обновить сейчас"), sub: L("Без пароля и документов")) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) } }.buttonStyle(Press()).padding(.vertical, 2)
            }
            Divider().padding(.leading, 45)
            Button { picking = true } label: { Row(icon: "arrow.counterclockwise", title: L("Вернуть из копии"), sub: L("Выбрать файл копии")) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) } }.buttonStyle(Press()).padding(.vertical, 2)
        }
        .padding(.horizontal, 13).padding(.vertical, 3).card(24)
    }

    private var ready: Bool { password == again && (withDocs ? password.count >= 8 : !locked || !password.isEmpty) }

    private func create() {
        problem = nil; done = nil
        work(L("Собираю копию")) {
            var docs: [(String, Data)] = [], count = 0
            if withDocs {
                if vault.state != .open { await vault.unlock() }
                guard vault.state == .open else { problem = vault.message ?? L("Документы не открылись, копию не сделал."); return }
                guard let x = vault.pack() else { problem = L("Не все документы прочитались, копию не сделал."); return }
                docs = x.0; count = x.1
                vault.lock()
            }
            guard var p = try? store.pack() else { problem = L("Копия не получилась. Попробуй ещё раз."); return }
            p.head.docs = count
            let u = URL.temporaryDirectory.appending(path: "Daleko \(store.today)." + Backup.ext), pw = password
            let ok = await Task.detached(priority: .userInitiated) { (try? Backup.write(to: u, head: p.head, main: p.main, files: p.files, docs: docs, password: pw)) != nil }.value
            if ok { withAnimation(DS.move) { file = u } } else { problem = L("Копия не получилась. Проверь свободное место на телефоне.") }
        }
    }

    // MARK: восстановление

    @ViewBuilder private func restore(_ h: Backup.Head, _ u: URL) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(DocDate.text(DayText.text(h.date, tz: .current))).font(.title3.bold())
            Text([Fmt.plural(h.trips, L("поездка"), L("поездки"), L("поездок")), Fmt.plural(h.places, L("место"), L("места"), L("мест")), L("фото и видео: \(h.files)"), h.docs > 0 ? L("документы: \(h.docs)") : nil].compactMap { $0 }.joined(separator: ", ")).foregroundStyle(DS.mut)
        }
        .padding(13).frame(maxWidth: .infinity, alignment: .leading).card()
        if h.locked { SecureField(L("Пароль от копии"), text: $key).field() }
        Button(L("Добавить недостающее")) { bring(u, replace: false) }.buttonStyle(Pill(look: .dark, wide: true)).disabled(h.locked && key.isEmpty)
        Text(L("Всё, что есть на телефоне, останется. Из копии добавится то, чего нет.")).font(.caption).foregroundStyle(DS.mut)
        Button(L("Заменить всё")) { replacing = true }.buttonStyle(Pill(wide: true)).disabled(h.locked && key.isEmpty)
            .confirmationDialog(L("Заменить всё на телефоне данными из копии?"), isPresented: $replacing, titleVisibility: .visible) { Button(L("Заменить всё"), role: .destructive) { bring(u, replace: true) } } message: { Text(L("Поездки, дневник, траты и коллекция на телефоне исчезнут. Документы останутся.")) }
        Button(L("Отмена")) { source = nil; head = nil; key = ""; problem = nil }.buttonStyle(Pill(wide: true))
    }

    /// Файл из «Файлов» доступен недолго, поэтому сразу копируем к себе.
    private func take(_ u: URL) {
        let ok = u.startAccessingSecurityScopedResource()
        defer { if ok { u.stopAccessingSecurityScopedResource() } }
        guard let c = BackupPage.local(u) else { problem = L("Файл не открылся."); return }
        open(c)
    }
    static func local(_ u: URL) -> URL? {
        let c = URL.temporaryDirectory.appending(path: "restore." + Backup.ext)
        try? FileManager.default.removeItem(at: c)
        var e: NSError?, ok = false
        NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: &e) { ok = (try? FileManager.default.copyItem(at: $0, to: c)) != nil }
        return ok ? c : nil
    }
    private func open(_ u: URL) {
        problem = nil; done = nil
        do { head = try Backup.head(u); source = u } catch Backup.Failure.newer { problem = L("Копия сделана в более новой версии. Обнови приложение.") } catch { problem = L("Это не копия Daleko.") }
    }

    private func bring(_ u: URL, replace: Bool) {
        problem = nil
        let pw = key
        work(L("Возвращаю данные")) {
            let dir = URL.temporaryDirectory.appending(path: "restore")
            defer { try? FileManager.default.removeItem(at: dir) }
            let e: Backup.Failure? = await Task.detached(priority: .userInitiated) {
                do { try Backup.unpack(u, password: pw, to: dir); return nil } catch let e as Backup.Failure { return e } catch { return .broken }
            }.value
            if let e { problem = e == .password ? L("Пароль не подошёл.") : L("Файл повреждён или на телефоне мало места. Ничего не изменено."); return }
            guard store.restore(from: dir, replace: replace) else { problem = L("Файл повреждён или на телефоне мало места. Ничего не изменено."); return }
            var text = L("Готово, данные вернулись.")
            if let h = head, h.docs > 0 {
                if vault.state != .open { await vault.unlock() }
                if vault.state == .unreadable { vault.reset() }
                text += " " + (vault.state == .open && vault.unpack(dir.appending(path: "doc")) ? L("Документы тоже.") : L("Документы не вернулись: открой копию ещё раз и подтверди Face ID."))
                vault.lock()
            }
            try? FileManager.default.removeItem(at: u)
            source = nil; head = nil; key = ""; done = text; size = store.backupSize
        }
    }

    private func work(_ t: String, _ f: @escaping @MainActor () async -> Void) { busy = t; Task { @MainActor in await f(); busy = nil } }
}
