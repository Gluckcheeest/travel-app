import AVFoundation
import MapKit
import UIKit

/// Черновик вертикального ролика: глобус, маршрут каждого дня на карте, фото из дневника.
enum VideoMaker {
    static let size = CGSize(width: 1080, height: 1920)
    static let fps = 30
    struct Failure: Error {}
    private enum Scene {
        case globe
        case day(UIImage, [CGPoint], String, String, UIColor)
        case photo(UIImage, String)
        case end
        var seconds: Double { switch self { case .globe: 4; case .day: 3.5; case .photo: 1.8; case .end: 2.5 } }
    }

    static func make(_ t: Trip, marks: [String: Mark], progress: @escaping @MainActor (Double) -> Void) async throws -> URL {
        var scenes: [Scene] = [.globe]
        for d in t.days.indices.prefix(7) {
            let items = t.items(d)
            if items.count > 1, let s = try? await map(items) {
                scenes.append(.day(s.0, s.1, L("День \(d + 1)"), items.filter { $0.place.kind != .move && $0.place.kind != .stay }.prefix(4).map(\.place.name).joined(separator: "\n"), UIColor(DS.day(d))))
            }
            for e in t.entries.filter({ $0.date == t.dateText(ofDay: d) }).sorted(by: { ($0.minute ?? 0) < ($1.minute ?? 0) }) {
                var images: [UIImage] = []
                for n in e.photos.prefix(3) { if let i = await Media.image(n, size: 1920) { images.append(i) } }
                if images.isEmpty, let a = e.art, let i = UIImage(named: "art-" + a) { images = [i] }
                let title = e.title.isEmpty ? e.placeID.flatMap { t.place($0)?.name } ?? "" : e.title
                scenes += images.map { .photo($0, title) }
            }
        }
        scenes = Array(scenes.prefix(30)) + [.end]
        let list = scenes, url = URL.temporaryDirectory.appending(path: "\(t.title.replacingOccurrences(of: "/", with: "-")).mp4")
        return try await Task.detached(priority: .userInitiated) {
            try? FileManager.default.removeItem(at: url)
            let w = try AVAssetWriter(outputURL: url, fileType: .mp4)
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height), AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 9_000_000]])
            input.expectsMediaDataInRealTime = false
            let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height)])
            w.add(input)
            guard w.startWriting() else { throw w.error ?? Failure() }
            w.startSession(atSourceTime: .zero)
            let total = list.reduce(0) { $0 + Int($1.seconds * Double(fps)) }
            var n = 0
            for s in list {
                let count = Int(s.seconds * Double(fps))
                for f in 0..<count {
                    try Task.checkCancellation()
                    while !input.isReadyForMoreMediaData { if w.status == .failed { throw w.error ?? Failure() }; try await Task.sleep(for: .milliseconds(4)) }
                    try autoreleasepool {
                        var buffer: CVPixelBuffer?
                        guard let pool = ad.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let b = buffer else { throw Failure() }
                        CVPixelBufferLockBaseAddress(b, [])
                        defer { CVPixelBufferUnlockBaseAddress(b, []) }
                        guard let g = CGContext(data: CVPixelBufferGetBaseAddress(b), width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { throw Failure() }
                        g.translateBy(x: 0, y: size.height); g.scaleBy(x: 1, y: -1)
                        UIGraphicsPushContext(g)
                        frame(s, Double(f) / Double(max(1, count - 1)), t, marks, g)
                        UIGraphicsPopContext()
                        guard ad.append(b, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: CMTimeScale(fps))) else { throw w.error ?? Failure() }
                    }
                    n += 1
                    if n % 15 == 0 { let p = Double(n) / Double(total); await progress(p) }
                }
            }
            input.markAsFinished()
            await w.finishWriting()
            guard w.status == .completed else { throw w.error ?? Failure() }
            return url
        }.value
    }

    private static func ease(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }

    private static func text(_ s: String, _ y: CGFloat, _ size: CGFloat, _ weight: UIFont.Weight = .bold, alpha: CGFloat = 1, lines: CGFloat = 600) {
        let p = NSMutableParagraphStyle(); p.lineSpacing = 6
        let sh = NSShadow(); sh.shadowColor = UIColor.black.withAlphaComponent(0.55 * alpha); sh.shadowBlurRadius = 18
        (s as NSString).draw(with: CGRect(x: 80, y: y, width: Self.size.width - 160, height: lines), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: UIColor.white.withAlphaComponent(alpha), .paragraphStyle: p, .shadow: sh], context: nil)
    }

    private static func frame(_ s: Scene, _ k: Double, _ t: Trip, _ marks: [String: Mark], _ g: CGContext) {
        let r = CGRect(origin: .zero, size: size)
        g.setFillColor(UIColor(red: 0.03, green: 0.05, blue: 0.13, alpha: 1).cgColor); g.fill(r)
        switch s {
        case .globe:
            let e = ease(min(1, k / 0.85))
            Globe.draw(g, center: CGPoint(x: size.width / 2, y: size.height * 0.5), r: 430 * (1 + e * 2.2), look: .init(lat: 15 + (t.center.lat - 15) * e, lon: t.center.lon - 110 * (1 - e)), marks: marks, pin: t.center)
            text(t.title, 190, 120, .heavy, alpha: min(1, k * 4))
            text(RuDate.range(t), 340, 50, .semibold, alpha: min(1, k * 4))
        case .day(let image, let pts, let title, let names, let color):
            image.draw(in: r)
            let path = UIBezierPath()
            let e = ease(min(1, k / 0.75)) * Double(max(1, pts.count - 1))
            for (i, p) in pts.enumerated() {
                if i == 0 { path.move(to: p); continue }
                guard e > Double(i - 1) else { break }
                let part = min(1, e - Double(i - 1)), a = pts[i - 1]
                path.addLine(to: CGPoint(x: a.x + (p.x - a.x) * part, y: a.y + (p.y - a.y) * part))
            }
            path.lineCapStyle = .round; path.lineJoinStyle = .round
            UIColor.white.setStroke(); path.lineWidth = 22; path.stroke()
            color.setStroke(); path.lineWidth = 13; path.stroke()
            for (i, p) in pts.enumerated() where e >= Double(i) - 0.02 {
                UIColor.white.setFill(); UIBezierPath(ovalIn: CGRect(x: p.x - 30, y: p.y - 30, width: 60, height: 60)).fill()
                color.setFill(); UIBezierPath(ovalIn: CGRect(x: p.x - 22, y: p.y - 22, width: 44, height: 44)).fill()
            }
            shade(g, top: true); shade(g, top: false)
            text(title, 170, 110, .heavy)
            text(names, 1400, 52, .semibold, lines: 330)
        case .photo(let image, let title):
            let z = 1.04 + 0.08 * k, f = max(size.width / image.size.width, size.height / image.size.height) * z
            let w = image.size.width * f, h = image.size.height * f
            image.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
            shade(g, top: false)
            text(title, 1520, 68, .bold, lines: 260)
        case .end:
            Globe.draw(g, center: CGPoint(x: size.width / 2, y: size.height * 0.52), r: 430, look: .init(lat: t.center.lat * 0.7, lon: t.center.lon + 25 * k), marks: marks, pin: t.center)
            let places = Set(t.days.indices.flatMap { t.items($0) }.map(\.place.id)).count
            text("\(Fmt.plural(t.days.count, L("день"), L("дня"), L("дней"))), \(Fmt.plural(places, L("место"), L("места"), L("мест")))", 190, 84, .heavy)
            text(L("Список мест в описании"), 1560, 56, .semibold)
        }
    }

    private static func shade(_ g: CGContext, top: Bool) {
        let c = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [UIColor.black.withAlphaComponent(0.65).cgColor, UIColor.clear.cgColor] as CFArray, locations: [0, 1])!
        g.drawLinearGradient(c, start: CGPoint(x: 0, y: top ? 0 : size.height), end: CGPoint(x: 0, y: top ? 460 : size.height - 760), options: [])
    }

    private static func map(_ items: [Item]) async throws -> (UIImage, [CGPoint]) {
        var r = MKMapRect.null
        for e in items { let p = MKMapPoint(e.place.coord.cl); r = r.union(MKMapRect(x: p.x, y: p.y, width: 1, height: 1)) }
        let pad = max(r.width, r.height, 6000) * 0.35
        let o = MKMapSnapshotter.Options()
        o.mapRect = r.insetBy(dx: -pad, dy: -pad * 1.4)
        o.size = CGSize(width: size.width / 2, height: size.height / 2)
        o.traitCollection = UITraitCollection { $0.displayScale = 2; $0.userInterfaceStyle = .dark }
        o.preferredConfiguration = { let c = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted); c.pointOfInterestFilter = .excludingAll; return c }()
        let s = try await MKMapSnapshotter(options: o).start()
        return (s.image, items.map { let p = s.point(for: $0.place.coord.cl); return CGPoint(x: p.x * 2, y: p.y * 2) })
    }
}
