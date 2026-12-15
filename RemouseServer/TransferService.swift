import AppKit
import ApplicationServices

/// Collects what an app is showing so it can be sent to the iPhone:
/// the current tab's URL for browsers, otherwise the selected text (copied with ⌘C).
enum TransferService {
    struct Payload { let kind: TransferKind; let value: String; let title: String }

    private static let safari = "com.apple.Safari"
    private static let chromium: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.brave.Browser", "com.microsoft.edgemac",
        "company.thebrowser.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
    ]
    /// Browsers without (or with unreliable) AppleScript: the address bar is copied with ⌘L, ⌘C.
    private static let others: Set<String> = [
        "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "app.zen-browser.zen",
        "org.mozilla.nightly", "com.duckduckgo.macos.browser", "org.chromium.Chromium",
        "com.operasoftware.OperaGX", "com.sigmaos.sigmaos.macos", "ru.yandex.desktop.yandex-browser",
    ]

    @MainActor
    static func collect(pid: pid_t, bundleID: String, copy: @MainActor (_ key: String) -> Void) async -> Payload {
        let isBrowser = bundleID == safari || chromium.contains(bundleID) || others.contains(bundleID)
        if bundleID == safari || chromium.contains(bundleID) {
            if let p = await browserTab(bundleID) { return p }
        }
        if isBrowser, let p = await addressBar(pid: pid, copy: copy) { return p }
        if let p = await appleAppItem(bundleID) { return p }
        if bundleID == "com.apple.mail", let p = await mailMessage() { return p }
        if bundleID == "com.apple.MobileSMS", let p = await messagesConversation(pid: pid) { return p }
        // Any other app: what is selected (read directly, no clipboard), a music track, a link in a document…
        if let t = accessibilitySelection(pid: pid) { return payload(for: t) }
        if bundleID == "com.spotify.client", let p = await spotifyTrack() { return p }
        let p = await selection(pid: pid, copy: copy)
        if p.kind != .nothing { return p }
        if let u = universal(pid: pid) { return u }
        if let a = iPhoneApp(pid: pid, bundleID: bundleID) { return a }
        return titleOnly(pid: pid) ?? p
    }

    // MARK: Open the same app on the iPhone

    /// iPhone URL schemes of Apple apps that exist on both platforms.
    private static let appSchemes: [String: String] = [
        "com.apple.Notes": "mobilenotes://", "com.apple.mail": "message://", "com.apple.Maps": "maps://",
        "com.apple.Music": "music://", "com.apple.reminders": "x-apple-reminderkit://", "com.apple.iCal": "calshow://",
        "com.apple.FaceTime": "facetime://", "com.apple.Photos": "photos-redirect://", "com.apple.podcasts": "podcasts://",
        "com.apple.iBooksX": "itms-books://", "com.apple.shortcuts": "shortcuts://", "com.apple.Home": "x-hm://",
        "com.apple.MobileSMS": "sms:", "com.apple.TV": "videos://", "com.apple.AddressBook": "contacts://",
        "com.apple.findmy": "findmy://", "com.apple.Passwords": "apple-passwords://",
    ]

    /// Apple app → its iPhone twin; any other app → its App Store search page on the iPhone.
    private static func iPhoneApp(pid: pid_t, bundleID: String) -> Payload? {
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? ""
        if let scheme = appSchemes[bundleID] { return Payload(kind: .url, value: scheme, title: name) }
        guard !name.isEmpty, !bundleID.hasPrefix("com.apple."),
              let q = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return Payload(kind: .url, value: "itms-apps://search.itunes.apple.com/WebObjects/MZSearch.woa/wa/search?q=\(q)", title: name)
    }

    private static func titleOnly(pid: pid_t) -> Payload? {
        let app = AXUIElementCreateApplication(pid)
        var w: CFTypeRef?, t: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &w) == .success,
              let w, CFGetTypeID(w) == AXUIElementGetTypeID(),
              AXUIElementCopyAttributeValue(w as! AXUIElement, kAXTitleAttribute as CFString, &t) == .success,
              let s = (t as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return Payload(kind: .text, value: s, title: "")
    }

    /// Any app, whatever it shows: a link under focus, the document open in the window (web address or file name),
    /// else the window title, so something always reaches the iPhone.
    private static func universal(pid: pid_t) -> Payload? {
        let app = AXUIElementCreateApplication(pid)
        func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
            var v: CFTypeRef?
            return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
        }
        func element(_ v: CFTypeRef?) -> AXUIElement? {
            guard let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
            return (v as! AXUIElement)
        }
        let window = element(attr(app, kAXFocusedWindowAttribute)) ?? element(attr(app, kAXMainWindowAttribute))
        let title = (window.flatMap { attr($0, kAXTitleAttribute) } as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        for el in [element(attr(app, kAXFocusedUIElementAttribute)), window].compactMap({ $0 }) {
            if let u = attr(el, kAXURLAttribute) as? URL ?? (attr(el, kAXURLAttribute) as? String).flatMap(URL.init(string:)),
               ["http", "https"].contains(u.scheme) { return Payload(kind: .url, value: u.absoluteString, title: title) }
        }
        if let w = window, let d = attr(w, kAXDocumentAttribute) as? String, let u = URL(string: d) {
            if ["http", "https"].contains(u.scheme) { return Payload(kind: .url, value: d, title: title) }
            if u.isFileURL { return Payload(kind: .text, value: u.lastPathComponent, title: title) }
        }
        return nil
    }

    // MARK: Browsers (AppleScript; macOS asks the user to allow it the first time)

    private static func browserTab(_ id: String) async -> Payload? {
        let script = id == safari
            ? "tell application id \"\(id)\" to return (URL of current tab of front window) & linefeed & (name of current tab of front window)"
            : "tell application id \"\(id)\" to return (URL of active tab of front window) & linefeed & (title of active tab of front window)"
        let out: String? = await Task.detached {
            var err: NSDictionary?
            let r = NSAppleScript(source: script)?.executeAndReturnError(&err).stringValue
            if let err { NSLog("Rem0use transfer AppleScript failed: \(err)") }
            return r
        }.value
        guard let out, !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "\n")
        let url = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        guard URL(string: url)?.scheme != nil else { return nil }
        return Payload(kind: .url, value: url, title: parts.dropFirst().joined(separator: " "))
    }

    /// Any browser: focus the address bar, copy it, restore the clipboard.
    @MainActor
    private static func addressBar(pid: pid_t, copy: @MainActor (_ key: String) -> Void) async -> Payload? {
        let pb = NSPasteboard.general
        let saved = pb.string(forType: .string)
        let before = pb.changeCount
        NSRunningApplication(processIdentifier: pid)?.activate()
        try? await Task.sleep(for: .milliseconds(300))
        copy("l")
        try? await Task.sleep(for: .milliseconds(250))
        copy("c")
        try? await Task.sleep(for: .milliseconds(300))
        copy("escape")
        defer { if pb.changeCount != before { pb.clearContents(); if let saved { pb.setString(saved, forType: .string) } } }
        guard pb.changeCount != before, let text = pb.string(forType: .string) else { return nil }
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.contains("://"), !t.contains(where: \.isWhitespace), t.contains(".") { t = "https://" + t }
        guard !t.contains(where: \.isWhitespace), let u = URL(string: t), ["http", "https"].contains(u.scheme) else { return nil }
        return Payload(kind: .url, value: t, title: "")
    }

    // MARK: Any other app

    /// Selected text through Accessibility: works in most native and Electron apps without touching the clipboard.
    private static func accessibilitySelection(pid: pid_t) -> String? {
        let app = AXUIElementCreateApplication(pid)
        func text(of el: AXUIElement) -> String? {
            var v: CFTypeRef?
            guard AXUIElementCopyAttributeValue(el, kAXSelectedTextAttribute as CFString, &v) == .success,
                  let s = v as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return s
        }
        var f: CFTypeRef?
        if AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &f) == .success,
           let f, CFGetTypeID(f) == AXUIElementGetTypeID(), let s = text(of: f as! AXUIElement) { return s }
        return nil
    }

    /// Messages: the conversation shown in the window, as an sms: link that opens the same thread on the iPhone.
    private static func messagesConversation(pid: pid_t) async -> Payload? {
        let app = AXUIElementCreateApplication(pid)
        var w: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &w) == .success
                || AXUIElementCopyAttributeValue(app, kAXMainWindowAttribute as CFString, &w) == .success,
              let w, CFGetTypeID(w) == AXUIElementGetTypeID() else { return nil }
        var t: CFTypeRef?
        guard AXUIElementCopyAttributeValue(w as! AXUIElement, kAXTitleAttribute as CFString, &t) == .success,
              let title = (t as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
        let safe = title.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        // Handles (number or Apple ID e-mail) of the chat whose participant, or chat name, matches the window title.
        let script = """
        tell application id "com.apple.MobileSMS"
            repeat with c in chats
                try
                    set ps to participants of c
                    set hit to false
                    if (count of ps) is 1 then
                        set n to ""
                        try
                            set n to name of item 1 of ps
                        end try
                        if n is "\(safe)" or (handle of item 1 of ps) is "\(safe)" then set hit to true
                    else
                        try
                            if (name of c) is "\(safe)" then set hit to true
                        end try
                    end if
                    if hit then
                        set hs to {}
                        repeat with p in ps
                            set end of hs to (handle of p)
                        end repeat
                        set AppleScript's text item delimiters to ","
                        return hs as text
                    end if
                end try
            end repeat
        end tell
        return ""
        """
        let out: String? = await Task.detached {
            var err: NSDictionary?
            let r = NSAppleScript(source: script)?.executeAndReturnError(&err).stringValue
            if let err { NSLog("Rem0use Messages lookup failed: \(err)") }
            return r
        }.value
        guard let handles = out?.trimmingCharacters(in: .whitespacesAndNewlines), !handles.isEmpty else { return nil }
        let list = handles.split(separator: ",").map { String($0) }
        var allowed = CharacterSet.urlQueryAllowed; allowed.remove(charactersIn: "+&=,")
        let url: String
        if list.count == 1 {
            url = "sms:" + (list[0].addingPercentEncoding(withAllowedCharacters: allowed) ?? list[0])
        } else {
            url = "sms://open?addresses=" + list.compactMap { $0.addingPercentEncoding(withAllowedCharacters: allowed) }.joined(separator: ",")
        }
        return Payload(kind: .url, value: url, title: title)
    }

    private static func run(_ script: String, label: String) async -> String? {
        await Task.detached {
            var err: NSDictionary?
            let r = NSAppleScript(source: script)?.executeAndReturnError(&err).stringValue
            if let err { NSLog("Rem0use \(label) lookup failed: \(err)") }
            return r
        }.value
    }

    /// Notes: the selected note's text. Music: the playing track (opened in Apple Music on the iPhone).
    /// Contacts: the selected card (name, phones, e-mails).
    private static func appleAppItem(_ bundleID: String) async -> Payload? {
        switch bundleID {
        case "com.apple.Notes":
            guard let out = await run("""
            tell application id "com.apple.Notes"
                set n to item 1 of (selection)
                return (name of n) & linefeed & (plaintext of n)
            end tell
            """, label: "Notes") else { return nil }
            let parts = out.components(separatedBy: "\n")
            let body = parts.dropFirst().joined(separator: "\n").replacingOccurrences(of: "\u{FFFC}", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Payload(kind: .text, value: String((body.isEmpty ? parts[0] : body).prefix(20000)), title: parts[0])
        case "com.apple.Music":
            guard let out = await run("""
            tell application id "com.apple.Music" to return (name of current track) & " " & (artist of current track)
            """, label: "Music"), !out.isEmpty,
                  let q = out.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
            return Payload(kind: .url, value: "https://music.apple.com/search?term=\(q)", title: out)
        case "com.apple.AddressBook":
            guard let out = await run("""
            tell application id "com.apple.AddressBook"
                set p to item 1 of (selection)
                set r to name of p
                repeat with ph in phones of p
                    set r to r & linefeed & (value of ph)
                end repeat
                repeat with em in emails of p
                    set r to r & linefeed & (value of em)
                end repeat
                return r
            end tell
            """, label: "Contacts"), !out.isEmpty else { return nil }
            let parts = out.components(separatedBy: "\n")
            return Payload(kind: .text, value: out, title: parts[0])
        default: return nil
        }
    }

    /// Mail: the selected message, as a message:// link that opens that very mail on the iPhone.
    private static func mailMessage() async -> Payload? {
        let script = """
        tell application id "com.apple.mail"
            set sel to selected messages of front message viewer
            set m to item 1 of sel
            return (message id of m) & linefeed & (subject of m)
        end tell
        """
        let out: String? = await Task.detached {
            var err: NSDictionary?
            let r = NSAppleScript(source: script)?.executeAndReturnError(&err).stringValue
            if let err { NSLog("Rem0use Mail lookup failed: \(err)") }
            return r
        }.value
        guard let out else { return nil }
        let parts = out.components(separatedBy: "\n")
        let id = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return nil }
        let wrapped = id.hasPrefix("<") ? id : "<\(id)>"
        var allowed = CharacterSet.urlPathAllowed; allowed.remove(charactersIn: "/+")
        guard let enc = wrapped.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return Payload(kind: .url, value: "message://" + enc, title: parts.dropFirst().joined(separator: " "))
    }

    private static func spotifyTrack() async -> Payload? {
        let script = "tell application id \"com.spotify.client\" to return (spotify url of current track) & linefeed & (name of current track) & \" – \" & (artist of current track)"
        let out: String? = await Task.detached {
            var err: NSDictionary?
            return NSAppleScript(source: script)?.executeAndReturnError(&err).stringValue
        }.value
        guard let out else { return nil }
        let parts = out.components(separatedBy: "\n")
        let bits = parts[0].split(separator: ":")
        guard bits.count == 3, bits[0] == "spotify" else { return nil }
        return Payload(kind: .url, value: "https://open.spotify.com/\(bits[1])/\(bits[2])", title: parts.dropFirst().joined(separator: " "))
    }

    private static func payload(for text: String) -> Payload {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.contains(where: \.isWhitespace), let u = URL(string: t), ["http", "https"].contains(u.scheme) {
            return Payload(kind: .url, value: t, title: "")
        }
        return Payload(kind: .text, value: text, title: "")
    }

    @MainActor
    private static func selection(pid: pid_t, copy: @MainActor (_ key: String) -> Void) async -> Payload {
        let pb = NSPasteboard.general
        let saved = pb.string(forType: .string)
        let before = pb.changeCount
        NSRunningApplication(processIdentifier: pid)?.activate()
        try? await Task.sleep(for: .milliseconds(250))
        copy("c")
        try? await Task.sleep(for: .milliseconds(300))
        var copied = pb.string(forType: .string)
        if copied?.isEmpty ?? true,
           let files = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty {
            copied = files.map(\.lastPathComponent).joined(separator: "\n")   // Finder: names of the selected files
        }
        guard pb.changeCount != before, let text = copied, !text.isEmpty else {
            return Payload(kind: .nothing, value: "", title: "")
        }
        // Leave the Mac clipboard as it was.
        pb.clearContents()
        if let saved { pb.setString(saved, forType: .string) }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.contains(where: \.isWhitespace), let u = URL(string: t), ["http", "https"].contains(u.scheme) {
            return Payload(kind: .url, value: t, title: "")
        }
        return Payload(kind: .text, value: text, title: "")
    }
}
