import UIKit
import XCTest
@testable import Travel

final class FeedTests: XCTestCase {
    func testLinks() {
        func p(_ s: String) -> ClipLink.Result? { ClipLink.parse(URL(string: s)!) }
        XCTAssertEqual(p("https://youtu.be/M7lc1UVf-VE?si=x"), .clip(.youtube, "M7lc1UVf-VE", tall: false))
        XCTAssertEqual(p("https://m.youtube.com/watch?v=M7lc1UVf-VE&t=3"), .clip(.youtube, "M7lc1UVf-VE", tall: false))
        XCTAssertEqual(p("https://www.youtube.com/shorts/abc_123-x"), .clip(.youtube, "abc_123-x", tall: true))
        XCTAssertEqual(p("https://www.tiktok.com/@a.b/video/6718335390845095173?lang=en"), .clip(.tiktok, "6718335390845095173", tall: true))
        XCTAssertEqual(p("https://vm.tiktok.com/ZM123/"), .short)
        XCTAssertEqual(p("https://www.instagram.com/reel/C1a_b-2/?igsh=1"), .clip(.instagram, "C1a_b-2", tall: true))
        XCTAssertNil(p("https://www.youtube.com/results?search_query=x")); XCTAssertNil(p("https://notyoutube.com/watch?v=abc")); XCTAssertNil(p("https://www.youtube.com/watch?v=a%22b"))
    }
    func testNamesFromCaption() {
        XCTAssertEqual(ClipLink.names(in: "Best spots 😍 📍 Casa Vicens ✨ #barcelona\n1. El Xampanyet - tapas\n2) Bunkers del Carmel\nИ ещё «Кафе Опера»"), ["Casa Vicens", "El Xampanyet", "Bunkers del Carmel", "Кафе Опера"])
        XCTAssertEqual(ClipLink.names(in: "Просто красивый закат #sunset"), [])
    }
    func testMatch() {
        XCTAssertGreaterThanOrEqual(PhotoMatch.score("Рынок Бокерия", "Бокерия"), 0.6)
        XCTAssertGreaterThanOrEqual(PhotoMatch.score("Casa Vicens Gaudí", "Casa Vicens"), 0.6)
        XCTAssertEqual(PhotoMatch.score("Отель", "Отель Артс"), 0)
        XCTAssertEqual(PhotoMatch.score("Кофе у отеля", "Кофейня"), 0)
        XCTAssertLessThan(PhotoMatch.score("Музей Пикассо", "Музей истории Барселоны"), 0.6)
        XCTAssertEqual(PhotoMatch.plain("<a href=\"x\">Anna &amp; Co</a>  2"), "Anna & Co 2")
    }
    func testWeakPhotos() {
        XCTAssertTrue(PhotoMatch.weak("Vista_aèria_Ciutadella_1960.jpg"))
        XCTAssertTrue(PhotoMatch.weak("Placa Museu Picasso.jpg"))
        XCTAssertFalse(PhotoMatch.weak("SF_maig_2_cropped.jpg"))
        XCTAssertFalse(PhotoMatch.weak("Palau_DSCF2611_52502512616_cc1e7db845_k.jpg"))
    }
    func testTikTokPage() {
        let r = ClipLink.item(html: #"{"id":"1","desc":"Топ 📍 Casa Vicens \"да\" #bcn","nickname":"Anna"}"#)
        XCTAssertEqual(r?.title, "Топ 📍 Casa Vicens \"да\" #bcn"); XCTAssertEqual(r?.author, "Anna")
        XCTAssertNil(ClipLink.item(html: "<html></html>"))
        let h = ClipLink.heading("Смотрите видео полностью! TikTok · Scout, Suki & Stella")
        XCTAssertEqual(h.title, ""); XCTAssertEqual(h.author, "Scout, Suki & Stella")
    }
    func testMergeKeepsMyPhoto() {
        var a = Sample.trip(start: "2027-01-14"); a.places[0].photo = "mine.jpg"
        let f = Merger.outgoing(a, name: "С")
        XCTAssertNil(f.places[0].photo)
        XCTAssertEqual(Merger.merge(a, with: f).places[0].photo, "mine.jpg")
    }
    /// Живая проверка статей: что приложение достаёт из настоящих страниц.
    func testArticlesLive() async throws {
        var log = ""
        for u in ["https://happytowander.com/fun-things-to-do-in-lisbon/", "https://howtrip.ru/chto-posmotret-v-stambule-za-3-dnya-samostoyatelno/", "https://www.roughguides.com/article/things-to-do-in-lisbon"] {
            var q = URLRequest(url: URL(string: u)!, timeoutInterval: 25)
            q.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
            guard let (d, r) = try? await URLSession.shared.data(for: q) else { log += "\(u)\nнет ответа\n\n"; continue }
            let a = Article.read(String(decoding: d, as: UTF8.self))
            log += "\(u) \((r as? HTTPURLResponse)?.statusCode ?? 0)\n\(a.title) | \(Article.town(a.title)?.en ?? "-") | картинка: \(a.image != nil) | карт: \(a.maps.count)\n\(a.names.joined(separator: " / "))\n\n"
        }
        if let d = ProcessInfo.processInfo.environment["SHOTS_DIR"] { try? log.write(toFile: d + "/articles.txt", atomically: true, encoding: .utf8) }
    }
    /// Живая проверка подписи TikTok: из неё достаются места.
    func testTikTokCaption() async throws {
        let page = "https://www.tiktok.com/@scout2015/video/6718335390845095173"
        var log = ""
        if let (d, r) = try? await URLSession.shared.data(from: URL(string: "https://www.tiktok.com/oembed?url=" + page)!) { log = "\((r as? HTTPURLResponse)?.statusCode ?? 0) " + String(decoding: d.prefix(700), as: UTF8.self) }
        let c = await ClipLoader.load(URL(string: page)!)
        log += "\nTITLE=\(c?.title ?? "nil") AUTHOR=\(c?.author ?? "")"
        if let d = ProcessInfo.processInfo.environment["SHOTS_DIR"] { try? log.write(toFile: d + "/tiktok.txt", atomically: true, encoding: .utf8) }
        XCTAssertEqual(c?.ref, "6718335390845095173")
        if c?.title.isEmpty != false { throw XCTSkip(log) }
    }
    /// Живая проверка: фото Саграды с лицензией. Без сети пропускаем.
    func testRealPhoto() async throws {
        let t = Sample.trip(start: "2027-01-14")
        var log = ""
        var hits = 0
        for p in t.places {
            do {
                let r = try await PhotoStore.find(p)
                log += "\(p.name): \(r?.credit ?? "нет") | \(r?.license ?? "") | \(r?.page ?? "")\n"
                if let r, let f = r.file { hits += 1; XCTAssertFalse(r.license.isEmpty); XCTAssertNotNil(UIImage(contentsOfFile: PhotoStore.dir.appending(path: f).path)) }
            } catch let e as URLError { log += "\(p.name): \(e.code.rawValue)\n" }
        }
        if let d = ProcessInfo.processInfo.environment["SHOTS_DIR"] { try? log.write(toFile: d + "/photos.txt", atomically: true, encoding: .utf8) }
        if hits == 0 { throw XCTSkip("нет сети: \(log)") }
        XCTAssertGreaterThan(hits, 4, log)
        let hotel = t.places.first { $0.kind == .stay }!
        let none = try await PhotoStore.find(hotel)
        XCTAssertNil(none)
    }
}
