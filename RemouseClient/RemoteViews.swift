import SwiftUI
import UIKit

// MARK: - Root

struct ContentView: View {
    @StateObject private var client = RemoteClient()

    var body: some View {
        Group {
            if case .connected(let host) = client.state {
                RemoteView(client: client, hostName: host)
            } else {
                HostListView(client: client)
            }
        }
        .onAppear { client.startBrowsing() }
    }
}

// MARK: - Host list + PIN

struct HostListView: View {
    @ObservedObject var client: RemoteClient
    @State private var selected: DiscoveredMac?

    var body: some View {
        NavigationStack {
            List {
                Section("Macs à proximité") {
                    if client.macs.isEmpty {
                        HStack { ProgressView(); Text("Recherche…").foregroundStyle(.secondary) }
                    }
                    ForEach(client.macs) { mac in
                        Button { selected = mac } label: { Label(mac.name, systemImage: "desktopcomputer") }
                    }
                }
                if case .failed(let msg) = client.state {
                    Section { Text(msg).foregroundStyle(.red) }
                }
                if client.state == .connecting { Section { ProgressView("Connexion…") } }
            }
            .navigationTitle("Rem0use")
            // A fresh pad every time: the code changes on the Mac, so nothing is remembered.
            .sheet(item: $selected) { mac in
                PinPadView(macName: mac.name) { pin in client.connect(to: mac, pin: pin) }
                    .presentationDetents([.large])
            }
        }
    }
}

/// Numeric keypad for the 6-digit code shown on the Mac. Connects as soon as 6 digits are entered.
struct PinPadView: View {
    let macName: String
    let onSubmit: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var digits = ""
    private let haptic = UIImpactFeedbackGenerator(style: .light)
    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"]

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 6) {
                Text(macName).font(.headline)
                Text("Saisis le code affiché sur ton Mac").font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.top, 36)

            HStack(spacing: 16) {
                ForEach(0..<6, id: \.self) { i in
                    Circle().fill(i < digits.count ? Color.primary : Color.secondary.opacity(0.3)).frame(width: 16, height: 16)
                }
            }

            Spacer()

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: 3), spacing: 18) {
                ForEach(keys.indices, id: \.self) { i in
                    let key = keys[i]
                    if key.isEmpty {
                        Color.clear.frame(height: 72)
                    } else {
                        Button { press(key) } label: {
                            Group {
                                if key == "⌫" { Image(systemName: "delete.left") } else { Text(key) }
                            }
                            .font(.system(size: 30, weight: .medium, design: .rounded))
                            .frame(maxWidth: .infinity, minHeight: 72)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 20))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 28)

            Button("Annuler", role: .cancel) { dismiss() }.padding(.bottom, 16)
        }
    }

    private func press(_ key: String) {
        haptic.impactOccurred()
        if key == "⌫" { digits = String(digits.dropLast()); return }
        guard digits.count < 6 else { return }
        digits += key
        if digits.count == 6 {
            let pin = digits
            dismiss()
            onSubmit(pin)
        }
    }
}

// MARK: - Remote

struct RemoteView: View {
    @ObservedObject var client: RemoteClient
    let hostName: String
    @State private var tab = 0
    @Environment(\.verticalSizeClass) private var vsc

