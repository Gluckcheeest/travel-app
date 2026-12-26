import CommonCrypto
import CoreNFC
import Foundation

/// Чтение чипа паспорта по стандарту ICAO 9303: ключ получается из строки внизу страницы с фото. Всё происходит на телефоне.
enum ChipKey {
    static func sha1(_ d: Data) -> Data { var h = Data(count: 20); h.withUnsafeMutableBytes { o in d.withUnsafeBytes { _ = CC_SHA1($0.baseAddress, CC_LONG(d.count), o.bindMemory(to: UInt8.self).baseAddress) } }; return h }
    /// Ключ 3DES из затравки. 1: шифрование, 2: подпись.
    static func derive(_ seed: Data, _ c: UInt8) -> Data {
        let h = sha1(seed + Data([0, 0, 0, c]))
        return Data(h.prefix(16).map { b in let x = b & 0xFE; return x.nonzeroBitCount % 2 == 0 ? x | 1 : x })
    }
    static func des(_ key: Data, _ d: Data, encrypt: Bool, triple: Bool = true) -> Data {
        let k = triple ? key.prefix(16) + key.prefix(8) : key.prefix(8)
        var out = Data(count: d.count + 8), n = 0
        let size = out.count
        let r = out.withUnsafeMutableBytes { o in d.withUnsafeBytes { i in Data(k).withUnsafeBytes { kb in
            CCCrypt(CCOperation(encrypt ? kCCEncrypt : kCCDecrypt), CCAlgorithm(triple ? kCCAlgorithm3DES : kCCAlgorithmDES), 0, kb.baseAddress, triple ? 24 : 8, nil, i.baseAddress, d.count, o.baseAddress, size, &n)
        } } }
        return r == CCCryptorStatus(kCCSuccess) ? out.prefix(n) : Data()
    }
    static func pad(_ d: Data) -> Data { var x = d + Data([0x80]); while x.count % 8 != 0 { x.append(0) }; return x }
    static func unpad(_ d: Data) -> Data { var x = Data(d); while x.last == 0 { x.removeLast() }; if x.last == 0x80 { x.removeLast() }; return x }
    /// Подпись ISO 9797-1, алгоритм 3, дополнение способом 2.
    static func mac(_ key: Data, _ d: Data) -> Data {
        let a = Data(key.prefix(8)), b = Data(key.dropFirst(8).prefix(8)), p = pad(d)
        let last = Data(des(a, p, encrypt: true, triple: false).suffix(8))
        return des(a, des(b, last, encrypt: false, triple: false), encrypt: true, triple: false)
    }
    static func xor(_ a: Data, _ b: Data) -> Data { Data(zip(a, b).map { $0 ^ $1 }) }
}

/// Защищённый канал после входа.
struct ChipChannel {
    var enc: Data
    var sign: Data
    var count: Data

    private mutating func step() { var c = [UInt8](count); for i in c.indices.reversed() { c[i] &+= 1; if c[i] != 0 { break } }; count = Data(c) }

    mutating func wrap(ins: UInt8, p1: UInt8, p2: UInt8, data: Data? = nil, le: UInt8? = nil) -> Data {
        step()
        let head = Data([0x0C, ins, p1, p2])
        var body = Data()
        if let data { let e = ChipKey.des(enc, ChipKey.pad(data), encrypt: true); body += Data([0x87, UInt8(e.count + 1), 0x01]) + e }
        if let le { body += Data([0x97, 0x01, le]) }
        let cc = ChipKey.mac(sign, count + ChipKey.pad(head) + body)
        body += Data([0x8E, 0x08]) + cc
        return head + Data([UInt8(body.count)]) + body + Data([0])
    }
    /// nil, если подпись ответа не сошлась.
    mutating func open(_ d: Data) -> Data? {
        step()
        let b = [UInt8](d)
        var i = 0, signed = Data(), secret = Data(), cc = Data()
        while i + 1 < b.count {
            let tag = b[i], at = i
            var n = Int(b[i + 1]); i += 2
            if n == 0x81, i < b.count { n = Int(b[i]); i += 1 } else if n == 0x82, i + 1 < b.count { n = Int(b[i]) << 8 | Int(b[i + 1]); i += 2 }
            guard i + n <= b.count else { return nil }
            if tag == 0x8E { cc = Data(b[i..<i + n]) } else { signed += Data(b[at..<i + n]); if tag == 0x87, n > 1 { secret = Data(b[i + 1..<i + n]) } }
            i += n
        }
        guard ChipKey.mac(sign, count + signed) == cc else { return nil }
        return secret.isEmpty ? Data() : ChipKey.unpad(ChipKey.des(enc, secret, encrypt: false))
    }
}

