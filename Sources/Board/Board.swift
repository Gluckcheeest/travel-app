import SwiftUI

/// Цвета вне приложения: те же, что внутри. Часы всегда тёмные.
enum Tone {
    private static func rgb(_ h: UInt32) -> (Double, Double, Double) { (Double(h >> 16 & 255) / 255, Double(h >> 8 & 255) / 255, Double(h & 255) / 255) }
    private static func mix(_ light: UInt32, _ dark: UInt32, _ a: Double = 1, _ b: Double = 1) -> Color {
        #if os(watchOS)
        let c = rgb(dark); return Color(red: c.0, green: c.1, blue: c.2).opacity(b)
        #else
        return Color(UIColor { t in let on = t.userInterfaceStyle == .dark, c = rgb(on ? dark : light); return UIColor(red: c.0, green: c.1, blue: c.2, alpha: on ? b : a) })
        #endif
    }
    static let ink = mix(0x161618, 0xF5F5F6)
    static let mut = mix(0x6A6B70, 0xA1A2A8)
    static let card = mix(0xFFFFFF, 0x1C1C1F)
    static let fill = mix(0x000000, 0xFFFFFF, 0.06, 0.12)
    static let solid = mix(0x161618, 0xF5F5F6)
    static let onSolid = mix(0xFFFFFF, 0x161618)
    static let accent = mix(0xEB4E1F, 0xFF6B3D)
    /// Экран блокировки: графит в обеих темах, поверх обоев читается всегда.
    static let night = Color(red: 0.11, green: 0.11, blue: 0.122)
    static let glow = Color(red: 1, green: 0.42, blue: 0.24)
}

/// Что сказать прямо сейчас: одна крупная строка и к чему она относится.
struct Cue: Equatable {
    var icon = "suitcase.rolling.fill"
    var label: String
    var big: String
    var name = ""
    /// До этого момента идёт обратный отсчёт.
    var until: Date?
    var hurry = false

    init(_ g: Glance?, at now: Date) {
        guard let g else { label = "Daleko"; big = L("Куда дальше?"); name = L("Создай поездку, и план появится здесь"); return }
        label = ""; big = ""
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: g.tz) ?? .current
        func out(_ s: Glance.Stop) {
            icon = s.icon; name = s.name
            let far = !cal.isDate(s.leave, inSameDayAs: now)
            label = far ? L("Завтра в") : s.leg.isEmpty ? L("Начало в") : L("Выходи в")
            big = g.time(s.leave); until = far ? nil : s.leave
        }
        switch g.state(at: now) {
        case .before(let d):
            let n = max(1, cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: d)).day ?? 1)
            label = L("До поездки"); big = Self.days(n); name = g.trip
        case .go(let s): icon = s.icon; label = L("Пора выходить"); big = g.time(s.start); name = s.name; until = s.start; hurry = true
        case .wait(let s): out(s)
        case .stay(let c, let n): if let n { out(n) } else { icon = c.icon; label = L("Ты здесь до"); big = g.time(c.end); name = c.name; until = c.end }
        case .done: icon = "moon.stars.fill"; label = g.trip; big = L("На сегодня всё")
        }
    }
    static func days(_ n: Int) -> String {
        if Lang.en { return n == 1 ? "1 day" : "\(n) days" }
        let x = n % 100, y = n % 10
        return "\(n) " + ((11...14).contains(x) ? "дней" : y == 1 ? "день" : (2...4).contains(y) ? "дня" : "дней")
    }
}

extension Glance {
    /// Остановки того дня, о котором сейчас речь: сегодня, а поздно вечером уже завтра.
    func today(_ now: Date) -> [Stop] {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: tz) ?? .current
        guard let x = stops.first(where: { $0.end > now }) ?? stops.last else { return [] }
        return stops.filter { cal.isDate($0.start, inSameDayAs: x.start) }
    }
    /// Сколько пройдено, в остановках: 2 значит «на второй», 2.5 значит «в пути к третьей».
    func passed(_ day: [Stop], _ now: Date) -> Double {
        let n = day.filter { $0.start <= now }.count
        if n < day.count, now >= day[n].leave, n > 0 { return Double(n) + 0.5 }
        return Double(n)
    }
}

