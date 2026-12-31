import Foundation

/// Видео в личной ленте: ссылка на ролик или свой файл.
struct Clip: Codable, Identifiable, Hashable {
    enum Source: String, Codable { case youtube, tiktok, instagram, own
        var title: String { switch self { case .youtube: "YouTube"; case .tiktok: "TikTok"; case .instagram: "Instagram"; case .own: L("Моё видео") } }
    }
    var id = UUID()
    var source: Source
    /// Номер ролика на площадке или имя файла в Media.
    var ref: String
    var title = ""
    var author = ""
    var thumb: String?
    /// YouTube Shorts, TikTok и Reels вертикальные.
    var tall = true
    var places: [Place] = []
    var code: String?
    var date: String = ""

    var page: URL? {
        switch source {
        case .youtube: URL(string: "https://www.youtube.com/watch?v=\(ref)")
        case .tiktok: URL(string: "https://www.tiktok.com/@/video/\(ref)")
        case .instagram: URL(string: "https://www.instagram.com/reel/\(ref)/")
        case .own: nil
        }
    }
    /// Вертикальным роликом управляем сами: палец на видео листает ленту, а не попадает в чужой плеер.
    var remote: Bool { tall && (source == .tiktok || source == .youtube) }
    /// Официальный встроенный плеер площадки.
    var embed: String? {
        switch source {
        case .youtube: "https://www.youtube.com/embed/\(ref)?autoplay=1&playsinline=1&loop=1&playlist=\(ref)&rel=0&enablejsapi=1\(tall ? "&controls=0" : "")"
        case .tiktok: "https://www.tiktok.com/player/v1/\(ref)?autoplay=1&loop=1&rel=0&music_info=0&description=0&controls=0"
        case .instagram: "https://www.instagram.com/reel/\(ref)/embed/"
        case .own: nil
        }
    }
}

enum ClipLink {
    enum Result: Equatable { case clip(Clip.Source, String, tall: Bool), short }

    static func parse(_ u: URL) -> Result? {
        guard let h = u.host()?.lowercased() else { return nil }
        let p = u.pathComponents.filter { $0 != "/" }
        func safe(_ s: String?) -> String? { s.flatMap { x in !x.isEmpty && x.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") } ? x : nil } }
        func after(_ k: String...) -> String? { p.firstIndex { k.contains($0) }.flatMap { p.indices.contains($0 + 1) ? safe(p[$0 + 1]) : nil } }
        func site(_ d: String) -> Bool { h == d || h.hasSuffix("." + d) }
        if h == "youtu.be" { return safe(p.first).map { .clip(.youtube, $0, tall: false) } }
        if site("youtube.com") {
            if let s = after("shorts") { return .clip(.youtube, s, tall: true) }
            if let s = after("live", "embed") { return .clip(.youtube, s, tall: false) }
            return safe(URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value).map { .clip(.youtube, $0, tall: false) }
        }
        if site("tiktok.com") {
            if let s = after("video", "v1"), s.allSatisfy(\.isNumber) { return .clip(.tiktok, s, tall: true) }
            return h.hasPrefix("vm.") || h.hasPrefix("vt.") || p.first == "t" ? .short : nil
        }
        if site("instagram.com") { return after("reel", "reels", "p").map { .clip(.instagram, $0, tall: true) } }
        return nil
    }

    /// Общий заголовок площадки вида «Смотрите видео полностью! TikTok · Имя» подписью не считаем, берём из него автора.
    static func heading(_ t: String) -> (title: String, author: String) {
        if ["TikTok", "Instagram", "TikTok - Make Your Day"].contains(t) { return ("", "") }
        if let r = t.range(of: "TikTok · ") { return ("", String(t[r.upperBound...]).trimmingCharacters(in: .whitespaces)) }
        return (t, "")
    }

    /// Подпись и автор из данных страницы TikTok.
    static func item(html: String) -> (title: String, author: String)? {
        func value(_ k: String) -> String? {
            guard let re = try? NSRegularExpression(pattern: "\"" + k + #"":("(?:[^"\\]|\\.)*")"#),
                  let m = re.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)), let r = Range(m.range(at: 1), in: html) else { return nil }
            return try? JSONDecoder().decode(String.self, from: Data(html[r].utf8))
        }
        guard let d = value("desc")?.trimmingCharacters(in: .whitespacesAndNewlines), !d.isEmpty else { return nil }
        return (d, value("nickname") ?? "")
    }

    static func links(in s: String) -> [URL] {
        guard let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        return d.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap(\.url)
    }

    /// Возможные названия мест из подписи: после 📍, из нумерованных строк и по заглавным словам в кавычках.
    static func names(in caption: String) -> [String] {
        var r: [String] = []
        let cut = CharacterSet(charactersIn: "📍#\n|•")
        for part in caption.components(separatedBy: "📍").dropFirst() {
            if let s = part.components(separatedBy: cut).first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { r.append(s) }
        }
        for line in caption.components(separatedBy: .newlines) where line.range(of: #"^\s*\d{1,2}[.)]\s*\S"#, options: .regularExpression) != nil {
            r.append(line.replacingOccurrences(of: #"^\s*\d{1,2}[.)]\s*"#, with: "", options: .regularExpression))
        }
        if let re = try? NSRegularExpression(pattern: #"[«“"]([^»”"]{3,40})[»”"]"#) {
            for m in re.matches(in: caption, range: NSRange(caption.startIndex..., in: caption)) { if let x = Range(m.range(at: 1), in: caption) { r.append(String(caption[x])) } }
        }
        var seen = Set<String>()
        return r.map { s in
            let clean = s.unicodeScalars.filter { !($0.properties.isEmojiPresentation || $0.value == 0xFE0F) }
            return Importer.clean(String(String.UnicodeScalarView(clean)).components(separatedBy: " - ")[0])
        }.filter { $0.filter(\.isLetter).count >= 3 && $0.count <= 60 && seen.insert($0.lowercased()).inserted }
    }
}
