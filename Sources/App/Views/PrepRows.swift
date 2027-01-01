import SwiftUI

/// Строка подготовки со значением справа. Догадка бледная и со звёздочкой, пока её не подтвердили.
struct PrepLine: View {
    var icon: String
    var title: String
    var value: String?
    var hint: String?
    /// nil: справа меню. Иначе строка раскрывается, стрелка это показывает.
    var open: Bool?
    var body: some View {
        HStack(spacing: 11) {
            Plate(icon: icon, hex: 0x1669C0, size: 34); Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).layoutPriority(1); Spacer(minLength: 6)
            HStack(spacing: 5) {
                if value == nil, hint != nil { Image(systemName: "sparkles").font(.caption2) }
                Text(value ?? hint ?? L("Выбрать")).font(.footnote.weight(value == nil ? .medium : .semibold)).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.8)
                if let open { Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(open ? 180 : 0)) } else { Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .bold)) }
            }
            .foregroundStyle(value == nil ? DS.mut : DS.ink)
        }
        .foregroundStyle(DS.ink).frame(minHeight: 48).contentShape(.rect).accessibilityElement(children: .combine)
    }
}

/// Маленькая кнопка внутри раскрытой строки.
struct Bit: View {
    var title: String
    var icon: String?
    var on = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) { if let icon { Image(systemName: icon).font(.system(size: 10, weight: .bold)) }; Text(title).font(.caption.weight(.semibold)).lineLimit(1) }
                .foregroundStyle(on ? DS.onSolid : DS.ink).padding(.horizontal, 11).frame(height: 30).chipBack(on).contentShape(Rectangle().inset(by: -5))
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Часы работы одной строкой. По нажатию открывается шкала суток: концы тянутся пальцем, визит виден на ней же.
struct HoursRow: View {
    @Binding var opens: Int?
    @Binding var closes: Int?
    var visit: ClosedRange<Int>?
    /// Передвинуть визит на эту минуту.
    var come: (Int) -> Void = { _ in }
    @State private var open = Look.unfold
    private var now: OpenHours? { opens.map { OpenHours(opens: $0, closes: closes ?? 1440) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(DS.move) { if now == nil { set(.usual); open = true } else { open.toggle() } } } label: {
                PrepLine(icon: "clock.fill", title: L("Часы работы"), value: now.map { $0.whole ? L("Круглосуточно") : "\(Fmt.time($0.opens)) – \(Fmt.time($0.closes))" }, open: open && now != nil)
            }
            .buttonStyle(.plain).accessibilityHint(now == nil ? L("План предупредит, если закрыто") : "")
            if open, let h = now {
                VStack(alignment: .leading, spacing: 10) {
                    DayScale(hours: Binding(get: { now ?? h }, set: set), visit: visit)
                    Wrap(gap: 7, line: 8) {
                        if let v = visit, h.clash(v) == .early { Bit(title: L("Прийти к \(Fmt.time(h.opens))"), icon: "arrow.right") { withAnimation(DS.move) { come(h.opens) } } }
                        Bit(title: L("24 часа"), on: h.whole) { withAnimation(DS.move) { set(h.whole ? .usual : .always) } }
                        Bit(title: L("Убрать"), icon: "xmark") { withAnimation(DS.move) { opens = nil; closes = nil; open = false } }
                    }
                }
                .padding(.leading, 45).padding(.top, 2).padding(.bottom, 12).transition(.opacity)
            }
        }
    }
    private func set(_ h: OpenHours) { opens = h.opens; closes = h.closes }
}