/// Нить дня: пройденное цветное, следующая остановка кольцом.
struct DayThread: View {
    var count: Int
    var passed: Double
    var accent = Tone.accent
    var rest = Tone.fill
    var back = Tone.card
    var body: some View {
        GeometryReader { g in
            let n = max(count, 1), r = 4.5, w = g.size.width - r * 2, mid = g.size.height / 2
            let at = { (i: Int) in CGPoint(x: r + (n == 1 ? 0 : w * CGFloat(i) / CGFloat(n - 1)), y: mid + (i % 2 == 0 ? 2.5 : -2.5)) }
            let line = Path { p in
                p.move(to: at(0))
                for i in 1..<max(n, 2) where i < n { let a = at(i - 1), b = at(i), m = (a.x + b.x) / 2; p.addCurve(to: b, control1: CGPoint(x: m, y: a.y), control2: CGPoint(x: m, y: b.y)) }
            }
            let part = n < 2 ? 0 : min(1, max(0, (passed - 1) / Double(n - 1)))
            ZStack {
                line.stroke(rest, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                line.trimmedPath(from: 0, to: part).stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                ForEach(0..<n, id: \.self) { i in
                    let next = i == Int(passed)
                    Circle().fill(Double(i) < passed.rounded(.down) ? accent : back).overlay { Circle().strokeBorder(Double(i) < passed.rounded(.down) || next ? accent : rest, lineWidth: 2.2) }
                        .frame(width: next ? 9 : 7, height: next ? 9 : 7).position(at(i))
                }
            }
        }
        .frame(height: 14).accessibilityHidden(true)
    }
}

/// Живой отсчёт одной строкой.
struct Left: View {
    var cue: Cue
    var now: Date
    var body: some View {
        if let u = cue.until, u > now {
            HStack(spacing: 4) { Text(cue.hurry ? L("осталось") : L("через")); Text(timerInterval: now...u, countsDown: true).monospacedDigit().multilineTextAlignment(.leading) }.lineLimit(1)
        }
    }
}

/// Главная часть любого виджета: подпись, крупное время, место.
struct CueView: View {
    var cue: Cue
    var now: Date
    var size: CGFloat = 34
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(cue.label).font(.caption.weight(.medium)).foregroundStyle(cue.hurry ? Tone.accent : Tone.mut).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                Image(systemName: cue.icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(Tone.accent)
            }
            Text(cue.big).font(.face(size, .semibold)).tracking(-size / 26).foregroundStyle(Tone.ink).lineLimit(cue.until == nil ? 2 : 1).minimumScaleFactor(0.55).padding(.top, 1)
            Left(cue: cue, now: now).font(.caption).foregroundStyle(Tone.mut)
            Spacer(minLength: 4)
            Text(cue.name).font(.footnote.weight(.semibold)).foregroundStyle(Tone.ink).lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if os(iOS)
/// Виджеты на экран «Домой». Рисуются одним кодом и в виджете, и на странице «Виджеты» в приложении.
struct BoardView: View {
    enum Size: CaseIterable { case small, medium, large }
    var size: Size
    var glance: Glance?
    var now: Date
    static func link(_ s: String) -> URL { URL(string: "daleko://open/\(s)")! }

