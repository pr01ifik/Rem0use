import AppKit
import ApplicationServices

/// Lists and controls the windows of other apps through the Accessibility API.
enum WindowManager {
    // MARK: Attribute helpers

    private static func value(_ el: AXUIElement, _ attr: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success ? v : nil
    }
    private static func string(_ el: AXUIElement, _ attr: String) -> String? { value(el, attr) as? String }
    private static func bool(_ el: AXUIElement, _ attr: String) -> Bool { (value(el, attr) as? Bool) ?? false }
    private static func point(_ el: AXUIElement) -> CGPoint {
        var p = CGPoint.zero
        if let v = value(el, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
        return p
    }
    private static func size(_ el: AXUIElement) -> CGSize {
        var s = CGSize.zero
        if let v = value(el, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &s) }
        return s
    }
    private static func setPoint(_ el: AXUIElement, _ p: CGPoint) {
        var p = p
        if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(el, kAXPositionAttribute as CFString, v) }
    }
    private static func setSize(_ el: AXUIElement, _ s: CGSize) {
        var s = s
        if let v = AXValueCreate(.cgSize, &s) { AXUIElementSetAttributeValue(el, kAXSizeAttribute as CFString, v) }
    }

    private static func windows(pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.4)
        let all = (value(app, kAXWindowsAttribute) as? [AXUIElement]) ?? []
        return all.filter { string($0, kAXSubroleAttribute) == kAXStandardWindowSubrole as String }
    }

    private static func signature(pid: pid_t, _ w: AXUIElement) -> String {
        let p = point(w), s = size(w)
        return "\(pid)|\(string(w, kAXTitleAttribute) ?? "")|\(Int(p.x))|\(Int(p.y))|\(Int(s.width))|\(Int(s.height))"
    }

    // MARK: Listing

    static func list() -> [WindowInfo] {
        guard AXIsProcessTrusted() else { return [] }
        let me = ProcessInfo.processInfo.processIdentifier
        var result: [WindowInfo] = []
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.processIdentifier != me {
            var focusedWindow: CFTypeRef?
            if app.processIdentifier == frontPID {
                let ax = AXUIElementCreateApplication(app.processIdentifier)
                AXUIElementSetMessagingTimeout(ax, 0.4)
                focusedWindow = value(ax, kAXFocusedWindowAttribute) ?? value(ax, kAXMainWindowAttribute)
            }
            for w in windows(pid: app.processIdentifier) {
                result.append(WindowInfo(id: signature(pid: app.processIdentifier, w), pid: app.processIdentifier,
                                         app: app.localizedName ?? "", bundleID: app.bundleIdentifier ?? "",
                                         title: string(w, kAXTitleAttribute) ?? "", minimized: bool(w, kAXMinimizedAttribute),
                                         focused: focusedWindow.map { CFEqual($0, w) } ?? false))
            }
        }
        return result
    }

    // MARK: Actions

    static func perform(_ action: WindowAction, id: String, pid: pid_t) {
        guard AXIsProcessTrusted() else { return }
        if action == .hideApp || action == .quitApp || action == .forceQuitApp {
            guard pid != ProcessInfo.processInfo.processIdentifier, let app = NSRunningApplication(processIdentifier: pid) else { return }
            switch action {
            case .hideApp: app.hide()
            case .quitApp: app.terminate()
            default: app.forceTerminate()
            }
            return
        }
        let all = windows(pid: pid)
        let title = id.split(separator: "|", omittingEmptySubsequences: false).dropFirst().first.map(String.init)
        guard let w = all.first(where: { signature(pid: pid, $0) == id }) ?? all.first(where: { string($0, kAXTitleAttribute) == title }) else { return }

        switch action {
        case .hideApp, .quitApp, .forceQuitApp: break
        case .focus:
            AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, false as CFBoolean)
            NSRunningApplication(processIdentifier: pid)?.activate()
            AXUIElementPerformAction(w, kAXRaiseAction as CFString)
        case .close:
            if let b = value(w, kAXCloseButtonAttribute) { AXUIElementPerformAction(b as! AXUIElement, kAXPressAction as CFString) }
        case .minimize:
            AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, true as CFBoolean)
        case .fullscreen:
            let now = bool(w, "AXFullScreen")
            AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, (!now) as CFBoolean)
        case .maximize, .tileLeft, .tileRight:
            DispatchQueue.main.sync {
                guard let screen = NSScreen.screens.first else { return }
                let vis = screen.visibleFrame
                let top = screen.frame.maxY - vis.maxY          // AX uses a top-left origin
                var rect = CGRect(x: vis.minX, y: top, width: vis.width, height: vis.height)
                if action == .tileLeft { rect.size.width /= 2 }
                if action == .tileRight { rect.size.width /= 2; rect.origin.x += rect.size.width }
                AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, false as CFBoolean)
                setPoint(w, rect.origin); setSize(w, rect.size); setPoint(w, rect.origin)
                NSRunningApplication(processIdentifier: pid)?.activate()
                AXUIElementPerformAction(w, kAXRaiseAction as CFString)
            }
        }
    }

    // MARK: Pinch resize

    private static let resizeQueue = DispatchQueue(label: "rem0use.resize", qos: .userInteractive)
    private static var pinched: (win: AXUIElement, origin: CGPoint, size: CGSize)?
    /// Which sides of the grabbed window the finger is on (1 left, 2 right, 4 top, 8 bottom): a long press on a side resizes from it.
    private static var grabEdges = 0

    /// true when a standard window lies under the point (0...1 of the main display); false on the desktop, Dock, menu bar.
    static func windowExists(x: Double, y: Double) -> Bool {
        guard AXIsProcessTrusted() else { return true }
        let b = CGDisplayBounds(CGMainDisplayID())
        let pt = CGPoint(x: b.minX + x * (b.width - 1), y: b.minY + y * (b.height - 1))
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, 0.3)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(sys, Float(pt.x), Float(pt.y), &hit) == .success, var el = hit else { return false }
        for _ in 0..<12 {
            if string(el, kAXRoleAttribute) == kAXWindowRole as String { return true }
            guard let parent = value(el, kAXParentAttribute) else { return false }
            el = parent as! AXUIElement
        }
        return false
    }

    /// Finds the window under a point (0...1 of the main display) and remembers its frame.
    private static func grab(x: Double, y: Double) {
        let b = CGDisplayBounds(CGMainDisplayID())
        let pt = CGPoint(x: b.minX + x * (b.width - 1), y: b.minY + y * (b.height - 1))
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(pt.x), Float(pt.y), &hit) == .success,
              var el = hit else { pinched = nil; return }
        for _ in 0..<12 {
            if string(el, kAXRoleAttribute) == kAXWindowRole as String { break }
            guard let parent = value(el, kAXParentAttribute) else { pinched = nil; return }
            el = parent as! AXUIElement
        }
        guard string(el, kAXRoleAttribute) == kAXWindowRole as String else { pinched = nil; return }
        AXUIElementSetMessagingTimeout(el, 0.3)
        let o = point(el), sz = size(el)
        pinched = (el, o, sz)
        let band: CGFloat = 44
        let l = pt.x - o.x < band, r = o.x + sz.width - pt.x < band, bt = o.y + sz.height - pt.y < band
        let t = pt.y - o.y < band && (l || r)       // the top side alone is the title bar: it moves the window
        grabEdges = (l ? 1 : 0) | (r ? 2 : 0) | (t ? 4 : 0) | (bt ? 8 : 0)
    }

    /// The tiling a drop at this finger position (0...1 of the screen) would give.
    static func snapZone(x: Double, y: Double) -> WindowAction? {
        if x < 0.03 { return .tileLeft }
        if x > 0.97 { return .tileRight }
        if y < 0.02 { return .maximize }
        return nil
    }

    /// Fills the left half, the right half or all of the visible screen.
    /// The area (Cocoa coordinates) a tiling action fills.
    static func tileFrame(_ action: WindowAction) -> NSRect? {
        guard let screen = NSScreen.screens.first else { return nil }
        var r = screen.visibleFrame
        if action == .tileLeft { r.size.width /= 2 }
        if action == .tileRight { r.size.width /= 2; r.origin.x += r.size.width }
        return r
    }

    private static func snap(_ w: AXUIElement, _ action: WindowAction) {
        DispatchQueue.main.sync {
            guard let screen = NSScreen.screens.first else { return }
            let vis = screen.visibleFrame
            let top = screen.frame.maxY - vis.maxY          // AX uses a top-left origin
            var rect = CGRect(x: vis.minX, y: top, width: vis.width, height: vis.height)
            if action == .tileLeft { rect.size.width /= 2 }
            if action == .tileRight { rect.size.width /= 2; rect.origin.x += rect.size.width }
            setPoint(w, rect.origin); setSize(w, rect.size); setPoint(w, rect.origin)
        }
    }

    /// Moves the window under the fingers, wherever it is grabbed (title bar not needed, works for windows overflowing the screen).
    static func move(x: Double, y: Double, dx: Double, dy: Double, phase: Int) {
        resizeQueue.async {
            guard AXIsProcessTrusted() else { return }
            if phase == 0 { grab(x: x, y: y); return }
            guard let p = pinched else { return }
            if phase == 2 { pinched = nil; return }
            let b = CGDisplayBounds(CGMainDisplayID())
            // Keep the title bar reachable: never above the menu bar.
            let mx = dx * b.width, my = dy * b.height
            let e = grabEdges
            guard e != 0 else {
                // Near a side of the screen: show where the window will land (like macOS tiling).
                if let z = snapZone(x: x + dx, y: y + dy) { SnapPreview.show(z) } else { SnapPreview.hide() }
                setPoint(p.win, CGPoint(x: p.origin.x + mx, y: max(p.origin.y + my, b.minY + 25)))
                return
            }
            // Resize from the grabbed sides; the opposite sides stay where they are.
            var x = p.origin.x, y = p.origin.y, w = p.size.width, h = p.size.height
            if e & 1 != 0 { w = max(p.size.width - mx, 200); x = p.origin.x + p.size.width - w }
            if e & 2 != 0 { w = max(p.size.width + mx, 200) }
            if e & 4 != 0 { h = max(p.size.height - my, 120); y = p.origin.y + p.size.height - h }
            if e & 8 != 0 { h = max(p.size.height + my, 120) }
            setSize(p.win, CGSize(width: w, height: h))
            setPoint(p.win, CGPoint(x: x, y: max(y, b.minY + 25)))
        }
    }

    /// Resizes the window under the pinch around its centre. Setting the size first then the origin keeps it smooth.
    static func resize(x: Double, y: Double, scale: Double, dx: Double, dy: Double, phase: Int) {
        resizeQueue.async {
            guard AXIsProcessTrusted() else { return }
            if phase == 0 { grab(x: x, y: y); return }
            guard let p = pinched else { return }
            if phase == 2 { pinched = nil; return }
            let k = min(max(scale, 0.3), 4)
            let vis = CGDisplayBounds(CGMainDisplayID())
            let w = min(max(p.size.width * k, 200), vis.width)
            let h = min(max(p.size.height * k, 120), vis.height)
            let cx = p.origin.x + p.size.width / 2 + dx * vis.width, cy = p.origin.y + p.size.height / 2 + dy * vis.height
            let o = CGPoint(x: min(max(cx - w / 2, vis.minX), vis.maxX - w), y: min(max(cy - h / 2, vis.minY + 25), vis.maxY - h))
            setSize(p.win, CGSize(width: w, height: h))
            setPoint(p.win, o)
        }
    }
}

