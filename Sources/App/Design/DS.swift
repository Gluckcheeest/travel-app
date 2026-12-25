import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

enum DS {
    static let ink = Color(hex: 0x14161B)
    static let mut = Color(hex: 0x676C75)
    static let line = Color(hex: 0xEBECEF)
    static let fill = Color(hex: 0xF3F4F6)
    static let blue = Color(hex: 0x1669C0)
    static let sun = Color(hex: 0xFFCF4D)
    static let bad = Color(hex: 0xB3213A), badBG = Color(hex: 0xFFE3E7)
    static let move = Animation.spring(duration: 0.42, bounce: 0.08)
    static let quick = Animation.snappy(duration: 0.25)
    private static let dayColors: [UInt32] = [0x1B7FE6, 0xE8501F, 0x0E8A66, 0x8B3FD1, 0xD0326A, 0xB26A00, 0x2F6B8F]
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
    var tint: Color {
        let hex: UInt32 = switch self {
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
        return Color(hex: hex)
    }
    var soft: Color {
        let hex: UInt32 = switch self {
        case .sight: 0xFFE3EA
        case .food: 0xFFECD6
        case .cafe: 0xF6E8D8
        case .nature: 0xDCF5E0
        case .museum: 0xE6E8FF
        case .view: 0xDCEDFF
        case .shop: 0xFBE3F7
        case .stay: 0xE9E2FF
        case .move, .other: 0xE4E7EC
        }
        return Color(hex: hex)
    }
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
            .font(.callout.weight(.semibold))
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 18)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: 50)
            .foregroundStyle(look == .dark || look == .clear ? .white : DS.ink)
            .background(look == .dark ? DS.ink : look == .soft ? DS.fill : look == .white ? .white : .white.opacity(0.2), in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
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
            HStack(spacing: 7) {
                if let dot { Circle().fill(dot).frame(width: 10, height: 10) }
                if let icon { Image(systemName: icon).font(.footnote.weight(.semibold)) }
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).fixedSize()
                if let sky {
                    SkyIcon(sky: sky).font(.footnote)
                    Text(Sky.deg(sky.high)).font(.subheadline).monospacedDigit().accessibilityLabel(L("днём \(Sky.deg(sky.high))"))
                }
            }
            .padding(.horizontal, 15).frame(minHeight: 44)
            .foregroundStyle(on ? .white : Color(hex: 0x50555E))
            .background(on ? Color(hex: 0x2B2D31) : DS.fill, in: .capsule)
        }
        .buttonStyle(Press())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct Tag: View {
    var text: String
    var icon: String?
    var bg = DS.fill
    var fg = Color(hex: 0x50555E)
    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.caption2.weight(.bold)) }
            Text(text).font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .foregroundStyle(fg).background(bg, in: .rect(cornerRadius: 9))
    }
}

extension View {
    @ViewBuilder func glass<S: Shape>(_ shape: S) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(.regularMaterial, in: shape).shadow(color: .black.opacity(0.1), radius: 12, y: 5)
        }
    }
    func card(_ radius: CGFloat = 24) -> some View {
        background(.white, in: .rect(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).stroke(DS.line, lineWidth: 1) }
            .shadow(color: Color(hex: 0x102030).opacity(0.05), radius: 9, y: 5)
    }
    func title() -> some View { font(.title2.bold()).tracking(-0.4).foregroundStyle(DS.ink) }
}
