import AppKit

/// Collects what an app is showing so it can be sent to the iPhone:
/// the current tab's URL for browsers, otherwise the selected text (copied with ⌘C).
enum TransferService {
    struct Payload { let kind: TransferKind; let value: String; let title: String }

    private static let safari = "com.apple.Safari"
    private static let chromium: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.brave.Browser", "com.microsoft.edgemac",
        "company.thebrowser.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
    ]

    @MainActor
    static func collect(pid: pid_t, bundleID: String, copy: @MainActor () -> Void) async -> Payload {
        if bundleID == safari || chromium.contains(bundleID) {
            if let p = await browserTab(bundleID) { return p }
        }
        return await selection(pid: pid, copy: copy)
    }

    // MARK: Browsers (AppleScript; macOS asks the user to allow it the first time)

    private static func browserTab(_ id: String) async -> Payload? {
        let script = id == safari
            ? "tell application id \"\(id)\" to return (URL of current tab of front window) & linefeed & (name of current tab of front window)"
            : "tell application id \"\(id)\" to return (URL of active tab of front window) & linefeed & (title of active tab of front window)"
        let out: String? = await Task.detached {
            var err: NSDictionary?
            return NSAppleScript(source: script)?.executeAndReturnError(&err).stringValue
        }.value
        guard let out, !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "\n")
        let url = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        guard URL(string: url)?.scheme != nil else { return nil }
        return Payload(kind: .url, value: url, title: parts.dropFirst().joined(separator: " "))
    }

    // MARK: Any other app: the selected text

    @MainActor
    private static func selection(pid: pid_t, copy: @MainActor () -> Void) async -> Payload {
        let pb = NSPasteboard.general
        let saved = pb.string(forType: .string)
        let before = pb.changeCount
        NSRunningApplication(processIdentifier: pid)?.activate()
        try? await Task.sleep(for: .milliseconds(250))
        copy()
        try? await Task.sleep(for: .milliseconds(300))
        guard pb.changeCount != before, let text = pb.string(forType: .string), !text.isEmpty else {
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
