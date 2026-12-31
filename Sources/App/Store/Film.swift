import AVFoundation
import MapKit
import UIKit

/// Фильм поездки: перелёт над глобусом, дорога каждого дня по карте, снимки и титры.
/// Кадр рисуется по времени, поэтому черновик играет сразу, а в файл идёт то же самое.
struct Film: @unchecked Sendable {
    enum Format: String, CaseIterable { case story, post, wide
        var size: CGSize { switch self { case .story: CGSize(width: 1080, height: 1920); case .post: CGSize(width: 1080, height: 1350); case .wide: CGSize(width: 1920, height: 1080) } }
    }
    enum Look: String, CaseIterable { case night, day, space }
    struct Options: Equatable { var format = Format.story; var look = Look.night; var photos = true; var short = false }

    struct Map { var image: UIImage; var size: CGSize; var path: [CGPoint]; var stops: [(at: Double, p: CGPoint, name: String, face: UIImage?)]; var length: Double; var title: String; var date: String; var color: UIColor }
    enum Scene { case fly([Coord], Coord, String?), day(Map), photo(UIImage, String), end }

    var title: String
    var dates: String
    var totals: [(String, String)]
    var center: Coord
    var marks: [String: Mark]
    var size: CGSize
    var scenes: [(scene: Scene, seconds: Double)]
    var seconds: Double { scenes.reduce(0) { $0 + $1.seconds } }

    // MARK: сборка

    @MainActor static func make(_ t: Tale, home: Coord?, marks: [String: Mark], _ o: Options, draft: Bool, part: ((Film) -> Void)? = nil, step: ((Double) -> Void)? = nil) async -> Film {
        let k = o.short ? 0.6 : 1.0, size = o.format.size
        var s: [(Scene, Double)] = []
        let arc = home.flatMap { h in Planner.distance(h, t.center) > 80 ? Geo.arc(h, t.center, steps: 90) : nil } ?? []
        s.append((.fly(arc, t.center, nil), arc.isEmpty ? 3.2 * k : 4.6 * k))
        let use = t.days.enumerated().filter { $0.element.stops.count > 1 || !$0.element.frames.isEmpty }.prefix(o.short ? 5 : 10)
        // Не больше двадцати снимков на фильм: в памяти они лежат раскрытыми.
        let each = o.short ? 1 : max(1, min(3, 20 / max(1, use.count)))
        // Перелёт готов сразу, его и показываем, пока снимаются карты.
        func film(_ s: [(Scene, Double)]) -> Film { Film(title: t.title, dates: t.dates, totals: [], center: t.center, marks: marks, size: size, scenes: s) }
        part?(film(s))
        // Черновик снимает все карты разом, для файла по одной: большие картинки не лежат в памяти вместе.
        let jobs: [Task<Map?, Never>] = draft ? use.map { d, day in Task { @MainActor in day.stops.count > 1 ? try? await map(day, d, size, o, true) : nil } } : []
        defer { jobs.forEach { $0.cancel() } }
        for (n, (d, day)) in use.enumerated() {
            if Task.isCancelled { break }
            // Дальний переезд виден с высоты: точка летит из города в город.
            if let h = day.hop, Planner.distance(h.from, h.to) > 80 { s.append((.fly(Geo.arc(h.from, h.to, steps: 60), h.to, h.name), 2.6 * k)) }
            if day.stops.count > 1, let m = draft ? await jobs[n].value : try? await map(day, d, size, o, false) { s.append((.day(m), min(6.5, 2.4 + Double(day.stops.count) * 0.55) * k)) }
            if o.photos { for f in day.frames.prefix(each) { if let i = await f.shot.image(draft ? 700 : 1700, fast: draft) { s.append((.photo(i, f.title), 1.9 * k)) } } }
            if n + 1 < use.count { part?(film(s)) }
            step?(Double(n + 1) / Double(use.count))
        }
        s.append((.end, 3))
        let places = Set(t.days.flatMap { $0.stops.map(\.name) }).subtracting([""]).count, count = t.days.count
        let km = t.days.reduce(0.0) { $0 + zip($1.stops, $1.stops.dropFirst()).reduce(0) { $0 + Planner.distance($1.0.coord, $1.1.coord) } }
        return Film(title: t.title, dates: t.dates, totals: [("\(count)", Fmt.word(count, L("день"), L("дня"), L("дней"))), ("\(places)", Fmt.word(places, L("место"), L("места"), L("мест")))] + (km > 1 ? [(Fmt.km(km), L("в пути"))] : []),
                    center: t.center, marks: marks, size: size, scenes: s)
    }

