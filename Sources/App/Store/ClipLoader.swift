import AVFoundation
import LinkPresentation
import CoreTransferable
import UIKit
import UniformTypeIdentifiers

enum ClipLoader {
    /// Ролик по ссылке с названием и обложкой. nil: это не видео.
    static func load(_ link: URL) async -> Clip? {
        var u = link, r = ClipLink.parse(link)
        if r == .short {
            var q = URLRequest(url: link, timeoutInterval: 12)
            q.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
            guard let (_, a) = try? await URLSession.shared.data(for: q), let real = a.url else { return nil }
            u = real; r = ClipLink.parse(real)
        }
        guard case .clip(let s, let id, let tall)? = r else { return nil }
        var c = Clip(source: s, ref: id, tall: tall)
        let api: String? = switch s { case .youtube: "https://www.youtube.com/oembed"; case .tiktok: "https://www.tiktok.com/oembed"; default: nil }
        if let api, var q = URLComponents(string: api) {
            let page = s == .youtube ? c.page!.absoluteString : u.absoluteString.components(separatedBy: "?")[0]
            q.queryItems = [URLQueryItem(name: "url", value: page)] + (s == .youtube ? [URLQueryItem(name: "format", value: "json")] : [])
            if let x = q.url, let (d, _) = try? await URLSession.shared.data(from: x), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                c.title = (j["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                c.author = j["author_name"] as? String ?? ""
                c.thumb = j["thumbnail_url"] as? String
            }
        }
        if c.title.isEmpty, let p = s == .tiktok ? URL(string: u.absoluteString.components(separatedBy: "?")[0]) : c.page {
            if s == .tiktok, let w = await tiktok(p) { c.title = w.title; if c.author.isEmpty { c.author = w.author } }
            if c.title.isEmpty {
                let t = ClipLink.heading(await caption(p))
                c.title = t.title; if c.author.isEmpty { c.author = t.author }
            }
        }
        return c
    }

    /// Подпись ролика со страницы TikTok, если она там есть.
    static func tiktok(_ u: URL) async -> (title: String, author: String)? {
        var q = URLRequest(url: u, timeoutInterval: 12)
        q.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        guard let (d, _) = try? await URLSession.shared.data(for: q) else { return nil }
        return ClipLink.item(html: String(decoding: d, as: UTF8.self))
    }

    /// Заголовок страницы из системного превью ссылки, если площадка не отдала подпись.
    @MainActor
    private static func caption(_ u: URL) async -> String {
        let m = LPMetadataProvider(); m.timeout = 10
        let t = (try? await m.startFetchingMetadata(for: u))?.title ?? ""
        return t
    }

    /// Ищет места из подписи ролика на карте.
    static func places(_ caption: String, near c: Coord) async -> [Place] {
        var r: [Place] = []
        for n in ClipLink.names(in: caption).prefix(12) {
            let near = (try? await PlaceSearch.places(n, near: c))?.first
            let p: Place?
            if let near, PhotoMatch.score(n, near.name) >= 0.5 { p = near } else { p = (try? await PlaceSearch.anywhere(n))?.first { PhotoMatch.score(n, $0.name) >= 0.5 } }
            if let p, !r.contains(where: { $0.name == p.name }) { r.append(p) }
        }
        return r
    }
}

/// Видео из медиатеки: копируется в папку приложения.
struct PickedMovie: Transferable {
    var name: String
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { f in
            let n = UUID().uuidString + "." + (f.file.pathExtension.isEmpty ? "mov" : f.file.pathExtension)
            try FileManager.default.copyItem(at: f.file, to: Media.dir.appending(path: n))
            return PickedMovie(name: n)
        }
    }
}
