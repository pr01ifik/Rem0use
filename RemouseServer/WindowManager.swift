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
}