    var body: some View {
        VStack(spacing: 0) {
            if vsc != .compact {
            HStack {
                Label(hostName, systemImage: "desktopcomputer").font(.subheadline.weight(.semibold))
                Spacer()
                Button("Déconnecter", role: .destructive) { client.disconnect() }.font(.subheadline)
            }
            .padding(.horizontal).padding(.vertical, 10)
            }

            TabView(selection: $tab) {
                PointerTab(client: client).tabItem { Label("Souris", systemImage: "cursorarrow.motionlines") }.tag(0)
                ScreenTab(client: client, active: tab == 1).tabItem { Label("Écran", systemImage: "display") }.tag(1)
                AppsTab(client: client, active: tab == 2).tabItem { Label("Apps", systemImage: "square.grid.2x2") }.tag(2)
                KeyboardTab(client: client).tabItem { Label("Clavier", systemImage: "keyboard") }.tag(3)
                MediaTab(client: client).tabItem { Label("Média", systemImage: "play.circle") }.tag(4)
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

// MARK: - Pointer (trackpad + air mouse)

struct PointerTab: View {
    @ObservedObject var client: RemoteClient
    @AppStorage("sensitivity") private var sensitivity = 1.6
    @AppStorage("tablePPM") private var tablePPM = 6000.0
    @AppStorage("wiiRange") private var wiiRange = 30.0
    @AppStorage("naturalScroll") private var naturalScroll = true
    @AppStorage("invertX") private var invertX = false
    @AppStorage("invertY") private var invertY = false
    @AppStorage("airClutch") private var clutch = false
    @State private var mode = 0            // 0 trackpad · 1 souris sur table · 2 Wiimote
    @State private var holding = false
    @State private var showSettings = false
    @State private var motion = MotionPointer()
    @State private var pressed = Set<MouseButton>()
    @State private var quietUntil = Date.distantPast
    private let haptic = UIImpactFeedbackGenerator(style: .medium)

    var body: some View {
        VStack(spacing: 12) {
            Picker("Mode", selection: $mode) {
                Text("Trackpad").tag(0)
                Text("Souris").tag(1)
                Text("Wiimote").tag(2)
            }
            .pickerStyle(.segmented)
            .onChange(of: mode) { _, _ in restartMotion() }

            HStack(spacing: 12) {
                clickButton("Clic gauche", .left)
                clickButton("Clic droit", .right)
            }
            .frame(height: 64)

            ZStack {
                RoundedRectangle(cornerRadius: 24).fill(.quaternary)
                if mode == 0 {
                    TrackpadSurface(client: client, sensitivity: sensitivity, naturalScroll: naturalScroll)
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                    Text("1 doigt : déplacer · tap : clic\n2 doigts : défiler · tap 2 doigts : clic droit\nMaintenir puis glisser : déplacer-déposer")
                        .font(.footnote).multilineTextAlignment(.center)
                        .foregroundStyle(.tertiary).allowsHitTesting(false)
                } else {
                    airPad
                }
            }

            DisclosureGroup("Réglages", isExpanded: $showSettings) {
                VStack {
                    switch mode {
                    case 1:
                        slider("Vitesse", value: $tablePPM, range: 2000...20000)
                    case 2:
                        slider("Amplitude (° pour couvrir l'écran)", value: $wiiRange, range: 10...60)
                        Button("Recentrer le pointeur") { motion.recenter() }
                    default:
                        slider("Vitesse trackpad", value: $sensitivity, range: 0.5...4)
                        Toggle("Défilement naturel", isOn: $naturalScroll)
                    }
                    if mode != 0 {
                        Toggle("Inverser horizontal", isOn: $invertX)
                        Toggle("Inverser vertical", isOn: $invertY)
                        Toggle("Maintenir la zone pour bouger", isOn: $clutch)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
        .padding()
        .onChange(of: tablePPM) { _, v in motion.pointsPerMetre = v }
        .onChange(of: wiiRange) { _, v in motion.halfRange = v * .pi / 180 }
        .onChange(of: invertX) { _, v in motion.invertX = v }
        .onChange(of: invertY) { _, v in motion.invertY = v }
        .onChange(of: clutch) { _, _ in holding = false }
        .onDisappear { motion.stop() }
        .onAppear { restartMotion() }
    }

    private var airActive: Bool { !clutch || holding }

    private var airPad: some View {
        VStack(spacing: 10) {
            Image(systemName: mode == 1 ? "computermouse.fill" : (airActive ? "scope" : "pause.circle"))
                .font(.system(size: 48))
            Text(LocalizedStringKey(!motion.isAvailable ? "Capteurs indisponibles"
                 : clutch && !holding ? "Maintiens pour viser"
                 : mode == 1 ? "Fais glisser l'iPhone sur la table" : "Vise ton écran avec l'iPhone"))
                .font(.headline)
            Text(LocalizedStringKey(mode == 1
                 ? "Pose-le à plat, écran vers le haut, et pousse-le comme une souris.\nExpérimental : sans capteur optique, ça dérive un peu."
                 : "Tiens-le comme une télécommande Wii, le haut vers l'écran.\nTape deux fois ici pour recentrer."))
                .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(airActive ? Color.accentColor.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 24))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { motion.recenter(); haptic.impactOccurred() }
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in if clutch && !holding { holding = true; haptic.impactOccurred() } }
            .onEnded { _ in if clutch { holding = false } })
    }

    private func restartMotion() {
        motion.stop()
        guard mode != 0 else { return }
        motion.mode = mode == 1 ? .table : .wiimote
        motion.pointsPerMetre = tablePPM
        motion.halfRange = wiiRange * .pi / 180
        motion.invertX = invertX
        motion.invertY = invertY
        motion.onDelta = { dx, dy in
            guard airActive, Date() > quietUntil else { return }
            client.send(.move(dx: dx, dy: dy))
        }
        motion.onAbsolute = { x, y in
            guard airActive, Date() > quietUntil else { return }
            client.send(.moveTo(x: x, y: y))
        }
        motion.start()
    }

    private func clickButton(_ title: LocalizedStringKey, _ b: MouseButton) -> some View {
        // Press/release are sent separately so a click button can also start a drag.
        Text(title).font(.headline)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 16))
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !pressed.contains(b) {
                        pressed.insert(b); haptic.impactOccurred()
                        // Tapping a button jolts the phone: freeze the pointer briefly (not in Wiimote mode, where it's absolute anyway).
                        if mode == 1 { quietUntil = Date().addingTimeInterval(0.15) }
                        client.send(.button(b, down: true, clickCount: 1))
                    }
                }
                .onEnded { _ in
                    pressed.remove(b)
                    if mode == 1 { quietUntil = Date().addingTimeInterval(0.15) }
                    client.send(.button(b, down: false, clickCount: 1))
                })
    }

    private func slider(_ title: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading) { Text(title).font(.caption); Slider(value: value, in: range) }
    }
}

extension MouseButton: Hashable {}

// MARK: - Keyboard

struct KeyboardTab: View {
    let client: RemoteClient
    @State private var typing = false