/// Hides the Mac's Dock while the iPhone shows the screen (the iPhone has its own dock), and puts it back afterwards.
/// The original settings are saved so they are restored even after a crash (at the next launch).
enum DockHider {
    private static let key = "dockHiderSaved"
    /// User option (menu bar checkbox): leave the Mac's Dock alone when off. On by default.
    static let enabledKey = "hideMacDock"
    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    @discardableResult
    private static func run(_ args: [String], exe: String = "/usr/bin/defaults") -> String? {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: exe); p.arguments = args
        p.standardOutput = pipe; p.standardError = Pipe()
        guard (try? p.run()) != nil else { return nil }
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Restarting the Dock makes it pop up over a full-screen app (a YouTube video, say), so while one is in front
    /// the settings are restored right away but the restart waits until the Mac leaves that Space.
    private static var pendingRestart: NSObjectProtocol?

    private static func cancelPendingRestart() {
        DispatchQueue.main.async {
            if let o = pendingRestart { NSWorkspace.shared.notificationCenter.removeObserver(o); pendingRestart = nil }
        }
    }

    /// True when the frontmost app has a window covering the whole display, menu bar included (native full screen).
    private static func frontmostIsFullScreen() -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        let screen = CGDisplayBounds(CGMainDisplayID())
        return list.contains { w in
            guard (w[kCGWindowOwnerPID as String] as? Int32) == pid, (w[kCGWindowLayer as String] as? Int) == 0,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  let r = CGRect(dictionaryRepresentation: b as CFDictionary) else { return false }
            return r.minY <= screen.minY + 1 && r.width >= screen.width - 1 && r.height >= screen.height - 1
        }
    }

    private static func restartDock() {
        run(["Dock"], exe: "/usr/bin/killall")
    }

    private static func restartDockWhenSafe() {
        DispatchQueue.main.async {
            if let o = pendingRestart { NSWorkspace.shared.notificationCenter.removeObserver(o); pendingRestart = nil }
            guard frontmostIsFullScreen() else { DispatchQueue.global(qos: .utility).async { restartDock() }; return }
            pendingRestart = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
                    guard !frontmostIsFullScreen() else { return }
                    if let o = pendingRestart { NSWorkspace.shared.notificationCenter.removeObserver(o); pendingRestart = nil }
                    DispatchQueue.global(qos: .utility).async { restartDock() }
                }
        }
    }

    static func hide() {
        guard enabled else { return }
        cancelPendingRestart()
        DispatchQueue.global(qos: .utility).async {
            let d = UserDefaults.standard
            guard d.dictionary(forKey: key) == nil else { return }   // already hidden by us
            d.set(["autohide": run(["read", "com.apple.dock", "autohide"]) ?? "",
                   "delay": run(["read", "com.apple.dock", "autohide-delay"]) ?? ""], forKey: key)
            run(["write", "com.apple.dock", "autohide", "-bool", "true"])
            run(["write", "com.apple.dock", "autohide-delay", "-float", "1000"])   // never pops up when the pointer touches the bottom
            run(["Dock"], exe: "/usr/bin/killall")
        }
    }

    static func restore(sync: Bool = false) {
        let work = {
            let d = UserDefaults.standard
            guard let saved = d.dictionary(forKey: key) as? [String: String] else { return }
            if let a = saved["autohide"], !a.isEmpty { run(["write", "com.apple.dock", "autohide", "-bool", a == "1" ? "true" : "false"]) }
            else { run(["delete", "com.apple.dock", "autohide"]) }
            if let v = saved["delay"], !v.isEmpty { run(["write", "com.apple.dock", "autohide-delay", "-float", v]) }
            else { run(["delete", "com.apple.dock", "autohide-delay"]) }
            d.removeObject(forKey: key)
            if sync { restartDock() } else { restartDockWhenSafe() }
        }
        if sync { work() } else { DispatchQueue.global(qos: .utility).async(execute: work) }
    }
}


