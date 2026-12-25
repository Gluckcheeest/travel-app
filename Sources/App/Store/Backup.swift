import CommonCrypto
import CryptoKit
import Foundation

/// Резервная копия одним файлом: поездки, коллекция, мир, лента, фото и по желанию документы.
/// Файл: метка, заголовок JSON, затем записи (имя, куски до 4 МБ). С паролем каждый кусок зашифрован AES-GCM.
enum Backup {
    struct Head: Codable, Equatable {
        var version = 1
        var date: Date
        var trips: Int
        var places: Int
        var files: Int
        var docs: Int
        var salt: Data?
        var rounds: Int?
        var locked: Bool { salt != nil }
    }
    enum Failure: Error { case notBackup, password, broken, newer }
    static let ext = "poezdkibackup"
    private static let magic = Data("POEZDKI1".utf8)
    private static let chunk = 4 << 20
    private static let endName = "end"

    // MARK: запись

    /// main: данные приложения. files: имя записи и адрес файла. docs: уже расшифрованные документы, только вместе с паролем.
    static func write(to url: URL, head h: Head, main: Data, files: [(String, URL)], docs: [(String, Data)], password: String?) throws {
        var head = h, key: SymmetricKey?
        if let password, !password.isEmpty {
            let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
            head.salt = salt; head.rounds = 310_000
            key = try derive(password, salt, 310_000)
        }
        let work = url.appendingPathExtension("part")
        FileManager.default.createFile(atPath: work.path, contents: nil, attributes: [.protectionKey: FileProtectionType.complete])
        do {
            let o = try FileHandle(forWritingTo: work)
            defer { try? o.close() }
            let hd = try JSONEncoder().encode(head)
            try o.write(contentsOf: magic + number(hd.count) + hd)
            var n = 0
            func record(_ name: String, _ next: () throws -> Data?) throws {
                let nm = Data(name.utf8)
                try o.write(contentsOf: number(nm.count) + nm)
                var i = 0
                while let d = try next(), !d.isEmpty {
                    let x = try key.map { try AES.GCM.seal(d, using: $0, authenticating: tag(name, i)).combined! } ?? d
                    try o.write(contentsOf: number(x.count) + x)
                    i += 1
                }
                try o.write(contentsOf: number(0)); n += 1
            }
            func whole(_ name: String, _ d: Data) throws {
                var at = 0
                try record(name) { guard at < d.count else { return nil }; let e = min(d.count, at + chunk); defer { at = e }; return d.subdata(in: d.startIndex + at..<d.startIndex + e) }
            }
            try whole("main", main)
            for (name, u) in files {
                guard let f = try? FileHandle(forReadingFrom: u) else { continue }
                defer { try? f.close() }
                try record(name) { try autoreleasepool { try f.read(upToCount: chunk) } }
            }
            if key != nil { for (name, d) in docs { try whole(name, d) } }
            try whole(endName, Data("\(n)".utf8))
        } catch { try? FileManager.default.removeItem(at: work); throw error }
        try? FileManager.default.removeItem(at: url)
        try FileManager.default.moveItem(at: work, to: url)
    }

    // MARK: чтение

    static func head(_ url: URL) throws -> Head {
        let f = try FileHandle(forReadingFrom: url)
        defer { try? f.close() }
        return try head(f)
    }
    private static func head(_ f: FileHandle) throws -> Head {
        guard try f.read(upToCount: magic.count) == magic else { throw Failure.notBackup }
        let n = try count(f)
        guard n > 0, n < 1 << 20, let d = try f.read(upToCount: n), d.count == n, let h = try? JSONDecoder().decode(Head.self, from: d) else { throw Failure.broken }
        guard h.version == 1 else { throw Failure.newer }
        return h
    }

