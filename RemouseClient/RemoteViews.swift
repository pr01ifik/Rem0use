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
                PinPadView(macName: mac.name,
                           keychainAvailable: client.keychainSecret(for: mac) != nil,
                           onKeychain: { client.connectWithKeychain(to: mac) }) { pin in client.connect(to: mac, pin: pin) }
                    .presentationDetents([.large])
            }
        }
    }
}

/// Numeric keypad for the 6-digit code shown on the Mac. Connects as soon as 6 digits are entered.
struct PinPadView: View {
    let macName: String
    var keychainAvailable = false
    var onKeychain: () -> Void = {}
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

            if keychainAvailable {
                Button { onKeychain(); dismiss() } label: {
                    Label("Trousseau iCloud", systemImage: "icloud.and.arrow.down").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .padding(.horizontal, 24)
            }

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
    @State private var showGamepad = false
    @Environment(\.verticalSizeClass) private var vsc

    var body: some View {
        VStack(spacing: 0) {
            if vsc != .compact {
            HStack {
                Label(hostName, systemImage: "desktopcomputer").font(.subheadline.weight(.semibold))
                Spacer()
                Button { showGamepad = true } label: { Image(systemName: "gamecontroller").font(.title3) }
                    .accessibilityLabel("Manette").padding(.trailing, 8)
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
        .fullScreenCover(isPresented: $showGamepad) { GamepadView(client: client) { showGamepad = false } }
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
    @State private var typing = false
    @State private var lastLeftClick = Date.distantPast
    @State private var leftRun = 0
    @State private var showEdit = false
    @State private var editToken = 0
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
                    TrackpadSurface(client: client, sensitivity: sensitivity, naturalScroll: naturalScroll,
                                    onDoubleTap: { typing = true }, onSelection: { revealEdit() })
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                    Text("1 doigt : déplacer · tap : clic\n2 doigts : défiler · tap 2 doigts : clic droit\nMaintenir puis glisser : déplacer-déposer")
                        .font(.footnote).multilineTextAlignment(.center)
                        .foregroundStyle(.tertiary).allowsHitTesting(false)
                } else {
                    airPad
                }
            }
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 4) {
                    Button { showEdit.toggle(); editToken += 1 } label: {
                        Image(systemName: "doc.on.clipboard").font(.footnote).padding(8)
                            .background(.black.opacity(0.35), in: Circle()).foregroundStyle(.white.opacity(0.85))
                    }
                    Button { typing.toggle() } label: {
                        Image(systemName: typing ? "keyboard.chevron.compact.down" : "keyboard").font(.footnote).padding(8)
                            .background(.black.opacity(0.35), in: Circle()).foregroundStyle(.white.opacity(0.85))
                    }
                }
                .padding(8)
            }
            .overlay(alignment: .bottom) {
                if showEdit { editBar.padding(.bottom, 10).transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .animation(.easeOut(duration: 0.2), value: showEdit)
            .task(id: editToken) {
                guard showEdit else { return }
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled { showEdit = false }
            }

            KeyCapture(active: $typing, onText: { client.send(.text($0)) }, onDelete: { client.send(.key(.delete, modifiers: [])) },
                       onKey: { client.send(.key($0, modifiers: [])) })
                .frame(width: 1, height: 1).opacity(0.01).allowsHitTesting(false)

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
                        // Repeated left clicks in quick succession count as a double click, and bring up the keyboard
                        // (a repeated click on a text field usually means the user wants to type).
                        if b == .left {
                            leftRun = Date().timeIntervalSince(lastLeftClick) < 0.5 ? leftRun + 1 : 1
                            lastLeftClick = Date()
                            if leftRun >= 2 { typing = true; revealEdit() }
                        }
                        client.send(.button(b, down: true, clickCount: b == .left ? max(leftRun, 1) : 1))
                    }
                }
                .onEnded { _ in
                    pressed.remove(b)
                    if mode == 1 { quietUntil = Date().addingTimeInterval(0.15) }
                    client.send(.button(b, down: false, clickCount: b == .left ? max(leftRun, 1) : 1))
                })
    }

    private func revealEdit() { showEdit = true; editToken += 1 }

    /// Cut / copy / paste / select all, sent to the Mac as ⌘X ⌘C ⌘V ⌘A.
    private var editBar: some View {
        HStack(spacing: 2) {
            editButton("scissors", "Couper", "x")
            editButton("doc.on.doc", "Copier", "c")
            editButton("doc.on.clipboard", "Coller", "v")
            editButton("character.textbox", "Tout sélectionner", "a")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .background(.black.opacity(0.78), in: Capsule())
    }

    private func editButton(_ symbol: String, _ title: LocalizedStringKey, _ key: String) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            client.send(.shortcut(key: key, modifiers: [.command]))
            editToken += 1
        } label: {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.body)
                Text(title).font(.caption2)
            }
            .frame(minWidth: 56).padding(.vertical, 6)
        }
        .buttonStyle(.plain)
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
    @AppStorage("screenMouse") private var mouseEffect = true
    @State private var selectedWin: String?
    @State private var showEdit = false
    @State private var typed = ""
    @AppStorage("screenDock") private var showDock = true
    @AppStorage("hideMacDock") private var hideMacDock = true
    @State private var showLauncher = false
    @State private var launcherQuery = ""
    @AppStorage("favoriteApps") private var favoritesRaw = ""
    @State private var typedToken = 0
    @State private var editToken = 0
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
            Button { mouseEffect.toggle(); UIImpactFeedbackGenerator(style: .light).impactOccurred() } label: {
                controlIcon(mouseEffect ? "computermouse.fill" : "computermouse", on: mouseEffect)
            }
            .accessibilityLabel(mouseEffect ? "Effet souris activé" : "Effet souris désactivé")
            Button {
                hideMacDock.toggle()
                client.send(.hideMacDock(hideMacDock), reliable: true)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: { controlIcon(hideMacDock ? "dock.arrow.down.rectangle" : "dock.arrow.up.rectangle", on: hideMacDock) }
            .accessibilityLabel(hideMacDock ? "Dock du Mac masqué" : "Dock du Mac visible")
            if landscape {
                Button {
                    showDock.toggle()
                    if showDock { client.send(.requestApps) }
                } label: { controlIcon("dock.rectangle", on: showDock) }
                Button { showDesktop() } label: { controlIcon("menubar.dock.rectangle") }
            }
            Button { showEdit.toggle(); editToken += 1 } label: { controlIcon("doc.on.clipboard") }
            Button { typing.toggle() } label: { controlIcon(typing ? "keyboard.chevron.compact.down" : "keyboard") }
        }
        .padding(.top, 6)
        .padding(.trailing, landscape ? max(safeInsets.right, safeInsets.top, 0) + 6 : 6)
    }

    private func controlIcon(_ name: String, on: Bool = false) -> some View {
        Image(systemName: name).font(.footnote).frame(width: 34, height: 34)
            .background(on ? Color.accentColor.opacity(0.85) : Color.black.opacity(0.4), in: Circle()).foregroundStyle(.white.opacity(0.9))
    }

    var body: some View {
        VStack(spacing: 8) {
            if !landscape {
                Picker("Qualité", selection: $quality) {
                    ForEach(Self.presets.indices, id: \.self) { Text(LocalizedStringKey(Self.presets[$0].0)).tag($0) }
                }
                .pickerStyle(.segmented)
                windowBar
            }

            ZStack {
                (landscape ? Color.black : Color.clear)
                ZStack {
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
                                   naturalScroll: naturalScroll, sensitivity: sensitivity, mouseEffect: mouseEffect, onDoubleTap: { typing = true },
                                   onSelection: nil, onInteract: { showEdit = false })
                }
                // Same room on both sides: the Mac image stays centred and never sits under the dock.
                .padding(.horizontal, landscape && !showsFill ? max(safeInsets.left, 0) + 70 : 0)
                KeyCapture(active: $typing,
                           onText: { client.send(.text($0)); echo($0) },
                           onDelete: { client.send(.key(.delete, modifiers: [])); if !typed.isEmpty { typed.removeLast(); typedToken += 1 } },
                           onKey: { client.send(.key($0, modifiers: [])); if $0 == .returnKey || $0 == .escape || $0 == .tab { typed = "" } })
                    .frame(width: 1, height: 1).opacity(0.01).allowsHitTesting(false)
            }
            .overlay(alignment: .topTrailing) { controls }
            .overlay(alignment: .topLeading) { if landscape { sideDock } }
            .overlay { if showLauncher { launcher.transition(.opacity) } }
            .animation(.easeOut(duration: 0.18), value: showLauncher)
            .overlay(alignment: .bottom) {
                VStack(spacing: 8) {
                    if typing && !typed.isEmpty { typedPreview.transition(.opacity) }
                    if showEdit { editBar.transition(.move(edge: .bottom).combined(with: .opacity)) }
                }
                .padding(.bottom, 10)
            }
            .animation(.easeOut(duration: 0.2), value: showEdit)
            .animation(.easeOut(duration: 0.2), value: showDock)
            .animation(.easeOut(duration: 0.15), value: typed.isEmpty)
            .task(id: typedToken) {
                // The preview fades out after a pause in typing.
                guard !typed.isEmpty else { return }
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { typed = "" }
            }
            .onChange(of: typing) { _, on in if !on { typed = "" } }
            .task(id: editToken) {
                guard showEdit else { return }
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled { showEdit = false }
            }
            if !landscape { openWindows }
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
        .sheet(item: $client.transfer) { TransferSheet(transfer: $0) }
        .task(id: active) {
            guard active else { return }
            if client.icons.isEmpty { client.send(.requestApps) }
            while !Task.isCancelled {
                client.send(.requestWindows)
                try? await Task.sleep(for: .seconds(landscape ? 1.5 : 2.5))
            }
        }
    }

    // MARK: Window bar (top) · open windows (bottom) · copy/paste

    private var currentWindow: WindowInfo? {
        client.windows.first { $0.id == selectedWin } ?? client.windows.first { $0.focused } ?? client.windows.first
    }

    private func act(_ w: WindowInfo, _ action: WindowAction) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        client.send(.windowAction(id: w.id, pid: w.pid, action: action))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { client.send(.requestWindows) }
    }

    private func light(_ color: Color, _ symbol: String, _ label: LocalizedStringKey, _ action: WindowAction) -> some View {
        Button { if let w = currentWindow { act(w, action) } } label: {
            Image(systemName: symbol).font(.system(size: 9, weight: .black)).foregroundStyle(.black.opacity(0.55))
                .frame(width: 22, height: 22).background(color, in: Circle())
                .frame(width: 36, height: 36).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }

    private var windowBar: some View {
        let w = currentWindow
        return HStack(spacing: 0) {
            light(.red, "xmark", "Fermer la fenêtre", .close)
            light(.yellow, "minus", "Réduire", .minimize)
            light(.green, "arrow.up.left.and.arrow.down.right", "Agrandir", .maximize)
            HStack(spacing: 6) {
                if let w, let icon = client.icons[w.bundleID] { Image(uiImage: icon).resizable().scaledToFit().frame(width: 18, height: 18) }
                Text(w.map { $0.title.isEmpty ? $0.app : $0.title } ?? String(localized: "Aucune fenêtre ouverte"))
                    .font(.footnote).lineLimit(1).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8).frame(maxWidth: .infinity, alignment: .leading)
            Button { if let w { sendToPhone(w) } } label: { Image(systemName: "iphone.and.arrow.forward").font(.title3).frame(width: 36, height: 36) }
                .disabled(w == nil).accessibilityLabel("Envoyer à l'iPhone")
            Menu {
                if let w {
                    Button { act(w, .focus) } label: { Label("Mettre au premier plan", systemImage: "macwindow") }
                    Button { act(w, .tileLeft) } label: { Label("Moitié gauche", systemImage: "rectangle.lefthalf.inset.filled") }
                    Button { act(w, .tileRight) } label: { Label("Moitié droite", systemImage: "rectangle.righthalf.inset.filled") }
                    Button { act(w, .fullscreen) } label: { Label("Plein écran", systemImage: "arrow.up.left.and.arrow.down.right.square") }
                    Button { act(w, .hideApp) } label: { Label("Masquer l'app", systemImage: "eye.slash") }
                    Button(role: .destructive) { act(w, .quitApp) } label: { Label("Quitter l'app", systemImage: "power") }
                    Button(role: .destructive) { act(w, .forceQuitApp) } label: { Label("Forcer à quitter", systemImage: "exclamationmark.octagon") }
                }
            } label: { Image(systemName: "ellipsis.circle").font(.title3).frame(width: 36, height: 36) }
            .disabled(w == nil)
        }
        .padding(.horizontal, 6)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private var openWindows: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button { showDesktop() } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "menubar.dock.rectangle").font(.title3).frame(width: 44, height: 44)
                            .background(.tertiary, in: RoundedRectangle(cornerRadius: 10))
                        Text("Bureau").font(.system(size: 9)).foregroundStyle(.secondary)
                    }.padding(4)
                }
                .buttonStyle(.plain)
                ForEach(client.windows) { w in
                    let selected = w.id == currentWindow?.id
                    Button {
                        selectedWin = w.id
                        act(w, .focus)
                    } label: {
                        VStack(spacing: 3) {
                            Group {
                                if let icon = client.icons[w.bundleID] { Image(uiImage: icon).resizable().scaledToFit() }
                                else { RoundedRectangle(cornerRadius: 10).fill(.quaternary) }
                            }
                            .frame(width: 44, height: 44).opacity(w.minimized ? 0.45 : 1)
                            Circle().fill(selected ? Color.accentColor : .clear).frame(width: 5, height: 5)
                        }
                        .padding(4)
                        .background(selected ? Color.accentColor.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button { sendToPhone(w) } label: { Label("Envoyer à l'iPhone", systemImage: "iphone.and.arrow.forward") }
                        Button { selectedWin = w.id; act(w, .focus) } label: { Label("Mettre au premier plan", systemImage: "macwindow") }
                        Button { act(w, .maximize) } label: { Label("Agrandir", systemImage: "arrow.up.left.and.arrow.down.right") }
                        Button { act(w, .tileLeft) } label: { Label("Moitié gauche", systemImage: "rectangle.lefthalf.inset.filled") }
                        Button { act(w, .tileRight) } label: { Label("Moitié droite", systemImage: "rectangle.righthalf.inset.filled") }
                        Button { act(w, .fullscreen) } label: { Label("Plein écran", systemImage: "arrow.up.left.and.arrow.down.right.square") }
                        Button { act(w, .minimize) } label: { Label("Réduire", systemImage: "minus.rectangle") }
                        Button { act(w, .hideApp) } label: { Label("Masquer l'app", systemImage: "eye.slash") }
                        Button(role: .destructive) { act(w, .close) } label: { Label("Fermer la fenêtre", systemImage: "xmark.circle") }
                        Button(role: .destructive) { act(w, .quitApp) } label: { Label("Quitter l'app", systemImage: "power") }
                        Button(role: .destructive) { act(w, .forceQuitApp) } label: { Label("Forcer à quitter", systemImage: "exclamationmark.octagon") }
                    }
                    .accessibilityLabel(w.title.isEmpty ? w.app : "\(w.app) – \(w.title)")
                }
                if client.windows.isEmpty { Text("Aucune fenêtre ouverte").font(.footnote).foregroundStyle(.secondary).padding(.vertical, 18) }
            }
            .padding(.horizontal, 4)
        }
        .frame(height: 68)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 16))
    }

    private func sendToPhone(_ w: WindowInfo) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        client.send(.sendToPhone(pid: w.pid, bundleID: w.bundleID))
    }

    private func showDesktop() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        client.send(.showDesktop)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { client.send(.requestWindows) }
    }

    /// Landscape: window buttons (red / yellow / green) and a scrollable dock in the black strip beside the Mac screen.
    private var sideDock: some View {
        let favs = Set(favoritesRaw.split(separator: ",").map(String.init))
        let list = client.apps.filter { favs.contains($0.bundleID) || $0.running }
            .sorted { (favs.contains($0.bundleID) ? 0 : 1, $0.name) < (favs.contains($1.bundleID) ? 0 : 1, $1.name) }
        return VStack(spacing: 8) {
            if let w = currentWindow {
                VStack(spacing: 9) {
                    trafficLight(.red, "xmark") { act(w, .close) }
                    trafficLight(.yellow, "minus") { act(w, .minimize) }
                    trafficLight(.green, "arrow.up.left.and.arrow.down.right") { act(w, .maximize) }
                }
                .padding(.horizontal, 8).padding(.vertical, 9)
                .background(.black.opacity(0.7), in: Capsule())
            }
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                client.send(.requestApps)
                launcherQuery = ""
                showLauncher = true
            } label: {
                Image(systemName: "square.grid.2x2.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Lanceur d'apps")
            if showDock {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 10) {
                        ForEach(list) { app in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                client.send(.launchApp(bundleID: app.bundleID))
                            } label: {
                                VStack(spacing: 2) {
                                    Group {
                                        if let icon = client.icons[app.bundleID] { Image(uiImage: icon).resizable().scaledToFit() }
                                        else { RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.2)) }
                                    }
                                    .frame(width: 40, height: 40)
                                    Circle().fill(app.running ? Color.white.opacity(0.85) : .clear).frame(width: 4, height: 4)
                                }
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { client.send(.launchApp(bundleID: app.bundleID)) } label: { Label(app.running ? "Mettre au premier plan" : "Ouvrir", systemImage: "arrow.up.forward.app") }
                                if app.running {
                                    Button { client.send(.appAction(bundleID: app.bundleID, action: .hideApp)) } label: { Label("Masquer l'app", systemImage: "eye.slash") }
                                    Button(role: .destructive) { client.send(.appAction(bundleID: app.bundleID, action: .quitApp)) } label: { Label("Quitter l'app", systemImage: "power") }
                                    Button(role: .destructive) { client.send(.appAction(bundleID: app.bundleID, action: .forceQuitApp)) } label: { Label("Forcer à quitter", systemImage: "exclamationmark.octagon") }
                                }
                            }
                            .accessibilityLabel(app.name)
                        }
                        if list.isEmpty { ProgressView().tint(.white).padding(.vertical, 20) }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 8)
                }
                .frame(width: 58)
                .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.12)))
                .padding(.bottom, 8)
            }
        }
        .padding(.leading, max(safeInsets.left, 0) + 6)
        .padding(.top, 6)
    }

    /// Every app installed on the Mac, with search; a tap launches it (or brings it forward).
    private var launcher: some View {
        let q = launcherQuery.trimmingCharacters(in: .whitespaces)
        let list = client.apps.filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { showLauncher = false }
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Rechercher une app", text: $launcherQuery)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button { showLauncher = false } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain)
                }
                .padding(10).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 12)], spacing: 14) {
                        ForEach(list) { app in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                client.send(.launchApp(bundleID: app.bundleID))
                                showLauncher = false
                            } label: {
                                VStack(spacing: 4) {
                                    Group {
                                        if let icon = client.icons[app.bundleID] { Image(uiImage: icon).resizable().scaledToFit() }
                                        else { RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.2)) }
                                    }
                                    .frame(width: 52, height: 52)
                                    Text(app.name).font(.system(size: 11)).lineLimit(1).foregroundStyle(.white)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                if list.isEmpty { Text(client.apps.isEmpty ? "Chargement…" : "Aucune app").foregroundStyle(.white.opacity(0.7)) }
            }
            .padding(14)
            .frame(maxWidth: 560, maxHeight: 340)
            .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 22))
        }
    }

    private func trafficLight(_ color: Color, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: { UIImpactFeedbackGenerator(style: .light).impactOccurred(); action() }) {
            Image(systemName: symbol).font(.system(size: 10, weight: .heavy)).foregroundStyle(.black.opacity(0.6))
                .frame(width: 26, height: 26).background(color, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol == "xmark" ? "Fermer" : symbol == "minus" ? "Réduire" : "Agrandir")
    }

    /// What is being typed, shown just above the keyboard (the Mac screen is hidden behind it).
    private var typedPreview: some View {
        Text(typed.suffix(80))
            .font(.callout).lineLimit(1).truncationMode(.head)
            .foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.black.opacity(0.78), in: Capsule())
            .padding(.horizontal, 16)
    }

    private func echo(_ text: String) {
        if text.contains("\n") { typed = ""; return }
        typed += text; typedToken += 1
    }

    private func revealEdit() {
        showEdit = true
        editToken += 1
    }

    private func edit(_ symbol: String, _ title: LocalizedStringKey, _ key: String) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            client.send(.shortcut(key: key, modifiers: [.command]))
            editToken += 1
        } label: {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.body)
                Text(title).font(.caption2)
            }
            .frame(minWidth: 56).padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    /// Cut / copy / paste / select all, sent to the Mac as ⌘X ⌘C ⌘V ⌘A.
    private var editBar: some View {
        HStack(spacing: 2) {
            edit("scissors", "Couper", "x")
            edit("doc.on.doc", "Copier", "c")
            edit("doc.on.clipboard", "Coller", "v")
            edit("character.textbox", "Tout sélectionner", "a")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .background(.black.opacity(0.78), in: Capsule())
    }

    private func start() {
        let p = Self.presets[min(quality, Self.presets.count - 1)]
        client.send(.hideMacDock(hideMacDock), reliable: true)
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
                            Button { act(w, .hideApp) } label: { Label("Masquer l'app", systemImage: "eye.slash") }
                            Button(role: .destructive) { act(w, .close) } label: { Label("Fermer la fenêtre", systemImage: "xmark.circle") }
                            Button(role: .destructive) { act(w, .quitApp) } label: { Label("Quitter l'app", systemImage: "power") }
                            Button(role: .destructive) { act(w, .forceQuitApp) } label: { Label("Forcer à quitter", systemImage: "exclamationmark.octagon") }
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

// MARK: - Content received from the Mac

struct TransferSheet: View {
    let transfer: Transfer
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        VStack(spacing: 16) {
            Text("Reçu du Mac").font(.footnote).foregroundStyle(.secondary)
            switch transfer.kind {
            case .nothing:
                Image(systemName: "text.cursor").font(.largeTitle).foregroundStyle(.secondary)
                Text("Rien à envoyer").font(.headline)
                Text("Sélectionne du texte dans l'app, puis réessaie.").font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            case .url:
                if !transfer.title.isEmpty { Text(transfer.title).font(.headline).lineLimit(2).multilineTextAlignment(.center) }
                Text(transfer.value).font(.footnote).foregroundStyle(.secondary).lineLimit(3).multilineTextAlignment(.center)
                if let url = URL(string: transfer.value) {
                    Button { openURL(url); dismiss() } label: { Label("Ouvrir", systemImage: url.scheme == "sms" ? "message.fill" : "safari").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                }
                actions
            case .text:
                ScrollView { Text(transfer.value).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }
                    .padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                actions
            }
        }
        .padding(20)
        .presentationDetents([.medium, .large])
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button {
                UIPasteboard.general.string = transfer.value
                copied = true
            } label: { Label(copied ? "Copié" : "Copier", systemImage: copied ? "checkmark" : "doc.on.doc").frame(maxWidth: .infinity) }
                .buttonStyle(.bordered).controlSize(.large)
            ShareLink(item: transfer.value) { Label("Partager", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                .buttonStyle(.bordered).controlSize(.large)
        }
    }
}
