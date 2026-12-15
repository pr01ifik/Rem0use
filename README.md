<p align="center"><img src="assets/icon.png" width="140" alt="Rem0use"></p>

<h1 align="center">Rem0use</h1>

<p align="center">
  <b>Français</b> · <a href="README.en.md">English</a> · <a href="README.es.md">Español</a>
</p>

<p align="center">
  Télécommande iPhone pour Mac : trackpad, air mouse (gyroscope), clavier, écran en direct, lancement d'apps et touches média.<br>
  Aucun compte, aucun serveur, aucun cloud : l'iPhone et le Mac communiquent en direct.
</p>

<p align="center">
  <img alt="iOS 18+" src="https://img.shields.io/badge/iOS-18%2B-blue">
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-blue">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI-orange">
</p>

## Aperçu

<table>
<tr><td align="center"><img src="assets/screenshots/pair_fr.png" width="190" alt="Appairage par PIN"><br><sub><b>Appairage par PIN</b></sub></td><td align="center"><img src="assets/screenshots/pad_fr.png" width="190" alt="Trackpad"><br><sub><b>Trackpad</b></sub></td><td align="center"><img src="assets/screenshots/air_fr.png" width="190" alt="Air mouse (Wiimote)"><br><sub><b>Air mouse (Wiimote)</b></sub></td><td align="center"><img src="assets/screenshots/screen_fr.png" width="190" alt="Écran en direct"><br><sub><b>Écran en direct</b></sub></td></tr>
<tr><td align="center"><img src="assets/screenshots/apps_fr.png" width="190" alt="Apps"><br><sub><b>Apps</b></sub></td><td align="center"><img src="assets/screenshots/keyboard_fr.png" width="190" alt="Clavier"><br><sub><b>Clavier</b></sub></td><td align="center"><img src="assets/screenshots/media_fr.png" width="190" alt="Média"><br><sub><b>Média</b></sub></td><td align="center"><img src="assets/screenshots/mac_fr.png" width="190" alt="PIN affiché dans la barre de menus du Mac"><br><sub><b>PIN affiché dans la barre de menus du Mac</b></sub></td></tr>
</table>

<p align="center"><i>Aperçu de l'interface (illustrations).</i></p>

## Fonctionnalités

| Onglet | Fonction |
|---|---|
| **Souris** | Trackpad multitouch, souris posée sur une table (accéléromètre, expérimental) ou air mouse façon Wiimote (gyroscope). Clic gauche et droit, défilement, glisser-déposer. |
| **Écran** | Affichage de l'écran du Mac en direct (720p, 1080p ou Max), en écran tactile : un toucher agit à l'endroit exact touché sur le Mac. Barre de fenêtre (fermer, réduire, agrandir, moitiés, plein écran) en haut, fenêtres ouvertes et bouton *Bureau* en bas (portrait), actions copier/coller après une sélection. |
| **Apps** | Lancement de n'importe quelle app, favoris, liste des fenêtres ouvertes et actions associées : premier plan, agrandir, moitié gauche ou droite, plein écran, réduire, fermer. |
| **Clavier** | Saisie de texte, touches spéciales (⏎ ⌫ ⇥ ⎋, flèches) et raccourcis (⌘C, ⌘V, ⌘Tab…). |
| **Manette** | Bouton 🎮 en haut de l'écran : manette de jeu tactile plein écran. Stick gauche = ZQSD/WASD ou flèches, boutons A/B/X/Y, L1/R1, Start/Select = touches du clavier (deux dispositions) ; stick droit = souris (caméra), L2/R2 = clic droit/gauche. |
| **Média** | Lecture/pause, piste précédente/suivante, volume, muet, luminosité. |

### Gestes du trackpad

| Geste | Action |
|---|---|
| 1 doigt | Déplacement du curseur |
| Tap | Clic |
| Double tap | Double-clic |
| Tap à 2 doigts | Clic droit |
| Glissement à 2 doigts | Défilement |
| Appui prolongé puis glissement | Glisser-déposer |

### Écran tactile

Dans l'onglet *Écran*, l'image du Mac se comporte comme un écran tactile : la position du doigt sur l'image correspond à la même position sur l'écran du Mac (position absolue, contrairement au trackpad).

| Geste | Action |
|---|---|
| Tap | Clic à l'endroit touché |
| Double tap | Double-clic (puis ouverture du clavier) |
| Tap à 2 doigts | Clic droit |
| Glissement à 1 doigt | Déplacement du curseur, comme une souris (bouton souris en haut à droite : désactivé = le glissement défile) |
| Glissement à 2 doigts | Défilement |
| Appui prolongé puis glissement | Glisser-déposer |

En portrait, une barre de fenêtre (pastilles fermer / réduire / agrandir, menu moitié gauche/droite et plein écran) agit sur la fenêtre active, et une rangée en bas liste les fenêtres ouvertes : un tap la met au premier plan. Le bouton *Bureau* masque toutes les apps pour afficher le bureau. Après un double tap ou un glisser-déposer (sélection de texte), une barre *Couper / Copier / Coller / Tout sélectionner* apparaît (⌘X ⌘C ⌘V ⌘A). Dans l'onglet *Souris*, un double tap ou deux clics gauches rapprochés ouvrent le clavier de l'iPhone.

