import SwiftUI
import UIKit

/// Список стоит в начале, а палец ведёт вниз: опускается вся панель. Сам список не отрывается от шапки.
struct PullDown: UIViewRepresentable {
    var moved: (CGFloat) -> Void
    /// Скорость пальца, точек в секунду.
    var ended: (CGFloat) -> Void
    func makeCoordinator() -> C { C() }
    func makeUIView(context: Context) -> Probe { let v = Probe(); v.isUserInteractionEnabled = false; v.found = { [c = context.coordinator] in c.attach($0) }; return v }
    func updateUIView(_ v: Probe, context: Context) { context.coordinator.moved = moved; context.coordinator.ended = ended }
    static func dismantleUIView(_ v: Probe, coordinator: C) { coordinator.detach() }

    final class Probe: UIView {
        var found: ((UIScrollView) -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            look()
        }
        override func layoutSubviews() { super.layoutSubviews(); look() }
        private func look() {
            guard window != nil else { return }
            var v = superview
            while let x = v { if let s = x as? UIScrollView { found?(s); return }; v = x.superview }
        }
    }
    final class C: NSObject {
        var moved: (CGFloat) -> Void = { _ in }
        var ended: (CGFloat) -> Void = { _ in }
        private weak var scroll: UIScrollView?
        private var base: CGFloat?
        private var watch: NSKeyValueObservation?
        func attach(_ s: UIScrollView) {
            guard scroll !== s else { return }
            detach(); scroll = s
            // Отскок не выключаем: без него система не начинает жест у самого верха. Просто не пускаем список ниже начала.
            watch = s.observe(\.contentOffset) { s, _ in
                let top = -s.adjustedContentInset.top
                if s.contentOffset.y < top - 0.01 { s.contentOffset.y = top }
            }
            s.panGestureRecognizer.addTarget(self, action: #selector(pan))
        }
        func detach() { scroll?.panGestureRecognizer.removeTarget(self, action: #selector(pan)); watch = nil; scroll = nil; base = nil }
        @objc private func pan(_ g: UIPanGestureRecognizer) {
            guard let s = scroll else { return }
            // Считаем в координатах окна: сама панель в это время едет.
            let y = g.translation(in: s.window).y, v = g.velocity(in: s.window), top = -s.adjustedContentInset.top
            switch g.state {
            case .began, .changed:
                if base == nil, s.contentOffset.y <= top + 0.5, v.y > 0, abs(v.y) > abs(v.x) { base = y }
                guard let b = base else { return }
                if y >= b { s.contentOffset.y = top; moved(y - b) } else { base = nil; moved(0) }
            case .ended, .cancelled, .failed:
                if base != nil { base = nil; ended(v.y) }
            default: break
            }
        }
    }
}

/// Список листа не уходит ниже своего начала: шапка не отрывается от кнопок «назад», «?» и «×».
struct TopStop: UIViewRepresentable {
    /// Страница, чьё место в списке помним: по «Назад» она откроется там же.
    var key = ""
    final class C {
        var watch: NSKeyValueObservation?
        weak var scroll: UIScrollView?
        private var ears: [NSObjectProtocol] = []
        private var keys: CGRect = .null
        private var next: Task<Void, Never>?
        /// Поле с клавиатурой держим выше неё: под ним видно кнопки и подсказки, а не край строки.
        func listen() {
            guard ears.isEmpty else { return }
            let c = NotificationCenter.default
            func on(_ n: Notification.Name, _ go: @escaping (Notification) -> Void) { ears.append(c.addObserver(forName: n, object: nil, queue: .main, using: go)) }
            on(UIResponder.keyboardWillShowNotification) { [weak self] n in self?.keys = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .null; self?.soon() }
            on(UIResponder.keyboardWillHideNotification) { [weak self] _ in self?.keys = .null; self?.next?.cancel() }
            on(UITextField.textDidBeginEditingNotification) { [weak self] _ in self?.soon() }
            on(UITextView.textDidBeginEditingNotification) { [weak self] _ in self?.soon() }
            // С первой буквой снизу появляется «Сохранить»: после неё поправляем ещё раз.
            on(UITextView.textDidChangeNotification) { [weak self] _ in self?.lift(); self?.soon() }
            on(UITextField.textDidChangeNotification) { [weak self] _ in self?.soon() }
        }
        func deaf() { ears.forEach(NotificationCenter.default.removeObserver); ears = []; next?.cancel(); watch = nil }
        private func soon() {
            next?.cancel()
            // Лист ещё поднимается вместе с клавиатурой, поэтому поправляем и сразу, и когда он встал.
            next = Task { @MainActor [weak self] in for ms in [60, 260, 320] { try? await Task.sleep(for: .milliseconds(ms)); if Task.isCancelled { return }; self?.lift() } }
        }
        private static func typing(_ v: UIView) -> UIView? { if v.isFirstResponder { return v }; for s in v.subviews { if let r = typing(s) { return r } }; return nil }
        private func lift() {
            guard !keys.isNull, let s = scroll, let w = s.window, !s.isTracking, !s.isDragging, let field = Self.typing(s) else { return }
            var box = field.convert(field.bounds, to: s)
            // В длинном тексте следим за строкой, где курсор.
            if box.height > 130, let x = field as? UITextInput, let r = x.selectedTextRange { let c = field.convert(x.caretRect(for: r.end), to: s); if c.minY.isFinite, c.height > 1 { box = c } }
            let top = s.contentOffset.y, shown = s.bounds.height - s.adjustedContentInset.bottom, edge = min(top + shown, s.convert(keys, from: w.screen.coordinateSpace).minY - MainActor.assumeIsolated { Keys.shared.trays.values.max() ?? 0 })
            let most = max(top, s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height)
            let go = min(top + box.maxY + 96 - edge, most, box.minY - s.adjustedContentInset.top - 64)
            guard go > top + 2 else { return }
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]) { s.contentOffset.y = go }
        }
    }
    func makeCoordinator() -> C { C() }
    func makeUIView(context: Context) -> PullDown.Probe {
        let v = PullDown.Probe(), c = context.coordinator
        v.isUserInteractionEnabled = false
        v.found = { s in
            guard c.scroll !== s else { return }
            c.scroll = s; c.listen()
            let key = key, want = key.isEmpty ? nil : PageFit.shared.spot(key)
            if let want { Self.restore(s, want) }
            c.watch = s.observe(\.contentOffset) { s, _ in
                let top = -s.adjustedContentInset.top
                if s.contentOffset.y < top - 0.01 { s.contentOffset.y = top }
                if !key.isEmpty, s.window != nil { PageFit.shared.live[key] = s.contentOffset.y - top }
            }
        }
        return v
    }
    /// Список собирается не сразу: ставим на место, пока он не дорастёт или пока его не тронули.
    private static func restore(_ s: UIScrollView, _ y: CGFloat) {
        guard y > 4 else { return }
        Task { @MainActor [weak s] in
            for i in 0..<45 {
                guard let s, !s.isTracking, !s.isDragging else { return }
                let top = -s.adjustedContentInset.top, most = max(top, s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height)
                let go = min(top + y, most)
                if abs(s.contentOffset.y - go) > 0.5 { s.contentOffset.y = go } else if i > 30, go >= top + y - 1 { return }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }
    func updateUIView(_ v: PullDown.Probe, context: Context) {}
    static func dismantleUIView(_ v: PullDown.Probe, coordinator: C) { coordinator.deaf() }
}
