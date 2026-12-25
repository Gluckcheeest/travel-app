import SwiftUI

/// Глобус рисуется кодом, поэтому тот же рисунок идёт и на экран, и в ролик.
enum Globe {
    struct Look: Equatable { var lat = 38.0; var lon = 15.0; var zoom = 1.0 }

    static func color(_ m: Mark?) -> CGColor {
        let c: Color = switch m { case .been: Color(hex: 0xFF9D2E); case .plan: Color(hex: 0x3D9BFF); case .dream: Color(hex: 0xF06CA0); case nil: Color(hex: 0x4C6C96) }
        return UIColor(c).cgColor
    }

    static func project(_ c: Coord, _ l: Look, center: CGPoint, r: CGFloat) -> (p: CGPoint, front: Bool) {
        let k = Double.pi / 180, a = c.lat * k, a0 = l.lat * k, d = (c.lon - l.lon) * k
        let sa = sin(a), ca = cos(a), s0 = sin(a0), c0 = cos(a0), cd = cos(d)
        var x: Double = ca * sin(d)
        var y: Double = c0 * sa
        y -= s0 * ca * cd
        var z: Double = s0 * sa
        z += c0 * ca * cd
        let front = z > 0
        if !front { let n: Double = max(0.0001, (x * x + y * y).squareRoot()); x /= n; y /= n }
        return (CGPoint(x: center.x + x * r, y: center.y - y * r), front)
    }

    static func coord(_ p: CGPoint, _ l: Look, center: CGPoint, r: CGFloat) -> Coord? {
        let x = (p.x - center.x) / r, y = (center.y - p.y) / r, rho = sqrt(x * x + y * y)
        guard rho < 1 else { return nil }
        let c = asin(rho), k = Double.pi / 180, a0 = l.lat * k
        let sc: Double = sin(c), cc: Double = cos(c), s0: Double = sin(a0), c0: Double = cos(a0)
        let up: Double = rho < 0.0001 ? 0 : Double(y) * sc * c0 / Double(rho)
        let lat: Double = rho < 0.0001 ? a0 : asin(cc * s0 + up)
        let down: Double = Double(rho) * cc * c0 - Double(y) * sc * s0
        let lon: Double = l.lon * k + atan2(Double(x) * sc, down)
        var deg = lon / k
        while deg > 180 { deg -= 360 }
        while deg < -180 { deg += 360 }
        return Coord(lat: lat / k, lon: deg)
    }

    static func draw(_ g: CGContext, center: CGPoint, r: CGFloat, look l: Look, marks: [String: Mark], pin: Coord? = nil) {
        let disc = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        func gradient(_ a: UIColor, _ b: UIColor) -> CGGradient { CGGradient(colorsSpace: space, colors: [a.cgColor, b.cgColor] as CFArray, locations: [0, 1])! }
        g.drawRadialGradient(gradient(UIColor(red: 0.35, green: 0.62, blue: 1, alpha: 0.35), UIColor(red: 0.35, green: 0.62, blue: 1, alpha: 0)), startCenter: center, startRadius: r * 0.97, endCenter: center, endRadius: r * 1.13, options: [])
        g.saveGState()
        g.addEllipse(in: disc); g.clip()
        g.drawRadialGradient(gradient(UIColor(red: 0.13, green: 0.31, blue: 0.58, alpha: 1), UIColor(red: 0.04, green: 0.11, blue: 0.27, alpha: 1)), startCenter: CGPoint(x: center.x - r * 0.3, y: center.y - r * 0.35), startRadius: 0, endCenter: center, endRadius: r * 1.05, options: .drawsAfterEndLocation)
        g.setLineWidth(max(0.5, r / 420)); g.setLineJoin(.round)
        g.setStrokeColor(UIColor(red: 0.05, green: 0.12, blue: 0.27, alpha: 1).cgColor)
        for c in Atlas.countries {
            let m = marks[c.i]
            g.setFillColor(color(m))
            for p in c.p {
                let path = CGMutablePath()
                var any = false
                for i in stride(from: 0, to: p.count - 1, by: 2) {
                    let q = project(Coord(lat: p[i + 1], lon: p[i]), l, center: center, r: r)
                    any = any || q.front
                    if i == 0 { path.move(to: q.p) } else { path.addLine(to: q.p) }
                }
                guard any else { continue }
                path.closeSubpath()
                g.addPath(path); g.drawPath(using: .fillStroke)
            }
            // Маленькие страны без контура видны точкой, если отмечены.
            if c.p.isEmpty, m != nil {
                let q = project(c.coord, l, center: center, r: r)
                if q.front { let s = max(5, r / 45); g.fillEllipse(in: CGRect(x: q.p.x - s / 2, y: q.p.y - s / 2, width: s, height: s)) }
            }
        }
        g.drawRadialGradient(gradient(.clear, UIColor(red: 0.01, green: 0.03, blue: 0.1, alpha: 0.55)), startCenter: CGPoint(x: center.x - r * 0.25, y: center.y - r * 0.3), startRadius: r * 0.6, endCenter: center, endRadius: r * 1.1, options: [])
        g.restoreGState()
        if let pin {
            let q = project(pin, l, center: center, r: r)
            if q.front {
                let s = max(12, r / 16)
                g.setFillColor(UIColor.white.cgColor); g.fillEllipse(in: CGRect(x: q.p.x - s / 2, y: q.p.y - s / 2, width: s, height: s))
                g.setFillColor(UIColor(red: 0.91, green: 0.31, blue: 0.12, alpha: 1).cgColor); g.fillEllipse(in: CGRect(x: q.p.x - s * 0.34, y: q.p.y - s * 0.34, width: s * 0.68, height: s * 0.68))
            }
        }
    }
}

