import Foundation

/// Вложение заметки: файл в папке Media или ссылка.
struct Attachment: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case photo, video, pdf, link }
    var id = UUID()
    var kind: Kind
    /// Имя файла или адрес страницы.
    var ref: String
    var title = ""
    /// Картинка для видео, PDF и ссылки: файл в Media.
    var thumb: String?
    var icon: String { switch kind { case .photo: "photo.fill"; case .video: "play.fill"; case .pdf: "doc.richtext.fill"; case .link: "link" } }
    var files: [String] { (kind == .link ? [] : [ref]) + (thumb.map { [$0] } ?? []) }
    var label: String {
        if !title.isEmpty { return title }
        switch kind {
        case .photo: return L("Фото"); case .video: return L("Видео"); case .pdf: return "PDF"
        case .link: return Self.host(ref)
        }
    }
    static func host(_ s: String) -> String { URL(string: s)?.host()?.replacingOccurrences(of: "www.", with: "") ?? s }
    /// Адрес из того, что вставили: первая ссылка в тексте или домен без https.
    static func url(_ s: String) -> URL? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if let w = t.split(whereSeparator: \.isWhitespace).first(where: { $0.lowercased().hasPrefix("http://") || $0.lowercased().hasPrefix("https://") }) { return URL(string: String(w)).flatMap { $0.host() == nil ? nil : $0 } }
        guard !t.isEmpty, !t.contains(where: \.isWhitespace), !t.contains("@"), t.range(of: #"^[^/\s:]+\.\p{L}{2,}([/?#].*)?$"#, options: .regularExpression) != nil else { return nil }
        return URL(string: "https://" + t)
    }
}

/// Заметка поездки, дня или места.
struct Memo: Codable, Identifiable, Hashable {
    var id = UUID()
    var title = ""
    var text = ""
    var items: [Attachment] = []
    /// День поездки. nil вместе с placeID: заметка ко всей поездке.
    var day: Int?
    var placeID: UUID?
    /// Когда записана, ГГГГ-ММ-ДД.
    var made = ""
    var empty: Bool { items.isEmpty && (title + text).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

extension Trip {
    func memos(day: Int) -> [Memo] { memos.filter { $0.day == day } }
    func memos(place: UUID) -> [Memo] { memos.filter { $0.placeID == place } }
    var general: [Memo] { memos.filter { $0.day == nil && $0.placeID == nil } }
    /// Все файлы поездки в Media: по этому списку при запуске чистится папка.
    var files: [String] {
        var r: [String] = []
        for e in entries { r += e.photos; for a in e.items { r += a.files } }
        for m in memos { for a in m.items { r += a.files } }
        r += places.compactMap(\.photo)
        if let cover { r.append(cover) }
        return r
    }
}
