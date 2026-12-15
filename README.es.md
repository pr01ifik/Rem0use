<p align="center"><img src="assets/icon.png" width="140" alt="Rem0use"></p>

<h1 align="center">Rem0use</h1>

<p align="center">
  <a href="README.md">Français</a> · <a href="README.en.md">English</a> · <b>Español</b>
</p>

<p align="center">
  Mando a distancia del iPhone para Mac: trackpad, air mouse (giroscopio), teclado, pantalla en directo, lanzador de apps y teclas multimedia.<br>
  Sin cuenta, sin servidor, sin nube: el iPhone y el Mac se comunican directamente.
</p>

<p align="center">
  <img alt="iOS 18+" src="https://img.shields.io/badge/iOS-18%2B-blue">
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-blue">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI-orange">
</p>

## Vista previa

<table>
<tr><td align="center"><img src="assets/screenshots/pair_es.png" width="190" alt="Emparejamiento por PIN"><br><sub><b>Emparejamiento por PIN</b></sub></td><td align="center"><img src="assets/screenshots/pad_es.png" width="190" alt="Trackpad"><br><sub><b>Trackpad</b></sub></td><td align="center"><img src="assets/screenshots/air_es.png" width="190" alt="Air mouse (Wiimote)"><br><sub><b>Air mouse (Wiimote)</b></sub></td><td align="center"><img src="assets/screenshots/screen_es.png" width="190" alt="Pantalla en directo"><br><sub><b>Pantalla en directo</b></sub></td></tr>
<tr><td align="center"><img src="assets/screenshots/apps_es.png" width="190" alt="Apps"><br><sub><b>Apps</b></sub></td><td align="center"><img src="assets/screenshots/keyboard_es.png" width="190" alt="Teclado"><br><sub><b>Teclado</b></sub></td><td align="center"><img src="assets/screenshots/media_es.png" width="190" alt="Multimedia"><br><sub><b>Multimedia</b></sub></td><td align="center"><img src="assets/screenshots/mac_es.png" width="190" alt="PIN mostrado en la barra de menús del Mac"><br><sub><b>PIN mostrado en la barra de menús del Mac</b></sub></td></tr>
</table>

<p align="center"><i>Vista previa de la interfaz (ilustraciones).</i></p>

## Funciones

| Pestaña | Función |
|---|---|
| **Ratón** | Trackpad multitáctil, modo ratón sobre una mesa (acelerómetro, experimental) o air mouse estilo Wiimote (giroscopio). Clic izquierdo y derecho, desplazamiento, arrastrar y soltar. |
| **Pantalla** | Vista en directo de la pantalla del Mac (720p, 1080p o Máx), como pantalla táctil: un toque actúa en el punto exacto tocado del Mac. Barra de ventana (cerrar, minimizar, maximizar, mitades, pantalla completa) arriba, ventanas abiertas y botón *Escritorio* abajo (vertical), acciones de copiar/pegar tras una selección. |
| **Apps** | Lanzamiento de cualquier app, favoritas, lista de ventanas abiertas y acciones sobre ellas: traer al frente, maximizar, mitad izquierda o derecha, pantalla completa, minimizar, cerrar. |
| **Teclado** | Entrada de texto, teclas especiales (⏎ ⌫ ⇥ ⎋, flechas) y atajos (⌘C, ⌘V, ⌘Tab…). |
| **Mando** | Botón 🎮 en la parte superior: mando táctil a pantalla completa. Stick izquierdo = WASD o flechas, A/B/X/Y, L1/R1, Start/Select = teclas del teclado (dos disposiciones); stick derecho = ratón (cámara), L2/R2 = clic derecho/izquierdo. |
| **Multimedia** | Reproducir/pausa, pista anterior/siguiente, volumen, silencio, brillo. |

### Gestos del trackpad

| Gesto | Acción |
|---|---|
| 1 dedo | Movimiento del cursor |
| Toque | Clic |
| Doble toque | Doble clic |
| Toque con 2 dedos | Clic derecho |
| Arrastre con 2 dedos | Desplazamiento |
| Pulsación larga y arrastre | Arrastrar y soltar |

### Pantalla táctil

En la pestaña *Pantalla*, la imagen del Mac se comporta como una pantalla táctil: la posición del dedo sobre la imagen corresponde a la misma posición en la pantalla del Mac (posición absoluta, a diferencia del trackpad).

| Gesto | Acción |
|---|---|
| Toque | Clic en el punto tocado |
| Doble toque | Doble clic (y abre el teclado) |
| Toque con 2 dedos | Clic derecho |
| Deslizar con 1 dedo | Mover el cursor, como un ratón (botón de ratón arriba a la derecha: desactivado, el deslizamiento desplaza) |
| Deslizar con 2 dedos | Desplazamiento |
| Pulsación larga y deslizar | Arrastrar y soltar |

En vertical, una barra de ventana (botones cerrar / minimizar / maximizar, menú de mitad izquierda/derecha y pantalla completa) actúa sobre la ventana activa, y una fila inferior lista las ventanas abiertas: un toque la trae al frente. El botón *Escritorio* oculta todas las apps para mostrar el escritorio. Tras un doble toque o un arrastrar y soltar (selección de texto), aparece una barra *Cortar / Copiar / Pegar / Seleccionar todo* (⌘X ⌘C ⌘V ⌘A). En la pestaña *Ratón*, un doble toque o dos clics izquierdos rápidos abren el teclado del iPhone.

En horizontal, la imagen ocupa toda la pantalla (opción *Llenar pantalla*), con los botones de opciones y teclado arriba a la derecha. Al abrir el teclado, la imagen se reduce para seguir visible por completo encima.