    /// Карта в полтора кадра: камера едет по ней за точкой.
    @MainActor private static func map(_ d: Tale.Day, _ n: Int, _ size: CGSize, _ o: Options, _ draft: Bool) async throws -> Map {
        let big = CGSize(width: size.width * 1.5, height: size.height * 1.5)
        var r = MKMapRect.null
        let line = d.roads.enumerated().flatMap { i, x in i == 0 ? x : Array(x.dropFirst()) }
        for c in d.stops.map(\.coord) + line { let p = MKMapPoint(c.cl); r = r.union(MKMapRect(x: p.x, y: p.y, width: 1, height: 1)) }
        let least = 1400 * MKMapPointsPerMeterAtLatitude(d.stops[0].coord.lat)
        let per = max(max(r.width, least) / (size.width * 0.95), max(r.height, least) / (size.height * 0.85))
        let mo = MKMapSnapshotter.Options()
        mo.mapRect = MKMapRect(x: r.midX - big.width * per / 2, y: r.midY - big.height * per / 2, width: big.width * per, height: big.height * per)
        mo.size = CGSize(width: big.width / 2, height: big.height / 2)
        mo.traitCollection = UITraitCollection { $0.displayScale = draft ? 1 : 2; $0.userInterfaceStyle = o.look == .night ? .dark : .light }
        mo.preferredConfiguration = o.look == .space ? MapLook.space.plain : MapLook.calm.plain
        let s = try await MKMapSnapshotter(options: mo).start()
        func at(_ c: Coord) -> CGPoint { let p = s.point(for: c.cl); return CGPoint(x: p.x * 2, y: p.y * 2) }
        var path: [CGPoint] = [at(d.stops[0].coord)], length = 0.0, stops: [(Double, CGPoint, String, UIImage?)] = []
        for (i, x) in d.stops.enumerated() {
            if i > 0 { for c in (d.roads.indices.contains(i - 1) ? d.roads[i - 1] : []) + [x.coord] { let p = at(c), l = path[path.count - 1]; length += hypot(p.x - l.x, p.y - l.y); path.append(p) } }
            stops.append((length, at(x.coord), x.name, o.photos ? await x.shot?.image(300, fast: draft) : nil))
        }
        return Map(image: s.image, size: big, path: path, stops: stops.map { (at: $0.0, p: $0.1, name: $0.2, face: $0.3) }, length: length, title: L("День \(n + 1)"), date: d.date.map(DocDate.text) ?? "", color: UIColor(DS.day(n)))
    }

    // MARK: кадр

    /// Один кадр в координатах size. Между сценами короткое растворение.
    func draw(_ g: CGContext, at t: Double) {
        var a = 0.0
        for (i, s) in scenes.enumerated() {
            if t < a + s.seconds || i == scenes.count - 1 {
                let k = min(1, max(0, (t - a) / s.seconds)), mix = min(1, (t - a) / 0.35)
                if i > 0, mix < 1 {
                    draw(g, scenes[i - 1].scene, 1)
                    g.saveGState(); g.setAlpha(mix); g.beginTransparencyLayer(auxiliaryInfo: nil); draw(g, s.scene, k); g.endTransparencyLayer(); g.restoreGState()
                } else { draw(g, s.scene, k) }
                return
            }
            a += s.seconds
        }
    }

