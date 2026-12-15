import Foundation
import MultipeerConnectivity
import Combine
import ApplicationServices
import AppKit

/// Advertises this Mac to nearby iPhones (Bluetooth / peer-to-peer Wi-Fi, encrypted)
/// and serves one iPhone at a time once it presents the right PIN.
@MainActor
final class RemoteServer: NSObject, ObservableObject, MCNearbyServiceAdvertiserDelegate, MCSessionDelegate {
    static let shared = RemoteServer()

    @Published var pin: String
    @Published var status = String(localized: "Démarrage…")
    @Published var clientName: String?
    @Published var connectedSince: Date?
    @Published var screenInfoText: String?
    /// Set when the iCloud Keychain secret could not be stored: only the PIN works then.
    @Published var autoConnectIssue: String?
    @Published var keychainInfo = ""
    @Published var hasAccessibility = AXIsProcessTrusted()
    @Published var hasScreenRecording = CGPreflightScreenCaptureAccess()

    private let myPeer = MCPeerID(displayName: Host.current().localizedName ?? "Mac")
    private var advertiser: MCNearbyServiceAdvertiser?
    private var session: MCSession?
    private var accountSecret: String?
    private var pendingTrust = false          // this session was opened with the PIN: hand the iPhone a token
    private var trustedTokens: [String] {
        get { UserDefaults.standard.stringArray(forKey: "trustedTokens") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "trustedTokens") }
    }
    private var frameInFlight = false
    private var frameSentAt = Date.distantPast
    private let injector = InputInjector()
    private var desktopDrag = false
    private var desktopDown = false
    private let screen = ScreenStreamer()
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private override init() {
        pin = Self.randomPIN()          // a fresh code at every launch
        super.init()
        screen.onFrame = { [weak self] data in
            DispatchQueue.main.async {
                guard let self, let s = self.session, let peer = s.connectedPeers.first else { return }
                // One frame in flight at a time: the iPhone acknowledges each one. Drop frames while waiting.
                if self.frameInFlight, Date().timeIntervalSince(self.frameSentAt) < 0.8 { return }
                self.frameInFlight = true
                self.frameSentAt = Date()
                try? s.send(data, toPeers: [peer], with: .reliable)
            }
        }
        DockHider.restore()      // a previous run may have crashed while the Dock was hidden
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in DockHider.restore(sync: true) }
        screen.onError = { [weak self] msg in DispatchQueue.main.async { self?.send(.screenError(msg)) } }
    }

    private static func randomPIN() -> String { String(format: "%06d", Int.random(in: 0...999_999)) }

    func disconnectClient() { session?.disconnect() }

    func regeneratePIN() {
        pin = Self.randomPIN()
        session?.disconnect()
    }

    func requestAccessibility() {
        hasAccessibility = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        if !hasAccessibility { Self.openPrivacyPane("Privacy_Accessibility") }
    }

    private static func openPrivacyPane(_ anchor: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") { NSWorkspace.shared.open(url) }
    }
    func requestScreenRecording() {
        // The system prompt only appears once; after that the user must flip the switch in Settings.
        if !CGRequestScreenCaptureAccess() { Self.openPrivacyPane("Privacy_ScreenCapture") }
        hasScreenRecording = CGPreflightScreenCaptureAccess()
    }

    func refreshPermissions() {
        hasAccessibility = AXIsProcessTrusted()
        hasScreenRecording = CGPreflightScreenCaptureAccess()
    }

    /// Ask for everything the app needs, right at launch.
    private func requestAllPermissions() {
        if !AXIsProcessTrusted() { requestAccessibility() }
        if !CGPreflightScreenCaptureAccess() { requestScreenRecording() }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPermissions() }
        }
    }

    func start() {
        guard advertiser == nil else { return }
        accountSecret = SharedSecret.readOrCreate()   // synced to the iPhones of the same Apple ID
        NSLog("Rem0use: iCloud Keychain secret %@ (status %d)", accountSecret == nil ? "UNAVAILABLE" : "ready", SharedSecret.lastError)
        keychainInfo = "Trousseau iCloud : empreinte \(SharedSecret.fingerprint(accountSecret))"
        if accountSecret == nil {
            autoConnectIssue = String(localized: "Trousseau iCloud indisponible (code \(SharedSecret.lastError)) : connexion automatique désactivée, utilise le PIN.")
        }
        let a = MCNearbyServiceAdvertiser(peer: myPeer, discoveryInfo: nil, serviceType: remouseServiceType)
        a.delegate = self
        a.startAdvertisingPeer()
        advertiser = a
        status = String(localized: "En attente de l'iPhone…")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.requestAllPermissions() }
    }

    private func send(_ m: ServerMessage) {
        guard let s = session, let peer = s.connectedPeers.first, let data = try? encoder.encode(m) else { return }
        try? s.send(data, toPeers: [peer], with: .reliable)
    }

    // MARK: Invitations

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                                withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        let ctx = context.flatMap { try? JSONDecoder().decode(InviteContext.self, from: $0) }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if self.accountSecret == nil { self.accountSecret = SharedSecret.readOrCreate() }   // keychain was locked at launch
                let sameAccount = ctx?.secret.map { s in self.accountSecret.map { SharedSecret.matches(s, $0) } ?? false } ?? false
                let known = ctx?.secret.map { s in self.trustedTokens.contains { SharedSecret.matches(s, $0) } } ?? false
                let pinOK = ctx?.pin == self.pin
                self.keychainInfo = "Trousseau iCloud : empreinte \(SharedSecret.fingerprint(self.accountSecret))"
                guard let ctx, sameAccount || known || pinOK else {
                    self.autoConnectIssue = String(localized: "Invitation refusée : secret iPhone \(SharedSecret.fingerprint(ctx?.secret)) ≠ Mac \(SharedSecret.fingerprint(self.accountSecret)), PIN \(ctx?.pin.isEmpty == false ? "faux" : "absent")")
                    invitationHandler(false, nil); return
                }
                self.autoConnectIssue = nil
                self.pendingTrust = pinOK && !known && !sameAccount
                self.session?.disconnect()
                let s = MCSession(peer: self.myPeer, securityIdentity: nil, encryptionPreference: .required)
                s.delegate = self
                self.session = s
                invitationHandler(true, s)
            }
        }
    }

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.status = String(localized: "Erreur : \(error.localizedDescription)") } }
    }

    // MARK: Session

    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard session === self.session else { return }
                switch state {
                case .connected:
                    self.clientName = peerID.displayName
                    self.connectedSince = Date()
                    self.pin = Self.randomPIN()     // single use: the next iPhone needs the new code
                    self.status = String(localized: "Connecté : \(peerID.displayName)")
                    self.injector.releaseAll()
                    if self.pendingTrust {
                        self.pendingTrust = false
                        var bytes = [UInt8](repeating: 0, count: 32)
                        if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess {
                            let token = bytes.map { String(format: "%02x", $0) }.joined()
                            self.trustedTokens.append(token)
                            self.send(.trust(token: token))
                        }
                    }
                case .notConnected:
                    self.session = nil
                    self.clientName = nil
                    self.connectedSince = nil
                    self.screenInfoText = nil
                    self.injector.releaseAll()
                    DockHider.restore()
                    Task { await self.screen.stop() }
                    self.status = String(localized: "En attente de l'iPhone…")
                default: break
                }
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let message = try? JSONDecoder().decode(ClientMessage.self, from: data) else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard session === self.session else { return }
                switch message {
                case .startScreen(let w, let fps, let q): self.startScreen(width: w, fps: fps, quality: q, peer: peerID)
                case .stopScreen:
                    self.screenInfoText = nil
                    DockHider.restore()
                    Task { await self.screen.stop() }
                case .frameAck: self.frameInFlight = false
                case .requestWindows: self.sendWindows()
                case .sendToPhone(let pid, let bundleID):
                    Task {
                        let r = await TransferService.collect(pid: pid, bundleID: bundleID) { key in
                            if key == "escape" { self.injector.handle(.key(.escape, modifiers: [])) } else { self.injector.handle(.shortcut(key: key, modifiers: [.command])) }
                        }
                        self.send(.transfer(kind: r.kind, value: r.value, title: r.title))
                    }
                case .showDesktop:
                    let me = ProcessInfo.processInfo.processIdentifier
                    for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.processIdentifier != me && app.bundleIdentifier != "com.apple.finder" { app.hide() }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.sendWindows() }
                case .windowAction(let id, let pid, let action):
                    DispatchQueue.global(qos: .userInitiated).async { WindowManager.perform(action, id: id, pid: pid) }
                case .moveWindow(let x, let y, let dx, let dy, let phase):
                    // No window under the finger (desktop): the same gesture draws the selection rectangle with the mouse.
                    if phase == 0 { self.desktopDrag = !WindowManager.windowExists(x: x, y: y); self.desktopDown = false }
                    if self.desktopDrag {
                        if phase == 1 {
                            if !self.desktopDown {
                                self.injector.handle(.moveTo(x: x, y: y))
                                self.injector.handle(.button(.left, down: true, clickCount: 1))
                                self.desktopDown = true
                            }
                            self.injector.handle(.moveTo(x: x + dx, y: y + dy))
                        } else if phase == 2 {
                            if self.desktopDown { self.injector.handle(.button(.left, down: false, clickCount: 1)) }
                            self.desktopDrag = false; self.desktopDown = false
                        }
                    } else {
                        WindowManager.move(x: x, y: y, dx: dx, dy: dy, phase: phase)
                    }
                case .resizeWindow(let x, let y, let scale, let dx, let dy, let phase):
                    WindowManager.resize(x: x, y: y, scale: scale, dx: dx, dy: dy, phase: phase)
                case .appAction(let id, let action):
                    for app in NSRunningApplication.runningApplications(withBundleIdentifier: id) {
                        switch action {
                        case .hideApp: app.hide()
                        case .quitApp: app.terminate()
                        case .forceQuitApp: app.forceTerminate()
                        default: break
                        }
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.sendApps() }
                case .requestApps: self.sendApps()
                case .launchApp(let id): AppCatalog.launch(bundleID: id)
                default: self.injector.handle(message)
                }
            }
        }
    }

    private func sendApps() {
        guard let s = session, let peer = s.connectedPeers.first else { return }
        let enc = encoder
        DispatchQueue.global(qos: .userInitiated).async {
            let apps = AppCatalog.installed()
            if let data = try? enc.encode(ServerMessage.appList(apps.map(\.info))) { try? s.send(data, toPeers: [peer], with: .reliable) }
            for app in apps {
                guard let png = AppCatalog.iconPNG(for: app.url),
                      let data = try? enc.encode(ServerMessage.appIcon(bundleID: app.info.bundleID, png: png)) else { continue }
                try? s.send(data, toPeers: [peer], with: .reliable)
            }
        }
    }

    private func startScreen(width: Int, fps: Int, quality: Double, peer: MCPeerID) {
        frameInFlight = false
        DockHider.hide()
        screenInfoText = String(localized: "Écran partagé · \(width) px")
        Task {
            if let size = await screen.start(width: width, fps: fps, quality: quality) {
                send(.screenInfo(width: size.width, height: size.height))
            }
        }
    }

    private func sendWindows() {
        guard let s = session, let peer = s.connectedPeers.first else { return }
        let enc = encoder
        DispatchQueue.global(qos: .userInitiated).async {
            let list = WindowManager.list()
            if let data = try? enc.encode(ServerMessage.windowList(list)) { try? s.send(data, toPeers: [peer], with: .reliable) }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}
