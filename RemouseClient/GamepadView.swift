import SwiftUI
import UIKit

// MARK: - Model

/// Turns touches on the virtual gamepad into held keys and mouse input on the Mac.
@MainActor
final class GamepadModel: ObservableObject {
    enum Preset: String, CaseIterable, Identifiable {
        case wasd, arrows
        var id: String { rawValue }
        var title: String { self == .wasd ? "WASD" : String(localized: "Flèches") }

        var up: String { self == .wasd ? "w" : "up" }
        var down: String { self == .wasd ? "s" : "down" }
        var left: String { self == .wasd ? "a" : "left" }
        var right: String { self == .wasd ? "d" : "right" }
        var a: String { self == .wasd ? "space" : "z" }
        var b: String { self == .wasd ? "e" : "x" }
        var x: String { self == .wasd ? "r" : "a" }
        var y: String { self == .wasd ? "q" : "s" }
        var l1: String { self == .wasd ? "shift" : "q" }
        var r1: String { self == .wasd ? "f" : "w" }
        var start: String { self == .wasd ? "escape" : "return" }
        var select: String { self == .wasd ? "tab" : "space" }
    }

    @Published var preset: Preset {
        didSet { releaseAll(); UserDefaults.standard.set(preset.rawValue, forKey: "gamepadPreset") }
    }

    private let client: RemoteClient
    private var held = Set<String>()
    private var look = CGVector.zero
    private var timer: Timer?
    private var stickKeys = Set<String>()

    init(client: RemoteClient) {
        self.client = client
        preset = Preset(rawValue: UserDefaults.standard.string(forKey: "gamepadPreset") ?? "") ?? .wasd
    }

    func start() {
        guard timer == nil else { return }
        // The right stick moves the pointer continuously while it is held off-centre.
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.look != .zero else { return }
                self.client.send(.move(dx: self.look.dx * 16, dy: self.look.dy * 16))
            }
        }
    }

    func stop() {
        timer?.invalidate(); timer = nil
        releaseAll()
    }

    func key(_ name: String, _ down: Bool) {
        if down { guard held.insert(name).inserted else { return } }
        else { guard held.remove(name) != nil else { return } }
        client.send(.keyState(key: name, down: down), reliable: true)
    }

    func mouse(_ b: MouseButton, _ down: Bool) {
        client.send(.button(b, down: down, clickCount: 1))
    }

    /// Left stick: up to two direction keys at once (8 directions).
    func leftStick(_ v: CGVector) {
        let t = 0.38
        var want = Set<String>()
        if v.dy < -t { want.insert(preset.up) }
        if v.dy > t { want.insert(preset.down) }
        if v.dx < -t { want.insert(preset.left) }
        if v.dx > t { want.insert(preset.right) }
        for k in stickKeys.subtracting(want) { key(k, false) }
        for k in want.subtracting(stickKeys) { key(k, true) }
        stickKeys = want
    }

    func rightStick(_ v: CGVector) {
        let dead = 0.12
        look = hypot(v.dx, v.dy) < dead ? .zero : v
    }

    func releaseAll() {
        for k in held { client.send(.keyState(key: k, down: false), reliable: true) }
        held.removeAll(); stickKeys.removeAll(); look = .zero
    }

    static func display(_ key: String) -> String {
        switch key {
        case "space": "␣"
        case "shift": "⇧"
        case "return": "↩"
        case "escape": "esc"
        case "tab": "⇥"
        case "up": "↑"
        case "down": "↓"
        case "left": "←"
        case "right": "→"
        default: key.uppercased()
        }
    }
}

// MARK: - Controls

private struct StickView: View {
    var size: CGFloat
    let onChange: (CGVector) -> Void
    @State private var offset = CGSize.zero

    var body: some View {
        let r = size / 2
        ZStack {
            Circle().fill(.tint.opacity(0.14))
            Circle().stroke(.tint.opacity(0.45), lineWidth: 2)
            Circle().fill(.tint.opacity(0.65)).frame(width: size * 0.42, height: size * 0.42).offset(offset)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                let dx = v.location.x - r, dy = v.location.y - r
                let d = hypot(dx, dy)
                let k = d > r ? r / d : 1
                offset = CGSize(width: dx * k, height: dy * k)
                onChange(CGVector(dx: dx * k / r, dy: dy * k / r))
            }
            .onEnded { _ in offset = .zero; onChange(.zero) })
    }
}

