import SwiftUI

/// Шрифт приложения: Onest. Имена стилей те же, что у системы, поэтому на всех экранах он один, а размеры растут вместе с настройкой iPhone.
extension Font {
    private static func one(_ size: CGFloat, _ style: TextStyle, _ w: Weight = .regular) -> Font { .custom("Onest", size: size, relativeTo: style).weight(w) }
    static let largeTitle = one(32, .largeTitle)
    static let title = one(27, .title)
    static let title2 = one(22, .title2)
    static let title3 = one(18.5, .title3)
    static let headline = one(16, .headline, .semibold)
    static let body = one(16, .body)
    static let callout = one(15, .callout)
    static let subheadline = one(14.5, .subheadline)
    static let footnote = one(13, .footnote)
    static let caption = one(12, .caption)
    static let caption2 = one(11, .caption2)
    /// Точный размер: крупные числа, подписи на карте.
    static func face(_ size: CGFloat, _ w: Weight = .regular) -> Font { .custom("Onest", size: size).weight(w) }
}
