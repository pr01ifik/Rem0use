<p align="center"><img src="assets/icon.png" width="128" alt="Rem0use"></p>

<h1 align="center">Rem0use</h1>

<p align="center">
  <b>Français</b> · <a href="README.en.md">English</a> · <a href="README.es.md">Español</a>
</p>

<p align="center">
  Transforme ton iPhone en télécommande pour ton Mac : trackpad, air mouse, clavier, écran en direct, apps et médias.<br>
  Aucun compte, aucun serveur, aucun cloud : tout passe en direct entre ton iPhone et ton Mac.
</p>

<p align="center">
  <img alt="iOS 18+" src="https://img.shields.io/badge/iOS-18%2B-blue">
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-blue">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI-orange">
</p>

## Aperçu

<table>
<tr><td align="center"><img src="assets/screenshots/pair_fr.png" width="190" alt="Appairage par PIN"><br><sub><b>Appairage par PIN</b></sub></td><td align="center"><img src="assets/screenshots/pad_fr.png" width="190" alt="Trackpad"><br><sub><b>Trackpad</b></sub></td><td align="center"><img src="assets/screenshots/air_fr.png" width="190" alt="Air mouse (Wiimote)"><br><sub><b>Air mouse (Wiimote)</b></sub></td><td align="center"><img src="assets/screenshots/screen_fr.png" width="190" alt="Écran en direct"><br><sub><b>Écran en direct</b></sub></td></tr>
<tr><td align="center"><img src="assets/screenshots/apps_fr.png" width="190" alt="Apps"><br><sub><b>Apps</b></sub></td><td align="center"><img src="assets/screenshots/keyboard_fr.png" width="190" alt="Clavier"><br><sub><b>Clavier</b></sub></td><td align="center"><img src="assets/screenshots/media_fr.png" width="190" alt="Média"><br><sub><b>Média</b></sub></td><td align="center"><img src="assets/screenshots/mac_fr.png" width="190" alt="Mac"><br><sub><b>Le Mac affiche le code PIN dans la barre de menus</b></sub></td></tr>
</table>

<p align="center"><i>Aperçu de l'interface (illustrations).</i></p>

## Fonctionnalités

| Onglet | Ce que tu peux faire |
|---|---|
| **Souris** | Trackpad multitouch, *souris posée sur la table*, ou **air mouse** façon Wiimote (gyroscope). Clic gauche / droit, défilement, glisser-déposer. |
| **Écran** | Vois l'écran du Mac en direct sur l'iPhone (720p, 1080p ou Max) et pilote-le en touchant l'image. |
| **Apps** | Lance n'importe quelle app du Mac, garde tes favoris, liste les fenêtres ouvertes et agis dessus : premier plan, agrandir, moitié gauche/droite, plein écran, réduire, fermer. |
| **Clavier** | Tape du texte directement, touches spéciales (⏎ ⌫ ⇥ ⎋ flèches) et raccourcis (⌘C, ⌘V, ⌘Tab…). |
| **Média** | Lecture/pause, piste précédente/suivante, volume, muet, luminosité. |

### Les gestes du trackpad

| Geste | Action |
|---|---|
| 1 doigt | Déplacer le curseur |
| Tap | Clic |
| Double tap | Double-clic |
| Tap à 2 doigts | Clic droit |
| Glisser à 2 doigts | Défiler |
| Maintenir puis glisser | Glisser-déposer |

### Air mouse

Dans l'onglet **Souris**, choisis le mode *Wiimote* : tiens l'iPhone comme une télécommande et **vise** l'écran. L'iPhone lit son gyroscope (CoreMotion) et convertit son orientation en position absolue du curseur. Maintiens la zone pour viser, lâche-la pour repositionner ta main, et utilise *Recentrer le pointeur* si le curseur dérive. L'amplitude (en degrés pour couvrir tout l'écran), la vitesse et l'inversion des axes sont réglables.

## Comment ça marche

Rem0use est composé de **deux apps** qui se parlent directement :

