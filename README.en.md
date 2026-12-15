<p align="center"><img src="assets/icon.png" width="140" alt="Rem0use"></p>

<h1 align="center">Rem0use</h1>

<p align="center">
  <a href="README.md">Français</a> · <b>English</b> · <a href="README.es.md">Español</a>
</p>

<p align="center">
  iPhone remote control for Mac: trackpad, air mouse (gyroscope), keyboard, live screen, app launcher and media keys.<br>
  No account, no server, no cloud: the iPhone and the Mac talk directly to each other.
</p>

<p align="center">
  <img alt="iOS 18+" src="https://img.shields.io/badge/iOS-18%2B-blue">
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-blue">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI-orange">
</p>

## Preview

<table>
<tr><td align="center"><img src="assets/screenshots/pair_en.png" width="190" alt="PIN pairing"><br><sub><b>PIN pairing</b></sub></td><td align="center"><img src="assets/screenshots/pad_en.png" width="190" alt="Trackpad"><br><sub><b>Trackpad</b></sub></td><td align="center"><img src="assets/screenshots/air_en.png" width="190" alt="Air mouse (Wiimote)"><br><sub><b>Air mouse (Wiimote)</b></sub></td><td align="center"><img src="assets/screenshots/screen_en.png" width="190" alt="Live screen"><br><sub><b>Live screen</b></sub></td></tr>
<tr><td align="center"><img src="assets/screenshots/apps_en.png" width="190" alt="Apps"><br><sub><b>Apps</b></sub></td><td align="center"><img src="assets/screenshots/keyboard_en.png" width="190" alt="Keyboard"><br><sub><b>Keyboard</b></sub></td><td align="center"><img src="assets/screenshots/media_en.png" width="190" alt="Media"><br><sub><b>Media</b></sub></td><td align="center"><img src="assets/screenshots/mac_en.png" width="190" alt="PIN shown in the Mac menu bar"><br><sub><b>PIN shown in the Mac menu bar</b></sub></td></tr>
</table>

<p align="center"><i>Interface preview (illustrations).</i></p>

## Features

| Tab | Function |
|---|---|
| **Mouse** | Multi-touch trackpad, mouse-on-a-table mode (accelerometer, experimental) or Wiimote-style air mouse (gyroscope). Left and right click, scrolling, drag and drop. |
| **Screen** | Live view of the Mac screen (720p, 1080p or Max), as a touch screen: a touch acts at the exact spot touched on the Mac. Window bar (close, minimize, maximize, halves, full screen) at the top, open windows and a *Desktop* button at the bottom (portrait), copy/paste actions after a selection. |
| **Apps** | Launch any app, favorites, list of open windows and actions on them: bring to front, maximize, left/right half, full screen, minimize, close. |
| **Keyboard** | Text input, special keys (⏎ ⌫ ⇥ ⎋, arrows) and shortcuts (⌘C, ⌘V, ⌘Tab…). |
| **Gamepad** | 🎮 button at the top of the screen: full-screen touch gamepad. Left stick = WASD or arrow keys, A/B/X/Y, L1/R1, Start/Select = keyboard keys (two layouts); right stick = mouse (camera), L2/R2 = right/left click. |
| **Media** | Play/pause, previous/next track, volume, mute, brightness. |

### Trackpad gestures

| Gesture | Action |
|---|---|
| 1 finger | Move the cursor |
| Tap | Click |
| Double tap | Double click |
| 2-finger tap | Right click |
| 2-finger drag | Scroll |
| Long press, then drag | Drag and drop |

### Touch screen

In the *Screen* tab, the Mac image behaves like a touch screen: the finger position on the image maps to the same position on the Mac screen (absolute positioning, unlike the trackpad).

| Gesture | Action |
|---|---|
| Tap | Click at the touched spot |
| Double tap | Double click (then opens the keyboard) |
| 2-finger tap | Right click |
| 1-finger drag | Move the pointer, like a mouse (mouse button at the top right: when off, the drag scrolls) |
| 2-finger drag | Scroll |
| Long press, then drag | Drag and drop |

In portrait, a window bar (close / minimize / maximize buttons, menu for left/right half and full screen) acts on the active window, and a row at the bottom lists the open windows: tap one to bring it to front. The *Desktop* button hides every app to reveal the desktop. After a double tap or a drag and drop (text selection), a *Cut / Copy / Paste / Select all* bar appears (⌘X ⌘C ⌘V ⌘A). In the *Mouse* tab, a double tap or two quick left clicks open the iPhone keyboard.

In landscape, the image fills the whole screen (*Fill screen* option), with the options and keyboard buttons at the top right. When the keyboard opens, the image shrinks so it stays fully visible above it.

### Air mouse

*Wiimote* mode is used by holding the iPhone like a remote, pointed at the screen. The gyroscope rotation rate (CoreMotion) is integrated into angles, then mapped to an absolute cursor position on the main display.

