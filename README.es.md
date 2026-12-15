<p align="center"><img src="assets/icon.png" width="128" alt="Rem0use"></p>

<h1 align="center">Rem0use</h1>

<p align="center"><a href="README.md">Français</a> · <a href="README.en.md">English</a> · <b>Español</b></p>

Controla tu Mac desde tu iPhone: trackpad, **air mouse (giroscopio)**, clic derecho, teclado, multimedia.

- `RemouseServer/` — app de barra de menús de macOS (Bluetooth LE L2CAP, captura de pantalla, inyecta eventos mediante CGEvent)
- `RemouseClient/` — app de iPhone (SwiftUI)
- `Shared/` — protocolo JSON con tramas prefijadas por su longitud
- `tools/gen_xcodeproj.py` — regenera `Rem0use.xcodeproj` (`python3 tools/gen_xcodeproj.py`)

## Empezar
1. Abre `Rem0use.xcodeproj`, elige tu Team en *Signing* para los dos targets (y cambia los bundle IDs `com.example.*`).
2. Ejecuta **Rem0useServer** en el Mac, concede el permiso de *Accesibilidad* y anota el PIN que aparece en la barra de menús.
3. Ejecuta **Rem0use** en el iPhone (Bluetooth activado), elige el Mac e introduce el PIN.

## Air mouse
Pestaña Ratón → *Air mouse*: mantén pulsada la zona para apuntar, gira/inclina el teléfono y suéltala para reposicionar la mano.
