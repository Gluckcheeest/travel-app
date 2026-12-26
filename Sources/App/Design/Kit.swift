import SwiftUI

// Общие детали экранов: плитка значка, шапка листа, подсказки, пустые состояния, переключатели.

/// Плитка со значком: цвет сверху ярче, снизу глубже.
struct Plate: View {
    var icon: String
    var hex: UInt32
    var size: CGFloat = 36
    var body: some View {
        Image(systemName: icon).font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [Color(hex: hex).opacity(0.78), Color(hex: hex)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: size * 0.3, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .clear], startPoint: .top, endPoint: .center), lineWidth: 0.8) }
            .accessibilityHidden(true)
    }
}

/// Круглая стеклянная кнопка: одна на всё приложение.
struct Round: View {
    var icon: String
    var label: String
    var size: CGFloat = 38
    var action: () -> Void
    var body: some View {
        Button(action: action) { RoundFace(icon: icon, size: size) }.buttonStyle(Press()).glass(.circle).accessibilityLabel(label)
    }
}
struct RoundFace: View {
    var icon: String
    var size: CGFloat = 38
    var body: some View {
        Image(systemName: icon).font(.system(size: size * 0.39, weight: .semibold)).foregroundStyle(DS.ink).contentTransition(.symbolEffect(.replace)).frame(width: size, height: size).contentShape(Circle().inset(by: -4))
    }
}

/// Нейтральный переключатель, как в приложении для трат: включён, значит залит цветом текста.
struct Switch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
            Spacer(minLength: 8)
            Capsule().fill(configuration.isOn ? DS.solid : DS.ink.opacity(0.15)).frame(width: 48, height: 29)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) { Circle().fill(configuration.isOn ? DS.onSolid : .white).shadow(color: .black.opacity(0.18), radius: 2, y: 1).padding(2.5) }
                .animation(.spring(duration: 0.28, bounce: 0.25), value: configuration.isOn)
        }
        .contentShape(.rect)
        .onTapGesture { configuration.isOn.toggle() }
        .sensoryFeedback(.selection, trigger: configuration.isOn)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// Выбор из двух-пяти: плашка переезжает к выбранному.
struct Segments<V: Hashable>: View {
    var items: [(V, String)]
    @Binding var value: V
    @Namespace private var ns
    init(_ items: [(V, String)], _ value: Binding<V>) { self.items = items; _value = value }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { v, t in
                let on = v == value
                Button { withAnimation(.spring(duration: 0.34, bounce: 0.18)) { value = v } } label: {
                    Text(t).font(.subheadline.weight(on ? .semibold : .medium)).foregroundStyle(on ? DS.onSolid : DS.mut).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 36)
                        .background { if on { Capsule().fill(DS.solid).matchedGeometryEffect(id: "s", in: ns) } }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3).track(.capsule)
        .sensoryFeedback(.selection, trigger: value)
    }
}

/// Минус, число, плюс.
struct Steps: View {
    var title: String
    @Binding var value: Int
    var range: ClosedRange<Int>
    var step = 1
    var text: (Int) -> String = { "\($0)" }
    var body: some View {
        HStack(spacing: 8) {
            knob("minus", value - step)
            Text(text(value)).font(.headline).monospacedDigit().contentTransition(.numericText(value: Double(value))).lineLimit(1).fixedSize().frame(minWidth: 34)
            knob("plus", value + step)
        }
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(text(value))
        .accessibilityAdjustableAction { d in set(value + (d == .increment ? step : -step)) }
    }
    private func set(_ v: Int) { withAnimation(DS.quick) { value = min(range.upperBound, max(range.lowerBound, v)) } }
    private func knob(_ i: String, _ v: Int) -> some View {
        Button { set(v) } label: { RoundFace(icon: i, size: 32) }.buttonStyle(Press()).buttonRepeatBehavior(.enabled).glass(.circle).opacity(range.contains(v) ? 1 : 0.35).disabled(!range.contains(v))
    }
}

// MARK: рисунок «Дорога»

