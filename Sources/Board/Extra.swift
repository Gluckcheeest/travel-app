#if os(iOS)
import SwiftUI

extension Color {
    fileprivate init(ink h: UInt32) { self.init(red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255) }
}

/// Штамп для виджета: та же форма, цвет и наклон, что в паспорте.
struct SealView: View {
    var seal: Brief.Seal
    var body: some View {
        let seed = seal.code.unicodeScalars.reduce(7) { $0 * 31 + Int($1.value) }
        let ink = Color(ink: [0x1F4E9E, 0x9A2340, 0x1E6B45, 0x5A3591, 0x8A4B10][seed % 5]), r: CGFloat = [7, 36, 18][seed / 5 % 3]
        VStack(spacing: 2) {
            Text(seal.name.uppercased()).font(.face(11, .heavy)).lineLimit(2).minimumScaleFactor(0.55).multilineTextAlignment(.center)
            if let d = seal.date { Text(d).font(.system(size: 9.5, weight: .bold, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.7) }
            Text(seal.code).font(.system(size: 9.5, weight: .semibold, design: .monospaced))
        }
        .foregroundStyle(ink).padding(9).frame(width: 92, height: 72)
        .overlay { RoundedRectangle(cornerRadius: r).strokeBorder(ink, lineWidth: 2.2); RoundedRectangle(cornerRadius: max(2, r - 4)).strokeBorder(ink.opacity(0.55), lineWidth: 0.8).padding(4) }
        .rotationEffect(.degrees(Double(seed % 13) - 6)).opacity(0.9)
    }
}

/// Последние штампы на бумаге паспорта.
struct SealsBoard: View {
    static let paper = LinearGradient(colors: [Color(ink: 0xF7F3E6), Color(ink: 0xE2EDE2)], startPoint: .topLeading, endPoint: .bottomTrailing)
    var brief: Brief?
    var wide: Bool
    var body: some View {
        let l = brief?.seals ?? [], text = Color(ink: 0x14342A)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 5) { Text("\(brief?.countries ?? 0)").font(.face(26, .bold)).monospacedDigit(); Text(L("в паспорте")).font(.face(12, .medium)).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7); Spacer(minLength: 0) }
            Spacer(minLength: 4)
            if l.isEmpty { Text(L("Отметь первую страну, и здесь появится штамп")).font(.face(12)).opacity(0.7) } else {
                HStack(spacing: 10) { ForEach(l.prefix(wide ? 3 : 1), id: \.code) { SealView(seal: $0) } }.frame(maxWidth: .infinity)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(text)
    }
}

/// Сколько дней ещё можно оставаться.
struct LimitsBoard: View {
    var brief: Brief?
    var now: Date
    var wide: Bool
    static func tint(_ n: Int, _ total: Int) -> Color { n == 0 ? Color(ink: 0xD93A55) : n <= min(14, total / 4) ? Color(ink: 0xE08A1E) : Color(ink: 0x1F9D6B) }
    var body: some View {
        let l = brief?.limits ?? []
        if l.isEmpty {
            VStack(alignment: .leading, spacing: 4) { Image(systemName: "hourglass").font(.title2).foregroundStyle(Tone.accent); Spacer(minLength: 0); Text(L("Дни по странам")).font(.face(15, .bold)); Text(L("Добавь срок в приложении")).font(.face(12)).foregroundStyle(Tone.mut) }.foregroundStyle(Tone.ink).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else if wide {
            HStack(spacing: 14) { ForEach(Array(l.prefix(3)), id: \.self) { one($0, 74).frame(maxWidth: .infinity) } }.frame(maxHeight: .infinity)
        } else { one(l[0], 86).frame(maxWidth: .infinity, maxHeight: .infinity) }
    }
    private func one(_ x: Brief.Limit, _ size: CGFloat) -> some View {
        let n = brief?.left(x, now) ?? 0
        return VStack(spacing: 7) {
            ZStack {
                Circle().stroke(Tone.fill, lineWidth: 8)
                Circle().trim(from: 0, to: min(1, Double(n) / Double(max(1, x.total)))).stroke(Self.tint(n, x.total), style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: -2) { Text("\(n)").font(.face(size * 0.34, .bold)).monospacedDigit().contentTransition(.numericText()); Text(x.flag).font(.system(size: size * 0.18)) }
            }
            .frame(width: size, height: size)
            VStack(spacing: 0) {
                Text(x.title).font(.face(12.5, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                if x.inside, let l = x.last { Text(L("до \(l)")).font(.face(10.5)).foregroundStyle(Tone.mut).lineLimit(1).minimumScaleFactor(0.6) }
            }
        }
        .foregroundStyle(Tone.ink)
    }
}

/// До поездки: крупное число и куда.
struct WaitBoard: View {
    var brief: Brief?
    var now: Date
    var wide: Bool
    var body: some View {
        let n = brief?.wait(now)
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                HStack { Text(brief?.next?.flag ?? "").font(.system(size: 22)); Spacer(minLength: 0); if !wide { Image(systemName: "airplane.departure").font(.system(size: 15, weight: .semibold)).foregroundStyle(Tone.accent) } }
                Spacer(minLength: 2)
                if let n, let x = brief?.next {
                    if n > 0 { Text("\(n)").font(.face(50, .bold)).tracking(-2).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6); Text(String(Cue.days(n).drop { $0 != " " }.dropFirst()) + " " + L("до поездки")).font(.face(12, .medium)).foregroundStyle(Tone.mut) } else { Text(L("Пора!")).font(.face(34, .bold)) }
                    if !wide { Text(x.title).font(.face(14, .bold)).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 3) }
                } else { Text(L("Куда дальше?")).font(.face(20, .bold)); Text(L("Создай поездку, и начнётся отсчёт")).font(.face(12)).foregroundStyle(Tone.mut) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if wide, let x = brief?.next {
                VStack(alignment: .leading, spacing: 3) {
                    Image(systemName: "airplane.departure").font(.system(size: 17, weight: .semibold)).foregroundStyle(Tone.accent); Spacer(minLength: 0)
                    Text(x.title).font(.face(19, .bold)).tracking(-0.4).lineLimit(2).minimumScaleFactor(0.7)
                    Text(x.dates).font(.face(12)).foregroundStyle(Tone.mut).lineLimit(2)
                }
                .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).background(Tone.fill, in: .rect(cornerRadius: 16, style: .continuous))
            }
        }
        .foregroundStyle(Tone.ink)
    }
}
#endif