    private let shortcuts: [(String, String, [Modifier])] = [
        ("⌘C", "c", [.command]), ("⌘V", "v", [.command]), ("⌘X", "x", [.command]), ("⌘Z", "z", [.command]),
        ("⌘A", "a", [.command]), ("⌘S", "s", [.command]), ("⌘W", "w", [.command]), ("⌘Q", "q", [.command]),
        ("⌘T", "t", [.command]), ("⌘F", "f", [.command]), ("⌘⇧Z", "z", [.command, .shift]), ("⌃⌘F", "f", [.control, .command]),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Button { typing.toggle() } label: {
                    Label(typing ? String(localized: "Masquer le clavier") : String(localized: "Taper au clavier"), systemImage: "keyboard")
                        .frame(maxWidth: .infinity).padding().background(.tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 14))
                }
                KeyCapture(active: $typing, onText: { client.send(.text($0)) }, onDelete: { client.send(.key(.delete, modifiers: [])) }, onKey: { client.send(.key($0, modifiers: [])) })
                    .frame(width: 1, height: 1).opacity(0.01)

                grid([("esc", .escape), ("tab", .tab), ("⏎", .returnKey), ("⌫", .delete)])

                HStack(spacing: 8) {
                    Spacer()
                    VStack(spacing: 8) {
                        keyButton("▲", .up)
                        HStack(spacing: 8) { keyButton("◀︎", .left); keyButton("▼", .down); keyButton("▶︎", .right) }
                    }
                    Spacer()
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(shortcuts, id: \.0) { s in
                        Button(s.0) { client.send(.shortcut(key: s.1, modifiers: s.2)) }
                            .buttonStyle(KeyStyle())
                    }
                    Button("⌘Tab") { client.send(.key(.tab, modifiers: [.command])) }.buttonStyle(KeyStyle())
                    Button("⌘Space") { client.send(.key(.space, modifiers: [.command])) }.buttonStyle(KeyStyle())
                    Button("Espace") { client.send(.key(.space, modifiers: [])) }.buttonStyle(KeyStyle())
                    Button("⌃←") { client.send(.key(.left, modifiers: [.control])) }.buttonStyle(KeyStyle())
                }
            }
            .padding()
        }
    }

    private func grid(_ keys: [(String, SpecialKey)]) -> some View {
        HStack(spacing: 8) { ForEach(keys, id: \.0) { keyButton($0.0, $0.1) } }
    }

    private func keyButton(_ label: String, _ key: SpecialKey) -> some View {
        Button(label) { client.send(.key(key, modifiers: [])) }.buttonStyle(KeyStyle())
    }
}

