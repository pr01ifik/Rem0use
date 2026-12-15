import SwiftUI
import UIKit

/// Touch-screen surface laid over the live Mac screen: a touch acts exactly where the finger is.
/// Touch screen and mouse at once:
/// tap = click where touched · double tap = double click · 2-finger tap = right click
/// 1-finger drag = move the pointer like a mouse · 2-finger drag = scroll · press-hold then drag = pick the window up and move it (pinch with a 2nd finger to resize) · press-hold still then release = right click, then move = mouse drag / selection rectangle · pinch = resize the window · 3-finger drag = move the window
/// UIView that also reports its raw touches (for the two-finger resize).
final class TouchView: UIView {
    weak var coordinator: TouchScreenSurface.Coordinator?
    private func report(_ event: UIEvent?) { coordinator?.touchesUpdated(Array(event?.allTouches ?? []), in: self) }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { super.touchesBegan(t, with: e); report(e) }
    override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) { super.touchesMoved(t, with: e); report(e) }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent?) { super.touchesEnded(t, with: e); report(e) }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent?) { super.touchesCancelled(t, with: e); report(e) }
}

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
        let v = TouchView()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = true
        let c = context.coordinator
        v.coordinator = c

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
        drag.minimumPressDuration = 0.3
        drag.allowableMovement = .greatestFiniteMagnitude
        drag.numberOfTouchesRequired = 1

        let move3 = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.moveWindow(_:)))
        move3.minimumNumberOfTouches = 3
        move3.maximumNumberOfTouches = 3
        scroll.delegate = c
        drag.delegate = c
        [pan, scroll, move3, tap, doubleTap, twoFinger, drag].forEach(v.addGestureRecognizer)
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
        // Mouse mode: the hold only counts if the finger stays put, like the trackpad (otherwise a slow move would start a drag).
        for case let g as UILongPressGestureRecognizer in uiView.gestureRecognizers ?? [] {
            g.allowableMovement = mouseEffect ? 8 : .greatestFiniteMagnitude
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: TouchScreenSurface
        private var dragging = false
        private var resizing = false
        private var moveStart: CGPoint = .zero
        private var lastPinch = Date.distantPast
        private let haptic = UIImpactFeedbackGenerator(style: .light)

        init(_ p: TouchScreenSurface) { parent = p }

        /// Converts a point of the view into 0...1 coordinates of the Mac screen.
        private func normalized(_ p: CGPoint, in view: UIView) -> (Double, Double) {
            let (x, y) = rawNormalized(p, in: view)
            return (min(max(x, 0), 1), min(max(y, 0), 1))
        }

        private func rawNormalized(_ p: CGPoint, in view: UIView) -> (Double, Double) {
            let b = view.bounds
            var rect = b
            if let s = parent.imageSize, s.width > 0, s.height > 0, b.width > 0, b.height > 0 {
                let k = parent.fill ? max(b.width / s.width, b.height / s.height) : min(b.width / s.width, b.height / s.height)
                let w = s.width * k, h = s.height * k
                rect = CGRect(x: b.midX - w / 2, y: b.midY - h / 2, width: w, height: h)
            }
            let x = (p.x - rect.minX) / rect.width, y = (p.y - rect.minY) / rect.height
            return (Double(x), Double(y))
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
            if parent.mouseEffect { haptic.impactOccurred(); parent.client.click(.left); parent.onInteract?(); return }
            haptic.impactOccurred(); clickAt(g.location(in: v), in: v, .left)
            parent.onInteract?()
        }

        @objc func doubleTap(_ g: UITapGestureRecognizer) {
            guard let v = g.view else { return }
            haptic.impactOccurred()
            if !parent.mouseEffect { place(g.location(in: v), in: v) }
            parent.client.click(.left, count: 1)
            parent.client.click(.left, count: 2)
            parent.onDoubleTap?()
            parent.onSelection?()
        }

        @objc func rightClick(_ g: UITapGestureRecognizer) {
            guard let v = g.view else { return }
            if parent.mouseEffect { haptic.impactOccurred(intensity: 1); parent.client.click(.right); return }
            haptic.impactOccurred(intensity: 1); clickAt(g.location(in: v), in: v, .right)
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard !dragging, let v = g.view else { return }
            if g.state == .began {
                parent.onInteract?()
                if !parent.mouseEffect { place(g.location(in: v), in: v) }
            }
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
            guard !dragging, !resizing, let v = g.view else { return }
            if g.state == .began { parent.onInteract?() }
            let t = g.translation(in: v)
            g.setTranslation(.zero, in: v)
            let s: Double = parent.naturalScroll ? 1 : -1
            parent.client.send(.scroll(dx: Double(t.x) * s * 2, dy: Double(t.y) * s * 2))
        }

        /// 3-finger drag = moves the window under the fingers (no need to reach its title bar).
        @objc func moveWindow(_ g: UIPanGestureRecognizer) {
            guard !parent.mouseEffect, let v = g.view else { return }
            let start = g.location(in: v)
            switch g.state {
            case .began:
                moveStart = start
                haptic.impactOccurred(intensity: 0.8)
                parent.onInteract?()
                let (x, y) = normalized(start, in: v)
                parent.client.send(.moveWindow(x: x, y: y, dx: 0, dy: 0, phase: 0), reliable: true)
            case .changed, .ended:
                let t = g.translation(in: v)
                let a = rawNormalized(moveStart, in: v), b = rawNormalized(CGPoint(x: moveStart.x + t.x, y: moveStart.y + t.y), in: v)
                let ended = g.state == .ended
                if ended || Date().timeIntervalSince(lastPinch) >= 1.0 / 60 {
                    lastPinch = Date()
                    parent.client.send(.moveWindow(x: a.0, y: a.1, dx: b.0 - a.0, dy: b.1 - a.1, phase: 1), reliable: ended)
                }
                if ended { let f = normalized(g.location(in: v), in: v); parent.client.send(.moveWindow(x: f.0, y: f.1, dx: 0, dy: 0, phase: 2), reliable: true) }
            case .cancelled, .failed:
                parent.client.send(.moveWindow(x: 0.5, y: 0.5, dx: 0, dy: 0, phase: 2), reliable: true)
            default: break
            }
        }

        // MARK: Two-finger pinch resize (tracked from raw touches so it also works while a window is being dragged)
        private var pinchTracking = false
        private var pinchD0: CGFloat = 0
        private var pinchC0 = CGPoint.zero
        private var grabPoint = CGPoint.zero
        private var lastSingle: CGPoint?

        func touchesUpdated(_ touches: [UITouch], in v: UIView) {
            if parent.mouseEffect { if resizing { endResize(in: v) }; pinchTracking = false; return }   // mouse mode: no window gestures
            let live = touches.filter { $0.phase != .ended && $0.phase != .cancelled }
            if live.count == 1 { lastSingle = live[0].location(in: v) }
            guard live.count == 2 else {
                if resizing { endResize(in: v) }
                pinchTracking = false
                return
            }
            let a = live[0].location(in: v), b = live[1].location(in: v)
            let d = hypot(a.x - b.x, a.y - b.y), c = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            if !pinchTracking {
                pinchTracking = true; pinchD0 = max(d, 1); pinchC0 = c
                grabPoint = lastSingle ?? a
                return
            }
            if !resizing {
                guard abs(d - pinchD0) > max(14, pinchD0 * 0.1) else { return }
                // A drag with one finger may be in progress: let go of the mouse button, the pinch takes over.
                holdTimer?.invalidate()
                if pressed { parent.client.send(.button(.left, down: false, clickCount: 1), reliable: true) }
                pressed = false; dragging = false; windowMode = false
                resizing = true
                pinchD0 = max(d, 1); pinchC0 = c
                haptic.impactOccurred(intensity: 0.8)
                parent.onInteract?()
                let (x, y) = normalized(grabPoint, in: v)
                parent.client.send(.resizeWindow(x: x, y: y, scale: 1, dx: 0, dy: 0, phase: 0), reliable: true)
                return
            }
            guard Date().timeIntervalSince(lastPinch) >= 1.0 / 60 else { return }
            lastPinch = Date()
            sendResize(d: d, c: c, in: v, reliable: false)
        }

        private func sendResize(d: CGFloat, c: CGPoint, in v: UIView, reliable: Bool) {
            let (x, y) = normalized(grabPoint, in: v)
            let n0 = rawNormalized(pinchC0, in: v), n1 = rawNormalized(c, in: v)
            parent.client.send(.resizeWindow(x: x, y: y, scale: Double(d / pinchD0), dx: n1.0 - n0.0, dy: n1.1 - n0.1, phase: 1), reliable: reliable)
        }

        private func endResize(in v: UIView) {
            let (x, y) = normalized(grabPoint, in: v)
            parent.client.send(.resizeWindow(x: x, y: y, scale: 1, dx: 0, dy: 0, phase: 2), reliable: true)
            resizing = false
        }

        // Long press = pick the window up wherever it is touched: it follows the finger, and a second finger pinches it
        // bigger or smaller. Keep holding still a little longer instead = mouse drag (text selection, drag & drop).
        private var pressOrigin: CGPoint = .zero
        private var pressed = false       // left button currently held on the Mac (mouse drag mode)
        private var windowMode = false    // window picked up
        private var snapZone = false
        private var armed = false         // held still long enough: right click / mouse drag
        private var holdTimer: Timer?
        private var lastSent = Date.distantPast

        private func release(_ v: UIView?, at p: CGPoint? = nil) {
            if windowMode {
                var x = 0.5, y = 0.5
                if let v, let p { (x, y) = normalized(p, in: v) }   // where the window was dropped: sides snap to half screen
                parent.client.send(.moveWindow(x: x, y: y, dx: 0, dy: 0, phase: 2), reliable: true)
                windowMode = false
            }
        }

        private var mouseDragLast = CGPoint.zero

        /// Mouse mode: hold then drag = drag & drop with the pointer, exactly like the trackpad tab.
        private func mouseDrag(_ g: UILongPressGestureRecognizer, _ v: UIView) {
            let p = g.location(in: v)
            switch g.state {
            case .began:
                dragging = true; mouseDragLast = p
                haptic.impactOccurred(intensity: 1)
                parent.onInteract?()
                parent.client.send(.button(.left, down: true, clickCount: 1), reliable: true)
            case .changed:
                let d = CGPoint(x: p.x - mouseDragLast.x, y: p.y - mouseDragLast.y)
                mouseDragLast = p
                parent.client.send(.move(dx: Double(d.x * parent.sensitivity), dy: Double(d.y * parent.sensitivity)))
            case .ended, .cancelled, .failed:
                if dragging { parent.client.send(.button(.left, down: false, clickCount: 1), reliable: true); parent.onSelection?() }
                dragging = false
            default: break
            }
        }

        @objc func drag(_ g: UILongPressGestureRecognizer) {
            guard let v = g.view else { return }
            if parent.mouseEffect { mouseDrag(g, v); return }
            let p = g.location(in: v)
            switch g.state {
            case .began:
                dragging = true; pressed = false; windowMode = false; armed = false
                pressOrigin = p
                haptic.impactOccurred(intensity: 0.6)
                parent.onInteract?()
                // Pick the window up right away; it only starts moving once the finger does.
                let (x, y) = normalized(p, in: v)
                parent.client.send(.moveWindow(x: x, y: y, dx: 0, dy: 0, phase: 0), reliable: true)
                holdTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in
                    // Held still: no longer moves the window. Release = right click, move = mouse drag (selection rectangle, text).
                    guard let self, self.dragging, !self.windowMode, !self.pressed else { return }
                    self.parent.client.send(.moveWindow(x: 0.5, y: 0.5, dx: 0, dy: 0, phase: 2), reliable: true)
                    self.armed = true
                    self.haptic.impactOccurred(intensity: 1)
                }
            case .changed:
                guard dragging else { return }
                if !pressed && !windowMode {
                    guard hypot(p.x - pressOrigin.x, p.y - pressOrigin.y) > 8 else { return }
                    holdTimer?.invalidate()
                    if armed {
                        pressed = true
                        place(pressOrigin, in: v)
                        parent.client.send(.button(.left, down: true, clickCount: 1), reliable: true)
                    } else {
                        windowMode = true
                        haptic.impactOccurred(intensity: 0.9)
                    }
                }
                // Unreliable + throttled to ~120 Hz: nothing queues up, the window follows the finger.
                let now = Date()
                guard now.timeIntervalSince(lastSent) >= 1.0 / 120 else { return }
                lastSent = now
                if windowMode {
                    let a = rawNormalized(pressOrigin, in: v), b = rawNormalized(p, in: v)
                    let inZone = b.0 < 0.03 || b.0 > 0.97 || b.1 < 0.02
                    if inZone && !snapZone { haptic.impactOccurred(intensity: 1) }
                    snapZone = inZone
                    parent.client.send(.moveWindow(x: a.0, y: a.1, dx: b.0 - a.0, dy: b.1 - a.1, phase: 1))
                } else {
                    let (x, y) = normalized(p, in: v)
                    parent.client.send(.moveTo(x: x, y: y))
                }
            case .ended, .cancelled, .failed:
                holdTimer?.invalidate(); holdTimer = nil
                if dragging {
                    if windowMode {
                        let a = rawNormalized(pressOrigin, in: v), b = rawNormalized(p, in: v)
                        if g.state == .ended { parent.client.send(.moveWindow(x: a.0, y: a.1, dx: b.0 - a.0, dy: b.1 - a.1, phase: 1), reliable: true) }
                        release(v, at: g.state == .ended ? p : nil)
                    } else if pressed {
                        place(p, in: v)
                        parent.client.send(.button(.left, down: false, clickCount: 1), reliable: true)
                        parent.onSelection?()
                    } else {
                        release(v)
                        if g.state == .ended { clickAt(pressOrigin, in: v, armed ? .right : .left) }   // held still then released: context menu
                    }
                }
                dragging = false; pressed = false; windowMode = false
            default: break
            }
        }

        func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool {
            // Pinch and 2-finger scroll run together; the scroll stops as soon as the pinch starts.
            (a is UIPinchGestureRecognizer && b is UIPanGestureRecognizer) || (a is UIPanGestureRecognizer && b is UIPinchGestureRecognizer)
        }
    }
}
