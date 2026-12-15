<p align="center"><img src="assets/icon.png" width="128" alt="Rem0use"></p>

<h1 align="center">Rem0use</h1>

<p align="center">
  <a href="README.md">Français</a> · <a href="README.en.md">English</a> · <b>Español</b>
</p>

<p align="center">
  Convierte tu iPhone en un mando a distancia para tu Mac: trackpad, air mouse, teclado, pantalla en directo, apps y multimedia.<br>
  Sin cuenta, sin servidor, sin nube: todo va directamente entre tu iPhone y tu Mac.
</p>

<p align="center">
  <img alt="iOS 18+" src="https://img.shields.io/badge/iOS-18%2B-blue">
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-blue">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI-orange">
</p>

## Vista previa

<table>
<tr><td align="center"><img src="assets/screenshots/pair_es.png" width="190" alt="Emparejamiento por PIN"><br><sub><b>Emparejamiento por PIN</b></sub></td><td align="center"><img src="assets/screenshots/pad_es.png" width="190" alt="Trackpad"><br><sub><b>Trackpad</b></sub></td><td align="center"><img src="assets/screenshots/air_es.png" width="190" alt="Air mouse (Wiimote)"><br><sub><b>Air mouse (Wiimote)</b></sub></td><td align="center"><img src="assets/screenshots/screen_es.png" width="190" alt="Pantalla en directo"><br><sub><b>Pantalla en directo</b></sub></td></tr>
<tr><td align="center"><img src="assets/screenshots/apps_es.png" width="190" alt="Apps"><br><sub><b>Apps</b></sub></td><td align="center"><img src="assets/screenshots/keyboard_es.png" width="190" alt="Teclado"><br><sub><b>Teclado</b></sub></td><td align="center"><img src="assets/screenshots/media_es.png" width="190" alt="Multimedia"><br><sub><b>Multimedia</b></sub></td><td align="center"><img src="assets/screenshots/mac_es.png" width="190" alt="Mac"><br><sub><b>El Mac muestra el PIN en su barra de menús</b></sub></td></tr>
</table>

<p align="center"><i>Vista previa de la interfaz (ilustraciones).</i></p>

## Funciones

| Pestaña | Qué puedes hacer |
|---|---|
| **Ratón** | Trackpad multitáctil, *ratón sobre la mesa* o **air mouse** estilo Wiimote (giroscopio). Clic izquierdo / derecho, desplazamiento, arrastrar y soltar. |
| **Pantalla** | Ve la pantalla del Mac en directo en el iPhone (720p, 1080p o Máx) y contrólala tocando la imagen. |
| **Apps** | Abre cualquier app del Mac, guarda favoritas, lista las ventanas abiertas y actúa sobre ellas: traer al frente, maximizar, mitad izquierda/derecha, pantalla completa, minimizar, cerrar. |
| **Teclado** | Escribe texto directamente, teclas especiales (⏎ ⌫ ⇥ ⎋ flechas) y atajos (⌘C, ⌘V, ⌘Tab…). |
| **Multimedia** | Reproducir/pausa, pista anterior/siguiente, volumen, silencio, brillo. |

### Gestos del trackpad

| Gesto | Acción |
|---|---|
| 1 dedo | Mover el cursor |
| Toque | Clic |
| Doble toque | Doble clic |
| Toque con 2 dedos | Clic derecho |
| Arrastrar con 2 dedos | Desplazar |
| Mantener y arrastrar | Arrastrar y soltar |

### Air mouse

En la pestaña **Ratón**, elige el modo *Wiimote*: sostén el iPhone como un mando y **apunta** a la pantalla. El iPhone lee su giroscopio (CoreMotion) y convierte su orientación en una posición absoluta del cursor. Mantén pulsada la zona para apuntar, suéltala para recolocar la mano y usa *Recentrar el puntero* si el cursor se desvía. El rango (grados para cubrir toda la pantalla), la velocidad y la inversión de ejes son ajustables.

## Cómo funciona

Rem0use se compone de **dos apps** que se comunican directamente:

```mermaid
flowchart LR
    subgraph iPhone["📱 iPhone — Rem0use"]
        T["Trackpad / giroscopio / teclado"]
        V["Pantalla del Mac mostrada"]
    end
    subgraph Mac["💻 Mac — Rem0useServer (barra de menús)"]
        I["Inyección de eventos<br/>(CGEvent)"]
        S["Captura de pantalla<br/>(ScreenCaptureKit → JPEG)"]
    end
    T -- "mensajes JSON cifrados<br/>(Multipeer Connectivity)" --> I
    S -- "imágenes JPEG, una a una" --> V
```

1. **Descubrimiento.** El Mac (`RemouseServer`) se anuncia a los dispositivos cercanos. El iPhone (`RemouseClient`) busca y lista los Mac disponibles. El transporte es **Multipeer Connectivity** de Apple: Bluetooth o Wi‑Fi punto a punto, sin router, con cifrado obligatorio.
2. **Emparejamiento por PIN.** El Mac muestra un código de 6 dígitos en su barra de menús. Lo introduces en el iPhone. Un código incorrecto se rechaza. El código es de **un solo uso**: se regenera en cuanto se conecta un iPhone y en cada arranque. Un solo iPhone a la vez.
3. **Comandos.** Cada gesto se convierte en un pequeño mensaje JSON (`move`, `button`, `scroll`, `text`, `key`, `shortcut`, `media`… ver [`Shared/Protocol.swift`](Shared/Protocol.swift)) enviado al Mac. El Mac los reproduce como eventos reales del sistema con **CGEvent**: el cursor se mueve y los clics y teclas funcionan como con un ratón y un teclado de verdad.
4. **Pantalla en directo.** Al abrir la pestaña Pantalla, el Mac captura su pantalla principal con **ScreenCaptureKit**, la comprime en JPEG y la envía al iPhone. El Mac envía la siguiente imagen solo **tras el acuse de recibo** de la anterior: si el enlace es lento, se descartan imágenes en lugar de acumular retraso.
5. **Apps y ventanas.** El Mac devuelve su lista de apps (con iconos) y de ventanas abiertas; el iPhone envía después órdenes (abrir, traer al frente, teselar, cerrar…).

### Seguridad y privacidad

- Nada sale de tu zona de proximidad: sin servidor, sin cuenta, sin analíticas.
- Enlace **cifrado** y protegido con un **PIN de 6 dígitos de un solo uso**.
- El Mac solo captura la pantalla mientras la pestaña Pantalla está abierta en el iPhone.
- Se piden dos permisos de macOS al primer arranque: **Accesibilidad** (para controlar ratón y teclado) y **Grabación de pantalla** (para la vista en directo).

## Instalación

Requisitos: un Mac con macOS 15+, un iPhone con iOS 18+, Xcode y una cuenta de desarrollador de Apple (una gratuita basta para probar en tu propio iPhone).

1. Clona el repositorio y abre `Rem0use.xcodeproj`.
2. En *Signing & Capabilities*, elige tu **Team** para los dos targets (`Rem0use` y `Rem0useServer`) y sustituye los bundle IDs `com.example.rem0use` / `com.example.rem0use.server` por los tuyos.
3. Ejecuta **Rem0useServer** en el Mac. Concede *Accesibilidad* y *Grabación de pantalla* y anota el **PIN** de la barra de menús.
4. Ejecuta **Rem0use** en el iPhone (Bluetooth activado, permite la red local), elige tu Mac e introduce el PIN.

## Estructura del proyecto

| Carpeta | Función |
|---|---|
| `RemouseServer/` | App de barra de menús de macOS: red, inyección de eventos (`InputInjector`), captura de pantalla (`ScreenStreamer`), ventanas y apps. |
| `RemouseClient/` | App de iPhone en SwiftUI: trackpad, sensores de movimiento (`MotionPointer`), pestañas. |
| `Shared/` | El protocolo de mensajes común a ambas apps. |
| `tools/` | Scripts: generación del proyecto Xcode, iconos y traducciones. |

Regenerar el proyecto Xcode: `python3 tools/gen_xcodeproj.py`.