private struct GlobeCanvas: View, Animatable {
    var look: Globe.Look
    var marks: [String: Mark]
    var center: CGPoint
    var radius: CGFloat
    var pin: Coord?
    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(look.lat, .init(look.lon, look.zoom)) }
        set { look.lat = newValue.first; look.lon = newValue.second.first; look.zoom = newValue.second.second }
    }
    var body: some View { Canvas { c, _ in c.withCGContext { Globe.draw($0, center: center, r: radius * look.zoom, look: look, marks: marks, pin: pin) } } }
}

struct GlobeScreen: View {
    var trip: Trip
    var bottom: CGFloat
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var from: Globe.Look?
    @State private var pinch: Double?

    var body: some View {
        GeometryReader { g in
            let free = g.size.height - bottom
            let center = CGPoint(x: g.size.width / 2, y: 66 + (free - 40) / 2)
            let r = min(g.size.width * 0.44, (free - 96) / 2)
            ZStack {
                RadialGradient(colors: [Color(hex: 0x1B2C57), Color(hex: 0x070B1C)], center: .top, startRadius: 0, endRadius: g.size.height * 0.8)
                GlobeCanvas(look: ui.globe, marks: store.world.all(store.trips, today: DayText.text(store.now, tz: .current)), center: center, radius: r, pin: trip.center)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 3)
                .onChanged { v in
                    let s = from ?? ui.globe
                    if from == nil { from = s }
                    ui.globe = turned(s, v.translation, r)
                }
                .onEnded { v in
                    guard let s = from else { return }
                    from = nil
                    withAnimation(calm ? nil : .easeOut(duration: 1.1)) { ui.globe = turned(s, v.predictedEndTranslation, r) }
                })
            .simultaneousGesture(MagnifyGesture().onChanged { v in
                let s = pinch ?? ui.globe.zoom
                if pinch == nil { pinch = s }
                ui.globe.zoom = min(6, max(0.9, s * v.magnification))
            }.onEnded { _ in pinch = nil })
            .simultaneousGesture(SpatialTapGesture().onEnded { v in
                if let c = Globe.coord(v.location, ui.globe, center: center, r: r * ui.globe.zoom), let k = Atlas.country(at: c) { ui.page = .country(k) }
            })
        }
        .ignoresSafeArea()
        .onAppear {
            guard !calm else { ui.globe = .init(lat: trip.center.lat, lon: trip.center.lon); return }
            ui.globe = .init(lat: 10, lon: trip.center.lon - 90, zoom: 0.9)
            withAnimation(.easeOut(duration: 1.5)) { ui.globe = .init(lat: trip.center.lat * 0.8, lon: trip.center.lon, zoom: 1) }
        }
        .accessibilityElement().accessibilityLabel(L("Глобус с отмеченными странами"))
    }

    private func turned(_ s: Globe.Look, _ t: CGSize, _ r: CGFloat) -> Globe.Look {
        let k = 57 / (r * s.zoom)
        return .init(lat: min(80, max(-80, s.lat + t.height * k)), lon: s.lon - t.width * k, zoom: s.zoom)
    }
}
