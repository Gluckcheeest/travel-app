import SwiftUI

/// Значок вещи: свой рисунок там, где у Apple нет подходящего.
struct Glyph: View {
    var name: String
    var size: CGFloat = 20
    var body: some View {
        if let d = Self.paths[name] {
            Drawn(d: d).fill().overlay { Drawn(d: d).stroke(style: StrokeStyle(lineWidth: size / 18, lineJoin: .round)) }.frame(width: size, height: size)
        } else {
            Image(systemName: name).resizable().scaledToFit().frame(width: size * 0.92, height: size * 0.92).frame(width: size, height: size)
        }
    }

    struct Drawn: Shape {
        var d: String
        func path(in r: CGRect) -> Path {
            var p = Path(), n: [CGFloat] = [], op: Character = "M"
            let k = min(r.width, r.height) / 24, ox = r.midX - 12 * k, oy = r.midY - 12 * k
            func at(_ i: Int) -> CGPoint { CGPoint(x: ox + n[i] * k, y: oy + n[i + 1] * k) }
            func flush() {
                switch op {
                case "M" where n.count >= 2: p.move(to: at(0))
                case "L" where n.count >= 2: p.addLine(to: at(0))
                case "C": var i = 0; while i + 5 < n.count { p.addCurve(to: at(i + 4), control1: at(i), control2: at(i + 2)); i += 6 }
                case "Z": p.closeSubpath()
                default: break
                }
                n = []
            }
            for w in d.split(separator: " ") {
                if let f = w.first, f.isLetter { flush(); op = f; if let v = Double(w.dropFirst()) { n.append(v) } } else if let v = Double(w) { n.append(v) }
            }
            flush()
            return p
        }
    }

    private static let paths: [String: String] = [
        "tee": "M8 3 L4 5 L1.5 10 L5 12 L6.5 10.5 L6.5 21 L17.5 21 L17.5 10.5 L19 12 L22.5 10 L20 5 L16 3 C15 5.6 9 5.6 8 3 Z",
        "pants": "M6 2.5 L18 2.5 L19.5 21.5 L13.8 21.5 L12 9 L10.2 21.5 L4.5 21.5 Z",
        "shorts": "M5 5 L19 5 L21 18 L13.6 18.8 L12 11.5 L10.4 18.8 L3 18 Z",
        "briefs": "M2.5 6 L21.5 6 L21 11 C17 11.5 14.6 14.5 14 18.5 L10 18.5 C9.4 14.5 7 11.5 3 11 Z",
        "socks": "M8 2.5 L15.5 2.5 L15.5 12.5 L20 16 C22 18 20.5 21.5 17.5 21.5 C14 21.5 8 17.5 8 13.5 Z",
        "hoodie": "M8.5 4 C8.5 1.5 15.5 1.5 15.5 4 L19.5 6 L22.5 18.5 L19 19.5 L17.5 13.5 L17.5 21.5 L6.5 21.5 L6.5 13.5 L5 19.5 L1.5 18.5 L4.5 6 Z",
        "coat": "M9 2.5 L4.5 5 L2 17 L5.4 18 L6.5 13 L6.5 22 L11.3 22 L11.3 8 Z M15 2.5 L19.5 5 L22 17 L18.6 18 L17.5 13 L17.5 22 L12.7 22 L12.7 8 Z",
        "beanie": "M12 2 C13.6 2 14.5 3.2 14 4.6 C18 5.6 20 9.5 20 14 L4 14 C4 9.5 6 5.6 10 4.6 C9.5 3.2 10.4 2 12 2 Z M3 16 L21 16 L21 20.5 L3 20.5 Z",
        "cap": "M3 15 C3 8.5 7 5 11.5 5 C16.5 5 19 8.8 19 13 C21 13.6 22.6 14.8 23 16.6 C19 15.4 14 15.6 11 17 C8 17.6 5 17 3 15 Z",
        "swim": "M7 3 L9 3 C9 8 15 8 15 3 L17 3 C16.6 8 17.5 10 18.5 13.5 C15.5 14.5 13.8 17.5 13.4 21 L10.6 21 C10.2 17.5 8.5 14.5 5.5 13.5 C6.5 10 7.4 8 7 3 Z",
        "flip": "M6 3 C9 3 10.6 6 10.2 10 C10 13 10.4 15 10 18 C9.6 21.4 4.6 21.4 4 18 C3.4 14 2.6 12 2.6 9 C2.6 5.5 3.6 3 6 3 Z M18 3 C20.4 3 21.4 5.5 21.4 9 C21.4 12 20.6 14 20 18 C19.4 21.4 14.4 21.4 14 18 C13.6 15 14 13 13.8 10 C13.4 6 15 3 18 3 Z",
        "shoe": "M3 7 C5 8.6 7.4 8.4 9 6.5 L15 12.5 C17.5 14 21.5 13.5 22.5 16 L22.5 19.5 L2 19.5 L2 9 Z",
        "tube": "M7 2.5 L17 2.5 L16 17 L8 17 Z M9 18.5 L15 18.5 L15 21.5 L9 21.5 Z",
        "brush": "M3 19 L15 7 L17.5 9.5 L5.5 21.5 Z M15 4 L17 2 L22 7 L20 9 Z",
        "bottle": "M10 2 L14 2 L14 5 L10 5 Z M8.5 6.5 L15.5 6.5 L17 10 L17 21.5 L7 21.5 L7 10 Z",
        "tripod": "M9 2.5 L15 2.5 L15 7 L13.4 7 L13.4 10 L19 21.5 L16.4 21.5 L12 13 L7.6 21.5 L5 21.5 L10.6 10 L10.6 7 L9 7 Z",
        "dress": "M8 2.5 L9.6 2.5 C10 5 14 5 14.4 2.5 L16 2.5 L16.4 6.5 L14.8 10.5 L20 21.5 L4 21.5 L9.2 10.5 L7.6 6.5 Z",
        "thermal": "M8 2.5 C9 4.6 15 4.6 16 2.5 L19 4 L21.5 16.5 L18.6 17.2 L17 10 L17 21.5 L7 21.5 L7 10 L5.4 17.2 L2.5 16.5 L5 4 Z",
        "towel": "M4 3 L20 3 L20 6 L4 6 Z M5.5 7.5 L18.5 7.5 L18.5 18.5 L5.5 18.5 Z M5.5 20 L18.5 20 L18.5 21.5 L5.5 21.5 Z",
        "scarf": "M6 3 C9 6 15 6 18 3 L20.5 7 C16 11 8 11 3.5 7 Z M12 11 L17 10.4 L18.5 21.5 L13 21.5 Z",
        "bank": "M7.5 2 L16.5 2 C18 2 19 3 19 4.5 L19 19.5 C19 21 18 22 16.5 22 L7.5 22 C6 22 5 21 5 19.5 L5 4.5 C5 3 6 2 7.5 2 Z",
        "bowl": "M2 9 L22 9 L19 19 C18.7 20 18 20.5 17 20.5 L7 20.5 C6 20.5 5.3 20 5 19 Z"
    ]
}
