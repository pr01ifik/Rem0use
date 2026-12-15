<p align="center"><img src="assets/icon.png" width="128" alt="Rem0use"></p>

<h1 align="center">Rem0use</h1>

<p align="center">
  <a href="README.md">Français</a> · <b>English</b> · <a href="README.es.md">Español</a>
</p>

<p align="center">
  Turn your iPhone into a remote control for your Mac: trackpad, air mouse, keyboard, live screen, apps and media.<br>
  No account, no server, no cloud: everything goes directly between your iPhone and your Mac.
</p>

<p align="center">
  <img alt="iOS 18+" src="https://img.shields.io/badge/iOS-18%2B-blue">
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-blue">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI-orange">
</p>

## Preview

<table>
<tr><td align="center"><img src="assets/screenshots/pair_en.png" width="190" alt="PIN pairing"><br><sub><b>PIN pairing</b></sub></td><td align="center"><img src="assets/screenshots/pad_en.png" width="190" alt="Trackpad"><br><sub><b>Trackpad</b></sub></td><td align="center"><img src="assets/screenshots/air_en.png" width="190" alt="Air mouse (Wiimote)"><br><sub><b>Air mouse (Wiimote)</b></sub></td><td align="center"><img src="assets/screenshots/screen_en.png" width="190" alt="Live screen"><br><sub><b>Live screen</b></sub></td></tr>
<tr><td align="center"><img src="assets/screenshots/apps_en.png" width="190" alt="Apps"><br><sub><b>Apps</b></sub></td><td align="center"><img src="assets/screenshots/keyboard_en.png" width="190" alt="Keyboard"><br><sub><b>Keyboard</b></sub></td><td align="center"><img src="assets/screenshots/media_en.png" width="190" alt="Media"><br><sub><b>Media</b></sub></td><td align="center"><img src="assets/screenshots/mac_en.png" width="190" alt="Mac"><br><sub><b>The Mac shows the PIN in its menu bar</b></sub></td></tr>
</table>

<p align="center"><i>Interface preview (illustrations).</i></p>

## Features

| Tab | What you can do |
|---|---|
| **Mouse** | Multi-touch trackpad, *mouse on a table*, or a Wiimote-style **air mouse** (gyroscope). Left / right click, scrolling, drag and drop. |
| **Screen** | See your Mac's screen live on the iPhone (720p, 1080p or Max) and control it by touching the image. |
| **Apps** | Launch any Mac app, keep favorites, list open windows and act on them: bring to front, maximize, left/right half, full screen, minimize, close. |
| **Keyboard** | Type text directly, special keys (⏎ ⌫ ⇥ ⎋ arrows) and shortcuts (⌘C, ⌘V, ⌘Tab…). |
| **Media** | Play/pause, previous/next track, volume, mute, brightness. |

### Trackpad gestures

| Gesture | Action |
|---|---|
| 1 finger | Move the cursor |
| Tap | Click |
| Double tap | Double click |
| 2-finger tap | Right click |
| 2-finger drag | Scroll |
| Hold, then drag | Drag and drop |

### Air mouse

In the **Mouse** tab, pick *Wiimote* mode: hold the iPhone like a remote and **point** at the screen. The iPhone reads its gyroscope (CoreMotion) and converts its orientation into an absolute cursor position. Hold the area to aim, release to reposition your hand, and use *Recenter pointer* if the cursor drifts. The range (degrees needed to cover the whole screen), speed and axis inversion are adjustable.

## How it works

Rem0use is made of **two apps** talking directly to each other:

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

1. **Discovery.** The Mac (`RemouseServer`) advertises itself to nearby devices. The iPhone (`RemouseClient`) browses and lists available Macs. The transport is Apple's **Multipeer Connectivity**: Bluetooth or peer-to-peer Wi‑Fi, no router needed, with mandatory encryption.
2. **PIN pairing.** The Mac shows a 6-digit code in its menu bar. You type it on the iPhone. A wrong code is rejected. The code is **single-use**: it is regenerated as soon as an iPhone connects, and at every launch. One iPhone at a time.
3. **Commands.** Each gesture becomes a small JSON message (`move`, `button`, `scroll`, `text`, `key`, `shortcut`, `media`… see [`Shared/Protocol.swift`](Shared/Protocol.swift)) sent to the Mac. The Mac replays them as real system events with **CGEvent**: the cursor moves, clicks and keys behave like a real mouse and keyboard.
4. **Live screen.** When you open the Screen tab, the Mac captures its main display with **ScreenCaptureKit**, compresses it to JPEG and sends it to the iPhone. The Mac sends the next frame only **after the previous one is acknowledged**: on a slow link, extra frames are dropped instead of piling up latency.
5. **Apps and windows.** The Mac sends back its list of apps (with icons) and open windows; the iPhone then sends orders (launch, bring to front, tile, close…).

### Security and privacy

- Nothing leaves your proximity: no server, no account, no analytics.
- **Encrypted** link protected by a **single-use 6-digit PIN**.
- The Mac captures the screen only while the Screen tab is open on the iPhone.
- Two macOS permissions are requested on first launch: **Accessibility** (to control mouse and keyboard) and **Screen Recording** (for the live view).

## Installation

Requirements: a Mac running macOS 15+, an iPhone running iOS 18+, Xcode, and an Apple developer account (a free one is enough to test on your own iPhone).

1. Clone the repo and open `Rem0use.xcodeproj`.
2. In *Signing & Capabilities*, choose your **Team** for both targets (`Rem0use` and `Rem0useServer`) and replace the `com.example.rem0use` / `com.example.rem0use.server` bundle IDs with your own.
3. Run **Rem0useServer** on the Mac. Grant *Accessibility* and *Screen Recording*, then note the **PIN** in the menu bar.
4. Run **Rem0use** on the iPhone (Bluetooth on, allow local network), pick your Mac and enter the PIN.

## Project structure

| Folder | Role |
|---|---|
| `RemouseServer/` | macOS menu bar app: networking, event injection (`InputInjector`), screen capture (`ScreenStreamer`), windows and apps. |
| `RemouseClient/` | SwiftUI iPhone app: trackpad, motion sensors (`MotionPointer`), tabs. |
| `Shared/` | The message protocol shared by both apps. |
| `tools/` | Scripts: Xcode project, icon and translation generation. |

Regenerate the Xcode project: `python3 tools/gen_xcodeproj.py`.
