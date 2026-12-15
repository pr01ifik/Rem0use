<p align="center"><img src="assets/icon.png" width="128" alt="Rem0use"></p>

<h1 align="center">Rem0use</h1>

<p align="center"><b>Français</b> · <a href="README.en.md">English</a> · <a href="README.es.md">Español</a></p>

Contrôle ton Mac depuis ton iPhone : trackpad, **air mouse (gyroscope)**, clic droit, clavier, médias.

- `RemouseServer/` — app barre de menus macOS (Bluetooth LE L2CAP, capture d'écran, injecte les événements via CGEvent)
- `RemouseClient/` — app iPhone (SwiftUI)
- `Shared/` — protocole JSON à trames préfixées par la longueur
- `tools/gen_xcodeproj.py` — régénère `Rem0use.xcodeproj` (`python3 tools/gen_xcodeproj.py`)

## Lancer
1. Ouvre `Rem0use.xcodeproj`, choisis ton Team dans *Signing* pour les deux cibles (et change les bundle IDs `com.example.*`).
2. Lance **Rem0useServer** sur le Mac, autorise *Accessibilité*, note le code PIN dans la barre de menus.
3. Lance **Rem0use** sur l'iPhone (Bluetooth activé), choisis le Mac, saisis le PIN.

## Air mouse
Onglet Souris → *Air mouse* : maintiens la zone pour viser, tourne/lève le téléphone, lâche pour repositionner la main.