    private static func ease(_ x: Double) -> Double { let x = min(1, max(0, x)); return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
    static func font(_ s: CGFloat, _ w: UIFont.Weight) -> UIFont { UIFont(descriptor: UIFontDescriptor(fontAttributes: [.family: "Onest", .traits: [UIFontDescriptor.TraitKey.weight: w]]), size: s) }

    /// Текст от левого края. Длинный уменьшается, пока не встанет в две строки.
    @discardableResult
    private func text(_ s: String, x: CGFloat = 72, y: CGFloat, _ big: CGFloat, _ w: UIFont.Weight = .bold, alpha: CGFloat = 1, bottom: Bool = false, lines: Int = 2) -> CGFloat {
        guard !s.isEmpty, alpha > 0 else { return 0 }
        let wide = size.width - x * 2, sh = NSShadow(); sh.shadowColor = UIColor.black.withAlphaComponent(0.45 * alpha); sh.shadowBlurRadius = 16
        var f = big, box = CGRect.zero, a: [NSAttributedString.Key: Any] = [:]
        while true {
            let font = Self.font(f, w), p = NSMutableParagraphStyle(); p.lineHeightMultiple = 0.95; p.lineBreakMode = .byWordWrapping
            a = [.font: font, .foregroundColor: UIColor.white.withAlphaComponent(alpha), .paragraphStyle: p, .shadow: sh, .kern: -f * 0.02]
            box = (s as NSString).boundingRect(with: CGSize(width: wide, height: 4000), options: .usesLineFragmentOrigin, attributes: a, context: nil)
            if box.height <= font.lineHeight * (CGFloat(lines) + 0.2) || f < big * 0.45 { break }
            f *= 0.92
        }
        let top = bottom ? y - box.height : y
        (s as NSString).draw(with: CGRect(x: x, y: top, width: wide, height: box.height + 8), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: a, context: nil)
        return box.height
    }
    private func shade(_ g: CGContext, top: Bool, _ part: CGFloat = 0.34) {
        let c = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [UIColor.black.withAlphaComponent(0.66).cgColor, UIColor.clear.cgColor] as CFArray, locations: [0, 1])!
        g.drawLinearGradient(c, start: CGPoint(x: 0, y: top ? 0 : size.height), end: CGPoint(x: 0, y: top ? size.height * part : size.height * (1 - part)), options: [])
    }

