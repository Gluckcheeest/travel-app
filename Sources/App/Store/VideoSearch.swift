import Foundation
import Observation

/// Поиск роликов через официальный YouTube Data API. Ключ владельца приходит при сборке из секретов GitHub, в коде его нет.
@Observable
final class VideoSearch {
    private(set) var clips: [Clip] = []
    private(set) var busy = false
    private(set) var failed = false
    @ObservationIgnored private static var memory: [String: [Clip]] = [:]

    private static let key = (Bundle.main.object(forInfoDictionaryKey: "YouTubeKey") as? String ?? "").trimmingCharacters(in: .whitespaces)
    static var on: Bool { key.count > 20 }

    @MainActor
    func find(_ q: String) async {
        let t = q.trimmingCharacters(in: .whitespaces).lowercased()
        guard Self.on, t.count > 1 else { return }
        failed = false
        // В день бесплатно около ста поисков, поэтому один и тот же запрос не повторяем.
        if let m = Self.memory[t] { clips = m; return }
        busy = true; clips = []
        defer { busy = false }
        var c = URLComponents(string: "https://www.googleapis.com/youtube/v3/search")!
        c.queryItems = ["part": "snippet", "type": "video", "videoDuration": "short", "videoEmbeddable": "true", "maxResults": "40", "safeSearch": "moderate", "relevanceLanguage": Lang.en ? "en" : "ru", "q": t + " shorts", "key": Self.key].map { URLQueryItem(name: $0.key, value: $0.value) }
        var r = URLRequest(url: c.url!, timeoutInterval: 15)
        r.setValue(Bundle.main.bundleIdentifier, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        guard let (d, a) = try? await URLSession.shared.data(for: r), (a as? HTTPURLResponse)?.statusCode == 200, let x = try? JSONDecoder().decode(Reply.self, from: d) else { failed = true; return }
        clips = x.items.compactMap { i in i.id.videoId.map { Clip(source: .youtube, ref: $0, title: PhotoMatch.plain(i.snippet.title), author: i.snippet.channelTitle, thumb: i.snippet.thumbnails["high"]?.url, tall: true) } }
        Self.memory[t] = clips
    }
    private struct Reply: Decodable {
        struct Item: Decodable { var id: ID; var snippet: Snippet }
        struct ID: Decodable { var videoId: String? }
        struct Snippet: Decodable { var title: String; var channelTitle: String; var thumbnails: [String: Thumb] }
        struct Thumb: Decodable { var url: String }
        var items: [Item]
    }
}
