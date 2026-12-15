import SwiftUI
import UIKit

/// Touch-screen surface laid over the live Mac screen: a touch acts exactly where the finger is.
/// Touch screen and mouse at once:
/// tap = click where touched · double tap = double click · 2-finger tap = right click
/// 1-finger drag = move the pointer like a mouse · 2-finger drag = scroll · press-hold then drag = drag & drop
struct TouchScreenSurface: UIViewRepresentable {
    let client: RemoteClient
    /// Size of the displayed Mac image (to map touches onto it); nil until the first frame.
    var imageSize: CGSize?
    /// true = image fills the view (cropped), false = image fits inside it.
    var fill: Bool
    var naturalScroll: Bool
    var sensitivity: Double = 1.6
    /// true = 1-finger drag moves the pointer like a mouse; false = pure touch screen (1-finger drag scrolls).
    var mouseEffect: Bool = true
    var onDoubleTap: (() -> Void)? = nil
    /// A text selection has probably just been made (double tap or end of a drag).
    var onSelection: (() -> Void)? = nil
    /// Any other touch interaction (click, scroll): hides selection actions.
    var onInteract: (() -> Void)? = nil

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = true
        let c = context.coordinator

        let pan = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 1

        let scroll = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.scroll(_:)))
        scroll.minimumNumberOfTouches = 2
        scroll.maximumNumberOfTouches = 2

        let tap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap(_:)))
        let doubleTap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.doubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        tap.require(toFail: doubleTap)

        let twoFinger = UITapGestureRecognizer(target: c, action: #selector(Coordinator.rightClick(_:)))
        twoFinger.numberOfTouchesRequired = 2

        let drag = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.drag(_:)))
        drag.minimumPressDuration = 0.35
        drag.allowableMovement = .greatestFiniteMagnitude
        drag.numberOfTouchesRequired = 1

        scroll.delegate = c
        drag.delegate = c
        [pan, scroll, tap, doubleTap, twoFinger, drag].forEach(v.addGestureRecognizer)
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) { context.coordinator.parent = self }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: TouchScreenSurface
        private var dragging = false
        private let haptic = UIImpactFeedbackGenerator(style: .light)

        init(_ p: TouchScreenSurface) { parent = p }

        /// Converts a point of the view into 0...1 coordinates of the Mac screen.
        private func normalized(_ p: CGPoint, in view: UIView) -> (Double, Double) {
            let b = view.bounds
            var rect = b
            if let s = parent.imageSize, s.width > 0, s.height > 0, b.width > 0, b.height > 0 {
                let k = parent.fill ? max(b.width / s.width, b.height / s.height) : min(b.width / s.width, b.height / s.height)
                let w = s.width * k, h = s.height * k
                rect = CGRect(x: b.midX - w / 2, y: b.midY - h / 2, width: w, height: h)
            }
            let x = (p.x - rect.minX) / rect.width, y = (p.y - rect.minY) / rect.height
            return (min(max(Double(x), 0), 1), min(max(Double(y), 0), 1))
        }

        private func place(_ p: CGPoint, in view: UIView) {
            let (x, y) = normalized(p, in: view)
            parent.client.send(.moveTo(x: x, y: y), reliable: true)
        }

        /// Near a screen edge the Dock (or the menu bar) reacts to the hover first: it reveals itself and magnifies
        /// its icons. A click sent right after the jump would land on a neighbouring icon, so we let it settle.
        private func nearEdge(_ p: CGPoint, in view: UIView) -> Bool {
            let (x, y) = normalized(p, in: view)
            return y > 0.85 || x < 0.07 || x > 0.93
        }

        /// Moves the pointer, and when it is at an edge waits for the hover, re-aims at the final position, then clicks.
        private func clickAt(_ p: CGPoint, in v: UIView, _ button: MouseButton) {
            place(p, in: v)
            guard nearEdge(p, in: v) else { parent.client.click(button); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self, weak v] in
                guard let self, let v else { return }
                self.place(p, in: v)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.parent.client.click(button) }
            }
        }

        @objc func tap(_ g: UITapGestureRecognizer) {
            guard let v = g.view else { return }
            haptic.impactOccurred(); clickAt(g.location(in: v), in: v, .left)
            parent.onInteract?()
        }

        @objc func doubleTap(_ g: UITapGestureRecognizer) {
            guard let v = g.view else { return }
            haptic.impactOccurred(); place(g.location(in: v), in: v)
            parent.client.click(.left, count: 1)
            parent.client.click(.left, count: 2)
            parent.onDoubleTap?()
            parent.onSelection?()
        }

        @objc func rightClick(_ g: UITapGestureRecognizer) {
            guard let v = g.view else { return }
            haptic.impactOccurred(intensity: 1); clickAt(g.location(in: v), in: v, .right)
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard !dragging, let v = g.view else { return }
            if g.state == .began { parent.onInteract?() }
            let t = g.translation(in: v)
            g.setTranslation(.zero, in: v)
            guard parent.mouseEffect else {
                let s: Double = parent.naturalScroll ? 1 : -1
                parent.client.send(.scroll(dx: Double(t.x) * s * 2, dy: Double(t.y) * s * 2))
                return
            }
            // Same pointer acceleration as the trackpad.
            let vel = g.velocity(in: v)
            let gain = parent.sensitivity * (1 + min(hypot(vel.x, vel.y) / 1500, 2.0))
            parent.client.send(.move(dx: Double(t.x * gain), dy: Double(t.y * gain)))
        }

        @objc func scroll(_ g: UIPanGestureRecognizer) {
            guard !dragging, let v = g.view else { return }
            if g.state == .began { parent.onInteract?() }
            let t = g.translation(in: v)
            g.setTranslation(.zero, in: v)
            let s: Double = parent.naturalScroll ? 1 : -1
            parent.client.send(.scroll(dx: Double(t.x) * s * 2, dy: Double(t.y) * s * 2))
        }

        @objc func drag(_ g: UILongPressGestureRecognizer) {
            guard let v = g.view else { return }
            let p = g.location(in: v)
            switch g.state {
            case .began:
                dragging = true
                haptic.impactOccurred(intensity: 1)
                place(p, in: v)
                parent.client.send(.button(.left, down: true, clickCount: 1))
            case .changed:
                place(p, in: v)
            case .ended, .cancelled, .failed:
                if dragging {
                    place(p, in: v)
                    parent.client.send(.button(.left, down: false, clickCount: 1))
                    parent.onSelection?()
                }
                dragging = false
            default: break
            }
        }

        func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { false }
    }
}
