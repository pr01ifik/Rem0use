#!/usr/bin/env python3
"""Generates the String Catalogs (fr source, en, es). Run from the repo root."""
import json

# key (French source) -> (English, Spanish)
SHARED = {}
CLIENT = {
 "Macs à proximité": ("Nearby Macs", "Macs cercanos"),
 "Recherche…": ("Searching…", "Buscando…"),
 "Connexion…": ("Connecting…", "Conectando…"),
 "Code PIN": ("PIN code", "Código PIN"),
 "6 chiffres": ("6 digits", "6 dígitos"),
 "Connecter": ("Connect", "Conectar"),
 "Annuler": ("Cancel", "Cancelar"),
 "Affiché dans la fenêtre Rem0use sur le Mac.": ("Shown in the Rem0use window on your Mac.", "Se muestra en la ventana de Rem0use en el Mac."),
 "Déconnecter": ("Disconnect", "Desconectar"),
 "Souris": ("Mouse", "Ratón"),
 "Manette": ("Gamepad", "Mando"),
 "Flèches": ("Arrows", "Flechas"),
 "Disposition": ("Layout", "Disposición"),
 "Caméra": ("Look", "Cámara"),
 "Gâchette gauche : clic droit · droite : clic gauche\nStick droit : souris (caméra)": ("Left trigger: right click · right: left click\nRight stick: mouse (camera)", "Gatillo izquierdo: clic derecho · derecho: clic izquierdo\nStick derecho: ratón (cámara)"),
 "Écran": ("Screen", "Pantalla"),
 "Apps": ("Apps", "Apps"),
 "Clavier": ("Keyboard", "Teclado"),
 "Média": ("Media", "Multimedia"),
 "Mode": ("Mode", "Modo"),
 "Clic gauche": ("Left click", "Clic izquierdo"),
 "Clic droit": ("Right click", "Clic derecho"),
 "1 doigt : déplacer · tap : clic\n2 doigts : défiler · tap 2 doigts : clic droit\nMaintenir puis glisser : déplacer-déposer":
   ("1 finger: move · tap: click\n2 fingers: scroll · 2-finger tap: right click\nHold then drag: drag and drop",
    "1 dedo: mover · toque: clic\n2 dedos: desplazar · toque con 2 dedos: clic derecho\nMantén y arrastra: arrastrar y soltar"),
 "Réglages": ("Settings", "Ajustes"),
 "Recentrer le pointeur": ("Recenter pointer", "Recentrar el puntero"),
 "Défilement naturel": ("Natural scrolling", "Desplazamiento natural"),
 "Inverser horizontal": ("Invert horizontal", "Invertir horizontal"),
 "Inverser vertical": ("Invert vertical", "Invertir vertical"),
 "Maintenir la zone pour bouger": ("Hold the pad to move", "Mantén pulsada la zona para mover"),
 "Vitesse": ("Speed", "Velocidad"),
 "Vitesse trackpad": ("Trackpad speed", "Velocidad del trackpad"),
 "Amplitude (° pour couvrir l'écran)": ("Range (° to cover the screen)", "Amplitud (° para cubrir la pantalla)"),
 "Capteurs indisponibles": ("Sensors unavailable", "Sensores no disponibles"),
 "Maintiens pour viser": ("Hold to aim", "Mantén para apuntar"),
 "Fais glisser l'iPhone sur la table": ("Slide the iPhone on the table", "Desliza el iPhone sobre la mesa"),
 "Vise ton écran avec l'iPhone": ("Point the iPhone at your screen", "Apunta a la pantalla con el iPhone"),
 "Pose-le à plat, écran vers le haut, et pousse-le comme une souris.\nExpérimental : sans capteur optique, ça dérive un peu.":
   ("Lay it flat, screen up, and push it like a mouse.\nExperimental: without an optical sensor it drifts a little.",
    "Colócalo plano, con la pantalla hacia arriba, y empújalo como un ratón.\nExperimental: sin sensor óptico, se desvía un poco."),
 "Tiens-le comme une télécommande Wii, le haut vers l'écran.\nTape deux fois ici pour recentrer.":
   ("Hold it like a Wii remote, top toward the screen.\nDouble-tap here to recenter.",
    "Sujétalo como un mando de Wii, con la parte superior hacia la pantalla.\nToca dos veces aquí para recentrar."),
 "Taper au clavier": ("Type on keyboard", "Escribir con el teclado"),
 "Masquer le clavier": ("Hide keyboard", "Ocultar el teclado"),
 "Espace": ("Space", "Espacio"),
 "Qualité": ("Quality", "Calidad"),
 "Éco": ("Eco", "Eco"),
 "Net": ("Sharp", "Nítida"),
 "En attente de l'écran du Mac…": ("Waiting for the Mac's screen…", "Esperando la pantalla del Mac…"),
 "Touchez l'image : l'action a lieu à cet endroit sur le Mac.": ("Touch the image: the action happens at that spot on the Mac.", "Toca la imagen: la acción ocurre en ese punto del Mac."),
 "Rechercher une app": ("Search apps", "Buscar app"),
 "Chargement des apps…": ("Loading apps…", "Cargando apps…"),
 "Favoris": ("Favorites", "Favoritas"),
 "Toutes les apps": ("All apps", "Todas las apps"),
 "Retirer des favoris": ("Remove from favorites", "Quitar de favoritas"),
 "Ajouter aux favoris": ("Add to favorites", "Añadir a favoritas"),
 "Mots de passe": ("Passwords", "Contraseñas"),
 "Valider avec Entrée": ("Press Return afterwards", "Pulsar Intro después"),
 "Aucun mot de passe. Ajoute-en un : il sera protégé par Face ID et jamais stocké sur le Mac.": ("No passwords yet. Add one: it is protected by Face ID and never stored on the Mac.", "Ninguna contraseña. Añade una: está protegida con Face ID y nunca se guarda en el Mac."),
 "Fermer": ("Close", "Cerrar"),
 "Ajouter": ("Add", "Añadir"),
 "Nom (ex. Compte Apple)": ("Name (e.g. Apple account)", "Nombre (p. ej. cuenta de Apple)"),
 "Mot de passe": ("Password", "Contraseña"),
 "Enregistrer": ("Save", "Guardar"),
 "Taper le mot de passe sur le Mac": ("Type the password on the Mac", "Escribir la contraseña en el Mac"),
 "Remplir l'écran": ("Fill screen", "Llenar pantalla"),
 "Saisis le code affiché sur ton Mac": ("Enter the code shown on your Mac", "Introduce el código que aparece en tu Mac"),
 "Section": ("Section", "Sección"),
 "Fenêtres": ("Windows", "Ventanas"),
 "Max": ("Max", "Máx."),
 "Bureau": ("Desktop", "Escritorio"),
 "Effet souris activé": ("Mouse effect on", "Efecto ratón activado"),
 "Effet souris désactivé": ("Mouse effect off", "Efecto ratón desactivado"),
 "Masquer l'app": ("Hide app", "Ocultar app"),
 "Quitter l'app": ("Quit app", "Salir de la app"),
 "Forcer à quitter": ("Force quit", "Forzar salida"),
 "Envoyer à l'iPhone": ("Send to iPhone", "Enviar al iPhone"),
 "Reçu du Mac": ("Received from Mac", "Recibido del Mac"),
 "Rien à envoyer": ("Nothing to send", "Nada que enviar"),
 "Sélectionne du texte dans l'app, puis réessaie.": ("Select some text in the app, then try again.", "Selecciona texto en la app y vuelve a intentarlo."),
 "Ouvrir": ("Open", "Abrir"),
 "Copié": ("Copied", "Copiado"),
 "Partager": ("Share", "Compartir"),
 "Couper": ("Cut", "Cortar"),
 "Copier": ("Copy", "Copiar"),
 "Coller": ("Paste", "Pegar"),
 "Tout sélectionner": ("Select all", "Seleccionar todo"),
 "Aucune fenêtre ouverte": ("No open windows", "Ninguna ventana abierta"),
 "Sans titre": ("Untitled", "Sin título"),
 "Mettre au premier plan": ("Bring to front", "Traer al frente"),
 "Agrandir": ("Maximize", "Maximizar"),
 "Moitié gauche": ("Left half", "Mitad izquierda"),
 "Moitié droite": ("Right half", "Mitad derecha"),
 "Plein écran": ("Full screen", "Pantalla completa"),
 "Réduire": ("Minimize", "Minimizar"),
 "Fermer la fenêtre": ("Close window", "Cerrar ventana"),
 "Refusé : code PIN incorrect ou Mac injoignable": ("Refused: wrong PIN code or Mac unreachable", "Rechazado: PIN incorrecto o Mac inaccesible"),
 "Connexion perdue": ("Connection lost", "Conexión perdida"),
}
SERVER = {
 "Autoriser": ("Allow", "Permitir"),
 "Code à saisir sur l'iPhone": ("Code to enter on your iPhone", "Código para introducir en el iPhone"),
 "Code PIN à saisir sur l'iPhone": ("PIN code to enter on your iPhone", "Código PIN para introducir en el iPhone"),
 "Nouveau code": ("New code", "Nuevo código"),
 "Masquer le Dock du Mac pendant le partage d'écran": ("Hide the Mac's Dock while sharing the screen", "Ocultar el Dock del Mac al compartir la pantalla"),
 "Accessibilité requise (souris et clavier)": ("Accessibility required (mouse and keyboard)", "Accesibilidad necesaria (ratón y teclado)"),
 "Autoriser l'Accessibilité…": ("Allow Accessibility…", "Permitir Accesibilidad…"),
 "Enregistrement de l'écran requis": ("Screen Recording required", "Grabación de pantalla necesaria"),
 "Autoriser l'enregistrement…": ("Allow Screen Recording…", "Permitir grabación de pantalla…"),
 "Quitter": ("Quit", "Salir"),
 "Accessibilité (souris et clavier)": ("Accessibility (mouse and keyboard)", "Accesibilidad (ratón y teclado)"),
 "Enregistrement de l'écran": ("Screen Recording", "Grabación de pantalla"),
 "En attente": ("Waiting", "En espera"),
 "Connecté : %@": ("Connected: %@", "Conectado: %@"),
 "Démarrage…": ("Starting…", "Iniciando…"),
 "En attente de l'iPhone…": ("Waiting for the iPhone…", "Esperando al iPhone…"),
 "Erreur : %@": ("Error: %@", "Error: %@"),
 "Capture d'écran impossible : autorise l'enregistrement de l'écran dans Réglages Système. (%@)":
   ("Screen capture failed: allow Screen Recording in System Settings. (%@)", "No se pudo capturar la pantalla: permite la grabación de pantalla en Ajustes del Sistema. (%@)"),
 "Capture arrêtée : %@": ("Capture stopped: %@", "Captura detenida: %@"),
}
CLIENT_PLIST = {
 "NSLocalNetworkUsageDescription": ("Rem0use connects your iPhone and your nearby Mac.", "Rem0use conecta tu iPhone con tu Mac cercano.", "Rem0use relie ton iPhone et ton Mac à proximité."),
 "NSMotionUsageDescription": ("Motion sensors move the cursor (air mouse).", "Los sensores de movimiento mueven el cursor (ratón aéreo).", "Le gyroscope sert à déplacer le curseur (air mouse)."),
}
SERVER_PLIST = {"NSLocalNetworkUsageDescription": CLIENT_PLIST["NSLocalNetworkUsageDescription"]}

def unit(v): return {"stringUnit": {"state": "translated", "value": v}}
def catalog(d, three=False):
    out = {}
    for k, v in d.items():
        if three:
            en, es, fr = v; key = k
            loc = {"fr": unit(fr), "en": unit(en), "es": unit(es)}
        else:
            en, es = v
            loc = {"fr": unit(k), "en": unit(en), "es": unit(es)}
        out[k] = {"extractionState": "manual", "localizations": loc}
    return {"sourceLanguage": "fr", "strings": out, "version": "1.0"}

def write(path, data): json.dump(data, open(path, "w"), ensure_ascii=False, indent=2)
write("RemouseClient/Localizable.xcstrings", catalog({**SHARED, **CLIENT}))
write("RemouseServer/Localizable.xcstrings", catalog({**SHARED, **SERVER}))
write("RemouseClient/InfoPlist.xcstrings", catalog(CLIENT_PLIST, True))
write("RemouseServer/InfoPlist.xcstrings", catalog(SERVER_PLIST, True))
print("ok")