- The touch area acts as a clutch: while held, the pointer follows the orientation; once released, the hand can be repositioned without moving the cursor.
- *Recenter pointer* makes the current orientation the screen center.
- Adjustable settings: range (angle needed to cover the whole screen), speed, axis inversion.

## How it works

Two apps talk directly to each other:

```mermaid
flowchart LR
    subgraph iPhone["📱 iPhone — Rem0use"]
        T["Trackpad / gyroscope / keyboard"]
        V["Mac screen displayed"]
    end
    subgraph Mac["💻 Mac — Rem0useServer (menu bar)"]
        I["Event injection<br/>(CGEvent)"]
        S["Screen capture<br/>(ScreenCaptureKit → JPEG)"]
    end
    T -- "encrypted JSON messages<br/>(Multipeer Connectivity)" --> I
    S -- "JPEG frames, one at a time" --> V
```

1. **Discovery.** `RemouseServer` advertises itself to nearby devices; `RemouseClient` lists the Macs it finds. Transport is **Multipeer Connectivity** (Bluetooth or peer-to-peer Wi‑Fi, no router needed) with mandatory encryption.
2. **PIN pairing.** The Mac shows a 6-digit code in its menu bar, to be typed on the iPhone. A wrong code gets the invitation rejected. The code is single-use: it is regenerated on every connection and at every launch. Only one iPhone is served at a time.
3. **Commands.** Each gesture becomes a JSON message (`move`, `button`, `scroll`, `text`, `key`, `shortcut`, `media`… see [`Shared/Protocol.swift`](Shared/Protocol.swift)). The Mac replays them as system events through **CGEvent**: movement, clicks and keystrokes are indistinguishable from a real mouse and keyboard.
4. **Live screen.** When the Screen tab opens, the Mac captures the main display with **ScreenCaptureKit**, compresses to JPEG and streams the frames. The next frame is sent only **after the previous one is acknowledged** (`frameAck`): on a slow link, surplus frames are dropped instead of piling up latency.
5. **Apps and windows.** The Mac returns its app list (with icons) and open windows; the iPhone then sends orders (launch, bring to front, tile, close…).

### Security and privacy

- No server, account or analytics: data stays within proximity range.
- Encrypted link, protected by a single-use 6-digit PIN.
- Screen capture runs only while the Screen tab is displayed.
- Two macOS permissions are required at first launch: **Accessibility** (mouse and keyboard control) and **Screen Recording** (live view).

## Installation

Requirements: macOS 15+, iOS 18+, Xcode, an iPhone connected over USB and an Apple account (the free tier is enough for personal use).

### 1. Get the code

```bash
git clone https://github.com/pr01ifik/Rem0use.git
cd Rem0use
open Rem0use.xcodeproj
```

### 2. Configure signing

For each of the two targets, `Rem0use` (iPhone) and `Rem0useServer` (Mac), under *Signing & Capabilities*:

1. Select a **Team** (Apple account added via *Xcode → Settings → Accounts*).
2. Replace the **Bundle Identifier** with a unique one, for example `com.myname.rem0use` (iPhone) and `com.myname.rem0use.server` (Mac). The values in the repo (`com.example.*`) cannot be signed.

### 3. Run the Mac app

1. Pick the **Rem0useServer** scheme, destination **My Mac**, then **⌘R**.
2. Grant **Accessibility** and **Screen Recording** in *System Settings → Privacy & Security*, then relaunch the app if needed.
3. Open the menu bar icon to read the **PIN**.

### 4. Run the iPhone app

1. Plug in the iPhone, unlock it and enable **Developer Mode** (*Settings → Privacy & Security → Developer Mode*, restart required).
2. Pick the **Rem0use** scheme, destination the iPhone, then **⌘R**.
3. On an "Untrusted Developer" message: *Settings → General → VPN & Device Management*, then trust the account.
4. Open the app, allow **local network** access, turn **Bluetooth** on, select the Mac and enter the PIN.

### Troubleshooting

| Symptom | Likely cause |
|---|---|
| The Mac does not show up | `Rem0useServer` is not running, Bluetooth is off, or local network access was denied (*Settings → Rem0use → Local Network*). |
| The cursor does not move | *Accessibility* permission missing for `Rem0useServer`. |
| Black screen | *Screen Recording* permission missing. |
| PIN rejected | The code changes on every connection and every launch: use the one currently displayed. |

## Project structure

| Folder | Role |
|---|---|
| `RemouseServer/` | macOS menu bar app: networking, event injection (`InputInjector`), screen capture (`ScreenStreamer`), windows and apps. |
| `RemouseClient/` | SwiftUI iPhone app: trackpad, motion sensors (`MotionPointer`), tabs. |
| `Shared/` | Message protocol shared by both apps. |
| `tools/` | Generation scripts: Xcode project, icons, translations. |

Regenerate the Xcode project: `python3 tools/gen_xcodeproj.py`.