/// Фирменная картинка приложения: по карте рисуется пунктир маршрута, на нём вырастают остановки, в конце летит самолёт.
struct Voyage: View {
    var icons: [(String, UInt32)]
    var hex: UInt32 = 0x1669C0
    var height: CGFloat = 132
    @State private var t: CGFloat = 0
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        GeometryReader { g in
            let s = g.size, road = Road(), path = road.path(in: CGRect(origin: .zero, size: s))
            ZStack {
                Hills().stroke(Color(hex: hex).opacity(0.13), lineWidth: 1)
                road.stroke(Color(hex: hex).opacity(0.22), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [1, 8]))
                road.trim(from: 0, to: t).stroke(Color.tint(hex), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [7, 7]))
                ForEach(icons.indices, id: \.self) { i in
                    let at = stop(i), p = path.trimmedPath(from: 0, to: max(0.001, at)).currentPoint ?? .zero
                    Plate(icon: icons[i].0, hex: icons[i].1, size: min(i == 1 ? 50 : 42, s.width * (i == 1 ? 0.24 : 0.2)))
                        .shadow(color: Color(hex: icons[i].1).opacity(0.3), radius: 8, y: 5)
                        .scaleEffect(up ? 1 : 0.2).opacity(up ? 1 : 0).rotationEffect(.degrees(up ? [-6, 4, -3, 6][i % 4] : 30))
                        .animation(calm ? nil : .spring(duration: 0.5, bounce: 0.4).delay(0.1 + 1.1 * at), value: up)
                        .position(x: p.x, y: p.y)
                }
                Image(systemName: "airplane").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.tint(hex)).modifier(Along(t: t, road: road))
            }
        }
        .frame(height: height).frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [Color(hex: hex).opacity(0.17), Color(hex: hex).opacity(0.04)], startPoint: .top, endPoint: .bottom))
        .clipShape(.rect(cornerRadius: 22, style: .continuous))
        .onAppear { if calm { t = 0.97; up = true } else { up = true; withAnimation(.easeInOut(duration: 1.7)) { t = 0.97 } } }
        .accessibilityHidden(true)
    }
    private func stop(_ i: Int) -> CGFloat { icons.count < 2 ? 0.45 : 0.12 + 0.66 * CGFloat(i) / CGFloat(icons.count - 1) }

    struct Road: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: r.width * 0.04, y: r.height * 0.78))
                p.addCurve(to: CGPoint(x: r.width * 0.5, y: r.height * 0.5), control1: CGPoint(x: r.width * 0.2, y: r.height * 0.2), control2: CGPoint(x: r.width * 0.33, y: r.height * 1.0))
                p.addCurve(to: CGPoint(x: r.width * 0.97, y: r.height * 0.22), control1: CGPoint(x: r.width * 0.68, y: r.height * 0.02), control2: CGPoint(x: r.width * 0.8, y: r.height * 0.95))
            }
        }
    }
    /// Линии высот, как на бумажной карте.
    private struct Hills: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                for (cx, cy, n) in [(0.2, 0.15, 5.0), (0.83, 0.9, 6.0)] {
                    for k in stride(from: 1.0, through: n, by: 1) { p.addEllipse(in: CGRect(x: r.width * cx - k * 23, y: r.height * cy - k * 14, width: k * 46, height: k * 28 + (k.truncatingRemainder(dividingBy: 2)) * 7)) }
                }
            }
        }
    }
    private struct Along: ViewModifier, Animatable {
        var t: CGFloat
        var road: Road
        var animatableData: CGFloat { get { t } set { t = newValue } }
        func body(content: Content) -> some View {
            GeometryReader { g in
                let p = road.path(in: CGRect(origin: .zero, size: g.size))
                let a = p.trimmedPath(from: 0, to: max(0.001, t - 0.012)).currentPoint ?? .zero, b = p.trimmedPath(from: 0, to: max(0.002, t)).currentPoint ?? .zero
                content.rotationEffect(.radians(atan2(b.y - a.y, b.x - a.x))).position(x: b.x, y: b.y).opacity(t < 0.02 ? 0 : 1)
            }
        }
    }
}

/// Пустой экран, который объясняет, что здесь будет, и сразу даёт начать.
struct Blank<Actions: View>: View {
    var icons: [(String, UInt32)]
    var hex: UInt32 = 0x1669C0
    var title: String
    var text: String
    var art: CGFloat = 132
    @ViewBuilder var actions: Actions
    var body: some View {
        VStack(spacing: 12) {
            Voyage(icons: icons, hex: hex, height: art)
            VStack(spacing: 4) {
                Text(title).font(.title3.weight(.bold)).tracking(-0.3).multilineTextAlignment(.center)
                Text(text).font(.subheadline).foregroundStyle(DS.mut).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8)
            actions
        }
        .foregroundStyle(DS.ink).padding(10).padding(.bottom, 4).frame(maxWidth: .infinity).card(28)
    }
}
extension Blank where Actions == EmptyView {
    init(icons: [(String, UInt32)], hex: UInt32 = 0x1669C0, title: String, text: String, art: CGFloat = 132) { self.init(icons: icons, hex: hex, title: title, text: text, art: art) { EmptyView() } }
}