struct ChipCard { var mrz: MRZ; var photo: Data? }

@MainActor
@Observable
final class ChipReader: NSObject {
    enum Trouble: LocalizedError {
        case key, lost, other
        var errorDescription: String? { switch self { case .key: L("Чип не открылся: проверь номер, дату рождения и срок."); case .lost: L("Связь прервалась. Держи телефон на паспорте неподвижно."); case .other: L("Чип ответил не так, как ожидалось. Возможно, этому паспорту нужен другой способ входа.") } }
    }
    static var available: Bool { NFCTagReaderSession.readingAvailable }
    private(set) var card: ChipCard?
    private(set) var message: String?
    @ObservationIgnored private var session: NFCTagReaderSession?
    @ObservationIgnored private var key = ""

    func read(key: String) {
        self.key = key; card = nil; message = nil
        session = NFCTagReaderSession(pollingOption: [.iso14443], delegate: self, queue: .main)
        session?.alertMessage = L("Приложи верх телефона к закрытой обложке паспорта и не двигай")
        session?.begin()
    }
    #if DEBUG
    func openDemo() { card = ChipCard(mrz: MRZ(number: "000000000", birth: "900101", expires: "310518", nation: "ROU", name: "Stanislav D", issuer: "ROU"), photo: nil) }
    #endif

