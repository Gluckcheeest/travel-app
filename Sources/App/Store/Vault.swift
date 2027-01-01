import CryptoKit
import Foundation
import LocalAuthentication
import Observation
import Security

/// Файлы, зашифрованные AES-GCM.
struct VaultFiles {
    var dir: URL
    var key: SymmetricKey

    func write(_ data: Data, _ name: String) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // Ключ живёт только на этом телефоне, поэтому копия в iCloud была бы бесполезной.
        var d = dir, v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? d.setResourceValues(v)
        guard let box = try AES.GCM.seal(data, using: key).combined else { throw CocoaError(.fileWriteUnknown) }
        try box.write(to: dir.appending(path: name + ".bin"), options: [.atomic, .completeFileProtection])
    }
    func read(_ name: String) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: Data(contentsOf: dir.appending(path: name + ".bin"))), using: key)
    }
    func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: dir.appending(path: name + ".bin").path) }
    func delete(_ name: String) { try? FileManager.default.removeItem(at: dir.appending(path: name + ".bin")) }
}

enum VaultKey {
    struct Failure: Error { var code: OSStatus }
    private static let base: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "com.stanislav.travelapp.vault", kSecAttrAccount: "key"]

    /// Берёт ключ из связки ключей или создаёт новый. Новый создаётся, только если его точно нет.
    static func load() throws -> SymmetricKey {
        var out: CFTypeRef?
        let s = SecItemCopyMatching(base.merging([kSecReturnData: true]) { $1 } as CFDictionary, &out)
        if s == errSecSuccess, let d = out as? Data { return SymmetricKey(data: d) }
        guard s == errSecItemNotFound else { throw Failure(code: s) }
        let key = SymmetricKey(size: .bits256)
        let data = key.withUnsafeBytes { Data($0) }
        let a = SecItemAdd(base.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { $1 } as CFDictionary, nil)
        guard a == errSecSuccess else { throw Failure(code: a) }
        return key
    }
}

@Observable
final class Vault {
    enum State: Equatable { case locked, open, unreadable }
    private(set) var state: State = .locked
    private(set) var docs: [Doc] = [] { didSet { if state == .open || !docs.isEmpty { count = docs.count; if !demo { UserDefaults.standard.set(docs.count, forKey: "vaultcount") } } } }
    /// Сколько документов было в прошлый раз. Только число: по нему экран рисует места под карточки до Face ID.
    private(set) var count = UserDefaults.standard.integer(forKey: "vaultcount")
    private(set) var checking = false
    var message: String?
    @ObservationIgnored private var files: VaultFiles?
    @ObservationIgnored private var leftAt: Date?
    @ObservationIgnored private var demo = false

    private static var dir: URL { URL.applicationSupportDirectory.appending(path: "Vault") }

    private enum Opened { case files(VaultFiles, [Doc]), noKey, broken }

    @MainActor
    func unlock() async {
        guard !checking, state == .locked else { return }
        checking = true; message = nil
        defer { checking = false }
        let c = LAContext()
        c.localizedCancelTitle = L("Отмена")
        // Проверка, ключ и расшифровка идут не на главном потоке: экран не замирает.
        guard await Task.detached(priority: .userInitiated, operation: { c.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }).value else {
            message = L("Сначала включи код-пароль в Настройках iPhone. Без него документы не защитить.")
            return
        }
        guard (try? await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: L("Открыть документы"))) == true else { return }
        let r = await Task.detached(priority: .userInitiated) { () -> Opened in
            do {
                let f = VaultFiles(dir: Self.dir, key: try VaultKey.load())
                guard f.exists("index") else { return .files(f, []) }
                return .files(f, try JSONDecoder().decode([Doc].self, from: f.read("index")))
            } catch is VaultKey.Failure { return .noKey } catch { return .broken }
        }.value
        switch r {
        case .files(let f, let d): files = f; state = .open; docs = d
        case .noKey: message = L("Телефон не отдал ключ к документам. Попробуй ещё раз.")
        case .broken: state = .unreadable
        }
    }

    func lock() {
        guard !demo else { return }
        files = nil; state = .locked; docs = []; message = nil
    }

    /// Старые документы не открываются (другой телефон): убираем их и начинаем заново.
    func reset() {
        try? FileManager.default.removeItem(at: Self.dir)
        state = .open; docs = []
    }

    func wentAway() { leftAt = Date() }
    func cameBack() {
        if let l = leftAt, Date().timeIntervalSince(l) > 60 { lock() }
        leftAt = nil
    }

    /// Сохраняет документ вместе с новыми файлами. false: записать не удалось, прежнее на месте.
    func save(_ doc: Doc, adding new: [UUID: Data]) -> Bool {
        guard let files else { return demo }
        var list = docs
        let old = list.first { $0.id == doc.id }
        if let i = list.firstIndex(where: { $0.id == doc.id }) { list[i] = doc } else { list.append(doc) }
        do {
            for f in doc.files { if let d = new[f.id] { try files.write(d, f.id.uuidString) } }
            try files.write(JSONEncoder().encode(list), "index")
        } catch { return false }
        docs = list
        for f in old?.files ?? [] where !doc.files.contains(f) { files.delete(f.id.uuidString) }
        return true
    }

    func delete(_ doc: Doc) -> Bool {
        guard let files else { return demo }
        let list = docs.filter { $0.id != doc.id }
        do { try files.write(JSONEncoder().encode(list), "index") } catch { return false }
        docs = list
        for f in doc.files { files.delete(f.id.uuidString) }
        return true
    }

    /// Расшифрованные документы для копии под паролем. nil: какой-то файл не прочитался.
    func pack() -> ([(String, Data)], Int)? {
        guard let files, state == .open, let list = try? JSONEncoder().encode(docs) else { return nil }
        var r = [("doc/index", list)]
        for f in docs.flatMap(\.files) { guard let d = try? files.read(f.id.uuidString) else { return nil }; r.append(("doc/" + f.id.uuidString, d)) }
        return (r, docs.count)
    }
    /// Добавляет документы из распакованной копии. Уже имеющиеся не трогает.
    func unpack(_ dir: URL) -> Bool {
        guard files != nil, state == .open, let d = try? Data(contentsOf: dir.appending(path: "index")), let list = try? JSONDecoder().decode([Doc].self, from: d) else { return false }
        for x in list where !docs.contains(where: { $0.id == x.id }) {
            var new: [UUID: Data] = [:]
            for f in x.files { guard let b = try? Data(contentsOf: dir.appending(path: f.id.uuidString)) else { return false }; new[f.id] = b }
            guard save(x, adding: new) else { return false }
        }
        return true
    }

    func data(_ f: DocFile) -> Data? { try? files?.read(f.id.uuidString) }

    #if DEBUG
    func shut() { demo = false; lock(); checking = true }
    func openDemo(_ t: Trip) {
        demo = true
        docs = [Doc(kind: .passport, title: L("Паспорт"), number: L("ПРИМЕР 0000"), date: "2027-03-30"),
                Doc(kind: .insurance, number: L("ПРИМЕР-01"), date: "2027-01-18", tripID: t.id),
                Doc(kind: .flight, title: L("Барселона — Бухарест"), number: "XX 0000", date: "2027-01-18", note: L("Место 14A"), tripID: t.id),
                Doc(kind: .stay, title: L("Отель"), number: L("ПРИМЕР-02"), date: "2027-01-14", tripID: t.id)]
        state = .open
    }
    #endif
}