/// Блоки появляются по очереди снизу, один раз.
private struct Rise: ViewModifier {
    var i: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var calm
    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0).offset(y: shown ? 0 : 16).scaleEffect(shown ? 1 : 0.98, anchor: .top)
            .onAppear { guard !shown else { return }; if calm { shown = true } else { withAnimation(.spring(duration: 0.5, bounce: 0.1).delay(Double(min(i, 8)) * 0.045)) { shown = true } } }
    }
}
extension View { func rise(_ i: Int = 0) -> some View { modifier(Rise(i: i)) } }

/// Поле ввода: одно на всё приложение.
extension View {
    func field(_ icon: String? = nil) -> some View {
        HStack(spacing: 10) { if let icon { Image(systemName: icon).font(.subheadline.weight(.semibold)).foregroundStyle(DS.mut) }; self }
            .padding(.horizontal, 15).padding(.vertical, 11).frame(minHeight: 46).background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DS.line, lineWidth: 0.6) }
    }
}

// MARK: лист

/// Чему учит экран: одна строка под названием и три шага под кнопкой «?».
struct Lesson: Equatable {
    struct Step: Equatable { var icon: String; var title: String; var text: String }
    var id: String
    var icon: String
    var hex: UInt32
    var line: String?
    var steps: [Step] = []
}

private struct LessonKey: EnvironmentKey { static let defaultValue: Lesson? = nil }
private struct SheetKey: EnvironmentKey { static let defaultValue = false }
private struct HeadKey: EnvironmentKey { static let defaultValue = false }
private struct BackKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var lesson: Lesson? { get { self[LessonKey.self] } set { self[LessonKey.self] = newValue } }
    var inSheet: Bool { get { self[SheetKey.self] } set { self[SheetKey.self] = newValue } }
    var hasBack: Bool { get { self[BackKey.self] } set { self[BackKey.self] = newValue } }
    var inHead: Bool { get { self[HeadKey.self] } set { self[HeadKey.self] = newValue } }
}
private extension Optional where Wrapped == Lesson { var room: CGFloat { self?.steps.isEmpty == false ? 88 : 44 } }

struct TitleLook: ViewModifier {
    var line: String?
    @Environment(\.lesson) private var lesson
    @Environment(\.inSheet) private var sheet
    @Environment(\.inHead) private var head
    @Environment(\.hasBack) private var back
    func body(content: Content) -> some View {
        if sheet {
            HStack(spacing: 12) {
                // Место значка занимает кнопка «Назад», когда есть куда вернуться.
                if back { Color.clear.frame(width: 38, height: 38) } else if let lesson { Plate(icon: lesson.icon, hex: lesson.hex, size: 44).shadow(color: Color(hex: lesson.hex).opacity(0.3), radius: 8, y: 4) }
                VStack(alignment: .leading, spacing: 1) {
                    content.font(.title2.weight(.bold)).tracking(-0.5).lineLimit(head ? 1 : 2).minimumScaleFactor(0.7)
                    if let l = line ?? (head ? nil : lesson?.line) { Text(l).font(.footnote).foregroundStyle(DS.mut).lineLimit(head ? 1 : 2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true) }
                }
            }
            .frame(minHeight: 44).padding(.trailing, head ? 0 : lesson.room).padding(.bottom, head ? 0 : 4)
        } else { content.font(.title3.bold()).tracking(-0.3).foregroundStyle(DS.ink) }
    }
}
struct HeadRow: ViewModifier {
    @Environment(\.lesson) private var lesson
    @Environment(\.inSheet) private var sheet
    func body(content: Content) -> some View { content.environment(\.inHead, true).frame(minHeight: sheet ? 44 : nil).padding(.trailing, sheet ? lesson.room : 0).padding(.bottom, sheet ? 4 : 0) }
}