struct KeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
            .background(configuration.isPressed ? Color.accentColor.opacity(0.4) : Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Invisible responder that captures software-keyboard input and forwards it.
struct KeyCapture: UIViewRepresentable {
    @Binding var active: Bool
    var onText: (String) -> Void
    var onDelete: () -> Void
    var onKey: (SpecialKey) -> Void = { _ in }

    final class View: UIView, UIKeyInput {
        var onText: ((String) -> Void)?
        var onDelete: (() -> Void)?
        var onKey: ((SpecialKey) -> Void)?
        var onDismiss: (() -> Void)?
        var hasText: Bool { true }
        override var canBecomeFirstResponder: Bool { true }
        func insertText(_ text: String) { onText?(text) }
        func deleteBackward() { onDelete?() }
        var keyboardType: UIKeyboardType = .default
        var autocorrectionType: UITextAutocorrectionType = .no
        var autocapitalizationType: UITextAutocapitalizationType = .none
        var spellCheckingType: UITextSpellCheckingType = .no

        /// A bar above the keyboard: quick keys and an easy way to hide the keyboard.
        override var inputAccessoryView: UIView? { bar }
        private lazy var bar: UIToolbar = {
            let t = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
            func key(_ title: String, _ k: SpecialKey) -> UIBarButtonItem {
                UIBarButtonItem(title: title, primaryAction: UIAction { [weak self] _ in self?.onKey?(k) })
            }
            let hide = UIBarButtonItem(image: UIImage(systemName: "keyboard.chevron.compact.down"),
                                       primaryAction: UIAction { [weak self] _ in self?.onDismiss?() })
            t.items = [key("esc", .escape), key("tab", .tab), key("⏎", .returnKey),
                       UIBarButtonItem(systemItem: .flexibleSpace), hide]
            return t
        }()
    }

    func makeUIView(context: Context) -> View { View() }

    func updateUIView(_ v: View, context: Context) {
        v.onText = onText
        v.onDelete = onDelete
        v.onKey = onKey
        let binding = $active
        v.onDismiss = { binding.wrappedValue = false }
        DispatchQueue.main.async {
            if active { v.becomeFirstResponder() } else { v.resignFirstResponder() }
        }
    }
}

// MARK: - Media

struct MediaTab: View {
    let client: RemoteClient

    var body: some View {
        VStack(spacing: 20) {
            row([("backward.fill", .previous), ("playpause.fill", .playPause), ("forward.fill", .next)])
            row([("speaker.minus.fill", .volumeDown), ("speaker.slash.fill", .mute), ("speaker.plus.fill", .volumeUp)])
            row([("sun.min.fill", .brightnessDown), ("sun.max.fill", .brightnessUp)])
            Spacer()
        }
        .padding()
    }

    private func row(_ items: [(String, MediaAction)]) -> some View {
        HStack(spacing: 12) {
            ForEach(items, id: \.1) { icon, action in
                Button { UIImpactFeedbackGenerator(style: .light).impactOccurred(); client.send(.media(action)) } label: {
                    Image(systemName: icon).font(.title)
                        .frame(maxWidth: .infinity, minHeight: 84)
                        .background(.tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 18))
                }
            }
        }
    }
}

// MARK: - Screen

struct ScreenTab: View {
    @ObservedObject var client: RemoteClient
    let active: Bool
    @AppStorage("screenPreset") private var quality = 1
    @AppStorage("screenFill2") private var fill = false
    @State private var typing = false
    @AppStorage("sensitivity") private var sensitivity = 1.6
    @AppStorage("naturalScroll") private var naturalScroll = true
    @Environment(\.verticalSizeClass) private var vsc

    // (label, width, fps, jpeg quality): never below 720p.
    static let presets: [(String, Int, Int, Double)] = [
        ("720p", 1280, 12, 0.55), ("1080p", 1920, 10, 0.65), ("Max", 2560, 8, 0.75),
    ]
    private var landscape: Bool { vsc == .compact }
    /// "Fill" crops the image; it is suspended while the keyboard is up so the whole Mac screen stays visible above it.
    private var showsFill: Bool { landscape && fill && !typing }
    private var safeInsets: UIEdgeInsets {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow?.safeAreaInsets ?? .zero
    }