### Air mouse

El modo *Wiimote* se usa sosteniendo el iPhone como un mando, orientado hacia la pantalla. La velocidad de rotación del giroscopio (CoreMotion) se integra en ángulos y se convierte en una posición absoluta del cursor en la pantalla principal.

- La zona táctil funciona como embrague: mientras se mantiene pulsada, el puntero sigue la orientación; al soltarla, la mano se puede recolocar sin mover el cursor.
- *Recentrar el puntero* convierte la orientación actual en el centro de la pantalla.
- Ajustes disponibles: amplitud (ángulo necesario para cubrir toda la pantalla), velocidad, inversión de ejes.

## Funcionamiento

Dos apps se comunican directamente:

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

1. **Descubrimiento.** `RemouseServer` se anuncia a los dispositivos cercanos; `RemouseClient` lista los Mac encontrados. El transporte usa **Multipeer Connectivity** (Bluetooth o Wi‑Fi punto a punto, sin router) con cifrado obligatorio.
2. **Emparejamiento por PIN.** El Mac muestra un código de 6 dígitos en su barra de menús, que se introduce en el iPhone. Un código incorrecto provoca el rechazo de la invitación. El código es de un solo uso: se regenera en cada conexión y en cada arranque. Solo se atiende a un iPhone a la vez.
3. **Comandos.** Cada gesto se convierte en un mensaje JSON (`move`, `button`, `scroll`, `text`, `key`, `shortcut`, `media`… ver [`Shared/Protocol.swift`](Shared/Protocol.swift)). El Mac los reproduce como eventos del sistema mediante **CGEvent**: movimientos, clics y pulsaciones son indistinguibles de los de un ratón y un teclado reales.
4. **Pantalla en directo.** Al abrir la pestaña Pantalla, el Mac captura la pantalla principal con **ScreenCaptureKit**, comprime a JPEG y envía las imágenes. La siguiente imagen se envía solo **tras el acuse de recibo** (`frameAck`) de la anterior: en un enlace lento, las imágenes sobrantes se descartan en lugar de acumular latencia.
5. **Apps y ventanas.** El Mac devuelve la lista de apps (con iconos) y de ventanas abiertas; el iPhone envía después las órdenes (abrir, traer al frente, teselar, cerrar…).

### Seguridad y privacidad

- Sin servidor, cuenta ni analíticas: los datos no salen de la zona de proximidad.
- Enlace cifrado y protegido por un PIN de 6 dígitos de un solo uso.
- La captura de pantalla solo está activa mientras se muestra la pestaña Pantalla.
- Se requieren dos permisos de macOS en el primer arranque: **Accesibilidad** (control de ratón y teclado) y **Grabación de pantalla** (vista en directo).

## Instalación

Requisitos: macOS 15+, iOS 18+, Xcode, un iPhone conectado por USB y una cuenta de Apple (la gratuita basta para uso personal).

### 1. Obtener el código

```bash
git clone https://github.com/pr01ifik/Rem0use.git
cd Rem0use
open Rem0use.xcodeproj
```

### 2. Configurar la firma

Para cada uno de los dos targets, `Rem0use` (iPhone) y `Rem0useServer` (Mac), en *Signing & Capabilities*:

1. Seleccionar un **Team** (cuenta de Apple añadida en *Xcode → Settings → Accounts*).
2. Sustituir el **Bundle Identifier** por uno único, por ejemplo `com.minombre.rem0use` (iPhone) y `com.minombre.rem0use.server` (Mac). Los valores del repositorio (`com.example.*`) no se pueden firmar.

### 3. Ejecutar la app del Mac

1. Elegir el esquema **Rem0useServer**, destino **My Mac**, y pulsar **⌘R**.
2. Conceder **Accesibilidad** y **Grabación de pantalla** en *Ajustes del Sistema → Privacidad y seguridad*, y relanzar la app si hace falta.
3. Abrir el icono de la barra de menús para leer el **PIN**.

### 4. Ejecutar la app del iPhone

1. Conectar el iPhone, desbloquearlo y activar el **Modo desarrollador** (*Ajustes → Privacidad y seguridad → Modo desarrollador*, requiere reiniciar).
2. Elegir el esquema **Rem0use**, destino el iPhone, y pulsar **⌘R**.
3. Ante el aviso «Desarrollador no de confianza»: *Ajustes → General → VPN y gestión de dispositivos*, y confiar en la cuenta.
4. Abrir la app, permitir la **red local**, activar el **Bluetooth**, seleccionar el Mac e introducir el PIN.

### Solución de problemas

| Síntoma | Causa probable |
|---|---|
| El Mac no aparece | `Rem0useServer` no está en ejecución, Bluetooth desactivado o red local denegada (*Ajustes → Rem0use → Red local*). |
| El cursor no se mueve | Falta el permiso de *Accesibilidad* para `Rem0useServer`. |
| Pantalla negra | Falta el permiso de *Grabación de pantalla*. |
| PIN rechazado | El código cambia en cada conexión y en cada arranque: usar el que se muestra en ese momento. |

## Estructura del proyecto

| Carpeta | Función |
|---|---|
| `RemouseServer/` | App de barra de menús de macOS: red, inyección de eventos (`InputInjector`), captura de pantalla (`ScreenStreamer`), ventanas y apps. |
| `RemouseClient/` | App de iPhone en SwiftUI: trackpad, sensores de movimiento (`MotionPointer`), pestañas. |
| `Shared/` | Protocolo de mensajes común a ambas apps. |
| `tools/` | Scripts de generación: proyecto Xcode, iconos, traducciones. |

Regenerar el proyecto Xcode: `python3 tools/gen_xcodeproj.py`.
