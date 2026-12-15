import SwiftUI
import UIKit

/// Multi-touch trackpad surface:
/// 1 finger = move · tap = click · 2-finger tap = right click · double tap = double click
/// 2-finger drag = scroll · tap-hold then drag = drag & drop
struct TrackpadSurface: UIViewRepresentable {
    let client: RemoteClient
    var sensitivity: Double
    var naturalScroll: Bool
    /// Called on a double tap (a double click on text usually means the user wants to type).
    var onDoubleTap: (() -> Void)? = nil
    /// Called when a text selection probably just happened (double tap, or end of a drag).
    var onSelection: (() -> Void)? = nil

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = true
        let c = context.coordinator

        let pan = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = c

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
        drag.allowableMovement = 8
        drag.numberOfTouchesRequired = 1

        [pan, scroll, tap, doubleTap, twoFinger, drag].forEach(v.addGestureRecognizer)
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: TrackpadSurface
        private var dragging = false
        private var dragLast: CGPoint = .zero
        private let haptic = UIImpactFeedbackGenerator(style: .light)

        init(_ p: TrackpadSurface) { parent = p }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard !dragging, let view = g.view else { return }
            let t = g.translation(in: view)
            g.setTranslation(.zero, in: view)
            // Pointer acceleration: slow = precise, fast flick = long distance.
            let v = g.velocity(in: view)
            let gain = parent.sensitivity * (1 + min(hypot(v.x, v.y) / 1500, 2.0))
            parent.client.send(.move(dx: Double(t.x * gain), dy: Double(t.y * gain)))
        }

        @objc func scroll(_ g: UIPanGestureRecognizer) {
            guard let view = g.view else { return }
            let t = g.translation(in: view)
            g.setTranslation(.zero, in: view)
            let s: Double = parent.naturalScroll ? 1 : -1
            parent.client.send(.scroll(dx: Double(t.x) * s * 2, dy: Double(t.y) * s * 2))
        }

        @objc func tap(_ g: UITapGestureRecognizer) { haptic.impactOccurred(); parent.client.click(.left) }
        @objc func doubleTap(_ g: UITapGestureRecognizer) {
            haptic.impactOccurred()
            parent.client.click(.left, count: 1)
            parent.client.click(.left, count: 2)
            parent.onDoubleTap?()
            parent.onSelection?()
        }
        @objc func rightClick(_ g: UITapGestureRecognizer) { haptic.impactOccurred(intensity: 1); parent.client.click(.right) }

        @objc func drag(_ g: UILongPressGestureRecognizer) {
            guard let view = g.view else { return }
            let p = g.location(in: view)
            switch g.state {
            case .began:
                dragging = true
                dragLast = p
                haptic.impactOccurred(intensity: 1)
                parent.client.send(.button(.left, down: true, clickCount: 1))
            case .changed:
                let d = CGPoint(x: p.x - dragLast.x, y: p.y - dragLast.y)
                dragLast = p
                parent.client.send(.move(dx: Double(d.x * parent.sensitivity), dy: Double(d.y * parent.sensitivity)))
            case .ended, .cancelled, .failed:
                if dragging { parent.client.send(.button(.left, down: false, clickCount: 1)); parent.onSelection?() }
                dragging = false
            default: break
            }
        }

        func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { true }
    }
}
