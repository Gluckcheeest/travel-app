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
    static let ink = Color(0x14161B, 0xF3F5F9)
    static let mut = Color(0x656B76, 0xA2AABA)
    static let line = Color(0x0E1A33, 0xFFFFFF, 0.08, 0.11)
    static let grab = Color(0x0E1A33, 0xFFFFFF, 0.2, 0.28)
    /// Подложка кнопок и полей: полупрозрачная, чтобы сквозь неё шёл цвет стекла.
    static let fill = Color(0x0E1A33, 0xFFFFFF, 0.055, 0.09)
    static let page = Color(0xF4F6FA, 0x0B0D13)
    static let card = Color(0xFFFFFF, 0xFFFFFF, 0.92, 0.085)
    /// Блик по краю стекла.
    static let rim = LinearGradient(colors: [Color(0xFFFFFF, 0xFFFFFF, 0.9, 0.22), Color(0xFFFFFF, 0xFFFFFF, 0.15, 0.04)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let solid = Color(0x17191F, 0xF3F5F9)
    static let onSolid = Color(0xFFFFFF, 0x14161B)
    /// Линии на картах: единственное место, где синий остаётся.
    static let route = Color(0x1669C0, 0x74B7FF)
    static let sun = Color(hex: 0xFFCF4D)
    static let bad = Color(0xB3213A, 0xFF8B9C), badBG = Color(0xB3213A, 0xFF8B9C, 0.11, 0.18)
    static let move = Animation.spring(duration: 0.42, bounce: 0.08)
    static let quick = Animation.snappy(duration: 0.25)
    private static let dayColors: [UInt32] = [0x1B7FE6, 0xE8501F, 0x0E8A66, 0x8B3FD1, 0xD0326A, 0xB26A00, 0x2F6B8F]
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
            .font((look == .dark ? Font.body : .subheadline).weight(.semibold))
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 16)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: look == .dark ? 50 : 44)
            .modifier(PillBack(look: look))
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.28, bounce: 0.3), value: configuration.isPressed)
    }
}
/// Главная кнопка: стекло, окрашенное в цвет текста. Остальные: прозрачное стекло.
private struct PillBack: ViewModifier {
    var look: Pill.Look
    @Environment(\.isEnabled) private var enabled
    func body(content: Content) -> some View {
        // Главная кнопка, которую пока нельзя нажать: сплошная серая, под ней ничего не просвечивает.
        if look == .dark, !enabled {
            content.foregroundStyle(DS.mut).background { Capsule().fill(DS.page).overlay { Capsule().fill(DS.fill) }.overlay { Capsule().strokeBorder(DS.rim, lineWidth: 0.7) } }
        } else { live(content.foregroundStyle(look == .dark ? DS.onSolid : look == .clear ? .white : look == .white ? Color(hex: 0x14161B) : DS.ink)) }
    }
    @ViewBuilder private func live(_ content: some View) -> some View {
        if #available(iOS 26, *) {
            switch look {
            case .dark: content.glassEffect(.regular.tint(DS.solid), in: .capsule)
            case .white: content.background(.white, in: .capsule)
            case .clear: content.background(.white.opacity(0.2), in: .capsule).overlay { Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.7) }
            case .soft: content.glassEffect(.regular, in: .capsule)
            }
        } else {
            content.background(look == .dark ? DS.solid : look == .soft ? DS.fill : look == .white ? .white : .white.opacity(0.2), in: .capsule)
                .overlay { if look == .soft || look == .clear { Capsule().strokeBorder(DS.rim, lineWidth: 0.7) } }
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
    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 9, weight: .bold)) }
            Text(text).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 7).padding(.vertical, 4)
        .foregroundStyle(fg).background(bg, in: .rect(cornerRadius: 7))
    }
}

extension View {
    /// Системное стекло для кнопок и панелей: Liquid Glass на iOS 26, матовое на старых.
    @ViewBuilder func glass<S: Shape>(_ shape: S) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(.regularMaterial, in: shape).overlay { shape.stroke(DS.line, lineWidth: 0.7) }.shadow(color: .black.opacity(0.08), radius: 12, y: 5)
        }
    }
    /// Тихое стекло: дорожка переключателя, выключенный чип, поле ввода.
    @ViewBuilder func track<S: Shape>(_ shape: S) -> some View {
        if #available(iOS 26, *) { glassEffect(.regular, in: shape) } else { background(DS.fill, in: shape).overlay { shape.stroke(DS.line, lineWidth: 0.6) } }
    }
    /// Карточка: светлая плоскость с мягкой тенью. hex подсвечивает её снизу цветом смысла, такая одна на экран.
    func card(_ radius: CGFloat = 22, glow: UInt32? = nil) -> some View { modifier(CardLook(radius: radius, glow: glow)) }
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
private struct CardLook: ViewModifier {
    var radius: CGFloat
    var glow: UInt32?
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let r = RoundedRectangle(cornerRadius: radius, style: .continuous), dark = scheme == .dark
        content
            .background {
                r.fill(DS.card)
                    .overlay { if let glow { r.fill(LinearGradient(colors: [.clear, Color(hex: glow).opacity(dark ? 0.26 : 0.12)], startPoint: .init(x: 0.5, y: 0.35), endPoint: .bottom)) } }
                    .overlay { r.strokeBorder(LinearGradient(colors: [dark ? .white.opacity(0.14) : .white, glow.map { Color(hex: $0).opacity(0.3) } ?? DS.line.opacity(0.6)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8) }
                    .shadow(color: Color(hex: 0x1E2440).opacity(dark ? 0 : 0.07), radius: 14, y: 5)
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
                Image(systemName: icon).font(.title3.weight(.medium)).symbolRenderingMode(.hierarchical).foregroundStyle(Color.tint(hex)).frame(maxWidth: .infinity).frame(height: 50)
                    .background(LinearGradient(colors: [Color(hex: hex).opacity(0.2), Color(hex: hex).opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 17, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color(hex: hex).opacity(0.14), lineWidth: 0.8) }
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