    var body: some View {
        let cue = Cue(glance, at: now), day = glance?.today(now) ?? [], p = glance?.passed(day, now) ?? 0
        switch size {
        case .small:
            VStack(alignment: .leading, spacing: 8) { CueView(cue: cue, now: now); if day.count > 1 { DayThread(count: day.count, passed: p) } }
        case .medium:
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 8) { CueView(cue: cue, now: now); if day.count > 1 { DayThread(count: day.count, passed: p) } }
                VStack(alignment: .leading, spacing: 0) {
                    if let g = glance, !day.isEmpty { rows(g, Array(day.filter { $0.start > now }.dropFirst().prefix(3))) }
                    Spacer(minLength: 0)
                    foot
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .large:
            VStack(alignment: .leading, spacing: 10) {
                CueView(cue: cue, now: now, size: 42).frame(height: 118)
                if day.count > 1 { DayThread(count: day.count, passed: p) }
                if let g = glance { rows(g, window(day), high: 28) }
                Spacer(minLength: 0)
                foot
            }
        }
    }
    /// Шесть строк вокруг текущей.
    private func window(_ d: [Glance.Stop]) -> [Glance.Stop] {
        let i = max(0, min((d.firstIndex { $0.end > now } ?? 0) - 1, d.count - 6)); return Array(d.dropFirst(i).prefix(6))
    }
    private func rows(_ g: Glance, _ l: [Glance.Stop], high: CGFloat = 23) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if l.isEmpty { Text(L("Дальше свободно")).font(.caption).foregroundStyle(Tone.mut).frame(height: high) }
            ForEach(l) { s in
                HStack(spacing: 8) {
                    Text(g.time(s.start)).font(.caption.weight(.semibold)).monospacedDigit().fixedSize()
                    Text(s.name).font(.caption).lineLimit(1)
                    Spacer(minLength: 0)
                    if size == .large { Image(systemName: s.icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(Tone.mut) }
                }
                .foregroundStyle(Tone.ink).opacity(s.end <= now ? 0.4 : 1).frame(height: high)
            }
        }
    }
    private var foot: some View {
        HStack(spacing: 6) {
            if let m = glance?.money { Text(m).font(.caption2.weight(.medium)).foregroundStyle(Tone.mut).lineLimit(2).minimumScaleFactor(0.8) }
            Spacer(minLength: 0)
            if glance != nil {
                Link(destination: Self.link("receipt")) { Image(systemName: "doc.text.viewfinder").font(.system(size: 13, weight: .semibold)).foregroundStyle(Tone.ink).frame(width: 32, height: 32).background(Tone.fill, in: .circle) }.accessibilityLabel(L("По чеку"))
                Link(destination: Self.link("expense")) { Image(systemName: "plus").font(.system(size: 14, weight: .bold)).foregroundStyle(Tone.onSolid).frame(width: 32, height: 32).background(Tone.solid, in: .circle) }.accessibilityLabel(L("Трата"))
            }
        }
    }
}

/// Полоса на экране блокировки: куда, когда и сколько осталось.
struct LiveView: View {
    var state: TripActivity.ContentState
    var stale = false
    var now = Date()
    var body: some View {
        let s = state.stop, go = now >= s.leave, to = go ? s.start : s.leave
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) { Image(systemName: s.icon).foregroundStyle(Tone.glow); Text(state.time + (s.leg.isEmpty ? "" : ", " + s.leg)).lineLimit(1) }.font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.7))
                    Text(s.name).font(.title3.weight(.semibold)).tracking(-0.4).lineLimit(2).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(stale ? L("Дальше") : go ? L("Пора выходить") : L("Выходи через")).font(.caption.weight(.medium)).foregroundStyle(go && !stale ? Tone.glow : .white.opacity(0.7))
                    if stale || to <= now { Text(L("в плане")).font(.title3.weight(.semibold)) } else { Text(timerInterval: now...to, countsDown: true).font(.face(28, .semibold)).monospacedDigit().multilineTextAlignment(.trailing).frame(width: 112, alignment: .trailing) }
                }
            }
            ProgressView(timerInterval: s.leave.addingTimeInterval(-3600)...s.leave, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }.tint(Tone.glow)
            if let t = state.then { Text(L("Потом: \(t)")).font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }
        }
        .foregroundStyle(.white)
    }
}
#endif