    private func draw(_ g: CGContext, _ s: Scene, _ k: Double) {
        let W = size.width, H = size.height, tall = H > W * 1.5, low = H - (tall ? 250 : 90)
        g.setFillColor(UIColor(red: 0.055, green: 0.055, blue: 0.065, alpha: 1).cgColor); g.fill(CGRect(origin: .zero, size: size))
        switch s {
        case .fly(let arc, let to, let name):
            let mid = CGPoint(x: W / 2, y: H * (tall ? 0.54 : 0.58)), e = Self.ease(k / 0.82), near = pow(max(0, (k - 0.5) / 0.5), 2)
            // Соседние города с высоты планеты слились бы: чем ближе они, тем крупнее глобус.
            let gap = arc.count > 1 ? Planner.distance(arc[0], to) : 4000, base = name == nil ? 1 : min(3.4, max(1.4, 2600 / max(200, gap)))
            let r = min(W, H) * 0.41 * (name == nil ? 1 + near * 1.5 : base)
            let i = Double(max(0, arc.count - 1)) * e, head = arc.isEmpty ? to : arc[Int(i)]
            let look = arc.isEmpty ? Globe.Look(lat: 15 + (to.lat * 0.85 - 15) * e, lon: to.lon - 100 * (1 - e)) : Globe.Look(lat: head.lat * 0.85, lon: head.lon)
            Globe.draw(g, center: mid, r: r, look: look, marks: marks, pin: k > 0.8 ? to : nil)
            if arc.count > 1 {
                let p = UIBezierPath(); var on = false, last: CGPoint?, prev: CGPoint?
                for c in arc.prefix(Int(i) + 1) {
                    let q = Globe.project(c, look, center: mid, r: r)
                    if q.front { if on { p.addLine(to: q.p) } else { p.move(to: q.p); on = true }; prev = last; last = q.p } else { on = false }
                }
                p.lineCapStyle = .round; p.lineJoinStyle = .round
                UIColor(DS.accent).setStroke(); p.lineWidth = 9; p.stroke()
                if let last, k < 0.86 { plane(g, last, prev.map { atan2(last.y - $0.y, last.x - $0.x) } ?? 0) }
            }
            shade(g, top: true, 0.42)
            let a = min(1, k * 4), h = text(name ?? title, y: tall ? 210 : 70, 118, .heavy, alpha: a)
            if name == nil { text(dates, y: (tall ? 210 : 70) + h + 14, 46, .medium, alpha: a * 0.85, lines: 1) }
        case .day(let m):
            let gone = Self.ease(k / 0.86) * m.length
            var head = m.path[0], left = gone, done: [CGPoint] = [m.path[0]], turn = 0.0
            for (a, b) in zip(m.path, m.path.dropFirst()) {
                let d = hypot(b.x - a.x, b.y - a.y); if d < 0.01 { continue }
                turn = atan2(b.y - a.y, b.x - a.x)
                if left >= d { done.append(b); head = b; left -= d } else { head = CGPoint(x: a.x + (b.x - a.x) * left / d, y: a.y + (b.y - a.y) * left / d); done.append(head); break }
            }
            // Камера держит точку чуть выше середины и не выходит за край карты.
            let cam = CGPoint(x: min(max(head.x, W / 2), m.size.width - W / 2), y: min(max(head.y + H * 0.04, H / 2), m.size.height - H / 2))
            g.saveGState(); g.translateBy(x: W / 2 - cam.x, y: H / 2 - cam.y)
            m.image.draw(in: CGRect(origin: .zero, size: m.size))
            let p = UIBezierPath(); p.move(to: done[0]); for q in done.dropFirst() { p.addLine(to: q) }
            p.lineCapStyle = .round; p.lineJoinStyle = .round
            UIColor.white.setStroke(); p.lineWidth = 20; p.stroke(); m.color.setStroke(); p.lineWidth = 12; p.stroke()
            for x in m.stops where gone >= x.at - 0.5 {
                let pop = CGFloat(Self.ease(min(1, (gone - x.at) / max(1, m.length * 0.05) + (x.at == 0 ? 1 : 0.05)))), big = (x.face == nil ? 26 : 74) * pop
                UIColor.white.setFill(); UIBezierPath(ovalIn: CGRect(x: x.p.x - big - 6, y: x.p.y - big - 6, width: big * 2 + 12, height: big * 2 + 12)).fill()
                if let f = x.face, big > 1 {
                    let box = CGRect(x: x.p.x - big, y: x.p.y - big, width: big * 2, height: big * 2)
                    g.saveGState(); UIBezierPath(ovalIn: box).addClip(); fill(f, box); g.restoreGState()
                } else { m.color.setFill(); UIBezierPath(ovalIn: CGRect(x: x.p.x - big, y: x.p.y - big, width: big * 2, height: big * 2)).fill() }
            }
            if gone < m.length { UIColor.white.setFill(); UIBezierPath(ovalIn: CGRect(x: head.x - 24, y: head.y - 24, width: 48, height: 48)).fill(); m.color.setFill(); let a = UIBezierPath(); a.move(to: CGPoint(x: 15, y: 0)); a.addLine(to: CGPoint(x: -10, y: 12)); a.addLine(to: CGPoint(x: -4, y: 0)); a.addLine(to: CGPoint(x: -10, y: -12)); a.close(); a.apply(CGAffineTransform(translationX: head.x, y: head.y).rotated(by: turn)); a.fill() }
            g.restoreGState()
            shade(g, top: true, 0.28); shade(g, top: false, 0.3)
            let h = text(m.title, y: tall ? 190 : 60, 92, .heavy, lines: 1)
            text(m.date, y: (tall ? 190 : 60) + h + 6, 42, .medium, alpha: 0.85, lines: 1)
            if let now = m.stops.last(where: { gone >= $0.at - 0.5 }) { text(now.name, y: low, 62, .bold, bottom: true) }
        case .photo(let i, let line):
            // Широкий снимок в высоком кадре проезжает вбок, остальные медленно приближаются.
            let f = max(W / i.size.width, H / i.size.height), wide = i.size.width * f > W * 1.25, z = f * (wide ? 1 : 1.03 + 0.07 * k)
            let w = i.size.width * z, h = i.size.height * z, slide = wide ? (w - W) * 0.35 * (0.5 - k) : 0
            i.draw(in: CGRect(x: (W - w) / 2 + slide, y: (H - h) / 2, width: w, height: h))
            if !line.isEmpty { shade(g, top: false, 0.3); text(line, y: low, 58, .bold, bottom: true) }
        case .end:
            Globe.draw(g, center: CGPoint(x: W / 2, y: H * (tall ? 0.6 : 0.75)), r: min(W, H) * (tall ? 0.43 : 0.5), look: .init(lat: center.lat * 0.7, lon: center.lon + 22 * k), marks: marks, pin: center)
            shade(g, top: true, 0.5)
            let a = min(1, k * 5); var y: CGFloat = tall ? 210 : 70
            y += text(title, y: y, 84, .heavy, alpha: a) + 30
            let step = (W - 144) / CGFloat(max(1, totals.count))
            for (n, x) in totals.enumerated() {
                let on = min(1, max(0, k * 5 - Double(n) * 0.5))
                (x.0 as NSString).draw(at: CGPoint(x: 72 + step * CGFloat(n), y: y), withAttributes: [.font: Self.font(72, .bold), .foregroundColor: UIColor.white.withAlphaComponent(on)])
                (x.1 as NSString).draw(at: CGPoint(x: 72 + step * CGFloat(n), y: y + 86), withAttributes: [.font: Self.font(36, .medium), .foregroundColor: UIColor.white.withAlphaComponent(on * 0.75)])
            }
        }
    }
    private func fill(_ i: UIImage, _ b: CGRect) {
        let f = max(b.width / i.size.width, b.height / i.size.height), w = i.size.width * f, h = i.size.height * f
        i.draw(in: CGRect(x: b.midX - w / 2, y: b.midY - h / 2, width: w, height: h))
    }
    private func plane(_ g: CGContext, _ p: CGPoint, _ a: Double) {
        guard let i = UIImage(systemName: "airplane", withConfiguration: UIImage.SymbolConfiguration(pointSize: 64, weight: .bold))?.withTintColor(.white, renderingMode: .alwaysOriginal) else { return }
        g.saveGState(); g.translateBy(x: p.x, y: p.y); g.rotate(by: a)
        g.setShadow(offset: .zero, blur: 14, color: UIColor.black.withAlphaComponent(0.6).cgColor)
        i.draw(at: CGPoint(x: -i.size.width / 2, y: -i.size.height / 2)); g.restoreGState()
    }

