<p align="center"><img src="assets/icon.png" width="128" alt="Rem0use"></p>

<h1 align="center">Rem0use</h1>

<p align="center"><a href="README.md">Français</a> · <b>English</b> · <a href="README.es.md">Español</a></p>

Control your Mac from your iPhone: trackpad, **air mouse (gyroscope)**, right click, keyboard, media keys.

- `RemouseServer/` — macOS menu bar app (Bluetooth LE L2CAP, screen capture, injects events via CGEvent)
- `RemouseClient/` — iPhone app (SwiftUI)
- `Shared/` — JSON protocol with length-prefixed frames
- `tools/gen_xcodeproj.py` — regenerates `Rem0use.xcodeproj` (`python3 tools/gen_xcodeproj.py`)

## Getting started
1. Open `Rem0use.xcodeproj`, pick your Team under *Signing* for both targets (and change the `com.example.*` bundle IDs).
2. Run **Rem0useServer** on the Mac, grant *Accessibility* access, and note the PIN shown in the menu bar.
3. Run **Rem0use** on the iPhone (Bluetooth on), choose your Mac, and enter the PIN.

## Air mouse
Mouse tab → *Air mouse*: hold the area to aim, rotate/tilt the phone, release to reposition your hand.