    /// Floating controls: options (landscape only) and keyboard, kept clear of the notch / rounded corners.
    private var controls: some View {
        HStack(spacing: 6) {
            if landscape {
                Menu {
                    Toggle("Remplir l'écran", isOn: $fill)
                    Picker("Qualité", selection: $quality) {
                        ForEach(Self.presets.indices, id: \.self) { Text(LocalizedStringKey(Self.presets[$0].0)).tag($0) }
                    }
                } label: { controlIcon("slider.horizontal.3") }
            }
            Button { typing.toggle() } label: { controlIcon(typing ? "keyboard.chevron.compact.down" : "keyboard") }
        }
        .padding(.top, 6)
        .padding(.trailing, landscape ? max(safeInsets.right, safeInsets.top, 0) + 6 : 6)
    }

    private func controlIcon(_ name: String) -> some View {
        Image(systemName: name).font(.footnote).frame(width: 34, height: 34)
            .background(.black.opacity(0.4), in: Circle()).foregroundStyle(.white.opacity(0.9))
    }

    var body: some View {
        VStack(spacing: 8) {
            if !landscape {
                Picker("Qualité", selection: $quality) {
                    ForEach(Self.presets.indices, id: \.self) { Text(LocalizedStringKey(Self.presets[$0].0)).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            ZStack {
                (landscape ? Color.black : Color.clear)
                if let img = client.screenImage {
                    // In landscape, "fill" covers the whole iPhone screen and crops the top/bottom a little.
                    let img = Image(uiImage: img).resizable()
                    if showsFill {
                        img.scaledToFill().frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                    } else {
                        // Fit, centred both ways: the whole Mac desktop is visible.
                        img.scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: landscape ? 0 : 14))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                } else if let err = client.screenError {
                    Text(err).foregroundStyle(.white).multilineTextAlignment(.center).padding()
                } else {
                    ProgressView("En attente de l'écran du Mac…").tint(.white).foregroundStyle(.white)
                }
                TouchScreenSurface(client: client, imageSize: client.screenImage?.size, fill: showsFill,
                                   naturalScroll: naturalScroll, onDoubleTap: { typing = true })
                KeyCapture(active: $typing, onText: { client.send(.text($0)) }, onDelete: { client.send(.key(.delete, modifiers: [])) },
                           onKey: { client.send(.key($0, modifiers: [])) })
                    .frame(width: 1, height: 1).opacity(0.01).allowsHitTesting(false)
            }
            .overlay(alignment: .topTrailing) { controls }
            if !landscape {
                Text("Touchez l'image : l'action a lieu à cet endroit sur le Mac.").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(landscape ? 0 : 16)
        .background(landscape ? Color.black : Color.clear)
        .ignoresSafeArea(landscape ? .container : [])
        .statusBarHidden(landscape && active)
        .persistentSystemOverlays(landscape && active ? .hidden : .automatic)
        .toolbar(landscape && active ? .hidden : .visible, for: .tabBar)
        .onChange(of: quality) { _, _ in start() }
        .onChange(of: active) { _, on in on ? start() : client.send(.stopScreen) }
        .onAppear { if active { start() } }
    }

    private func start() {
        let p = Self.presets[min(quality, Self.presets.count - 1)]
        client.send(.startScreen(width: p.1, fps: p.2, quality: p.3))
    }
}

// MARK: - App launcher

struct AppsTab: View {
    @ObservedObject var client: RemoteClient
    let active: Bool
    @AppStorage("favoriteApps") private var favoritesRaw = ""
    @State private var query = ""
    @State private var section = 0   // 0 apps · 1 windows

    private var favorites: Set<String> { Set(favoritesRaw.split(separator: ",").map(String.init)) }
    private let columns = [GridItem(.adaptive(minimum: 78), spacing: 14)]

    private var filtered: [AppInfo] {
        query.isEmpty ? client.apps : client.apps.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: 10) {
            Picker("Section", selection: $section) {
                Text("Apps").tag(0)
                Text("Fenêtres").tag(1)
            }
            .pickerStyle(.segmented)

            if section == 1 { windowsList } else { appsGrid }
        }
        .padding(.horizontal).padding(.top, 8)
        .onChange(of: active) { _, on in if on && client.apps.isEmpty { client.send(.requestApps) } }
        .onAppear { if active { client.send(.requestApps) } }
        .task(id: section == 1 && active) {
            guard section == 1, active else { return }
            if client.apps.isEmpty { client.send(.requestApps) }
            while !Task.isCancelled {
                client.send(.requestWindows)
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    // MARK: Windows

    private func act(_ w: WindowInfo, _ action: WindowAction) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        client.send(.windowAction(id: w.id, pid: w.pid, action: action))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { client.send(.requestWindows) }
    }

    private var windowsList: some View {
        Group {
            if client.windows.isEmpty {
                Spacer(); Text("Aucune fenêtre ouverte").foregroundStyle(.secondary); Spacer()
            } else {
                List(client.windows) { w in
                    HStack(spacing: 12) {
                        if let icon = client.icons[w.bundleID] {
                            Image(uiImage: icon).resizable().scaledToFit().frame(width: 36, height: 36)
                        } else {
                            RoundedRectangle(cornerRadius: 8).fill(.quaternary).frame(width: 36, height: 36)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(w.title.isEmpty ? String(localized: "Sans titre") : w.title).lineLimit(1)
                            Text(w.app).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if w.minimized { Image(systemName: "minus.circle").foregroundStyle(.secondary) }
                        Menu {
                            Button { act(w, .focus) } label: { Label("Mettre au premier plan", systemImage: "macwindow") }
                            Button { act(w, .maximize) } label: { Label("Agrandir", systemImage: "arrow.up.left.and.arrow.down.right") }
                            Button { act(w, .tileLeft) } label: { Label("Moitié gauche", systemImage: "rectangle.lefthalf.inset.filled") }
                            Button { act(w, .tileRight) } label: { Label("Moitié droite", systemImage: "rectangle.righthalf.inset.filled") }
                            Button { act(w, .fullscreen) } label: { Label("Plein écran", systemImage: "arrow.up.left.and.arrow.down.right.square") }
                            Button { act(w, .minimize) } label: { Label("Réduire", systemImage: "minus.rectangle") }
                            Button(role: .destructive) { act(w, .close) } label: { Label("Fermer la fenêtre", systemImage: "xmark.circle") }
                        } label: { Image(systemName: "ellipsis.circle").font(.title3) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { act(w, .focus) }
                }
                .listStyle(.plain)
            }
        }
    }

    // MARK: Apps

    private var appsGrid: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Rechercher une app", text: $query).textInputAutocapitalization(.never).autocorrectionDisabled()
                if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.foregroundStyle(.secondary) }
            }
            .padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 12))

            if client.apps.isEmpty {
                Spacer(); ProgressView("Chargement des apps…"); Spacer()
            } else {
                ScrollView {
                    let favs = filtered.filter { favorites.contains($0.bundleID) }
                    if !favs.isEmpty {
                        section("Favoris", favs)
                    }
                    section("Toutes les apps", filtered)
                }
            }
        }
    }

    private func section(_ title: LocalizedStringKey, _ apps: [AppInfo]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(apps) { app in tile(app) }
            }
        }
        .padding(.bottom, 16)
    }

    private func tile(_ app: AppInfo) -> some View {
        let isFav = favorites.contains(app.bundleID)
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            client.send(.launchApp(bundleID: app.bundleID))
        } label: {
            VStack(spacing: 6) {
                ZStack(alignment: .bottom) {
                    if let icon = client.icons[app.bundleID] {
                        Image(uiImage: icon).resizable().scaledToFit().frame(width: 58, height: 58)
                    } else {
                        RoundedRectangle(cornerRadius: 13).fill(.quaternary).frame(width: 58, height: 58)
                    }
                    if app.running { Circle().fill(.green).frame(width: 7, height: 7).offset(y: 10) }
                }
                Text(app.name).font(.caption2).lineLimit(2).multilineTextAlignment(.center).foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { toggleFavorite(app.bundleID) } label: {
                isFav ? Label("Retirer des favoris", systemImage: "star.slash") : Label("Ajouter aux favoris", systemImage: "star")
            }
        }
    }

    private func toggleFavorite(_ id: String) {
        var f = favorites
        if f.contains(id) { f.remove(id) } else { f.insert(id) }
        favoritesRaw = f.sorted().joined(separator: ",")
    }
}
