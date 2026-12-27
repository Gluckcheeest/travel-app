import SwiftUI

/// Клавиатура закрывается нажатием мимо поля на любом экране. Само нажатие при этом срабатывает: кнопку не надо жать дважды.
struct TapAway: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ v: Probe, context: Context) {}

    final class Probe: UIView, UIGestureRecognizerDelegate {
        private weak var home: UIWindow?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, window !== home else { return }
            home = window
            isUserInteractionEnabled = false
            let t = UITapGestureRecognizer(target: self, action: #selector(away))
            t.cancelsTouchesInView = false; t.delaysTouchesEnded = false; t.delegate = self
            window.addGestureRecognizer(t)
        }
        @objc private func away() { home?.endEditing(true) }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let home, Self.typing(home) else { return false }
            var v = touch.view
            while let x = v {
                // Поле ввода и меню «Вставить» клавиатуру не закрывают.
                if x is UITextField || x is UITextView || String(describing: type(of: x)).contains("EditMenu") { return false }
                v = x.superview
            }
            return true
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        /// Печатают ли в поле приложения. Поля внутри веб-страниц не трогаем.
        private static func typing(_ v: UIView) -> Bool { v.isFirstResponder ? v is UITextField || v is UITextView : v.subviews.contains(where: typing) }
    }
}
