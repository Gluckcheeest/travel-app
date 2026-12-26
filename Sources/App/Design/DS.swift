import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

extension Color {
    /// Цвет, у которого есть пара для тёмной темы.
    init(_ light: UInt32, _ dark: UInt32, _ la: Double = 1, _ da: Double = 1) {
        func c(_ h: UInt32, _ a: Double) -> UIColor { UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? c(dark, da) : c(light, la) })
    }
    private static func pale(_ h: UInt32) -> UInt32 {
        func mix(_ s: UInt32) -> UInt32 { let v = h >> s & 255; return (v + (255 - v) * 45 / 100) << s }
        return mix(16) | mix(8) | mix(0)
    }
    /// Цветной текст или иконка: в тёмной теме светлее, чтобы читалось.
    static func tint(_ h: UInt32) -> Color { Color(h, pale(h)) }
    /// Мягкая подложка того же цвета.
    static func soft(_ h: UInt32) -> Color { Color(h, pale(h), 0.11, 0.2) }
}

enum DS {
    static let ink = Color(0x161618, 0xF5F5F6)
    static let mut = Color(0x6A6B70, 0xA1A2A8)
    static let line = Color(0x000000, 0xFFFFFF, 0.075, 0.09)
    static let grab = Color(0x000000, 0xFFFFFF, 0.16, 0.24)
    /// Подложка чипов, полей и дорожек.
    static let fill = Color(0x000000, 0xFFFFFF, 0.05, 0.085)
    /// Фон листов и панели. Тёмная тема нейтральная: ни синевы, ни цвета раздела.
    static let page = Color(0xF5F5F6, 0x101012)
    static let card = Color(0xFFFFFF, 0x1C1C1F)
    /// Непрозрачная круглая кнопка: читается и на карточке, и на фото.
    static let knob = Color(0xEAEAEC, 0x2B2B2F)
    static let rim = LinearGradient(colors: [line, line], startPoint: .top, endPoint: .bottom)
    static let solid = Color(0x161618, 0xF5F5F6)
    static let onSolid = Color(0xFFFFFF, 0x161618)
    /// Единственный цвет интерфейса: нить маршрута. Всё остальное цветное приходит с фото и карты.
    static let accent = Color(0xEB4E1F, 0xFF6B3D)
    /// Прямые линии на картах без дня.
    static let route = Color(0x1669C0, 0x74B7FF)
    /// Тёмная карточка с главным ответом экрана: одна и та же в обеих темах.
    static let night = Color(0x1C1C1F, 0x29292D)
    static let sun = Color(hex: 0xFFCF4D)
    static let bad = Color(0xB3213A, 0xFF8B9C), badBG = Color(0xB3213A, 0xFF8B9C, 0.11, 0.18)
    static let move = Animation.spring(duration: 0.42, bounce: 0.08)
    static let quick = Animation.snappy(duration: 0.25)
    private static let dayColors: [UInt32] = [0x2C7BE0, 0xEB4E1F, 0x12906A, 0x8450D6, 0xD63F74, 0xB87400, 0x3A7A9C]
    static func dayHex(_ i: Int) -> UInt32 { dayColors[((i % 7) + 7) % 7] }
    static func day(_ i: Int) -> Color { Color(hex: dayColors[((i % 7) + 7) % 7]) }
}

extension PlaceKind {
    var icon: String {
        switch self {
        case .sight: "camera.fill"
        case .food: "fork.knife"
        case .cafe: "cup.and.saucer.fill"
        case .nature: "tree.fill"
        case .museum: "building.columns.fill"
        case .view: "binoculars.fill"
        case .shop: "bag.fill"
        case .stay: "bed.double.fill"
        case .move: "airplane"
        case .other: "mappin"
        }
    }
    var tint: Color { .tint(hex) }
    var hex: UInt32 {
        switch self {
        case .sight: 0xB91C47
        case .food: 0xA34A06
        case .cafe: 0x8A4F1D
        case .nature: 0x187A3B
        case .museum: 0x4338B8
        case .view: 0x1463B5
        case .shop: 0x9A2C8F
        case .stay: 0x5B35B8
        case .move, .other: 0x475061
        }
    }
    var soft: Color { DS.fill }
}

struct Press: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var calm
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !calm ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct Pill: ButtonStyle {
    enum Look { case dark, soft, white, clear }
    var look: Look = .soft
    var wide = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font((look == .dark ? Font.callout : .subheadline).weight(.semibold))
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 16)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: look == .dark ? 48 : 44)
            .modifier(PillBack(look: look))
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.28, bounce: 0.3), value: configuration.isPressed)
    }
}
/// Главная кнопка залита цветом текста, остальные тихие. Стекло остаётся тому, что лежит на карте.
private struct PillBack: ViewModifier {
    var look: Pill.Look
    @Environment(\.isEnabled) private var enabled
    func body(content: Content) -> some View {
        // Главная кнопка, которую пока нельзя нажать: сплошная серая, под ней ничего не просвечивает.
        if look == .dark, !enabled {
            content.foregroundStyle(DS.mut).background(DS.knob, in: .capsule)
        } else { live(content.foregroundStyle(look == .dark ? DS.onSolid : look == .clear ? .white : look == .white ? Color(hex: 0x14161B) : DS.ink)) }
    }
    @ViewBuilder private func live(_ content: some View) -> some View {
        switch look {
        case .dark: content.background(DS.solid, in: .capsule)
        case .soft: content.background(DS.fill, in: .capsule)
        case .white: content.background(.white, in: .capsule)
        case .clear: content.background(.white.opacity(0.2), in: .capsule)
        }
    }
}