En paysage, l'image occupe tout l'écran (option *Remplir l'écran*), avec les boutons d'options et de clavier en haut à droite. Quand le clavier s'ouvre, l'image se réduit pour rester entièrement visible au-dessus.

### Air mouse

Le mode *Wiimote* s'utilise en tenant l'iPhone comme une télécommande, orienté vers l'écran. La vitesse de rotation du gyroscope (CoreMotion) est intégrée en angles, puis convertie en position absolue du curseur sur l'écran principal.

- La zone tactile sert d'embrayage : maintenue, le pointeur suit l'orientation ; relâchée, la main peut être repositionnée sans bouger le curseur.
- *Recentrer le pointeur* fait de l'orientation courante le centre de l'écran.
- Réglages disponibles : amplitude (angle nécessaire pour couvrir tout l'écran), vitesse, inversion des axes.

## Fonctionnement

Deux apps communiquent directement :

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

1. **Découverte.** `RemouseServer` s'annonce aux appareils proches ; `RemouseClient` liste les Macs trouvés. Le transport repose sur **Multipeer Connectivity** (Bluetooth ou Wi‑Fi pair-à-pair, sans routeur), avec chiffrement obligatoire.
2. **Appairage par PIN.** Le Mac affiche un code à 6 chiffres dans sa barre de menus, à saisir sur l'iPhone. Un code incorrect entraîne le refus de l'invitation. Le code est à usage unique : il est régénéré à chaque connexion et à chaque lancement. Un seul iPhone est servi à la fois.
3. **Commandes.** Chaque geste devient un message JSON (`move`, `button`, `scroll`, `text`, `key`, `shortcut`, `media`…, voir [`Shared/Protocol.swift`](Shared/Protocol.swift)). Le Mac les rejoue en événements système via **CGEvent** : mouvements, clics et frappes sont indiscernables de ceux d'une vraie souris et d'un vrai clavier.
4. **Écran en direct.** À l'ouverture de l'onglet Écran, le Mac capture l'écran principal avec **ScreenCaptureKit**, compresse en JPEG et envoie les images. L'image suivante n'est émise qu'**après l'accusé de réception** (`frameAck`) de la précédente : sur une liaison lente, les images excédentaires sont abandonnées au lieu d'accumuler de la latence.
5. **Apps et fenêtres.** Le Mac renvoie la liste des apps (avec icônes) et des fenêtres ouvertes ; l'iPhone émet ensuite les ordres (lancer, premier plan, tuiler, fermer…).

### Sécurité et vie privée

- Aucun serveur, compte ou outil de mesure : les données ne quittent pas la zone de proximité.
- Liaison chiffrée, protégée par un PIN à 6 chiffres à usage unique.
- La capture d'écran n'est active que pendant l'affichage de l'onglet Écran.
- Deux autorisations macOS sont requises au premier lancement : **Accessibilité** (contrôle souris et clavier) et **Enregistrement de l'écran** (vue en direct).

## Installation

Prérequis : macOS 15+, iOS 18+, Xcode, un iPhone relié en USB et un compte Apple (la version gratuite suffit pour un usage personnel).

### 1. Récupérer le code

```bash
git clone https://github.com/pr01ifik/Rem0use.git
cd Rem0use
open Rem0use.xcodeproj
```

### 2. Configurer la signature

Pour chacune des deux cibles, `Rem0use` (iPhone) et `Rem0useServer` (Mac), dans *Signing & Capabilities* :

1. Sélectionner son **Team** (compte Apple ajouté via *Xcode → Settings → Accounts*).
2. Remplacer le **Bundle Identifier** par un identifiant unique, par exemple `com.monpseudo.rem0use` (iPhone) et `com.monpseudo.rem0use.server` (Mac). Les valeurs du dépôt (`com.example.*`) ne peuvent pas être signées.

### 3. Lancer l'app Mac

1. Choisir le schéma **Rem0useServer**, destination **My Mac**, puis **⌘R**.
2. Accorder **Accessibilité** et **Enregistrement de l'écran** dans *Réglages Système → Confidentialité et sécurité*, puis relancer l'app si nécessaire.
3. Ouvrir l'icône de la barre de menus pour lire le **code PIN**.

### 4. Lancer l'app iPhone

1. Brancher l'iPhone, le déverrouiller et activer le **Mode développeur** (*Réglages → Confidentialité et sécurité → Mode développeur*, redémarrage requis).
2. Choisir le schéma **Rem0use**, destination l'iPhone, puis **⌘R**.
3. En cas de message « Développeur non approuvé » : *Réglages → Général → VPN et gestion de l'appareil*, puis approuver le compte.
4. Ouvrir l'app, autoriser le **réseau local**, activer le **Bluetooth**, sélectionner le Mac et saisir le PIN.

### Dépannage

| Symptôme | Cause probable |
|---|---|
| Le Mac n'apparaît pas | `Rem0useServer` n'est pas lancé, Bluetooth désactivé, ou réseau local refusé (*Réglages → Rem0use → Réseau local*). |
| Le curseur ne bouge pas | Autorisation *Accessibilité* manquante pour `Rem0useServer`. |
| Écran noir | Autorisation *Enregistrement de l'écran* manquante. |
| PIN refusé | Le code change à chaque connexion et à chaque lancement : utiliser celui actuellement affiché. |

## Structure du projet

| Dossier | Rôle |
|---|---|
| `RemouseServer/` | App de barre de menus macOS : réseau, injection d'événements (`InputInjector`), capture d'écran (`ScreenStreamer`), fenêtres et apps. |
| `RemouseClient/` | App iPhone en SwiftUI : trackpad, capteurs de mouvement (`MotionPointer`), onglets. |
| `Shared/` | Protocole de messages commun aux deux apps. |
| `tools/` | Scripts de génération : projet Xcode, icônes, traductions. |

Régénération du projet Xcode : `python3 tools/gen_xcodeproj.py`.