```mermaid
flowchart LR
    subgraph iPhone["📱 iPhone — Rem0use"]
        T["Trackpad / gyroscope / clavier"]
        V["Écran du Mac affiché"]
    end
    subgraph Mac["💻 Mac — Rem0useServer (barre de menus)"]
        I["Injection des événements<br/>(CGEvent)"]
        S["Capture de l'écran<br/>(ScreenCaptureKit → JPEG)"]
    end
    T -- "messages JSON chiffrés<br/>(Multipeer Connectivity)" --> I
    S -- "images JPEG, une à la fois" --> V
```

1. **Découverte.** Le Mac (`RemouseServer`) s'annonce aux appareils proches. L'iPhone (`RemouseClient`) cherche et liste les Macs disponibles. Le transport est **Multipeer Connectivity** d'Apple : Bluetooth ou Wi‑Fi pair-à-pair, sans routeur nécessaire, avec chiffrement obligatoire.
2. **Appairage par PIN.** Le Mac affiche un code à 6 chiffres dans sa barre de menus. Tu le saisis sur l'iPhone. Si le code est faux, la connexion est refusée. Le code est **à usage unique** : il est régénéré dès qu'un iPhone se connecte, et à chaque lancement. Un seul iPhone à la fois.
3. **Commandes.** Chaque geste devient un petit message JSON (`move`, `button`, `scroll`, `text`, `key`, `shortcut`, `media`…, voir [`Shared/Protocol.swift`](Shared/Protocol.swift)) envoyé au Mac. Le Mac les rejoue comme de vrais événements système avec **CGEvent** : le curseur bouge, les clics et les touches partent comme avec une vraie souris et un vrai clavier.
4. **Écran en direct.** Quand tu ouvres l'onglet Écran, le Mac capture son écran principal avec **ScreenCaptureKit**, le compresse en JPEG et l'envoie à l'iPhone. Le Mac n'envoie l'image suivante qu'**après l'accusé de réception** de la précédente : si la liaison est lente, les images en trop sont abandonnées plutôt que d'accumuler du retard.
5. **Apps et fenêtres.** Le Mac renvoie la liste de ses apps (avec leurs icônes) et de ses fenêtres ouvertes ; l'iPhone envoie ensuite des ordres (lancer, mettre au premier plan, tuiler, fermer…).

### Sécurité et vie privée

- Rien ne sort de ta zone de proximité : pas de serveur, pas de compte, pas d'analytics.
- Liaison **chiffrée** et protégée par un **PIN à 6 chiffres à usage unique**.
- Le Mac ne capture l'écran que lorsque tu ouvres l'onglet Écran sur l'iPhone.
- Deux autorisations macOS sont demandées au premier lancement : **Accessibilité** (pour piloter souris et clavier) et **Enregistrement de l'écran** (pour la vue en direct).

## Installation

Prérequis : Mac sous macOS 15+, iPhone sous iOS 18+, Xcode, un compte développeur Apple (gratuit suffit pour tester sur ton propre iPhone).

1. Clone le dépôt et ouvre `Rem0use.xcodeproj`.
2. Dans *Signing & Capabilities*, choisis ton **Team** pour les deux cibles (`Rem0use` et `Rem0useServer`) et remplace les bundle IDs `com.example.rem0use` / `com.example.rem0use.server` par les tiens.
3. Lance **Rem0useServer** sur le Mac. Autorise *Accessibilité* et *Enregistrement de l'écran*, puis note le **code PIN** dans la barre de menus.
4. Lance **Rem0use** sur l'iPhone (Bluetooth activé, autorise le réseau local), choisis ton Mac et saisis le PIN.

## Structure du projet

| Dossier | Rôle |
|---|---|
| `RemouseServer/` | App de barre de menus macOS : réseau, injection d'événements (`InputInjector`), capture d'écran (`ScreenStreamer`), fenêtres et apps. |
| `RemouseClient/` | App iPhone en SwiftUI : trackpad, capteurs de mouvement (`MotionPointer`), onglets. |
| `Shared/` | Le protocole de messages commun aux deux apps. |
| `tools/` | Scripts : génération du projet Xcode, des icônes et des traductions. |

Regénérer le projet Xcode : `python3 tools/gen_xcodeproj.py`.
