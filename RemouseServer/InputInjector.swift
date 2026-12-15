import AppKit
import CoreGraphics

/// Turns remote messages into real macOS input events (needs Accessibility permission).
final class InputInjector {
    private var leftDown = false
    private var rightDown = false

    private static let keyCodes: [String: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
        "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21,
        "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29, "o": 31, "u": 32,
        "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46, ",": 43, ".": 47, "/": 44,
    ]

    /// Named keys usable with `keyState` (gamepad mode).
    private static let namedKeys: [String: CGKeyCode] = [
        "space": 49, "return": 36, "escape": 53, "tab": 48, "delete": 51, "shift": 56,
        "left": 123, "right": 124, "down": 125, "up": 126,
    ]
    private var heldKeys = Set<CGKeyCode>()

    private static func code(for key: SpecialKey) -> CGKeyCode {
        switch key {
        case .returnKey: 36
        case .tab: 48
        case .space: 49
        case .delete: 51
        case .escape: 53
        case .left: 123
        case .right: 124
        case .down: 125
        case .up: 126
        }
    }

    private static func flags(_ mods: [Modifier]) -> CGEventFlags {
        var f: CGEventFlags = []
        for m in mods {
            switch m {
            case .command: f.insert(.maskCommand)
            case .option: f.insert(.maskAlternate)
            case .control: f.insert(.maskControl)
            case .shift: f.insert(.maskShift)
            }
        }
        return f
    }

    func handle(_ message: ClientMessage) {
        switch message {
        case .move(let dx, let dy): move(dx: dx, dy: dy)
        case .moveTo(let x, let y): moveTo(x: x, y: y)
        case .button(let b, let down, let count): button(b, down: down, count: count)
        case .scroll(let dx, let dy): scroll(dx: dx, dy: dy)
        case .text(let s): type(s)
        case .key(let k, let mods): tap(Self.code(for: k), flags: Self.flags(mods))
        case .shortcut(let key, let mods):
            if let code = Self.keyCodes[key.lowercased()] { tap(code, flags: Self.flags(mods)) }
        case .media(let a): media(a)
        case .keyState(let key, let down): keyState(key, down: down)
        default: break
        }
    }

    // MARK: Mouse

    private var desktopBounds: CGRect {
        var count: UInt32 = 0
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        CGGetActiveDisplayList(16, &ids, &count)
        return ids.prefix(Int(count)).reduce(CGRect.null) { $0.union(CGDisplayBounds($1)) }
    }

    private func move(dx: Double, dy: Double) {
        let current = CGEvent(source: nil)?.location ?? .zero
        let bounds = desktopBounds
        let p = CGPoint(x: min(max(current.x + dx, bounds.minX), bounds.maxX - 1),
                        y: min(max(current.y + dy, bounds.minY), bounds.maxY - 1))
        let type: CGEventType = leftDown ? .leftMouseDragged : rightDown ? .rightMouseDragged : .mouseMoved
        let button: CGMouseButton = rightDown ? .right : .left
        guard let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: button) else { return }
        e.setDoubleValueField(.mouseEventDeltaX, value: dx)
        e.setDoubleValueField(.mouseEventDeltaY, value: dy)
        e.post(tap: .cghidEventTap)
    }

    private func moveTo(x: Double, y: Double) {
        let b = CGDisplayBounds(CGMainDisplayID())
        let p = CGPoint(x: b.minX + min(max(x, 0), 1) * (b.width - 1), y: b.minY + min(max(y, 0), 1) * (b.height - 1))
        let type: CGEventType = leftDown ? .leftMouseDragged : rightDown ? .rightMouseDragged : .mouseMoved
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: rightDown ? .right : .left)?
            .post(tap: .cghidEventTap)
    }

    private func button(_ b: MouseButton, down: Bool, count: Int) {
        let p = CGEvent(source: nil)?.location ?? .zero
        let type: CGEventType
        let cg: CGMouseButton
        switch (b, down) {
        case (.left, true): type = .leftMouseDown; cg = .left; leftDown = true
        case (.left, false): type = .leftMouseUp; cg = .left; leftDown = false
        case (.right, true): type = .rightMouseDown; cg = .right; rightDown = true
        case (.right, false): type = .rightMouseUp; cg = .right; rightDown = false
        }
        guard let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: cg) else { return }
        e.setIntegerValueField(.mouseEventClickState, value: Int64(max(count, 1)))
        e.post(tap: .cghidEventTap)
    }

    private func scroll(dx: Double, dy: Double) {
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                wheel1: Int32(dy.rounded()), wheel2: Int32(dx.rounded()), wheel3: 0)?
            .post(tap: .cghidEventTap)
    }

    /// Release anything left pressed when the phone disconnects.
    func releaseAll() {
        if leftDown { button(.left, down: false, count: 1) }
        if rightDown { button(.right, down: false, count: 1) }
        for code in heldKeys { postKey(code, down: false) }
        heldKeys.removeAll()
    }

    // MARK: Keyboard

    private func tap(_ code: CGKeyCode, flags: CGEventFlags) {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    /// Holds or releases a single key (gamepad buttons): no auto-tap, the state follows the finger.
    private func keyState(_ name: String, down: Bool) {
        guard let code = Self.namedKeys[name] ?? Self.keyCodes[name.lowercased()] else { return }
        if down { guard heldKeys.insert(code).inserted else { return } }
        else { guard heldKeys.remove(code) != nil else { return } }
        postKey(code, down: down)
    }

    private func postKey(_ code: CGKeyCode, down: Bool) {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
        // Shift (56) is a modifier: it must also show up in the flags of the other keys while held.
        e?.flags = heldKeys.contains(56) ? .maskShift : []
        e?.post(tap: .cghidEventTap)
    }

    private func type(_ text: String) {
        for ch in text {
            if ch == "\n" { tap(36, flags: []); continue }
            let units = Array(String(ch).utf16)
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
                e?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                e?.post(tap: .cghidEventTap)
            }
        }
    }

    // MARK: Media keys

    private func media(_ action: MediaAction) {
        let key: Int32 = switch action {
        case .volumeUp: 0
        case .volumeDown: 1
        case .brightnessUp: 2
        case .brightnessDown: 3
        case .mute: 7
        case .playPause: 16
        case .next: 17
        case .previous: 18
        }
        for down in [true, false] {
            let flags: Int = down ? 0xA00 : 0xB00
            let data1 = Int((key << 16)) | flags
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(flags)),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: data1, data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