private struct PadButton: View {
    let title: String
    var caption: String = ""
    var width: CGFloat = 58
    var height: CGFloat = 58
    var round = true
    let onChange: (Bool) -> Void
    @State private var pressed = false

    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(.headline.weight(.bold))
            if !caption.isEmpty { Text(caption).font(.system(size: 10, weight: .medium)).opacity(0.7) }
        }
        .frame(width: width, height: height)
        .background(pressed ? AnyShapeStyle(.tint) : AnyShapeStyle(.tint.opacity(0.2)),
                    in: RoundedRectangle(cornerRadius: round ? min(width, height) / 2 : 14))
        .foregroundStyle(pressed ? Color.white : Color.primary)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard !pressed else { return }
                pressed = true
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onChange(true)
            }
            .onEnded { _ in pressed = false; onChange(false) })
    }
}

// MARK: - Screen

struct GamepadView: View {
    @StateObject private var pad: GamepadModel
    let onClose: () -> Void

    init(client: RemoteClient, onClose: @escaping () -> Void) {
        _pad = StateObject(wrappedValue: GamepadModel(client: client))
        self.onClose = onClose
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            VStack(spacing: 10) {
                topBar
                shoulders
                if wide {
                    HStack(alignment: .center) {
                        leftStick
                        Spacer()
                        VStack(spacing: 14) { center; rightStick }
                        Spacer()
                        faces
                    }
                } else {
                    Spacer()
                    center
                    HStack(alignment: .center) { leftStick; Spacer(); faces }
                    Spacer(minLength: 8)
                    rightStick
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .onAppear { pad.start() }
        .onDisappear { pad.stop() }
    }

    private var topBar: some View {
        HStack {
            Button { onClose() } label: { Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary) }
                .accessibilityLabel("Fermer")
            Spacer()
            Label("Manette", systemImage: "gamecontroller").font(.subheadline.weight(.semibold))
            Spacer()
            Menu {
                Picker("Disposition", selection: $pad.preset) {
                    ForEach(GamepadModel.Preset.allCases) { Text($0.title).tag($0) }
                }
            } label: { Text(pad.preset.title).font(.subheadline.weight(.semibold)) }
        }
    }

    private var shoulders: some View {
        HStack {
            VStack(spacing: 8) {
                PadButton(title: "L2", caption: String(localized: "Clic droit"), width: 96, height: 40, round: false) { pad.mouse(.right, $0) }
                PadButton(title: "L1", caption: GamepadModel.display(pad.preset.l1), width: 96, height: 40, round: false) { pad.key(pad.preset.l1, $0) }
            }
            Spacer()
            VStack(spacing: 8) {
                PadButton(title: "R2", caption: String(localized: "Clic gauche"), width: 96, height: 40, round: false) { pad.mouse(.left, $0) }
                PadButton(title: "R1", caption: GamepadModel.display(pad.preset.r1), width: 96, height: 40, round: false) { pad.key(pad.preset.r1, $0) }
            }
        }
    }

    private var center: some View {
        HStack(spacing: 14) {
            PadButton(title: "Select", caption: GamepadModel.display(pad.preset.select), width: 74, height: 36, round: false) { pad.key(pad.preset.select, $0) }
            PadButton(title: "Start", caption: GamepadModel.display(pad.preset.start), width: 74, height: 36, round: false) { pad.key(pad.preset.start, $0) }
        }
    }

    private var leftStick: some View { StickView(size: 140) { pad.leftStick($0) } }

    private var rightStick: some View {
        VStack(spacing: 4) {
            StickView(size: 100) { pad.rightStick($0) }
            Text("Caméra").font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var faces: some View {
        let d: CGFloat = 46
        return ZStack {
            PadButton(title: "Y", caption: GamepadModel.display(pad.preset.y)) { pad.key(pad.preset.y, $0) }.offset(y: -d)
            PadButton(title: "A", caption: GamepadModel.display(pad.preset.a)) { pad.key(pad.preset.a, $0) }.offset(y: d)
            PadButton(title: "X", caption: GamepadModel.display(pad.preset.x)) { pad.key(pad.preset.x, $0) }.offset(x: -d)
            PadButton(title: "B", caption: GamepadModel.display(pad.preset.b)) { pad.key(pad.preset.b, $0) }.offset(x: d)
        }
        .frame(width: 2 * d + 58, height: 2 * d + 58)
    }
}