/// Свет раздела в шапке листа, как в приложении для трат: цвет у верхнего края тает к середине.
struct SheetGlow: View {
    var hex: UInt32
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let c = Color(hex: hex), dark = scheme == .dark
        // Свечение выше низкой панели, поэтому лежит накладкой: само оно размер панели не меняет.
        Color.clear.overlay(alignment: .top) { ZStack {
            LinearGradient(stops: [.init(color: c.opacity(dark ? 0.36 : 0.25), location: 0), .init(color: c.opacity(dark ? 0.15 : 0.1), location: 0.45), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
            EllipticalGradient(colors: [c.opacity(dark ? 0.34 : 0.28), .clear], center: .init(x: 0.7, y: -0.05), startRadiusFraction: 0, endRadiusFraction: 0.7)
            EllipticalGradient(colors: [Color(hex: 0x2F86DE).opacity(0.16), .clear], center: .init(x: 0.05, y: 0), startRadiusFraction: 0, endRadiusFraction: 0.5)
        }
        .frame(height: 380) }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Прокрученное тает под «×» и полоской листа, а не лезет на них.
private struct EdgeFade: View {
    var on: Bool
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(stops: [.init(color: .black.opacity(on ? 0 : 1), location: 0), .init(color: .black.opacity(on ? 0 : 1), location: 0.26), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom).frame(height: 88)
            Color.black
        }
        .ignoresSafeArea()
    }
}
private struct ScrollWatch: ViewModifier {
    @Binding var moved: Bool
    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 12 } action: { _, now in withAnimation(.easeOut(duration: 0.18)) { moved = now } }
        } else { content }
    }
}

/// Фото во всю ширину листа до самого верха: «×» лежит на снимке, а не режет ему угол. Тянется, когда лист оттягивают вниз.
struct Hero<P: View, O: View>: View {
    var height: CGFloat = 330
    @ViewBuilder var picture: P
    @ViewBuilder var over: O
    var body: some View {
        let h = height
        picture.frame(height: h).frame(maxWidth: .infinity)
            .overlay { LinearGradient(stops: [.init(color: .black.opacity(0.28), location: 0), .init(color: .clear, location: 0.28), .init(color: .clear, location: 0.45), .init(color: .black.opacity(0.72), location: 1)], startPoint: .top, endPoint: .bottom) }
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 30, bottomTrailingRadius: 30, style: .continuous))
            .visualEffect { c, g in
                let y = g.frame(in: .scrollView).minY
                return c.scaleEffect(y > 0 ? 1 + y / h : 1, anchor: .bottom)
            }
            .overlay(alignment: .bottom) { over.foregroundStyle(.white).padding(16).frame(maxWidth: .infinity, alignment: .leading) }
            .padding(.horizontal, -16).padding(.top, -24)
    }
}

/// Кнопка, прижатая к низу листа: список под ней тает.
extension View {
    func dock() -> some View {
        padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 8)
            .background { LinearGradient(stops: [.init(color: DS.page.opacity(0), location: 0), .init(color: DS.page, location: 0.3)], startPoint: .top, endPoint: .bottom).ignoresSafeArea(.container, edges: .bottom).allowsHitTesting(false) }
    }
}

/// Кружок выбора в списках: один на всё приложение.
struct Check: View {
    var on: Bool
    var body: some View {
        ZStack {
            Circle().strokeBorder(DS.grab, lineWidth: 1.6).opacity(on ? 0 : 1)
            Circle().fill(DS.solid).scaleEffect(on ? 1 : 0.4).opacity(on ? 1 : 0)
            Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(DS.onSolid).opacity(on ? 1 : 0)
        }
        .frame(width: 24, height: 24).animation(.spring(duration: 0.28, bounce: 0.35), value: on).accessibilityHidden(true)
    }
}