    private func send(_ t: NFCISO7816Tag, _ d: Data) async throws -> Data {
        guard let a = NFCISO7816APDU(data: d) else { throw Trouble.other }
        do {
            let r = try await t.sendCommand(apdu: a)
            guard r.1 == 0x90 else { throw r.1 == 0x63 || r.1 == 0x69 ? Trouble.key : Trouble.other }
            return r.0
        } catch let e as Trouble { throw e } catch { throw Trouble.lost }
    }
    private func work(_ t: NFCISO7816Tag) async throws -> ChipCard {
        let aid = Data([0xA0, 0, 0, 2, 0x47, 0x10, 0x01])
        _ = try await send(t, Data([0, 0xA4, 0x04, 0x0C, 7]) + aid)
        let seed = Data(ChipKey.sha1(Data(key.utf8)).prefix(16)), enc = ChipKey.derive(seed, 1), sign = ChipKey.derive(seed, 2)
        let theirs = try await send(t, Data([0, 0x84, 0, 0, 8]))
        var mine = Data(count: 8), part = Data(count: 16)
        _ = mine.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 8, $0.baseAddress!) }
        _ = part.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        let e = ChipKey.des(enc, mine + theirs + part, encrypt: true)
        let r = try await send(t, Data([0, 0x82, 0, 0, 40]) + e + ChipKey.mac(sign, e) + Data([40]))
        guard r.count == 40, ChipKey.mac(sign, Data(r.prefix(32))) == Data(r.suffix(8)) else { throw Trouble.key }
        let plain = ChipKey.des(enc, Data(r.prefix(32)), encrypt: false)
        guard Data(plain.dropFirst(8).prefix(8)) == mine else { throw Trouble.key }
        let next = ChipKey.xor(part, Data(plain.suffix(16)))
        var ch = ChipChannel(enc: ChipKey.derive(next, 1), sign: ChipKey.derive(next, 2), count: Data(theirs.suffix(4)) + Data(mine.suffix(4)))
        let dg1 = try await file(t, &ch, [0x01, 0x01]) { _ in }
        guard let at = dg1.range(of: Data([0x5F, 0x1F])), let mrz = Self.rows(Data(dg1[(at.upperBound + 1)...])) else { throw Trouble.other }
        // Фото большое, без него карточка тоже полезна.
        let dg2 = try? await file(t, &ch, [0x01, 0x02]) { [weak self] p in self?.session?.alertMessage = L("Читаю фото: \(Int(p * 100))%") }
        return ChipCard(mrz: mrz, photo: dg2.flatMap(Self.face))
    }
    private func file(_ t: NFCISO7816Tag, _ ch: inout ChipChannel, _ id: [UInt8], _ step: (Double) -> Void) async throws -> Data {
        let sel = ch.wrap(ins: 0xA4, p1: 0x02, p2: 0x0C, data: Data(id))
        guard ch.open(try await send(t, sel)) != nil else { throw Trouble.other }
        let first = ch.wrap(ins: 0xB0, p1: 0, p2: 0, le: 4)
        guard let h = ch.open(try await send(t, first)), h.count == 4 else { throw Trouble.other }
        let b = [UInt8](h), size = b[1] == 0x82 ? (Int(b[2]) << 8 | Int(b[3])) + 4 : b[1] == 0x81 ? Int(b[2]) + 3 : Int(b[1]) + 2
        var out = h
        while out.count < size {
            let n = min(0xA0, size - out.count), c = ch.wrap(ins: 0xB0, p1: UInt8(out.count >> 8 & 0x7F), p2: UInt8(out.count & 255), le: UInt8(n))
            guard let d = ch.open(try await send(t, c)), !d.isEmpty else { throw Trouble.lost }
            out += d
            step(Double(out.count) / Double(size))
        }
        return out
    }
    static func rows(_ d: Data) -> MRZ? {
        let s = String(decoding: d, as: UTF8.self), n = s.count >= 90 ? 30 : 44
        let c = Array(s)
        return MRZ.parse(stride(from: 0, to: c.count - n + 1, by: n).map { String(c[$0..<$0 + n]) })
    }
    /// Снимок внутри файла: JPEG или JPEG 2000.
    static func face(_ d: Data) -> Data? {
        for h in [[0xFF, 0xD8, 0xFF], [0x00, 0x00, 0x00, 0x0C, 0x6A, 0x50], [0xFF, 0x4F, 0xFF, 0x51]] as [[UInt8]] { if let r = d.range(of: Data(h)) { return Data(d[r.lowerBound...]) } }
        return nil
    }
}

extension ChipReader: NFCTagReaderSessionDelegate {
    nonisolated func tagReaderSessionDidBecomeActive(_ s: NFCTagReaderSession) {}
    nonisolated func tagReaderSession(_ s: NFCTagReaderSession, didInvalidateWithError e: Error) {
        let quiet = (e as? NFCReaderError)?.code == .readerSessionInvalidationErrorUserCanceled
        Task { @MainActor in if self.card == nil, self.message == nil, !quiet { self.message = L("Чтение прервалось. Попробуй ещё раз.") } }
    }
    nonisolated func tagReaderSession(_ s: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        Task { @MainActor in
            guard case .iso7816(let t)? = tags.first else { s.invalidate(errorMessage: L("Это не паспорт с чипом.")); return }
            do {
                try await s.connect(to: tags[0])
                s.alertMessage = L("Читаю чип, не убирай телефон")
                let c = try await self.work(t)
                self.card = c
                s.alertMessage = L("Готово"); s.invalidate()
            } catch {
                let m = (error as? Trouble ?? .lost).errorDescription ?? ""
                self.message = m; s.invalidate(errorMessage: m)
            }
        }
    }
}