/// Translucent rounded rectangle shown on the Mac (and so on the iPhone's screen view) where a dragged window will snap.
@MainActor
enum SnapPreview {
    private static var window: NSWindow?
    private static var current: WindowAction?

    static func show(_ action: WindowAction) {
        DispatchQueue.main.async {
            guard current != action, let r = WindowManager.tileFrame(action) else { return }
            current = action
            let frame = r.insetBy(dx: 8, dy: 8)
            if window == nil {
                let w = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
                w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false
                w.ignoresMouseEvents = true; w.level = .statusBar
                w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
                let v = NSVisualEffectView(frame: NSRect(origin: .zero, size: frame.size))
                v.material = .hudWindow; v.blendingMode = .behindWindow; v.state = .active
                v.autoresizingMask = [.width, .height]
                v.wantsLayer = true
                v.layer?.cornerRadius = 22; v.layer?.masksToBounds = true
                v.layer?.borderWidth = 3; v.layer?.borderColor = NSColor.white.withAlphaComponent(0.75).cgColor
                w.contentView = v
                w.alphaValue = 0
                window = w
            }
            window?.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                window?.animator().setFrame(frame, display: true)
                window?.animator().alphaValue = 1
            }
        }
    }

    static func hide() {
        DispatchQueue.main.async {
            guard current != nil else { return }
            current = nil
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.15
                window?.animator().alphaValue = 0
            }, completionHandler: { if current == nil { window?.orderOut(nil) } })
        }
    }
}
