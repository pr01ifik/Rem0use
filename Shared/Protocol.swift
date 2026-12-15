import Foundation

// MARK: - Messages shared by the iPhone client and the Mac server

struct AppInfo: Codable, Identifiable, Hashable {
    let name: String
    let bundleID: String
    var running: Bool
    var id: String { bundleID }
}

struct WindowInfo: Codable, Identifiable, Hashable {
    let id: String
    let pid: Int32
    let app: String
    let bundleID: String
    let title: String
    let minimized: Bool
    /// The window that currently has keyboard focus on the Mac.
    var focused: Bool = false
}

enum WindowAction: String, Codable {
    case focus, close, minimize, maximize, fullscreen, tileLeft, tileRight
    /// App-level actions (the whole app, not one window).
    case hideApp, quitApp, forceQuitApp
}

enum MouseButton: String, Codable { case left, right }

enum MediaAction: String, Codable, CaseIterable {
    case playPause, previous, next
    case volumeDown, volumeUp, mute
    case brightnessDown, brightnessUp
}

enum Modifier: String, Codable { case command, option, control, shift }

enum SpecialKey: String, Codable {
    case returnKey, delete, tab, escape, space
    case left, right, up, down
}

enum TransferKind: String, Codable { case url, text, nothing }

enum ClientMessage: Codable {
    case hello(pin: String, deviceName: String)
    case move(dx: Double, dy: Double)
    /// Absolute position on the main display, 0...1 on both axes (Wiimote mode).
    case moveTo(x: Double, y: Double)
    case button(MouseButton, down: Bool, clickCount: Int)
    case scroll(dx: Double, dy: Double)
    case text(String)
    case key(SpecialKey, modifiers: [Modifier])
    /// A letter/digit with modifiers, e.g. ⌘C
    case shortcut(key: String, modifiers: [Modifier])
    case media(MediaAction)
    /// A key held down or released (gamepad mode). `key` is a letter/digit or a name like "space", "shift", "up".
    case keyState(key: String, down: Bool)
    case startScreen(width: Int, fps: Int, quality: Double)
    case stopScreen
    /// Whether the Mac's Dock is hidden while the screen is shared (floating button of the Screen tab).
    case hideMacDock(Bool)
    case requestApps
    case launchApp(bundleID: String)
    /// Acknowledges a screen frame: the Mac sends the next one only after this.
    case frameAck
    case requestWindows
    /// Hides every app so the Mac desktop is visible.
    case showDesktop
    /// Asks the Mac for what an app is showing (browser URL or selected text) to open it on the iPhone.
    case sendToPhone(pid: Int32, bundleID: String)
    /// Hide / quit / force-quit an app by bundle id (dock long-press menu).
    case appAction(bundleID: String, action: WindowAction)
    case windowAction(id: String, pid: Int32, action: WindowAction)
    /// Pinch to resize the window under (x, y) (0...1 on the main display). phase: 0 begin, 1 change, 2 end. scale is relative to the size at begin; (dx, dy) moves the window too (fractions of the display).
    /// 3-finger drag: moves the window under (x, y) by (dx, dy), as fractions of the main display. phase: 0 begin, 1 change, 2 end.
    case moveWindow(x: Double, y: Double, dx: Double, dy: Double, phase: Int)
    case resizeWindow(x: Double, y: Double, scale: Double, dx: Double, dy: Double, phase: Int)
}

enum ServerMessage: Codable {
    case welcome(hostName: String)
    case rejected(reason: String)
    case screenInfo(width: Double, height: Double)
    case screenError(String)
    case appList([AppInfo])
    case appIcon(bundleID: String, png: Data)
    case windowList([WindowInfo])
    case transfer(kind: TransferKind, value: String, title: String)
    /// Sent once after a successful PIN connection: the iPhone keeps it and is recognised from then on, no PIN needed.
    case trust(token: String)
}

/// Multipeer Connectivity service type (<= 15 chars, a-z 0-9 -).
let remouseServiceType = "rem0use"

/// Sent as the invitation context: the Mac only accepts peers that know its PIN.
struct InviteContext: Codable {
    let pin: String
    let deviceName: String
    /// iCloud Keychain secret: proves the iPhone uses the same Apple ID as the Mac (PIN not needed).
    var secret: String? = nil
}
