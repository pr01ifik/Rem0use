import Foundation
import MultipeerConnectivity
import UIKit

struct Transfer: Identifiable {
    let id = UUID()
    let kind: TransferKind
    let value: String
    let title: String
}

struct DiscoveredMac: Identifiable {
    let peer: MCPeerID
    var name: String { peer.displayName }   // the Mac's full name
    var id: String { peer.displayName }
}

/// Finds the Mac with Multipeer Connectivity (Bluetooth / peer-to-peer Wi-Fi, encrypted) and drives it.
@MainActor
final class RemoteClient: NSObject, ObservableObject, MCNearbyServiceBrowserDelegate, MCSessionDelegate {
    enum State: Equatable { case idle, connecting, connected(String), failed(String) }

    @Published var state: State = .idle
    @Published var macs: [DiscoveredMac] = []
    @Published var screenImage: UIImage?
    @Published var screenSize: CGSize?
    @Published var screenError: String?
    @Published var apps: [AppInfo] = []
    @Published var windows: [WindowInfo] = []
    @Published var transfer: Transfer?
    @Published var icons: [String: UIImage] = [:]

    private let myPeer = MCPeerID(displayName: UIDevice.current.name)
    private var browser: MCNearbyServiceBrowser?
    private var session: MCSession?
    private let encoder = JSONEncoder()

    func startBrowsing() {
        guard browser == nil else { return }
        restartBrowser()
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if case .connected = self.state { return }
                self.restartBrowser()   // discovery may be stale after the background
            }
        }
    }

    private func restartBrowser() {
        browser?.stopBrowsingForPeers()
        browser?.delegate = nil
        macs = []
        let b = MCNearbyServiceBrowser(peer: myPeer, serviceType: remouseServiceType)
        b.delegate = self
        b.startBrowsingForPeers()
        browser = b
    }

    // MARK: Browser

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.macs.removeAll { $0.peer == peerID }
                self.macs.append(DiscoveredMac(peer: peerID))
                self.macs.sort { $0.name < $1.name }
            }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.macs.removeAll { $0.peer == peerID }
            }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.state = .failed(error.localizedDescription) } }
    }

    // MARK: Connection

    /// The Mac knows this iPhone (token from a previous PIN connection) or shares its Apple ID (iCloud Keychain).
    func keychainSecret(for mac: DiscoveredMac) -> String? { TrustStore.token(for: mac.id) ?? SharedSecret.read() }

    /// Every secret that may open this Mac, best first: its per-Mac token, then the iCloud Keychain one.
    /// A stale token must not hide a valid iCloud secret.
    private func keychainCandidates(for mac: DiscoveredMac) -> [String] {
        var out: [String] = []
        for s in [TrustStore.token(for: mac.id), SharedSecret.read()] { if let s, !out.contains(s) { out.append(s) } }
        return out
    }

    private var retryQueue: [String] = []
    private var retryMac: DiscoveredMac?

    func connectWithKeychain(to mac: DiscoveredMac) {
        var list = keychainCandidates(for: mac)
        guard !list.isEmpty else { return }
        if list.count == 1 { list.append(list[0]) }   // Multipeer drops the odd invitation: try once more
        let first = list.removeFirst()
        retryQueue = list; retryMac = mac
        connect(to: mac, pin: "", secret: first, keepRetries: true)
    }

    func connect(to mac: DiscoveredMac, pin: String, secret: String? = nil, keepRetries: Bool = false) {
        if !keepRetries { retryQueue = []; retryMac = nil }
        disconnect()
        state = .connecting
        let s = MCSession(peer: myPeer, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        session = s
        let ctx = try? encoder.encode(InviteContext(pin: pin, deviceName: UIDevice.current.name, secret: secret))
        browser?.invitePeer(mac.peer, to: s, withContext: ctx, timeout: 25)
    }

    func disconnect() {
        session?.delegate = nil
        session?.disconnect()
        session = nil
        screenImage = nil
        apps = []; icons = [:]
        state = .idle
    }

    private func fail(_ message: String) {
        session?.delegate = nil
        session?.disconnect()
        session = nil
        state = .failed(message)
    }

    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange newState: MCSessionState) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard session === self.session else { return }
                switch newState {
                case .connected:
                    self.state = .connected(peerID.displayName)
                case .notConnected:
                    if self.state == .connecting {
                        if !self.retryQueue.isEmpty, let mac = self.retryMac {
                            let next = self.retryQueue.removeFirst()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                                guard self.state == .connecting else { return }
                                self.connect(to: mac, pin: "", secret: next, keepRetries: true)
                            }
                            return
                        }
                        self.fail(String(localized: "Refusé : code PIN incorrect ou Mac injoignable"))
                    } else if case .connected = self.state {
                        self.fail(String(localized: "Connexion perdue"))
                    }
                default: break
                }
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        if data.first == 0xFF {   // a JPEG screen frame (JSON messages start with "{")
            let image = UIImage(data: data)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let image { self.screenImage = image }
                    self.send(.frameAck)
                }
            }
            return
        }
        guard let m = try? JSONDecoder().decode(ServerMessage.self, from: data) else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                switch m {
                case .screenInfo(let w, let h): self.screenSize = CGSize(width: w, height: h); self.screenError = nil
                case .screenError(let e): self.screenError = e
                case .appList(let list): self.apps = list
                case .windowList(let list): self.windows = list
                case .transfer(let k, let v, let t): self.transfer = Transfer(kind: k, value: v, title: t)
                case .trust(let token): if case .connected(let mac) = self.state { TrustStore.save(token, for: mac) }
                case .appIcon(let id, let png): if let img = UIImage(data: png) { self.icons[id] = img }
                default: break
                }
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    // MARK: API

    func send(_ m: ClientMessage, reliable: Bool = false) {
        guard let s = session, let peer = s.connectedPeers.first, let data = try? encoder.encode(m) else { return }
        // Absolute pointer positions are superseded by the next one, so they may be dropped.
        var mode = MCSessionSendDataMode.reliable
        if !reliable {
            switch m {
            case .moveTo, .moveWindow, .resizeWindow: mode = .unreliable
            default: break
            }
        }
        try? s.send(data, toPeers: [peer], with: mode)
    }

    func click(_ b: MouseButton = .left, count: Int = 1) {
        send(.button(b, down: true, clickCount: count))
        send(.button(b, down: false, clickCount: count))
    }
}