/// Сутки чёрточками по полчаса. Светлые: открыто, оранжевые: твой визит.
private struct DayScale: View {
    @Binding var hours: OpenHours
    var visit: ClosedRange<Int>?
    @State private var start: Bool?
    @State private var wide: CGFloat = 1
    var body: some View {
        let a = OpenHours.part(hours.opens), b = hours.whole ? 1 : OpenHours.part(hours.closes), clash = visit.flatMap(hours.clash)
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .leading) {
                Canvas { g, s in
                    let n = 48, step = s.width / CGFloat(n)
                    for i in 0..<n {
                        let p = (Double(i) + 0.5) / Double(n), m = OpenHours.day.lowerBound + i * 30 + 15
                        let inside = hours.whole || (p >= a && p <= b), here = visit?.contains(m) == true
                        let h: CGFloat = here ? 20 : inside ? 14 : 8
                        let r = CGRect(x: step * (CGFloat(i) + 0.5) - 1.25, y: (s.height - h) / 2, width: 2.5, height: h)
                        g.fill(Path(roundedRect: r, cornerRadius: 1.25), with: .color(here ? DS.accent : inside ? DS.ink.opacity(0.75) : DS.grab))
                    }
                }
                .allowsHitTesting(false)
                if !hours.whole { handle(true, a); handle(false, b) }
            }
            .frame(height: 40).contentShape(.rect)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { wide = max(1, $0) }
            .gesture(DragGesture(minimumDistance: 4).onChanged { g in
                // Вертикальное движение остаётся прокрутке страницы.
                if start == nil { guard abs(g.translation.width) >= abs(g.translation.height) else { return }; start = hours.nearStart(g.startLocation.x / wide) }
                var h = hours; h.move(start: start ?? true, to: OpenHours.minute(g.location.x / wide)); if h != hours { hours = h }
            }.onEnded { _ in start = nil })
            HStack(spacing: 0) {
                ForEach([6, 12, 18, 24], id: \.self) { x in
                    Text(Fmt.time(x * 60)).font(.caption2).monospacedDigit().foregroundStyle(DS.mut).fixedSize().frame(width: 0).offset(x: OpenHours.part(x * 60) * wide + (x == 6 ? 4 : 0))
                }
            }
            .frame(height: 13).accessibilityHidden(true)
            if let clash { Text(clash == .early ? L("Ты придёшь раньше открытия") : L("Закроется раньше, чем ты уйдёшь")).font(.caption).foregroundStyle(DS.bad).transition(.opacity) }
        }
        .sensoryFeedback(.selection, trigger: hours).animation(DS.quick, value: clash)
    }
    private func handle(_ first: Bool, _ at: Double) -> some View {
        let live = start == first
        return Capsule().fill(DS.solid).frame(width: 7, height: live ? 36 : 30).overlay { Capsule().strokeBorder(DS.card, lineWidth: 1.5).padding(-1.5) }
            .offset(x: at * wide - 3.5).animation(DS.quick, value: live)
            .accessibilityElement().accessibilityLabel(first ? L("Открывается") : L("Закрывается")).accessibilityValue(Fmt.time(first ? hours.opens : hours.closes))
            .accessibilityAdjustableAction { d in var h = hours; h.move(start: first, to: (first ? h.opens : h.closes) + (d == .increment ? 15 : -15)); hours = h }
    }
}

/// Что взять с собой, одной строкой. Список и своё поле открываются по нажатию.
struct BringRow: View {
    @Binding var bring: [String]
    var hints: [String]
    @State private var open = Look.unfold
    @State private var text = ""
    @FocusState private var typing: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(DS.move) { open.toggle() } } label: { PrepLine(icon: "bag.fill", title: L("Взять с собой"), value: brief(bring), hint: brief(hints), open: open) }.buttonStyle(.plain)
            if open {
                Wrap(gap: 7, line: 8) {
                    ForEach(bring, id: \.self) { x in Bit(title: x, icon: "checkmark", on: true) { withAnimation(DS.quick) { bring.removeAll { $0 == x } } }.accessibilityHint(L("Убрать")) }
                    ForEach(hints.filter { !bring.contains($0) }, id: \.self) { x in Bit(title: x, icon: "plus") { withAnimation(DS.quick) { bring.append(x) } } }
                    HStack(spacing: 4) {
                        TextField(L("Своё"), text: $text).font(.caption.weight(.semibold)).focused($typing).submitLabel(.done).onSubmit(add).accessibilityLabel(L("Добавить своё"))
                        if !text.isEmpty { Button(action: add) { Image(systemName: "arrow.up.circle.fill").font(.callout).contentShape(Rectangle().inset(by: -10)) }.buttonStyle(.plain).accessibilityLabel(L("Добавить")) }
                    }
                    .padding(.leading, 11).padding(.trailing, 7).frame(width: typing || !text.isEmpty ? 150 : 78, height: 30).overlay { Capsule().strokeBorder(DS.grab, style: StrokeStyle(lineWidth: 1, dash: [3, 3])) }.contentShape(.capsule).onTapGesture { typing = true }.animation(DS.quick, value: typing)
                }
                .padding(.leading, 45).padding(.top, 2).padding(.bottom, 12).transition(.opacity)
            }
        }
    }
    private func brief(_ l: [String]) -> String? { l.first.map { l.count > 1 ? "\($0) +\(l.count - 1)" : $0 } }
    private func add() { let s = String(text.trimmingCharacters(in: .whitespaces).prefix(40)); text = ""; if !s.isEmpty, !bring.contains(s) { withAnimation(DS.quick) { bring.append(s) } } }
}

/// Для снимков: строки сразу раскрыты, страница прокручена к ним.
enum Look {
    #if DEBUG
    static var unfold: Bool { ["hours", "dark_hours"].contains(UserDefaults.standard.string(forKey: "shot") ?? "") }
    static var anchor: UnitPoint { ["hours", "hoursrow", "setmaps"].contains(UserDefaults.standard.string(forKey: "shot") ?? "") ? UnitPoint(x: 0.5, y: 0.62) : .top }
    #else
    static let unfold = false
    static let anchor = UnitPoint.top
    #endif
}