    // MARK: файл

    static let fps = 30
    struct Failure: Error {}

    func write(progress: @escaping @MainActor (Double) -> Void) async throws -> URL {
        let bad = CharacterSet(charactersIn: "/:\\?%*|\"<>"), name = title.components(separatedBy: bad).joined(separator: "-")
        let film = self, url = URL.temporaryDirectory.appending(path: (name.isEmpty ? "Daleko" : name) + ".mp4")
        return try await Task.detached(priority: .userInitiated) {
            try? FileManager.default.removeItem(at: url)
            let W = Int(film.size.width), H = Int(film.size.height), w = try AVAssetWriter(outputURL: url, fileType: .mp4)
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: W, AVVideoHeightKey: H, AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 10_000_000]])
            input.expectsMediaDataInRealTime = false
            let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H])
            w.add(input)
            guard w.startWriting() else { throw w.error ?? Failure() }
            w.startSession(atSourceTime: .zero)
            let total = Int(film.seconds * Double(Self.fps)), space = CGColorSpace(name: CGColorSpace.sRGB)!
            for n in 0..<total {
                if Task.isCancelled { w.cancelWriting(); throw CancellationError() }
                while !input.isReadyForMoreMediaData { if w.status == .failed { throw w.error ?? Failure() }; try await Task.sleep(for: .milliseconds(4)) }
                try autoreleasepool {
                    var buffer: CVPixelBuffer?
                    guard let pool = ad.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let b = buffer else { throw Failure() }
                    CVPixelBufferLockBaseAddress(b, [])
                    defer { CVPixelBufferUnlockBaseAddress(b, []) }
                    guard let g = CGContext(data: CVPixelBufferGetBaseAddress(b), width: W, height: H, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { throw Failure() }
                    g.translateBy(x: 0, y: CGFloat(H)); g.scaleBy(x: 1, y: -1)
                    UIGraphicsPushContext(g); film.draw(g, at: Double(n) / Double(Self.fps)); UIGraphicsPopContext()
                    guard ad.append(b, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: CMTimeScale(Self.fps))) else { throw w.error ?? Failure() }
                }
                if n % 15 == 0 { let p = Double(n) / Double(max(1, total)); await progress(p) }
            }
            input.markAsFinished()
            await w.finishWriting()
            guard w.status == .completed else { throw w.error ?? Failure() }
            return url
        }.value
    }
}