struct Chip: View {
    var title: String
    var icon: String?
    var dot: Color?
    var sky: Sky?
    var on: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let dot { Circle().fill(dot).frame(width: 7, height: 7) }
                if let icon { Image(systemName: icon).font(.caption.weight(.semibold)) }
                Text(title).font(.footnote.weight(.semibold)).lineLimit(1).fixedSize()
                if let sky {
                    SkyIcon(sky: sky).font(.caption)
                    Text(Sky.deg(sky.high)).font(.footnote).monospacedDigit().accessibilityLabel(L("днём \(Sky.deg(sky.high))"))
                }
            }
            .padding(.horizontal, 13).frame(minHeight: 36)
            .foregroundStyle(on ? DS.onSolid : DS.ink.opacity(0.85))
            .background { if on { Capsule().fill(DS.solid) } }
            .modifier(TrackIfOff(on: on))
            .contentShape(Rectangle().inset(by: -5))
        }
        .buttonStyle(Press())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct Tag: View {
    var text: String
    var icon: String?
    var bg = DS.fill
    var fg = DS.mut
    /// Цвет только у значка, слово остаётся спокойным.
    var hue: Color?
    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 9, weight: .bold)).foregroundStyle(hue ?? fg) }
            Text(text).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 7).padding(.vertical, 4)
        .foregroundStyle(fg).background(bg, in: .rect(cornerRadius: 7))
    }
}

extension View {
    /// Кнопки на карте: системное стекло. В листах и на панели те же кнопки плоские и непрозрачные.
    func glass<S: Shape>(_ shape: S) -> some View { modifier(Knob(shape: shape)) }
    /// Тихая подложка: дорожка переключателя, выключенный чип, поле ввода.
    func track<S: Shape>(_ shape: S) -> some View { background(DS.fill, in: shape) }
    /// Карточка: ровная плоскость на тон светлее фона. Объём даёт разница тонов, а не блики и тени.
    func card(_ radius: CGFloat = 22) -> some View { background(DS.card, in: .rect(cornerRadius: radius, style: .continuous)) }
    /// line заменяет подпись из урока, когда она зависит от данных.
    /// Подложка чипа: выбранный залит, остальные из стекла.
    func chipBack(_ on: Bool) -> some View { background { if on { Capsule().fill(DS.solid) } }.modifier(TrackIfOff(on: on)) }
    func title(_ line: String? = nil) -> some View { modifier(TitleLook(line: line)) }
    /// Строка заголовка с кнопками справа: оставляет место кнопкам листа.
    func headRow() -> some View { modifier(HeadRow()) }
    func sheetLook(_ lesson: Lesson? = nil, close: Bool = true, back: (() -> Void)? = nil) -> some View { modifier(SheetLook(lesson: lesson, close: close, back: back)) }
}
private struct TrackIfOff: ViewModifier {
    var on: Bool
    func body(content: Content) -> some View { if on { content } else { content.track(.capsule) } }
}
private struct OnMapKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var onMap: Bool { get { self[OnMapKey.self] } set { self[OnMapKey.self] = newValue } } }
private struct Knob<S: Shape>: ViewModifier {
    var shape: S
    @Environment(\.onMap) private var map
    func body(content: Content) -> some View {
        if !map { content.background(DS.knob, in: shape) } else if #available(iOS 26, *) { content.glassEffect(.regular.interactive(), in: shape) } else {
            content.background(.regularMaterial, in: shape).overlay { shape.stroke(DS.line, lineWidth: 0.7) }.shadow(color: .black.opacity(0.08), radius: 12, y: 5)
        }
    }
}

/// Строка со значком: один вид для всех списков.
struct Row<T: View>: View {
    var icon: String
    var title: String
    var sub: String?
    var hex: UInt32 = 0x1669C0
    @ViewBuilder var tail: T
    var body: some View {
        HStack(spacing: 11) {
            Plate(icon: icon, hex: hex, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(DS.ink).multilineTextAlignment(.leading)
                if let sub { Text(sub).font(.caption).foregroundStyle(DS.mut).multilineTextAlignment(.leading) }
            }
            Spacer(minLength: 6)
            tail
        }
        .frame(minHeight: 46).contentShape(.rect)
    }
}
extension Row where T == EmptyView {
    init(icon: String, title: String, sub: String? = nil, hex: UInt32 = 0x1669C0) { self.init(icon: icon, title: title, sub: sub, hex: hex) { EmptyView() } }
}

/// Маленькая плитка: значок и слово.
struct Tile: View {
    var icon: String
    var title: String
    var hex: UInt32 = 0x1669C0
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 19, weight: .medium)).foregroundStyle(icon.hasPrefix("sos") ? DS.bad : DS.ink).frame(maxWidth: .infinity).frame(height: 52)
                    .background(DS.card, in: .rect(cornerRadius: 18, style: .continuous))
                Text(title).font(.caption2.weight(.medium)).foregroundStyle(DS.ink).lineLimit(1).minimumScaleFactor(0.75)
            }
            .contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}
struct Tiles<V: View>: View {
    var count = 5
    @ViewBuilder var content: V
    var body: some View { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: count), spacing: 10) { content } }
}
/// Заголовок группы с необязательным действием справа.
struct Head: View {
    var text: String
    var link: String?
    var go: (() -> Void)?
    init(_ t: String, link: String? = nil, go: (() -> Void)? = nil) { text = t; self.link = link; self.go = go }
    var body: some View {
        HStack { Text(text).font(.headline).tracking(-0.2); Spacer(); if let link, let go { Button(action: go) { HStack(spacing: 3) { Text(link); Image(systemName: "chevron.right").font(.caption2.bold()) }.font(.footnote.weight(.semibold)).foregroundStyle(DS.mut).contentShape(Rectangle().inset(by: -10)) }.buttonStyle(Press()) } }.padding(.top, 8)
    }
}