/// Строка места: фото, имя, подпись и что-то справа. Живёт в карточке, отступы одинаковые везде.
struct PlaceLine<T: View>: View {
    var place: Place
    var sub: String?
    var fetch = true
    var size: CGFloat = 50
    @ViewBuilder var tail: T
    var body: some View {
        HStack(spacing: 12) {
            PlacePicture(place: place, fetch: fetch).frame(width: size, height: size).clipShape(.rect(cornerRadius: size * 0.27, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                if let sub, !sub.isEmpty { Text(sub).font(.caption).foregroundStyle(DS.mut).lineLimit(1) }
            }
            Spacer(minLength: 4)
            tail
        }
        .foregroundStyle(DS.ink).padding(.vertical, 8).contentShape(.rect)
    }
}
extension PlaceLine where T == EmptyView { init(place: Place, sub: String? = nil, fetch: Bool = true, size: CGFloat = 50) { self.init(place: place, sub: sub, fetch: fetch, size: size) { EmptyView() } } }

struct SheetLook: ViewModifier {
    var lesson: Lesson?
    var close: Bool
    var back: (() -> Void)?
    @State private var moved = false
    func body(content: Content) -> some View {
        content
            .modifier(ScrollWatch(moved: $moved)).mask { EdgeFade(on: moved) }
            .environment(\.hasBack, back != nil)
            .overlay(alignment: .topLeading) { if let back { Round(icon: "chevron.left", label: L("Назад"), action: back).padding(.top, 27).padding(.leading, 16) } }
            .environment(\.lesson, lesson).environment(\.inSheet, true)
            .font(.subheadline).controlSize(.small).toggleStyle(Switch()).tint(DS.ink).scrollIndicators(.hidden)
            .overlay(alignment: .topTrailing) { if close { SheetTools(lesson: lesson).padding(.top, 27).padding(.trailing, 14) } }
            .presentationCornerRadius(36).presentationDragIndicator(.visible)
            .presentationBackground { DS.page.overlay { SheetGlow(hex: lesson?.hex ?? 0x1669C0) }.ignoresSafeArea() }
            .preferredColorScheme(Prefs.shared.dark ? .dark : .light)
    }
}

/// «?» и «×» в углу листа. При первом заходе «?» сама подсказывает, что тут есть объяснение.
private struct SheetTools: View {
    var lesson: Lesson?
    @Environment(\.dismiss) private var dismiss
    @State private var teaching = false
    @State private var tip = false
    @State private var bounce = 0
    var body: some View {
        HStack(spacing: 6) {
            if let lesson, !lesson.steps.isEmpty {
                Button { tip = false; teaching = true } label: { RoundFace(icon: "questionmark").symbolEffect(.bounce, value: bounce) }.buttonStyle(Press()).glass(.circle).accessibilityLabel(L("Как это работает"))
                    .sheet(isPresented: $teaching) { LessonSheet(lesson: lesson) }
            }
            Round(icon: "xmark", label: L("Закрыть")) { dismiss() }
        }
        .overlay(alignment: .topTrailing) {
            if tip {
                Button { withAnimation(DS.quick) { tip = false }; teaching = true } label: {
                    HStack(spacing: 6) { Image(systemName: "hand.tap.fill"); Text(L("Как это работает?")) }.font(.footnote.weight(.semibold)).foregroundStyle(DS.onSolid).padding(.horizontal, 14).frame(height: 38).background(DS.solid, in: .capsule).fixedSize()
                }
                .buttonStyle(Press()).offset(y: 46).transition(.scale(scale: 0.6, anchor: .topTrailing).combined(with: .opacity))
            }
        }
        .onAppear { if UserDefaults.standard.string(forKey: "shot") == "lesson" { teaching = true } }
        .task {
            guard let lesson, !lesson.steps.isEmpty, UserDefaults.standard.string(forKey: "shot") == nil else { return }
            var seen = UserDefaults.standard.stringArray(forKey: "lessons") ?? []
            guard !seen.contains(lesson.id) else { return }
            seen.append(lesson.id); UserDefaults.standard.set(seen, forKey: "lessons")
            try? await Task.sleep(for: .seconds(0.9))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.4, bounce: 0.35)) { tip = true }; bounce += 1
            try? await Task.sleep(for: .seconds(3))
            withAnimation(DS.quick) { tip = false }
        }
    }
}

/// Объяснение экрана: рисунок и три шага.
struct LessonSheet: View {
    var lesson: Lesson
    @Environment(\.dismiss) private var dismiss
    @State private var high: CGFloat = 480
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Voyage(icons: lesson.steps.map { ($0.icon, lesson.hex) }, hex: lesson.hex, height: 140)
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(lesson.steps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(i + 1)").font(.subheadline.bold()).foregroundStyle(DS.onSolid).frame(width: 28, height: 28).background(DS.solid, in: .circle)
                            VStack(alignment: .leading, spacing: 2) { Text(s.title).font(.headline); Text(s.text).font(.subheadline).foregroundStyle(DS.mut).fixedSize(horizontal: false, vertical: true) }
                        }
                        .rise(i + 3)
                    }
                }
                Button(L("Понятно")) { dismiss() }.buttonStyle(Pill(look: .dark, wide: true))
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 18).padding(.top, 28).padding(.bottom, 12)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { high = $0 }
        }
        .scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
        .presentationDetents([.height(high)]).presentationDragIndicator(.visible)
        .modifier(GlassSheet(hex: lesson.hex)).preferredColorScheme(Prefs.shared.dark ? .dark : .light)
    }
}

/// Невысокий лист поверх экрана: непрозрачный, чтобы текст читался на любом фоне.
struct GlassSheet: ViewModifier {
    var hex: UInt32 = 0x1669C0
    func body(content: Content) -> some View {
        content.presentationCornerRadius(36).presentationBackground { DS.page.overlay { SheetGlow(hex: hex) }.ignoresSafeArea() }
    }
}