    /// Раскладывает копию во временную папку: main, media/…, doc/…. Проверяет целостность до конца, раньше ничего не меняем.
    static func unpack(_ url: URL, password: String?, to dir: URL) throws {
        let f = try FileHandle(forReadingFrom: url)
        defer { try? f.close() }
        let h = try head(f)
        var key: SymmetricKey?
        if let s = h.salt { key = try derive(password ?? "", s, min(2_000_000, max(1, h.rounds ?? 310_000))) }
        try? FileManager.default.removeItem(at: dir)
        for d in ["media", "doc"] { try FileManager.default.createDirectory(at: dir.appending(path: d), withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete]) }
        var n = 0
        while true {
            let l = try count(f)
            guard l > 0, l < 512, let nd = try f.read(upToCount: l), nd.count == l, let name = String(data: nd, encoding: .utf8) else { throw Failure.broken }
            let last = name == endName
            var tail = Data(), out: FileHandle?
            if !last {
                let u = try place(name, dir)
                FileManager.default.createFile(atPath: u.path, contents: nil, attributes: [.protectionKey: FileProtectionType.complete])
                out = try FileHandle(forWritingTo: u)
            }
            defer { try? out?.close() }
            var i = 0
            while true {
                let more: Bool = try autoreleasepool {
                    let c = try count(f)
                    if c == 0 { return false }
                    guard c <= chunk + 64, let raw = try f.read(upToCount: c), raw.count == c else { throw Failure.broken }
                    let d: Data
                    if let key {
                        do { d = try AES.GCM.open(AES.GCM.SealedBox(combined: raw), using: key, authenticating: tag(name, i)) } catch { throw n == 0 && i == 0 ? Failure.password : Failure.broken }
                    } else { d = raw }
                    if last { tail += d } else { try out?.write(contentsOf: d) }
                    return true
                }
                if !more { break }
                i += 1
            }
            if last { guard String(data: tail, encoding: .utf8) == "\(n)" else { throw Failure.broken }; return }
            n += 1
        }
    }

    /// Только известные папки и простые имена: чужой файл не должен писать куда попало.
    private static func place(_ name: String, _ dir: URL) throws -> URL {
        if name == "main" { return dir.appending(path: "main") }
        let p = name.split(separator: "/", omittingEmptySubsequences: false)
        guard p.count == 2, p[0] == "media" || p[0] == "doc", !p[1].isEmpty, !p[1].hasPrefix("."), p[1].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-_.".contains($0)) }) else { throw Failure.broken }
        return dir.appending(path: String(p[0])).appending(path: String(p[1]))
    }
    private static func tag(_ name: String, _ i: Int) -> Data { Data("\(name)#\(i)".utf8) }
    private static func number(_ n: Int) -> Data { withUnsafeBytes(of: UInt32(n).bigEndian) { Data($0) } }
    private static func count(_ f: FileHandle) throws -> Int {
        guard let d = try f.read(upToCount: 4), d.count == 4 else { throw Failure.broken }
        return d.reduce(0) { $0 << 8 | Int($1) }
    }
    static func derive(_ password: String, _ salt: Data, _ rounds: Int) throws -> SymmetricKey {
        var out = [UInt8](repeating: 0, count: 32)
        let p = Array(password.precomposedStringWithCanonicalMapping.utf8).map { CChar(bitPattern: $0) }, s = [UInt8](salt)
        guard CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), p, p.count, s, s.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(rounds), &out, out.count) == kCCSuccess else { throw Failure.broken }
        return SymmetricKey(data: out)
    }
}

/// Раз в неделю сама кладёт свежую копию в выбранную папку, например в iCloud Drive. Без документов: они только под паролем.
enum AutoCopy {
    private static let d = UserDefaults.standard
    static var on: Bool { d.data(forKey: "copyFolder") != nil }
    static var last: Date? { d.object(forKey: "copyDate") as? Date }
    static var failed: Bool { d.bool(forKey: "copyFailed") }
    static let name = "Поездки." + Backup.ext

    static func choose(_ u: URL) -> Bool {
        let ok = u.startAccessingSecurityScopedResource()
        defer { if ok { u.stopAccessingSecurityScopedResource() } }
        guard let b = try? u.bookmarkData() else { return false }
        d.set(b, forKey: "copyFolder"); d.removeObject(forKey: "copyDate"); d.set(false, forKey: "copyFailed")
        return true
    }
    static func off() { for k in ["copyFolder", "copyDate", "copyFailed"] { d.removeObject(forKey: k) } }

    @MainActor
    static func run(_ store: Store, force: Bool = false) async {
        guard on, !store.trips.isEmpty || !store.world.shelf.spots.isEmpty, force || (last.map { Date().timeIntervalSince($0) > 7 * 86400 } ?? true), let b = d.data(forKey: "copyFolder"), let p = try? store.pack() else { return }
        let ok = await Task.detached(priority: .utility) { () -> Bool in
            var old = false
            guard let dir = try? URL(resolvingBookmarkData: b, bookmarkDataIsStale: &old) else { return false }
            let open = dir.startAccessingSecurityScopedResource()
            defer { if open { dir.stopAccessingSecurityScopedResource() } }
            let tmp = URL.temporaryDirectory.appending(path: "auto." + Backup.ext)
            defer { try? FileManager.default.removeItem(at: tmp) }
            guard (try? Backup.write(to: tmp, head: p.head, main: p.main, files: p.files, docs: [], password: nil)) != nil else { return false }
            var e: NSError?, done = false
            NSFileCoordinator().coordinate(writingItemAt: dir.appending(path: name), options: .forReplacing, error: &e) { u in
                do {
                    if FileManager.default.fileExists(atPath: u.path) { _ = try FileManager.default.replaceItemAt(u, withItemAt: tmp) } else { try FileManager.default.copyItem(at: tmp, to: u) }
                    done = true
                } catch {}
            }
            return done && e == nil
        }.value
        d.set(!ok, forKey: "copyFailed")
        if ok { d.set(Date(), forKey: "copyDate") }
    }
}
