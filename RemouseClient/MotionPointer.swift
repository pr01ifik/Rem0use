import CoreMotion
import Foundation

/// Two ways to point with the phone's motion sensors.
final class MotionPointer {
    enum Mode {
        /// Phone flat on a table, slid around like a mouse (accelerometer, experimental).
        case table
        /// Phone held like a Wii remote: orientation maps to an absolute position on screen.
        case wiimote
    }

    private let manager = CMMotionManager()
    var mode: Mode = .wiimote
    /// Relative movement (table mode), in points.
    var onDelta: ((Double, Double) -> Void)?
    /// Absolute position (Wiimote mode), 0...1 on both axes.
    var onAbsolute: ((Double, Double) -> Void)?

    /// Table mode: points per metre of travel.
    var pointsPerMetre: Double = 6000
    /// Wiimote mode: half-angle (radians) that spans the whole screen.
    var halfRange: Double = 30 * .pi / 180
    var invertX = false
    var invertY = false

    private var angleX = 0.0, angleY = 0.0
    private var vx = 0.0, vy = 0.0
    private var calmSamples = 0

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    /// Wiimote: make the current aim the screen centre. Table: stop any residual drift.
    func recenter() { angleX = 0; angleY = 0; vx = 0; vy = 0 }

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        recenter()
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        var last: TimeInterval = 0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let m = motion else { return }
            let dt = last == 0 ? 1.0 / 60.0 : min(m.timestamp - last, 0.1)
            last = m.timestamp
            switch self.mode {
            case .wiimote: self.stepWiimote(m, dt)
            case .table: self.stepTable(m, dt)
            }
        }
    }

    func stop() { manager.stopDeviceMotionUpdates(); recenter() }

    private func stepWiimote(_ m: CMDeviceMotion, _ dt: Double) {
        let r = m.rotationRate, g = m.gravity
        var yaw = r.x * g.x + r.y * g.y + r.z * g.z   // turning left/right around the vertical
        var pitch = r.x                                // raising / lowering the tip
        if abs(yaw) < 0.01 { yaw = 0 }                 // dead zone vs. hand tremor / gyro bias
        if abs(pitch) < 0.01 { pitch = 0 }
        angleX = min(max(angleX + yaw * dt, -halfRange), halfRange)
        angleY = min(max(angleY - pitch * dt, -halfRange), halfRange)
        var x = 0.5 + angleX / (2 * halfRange)
        var y = 0.5 + angleY / (2 * halfRange)
        if invertX { x = 1 - x }
        if invertY { y = 1 - y }
        onAbsolute?(x, y)
    }

    private func stepTable(_ m: CMDeviceMotion, _ dt: Double) {
        // userAcceleration is in g, gravity already removed. Flat on a table: x = right, y = away from you.
        let ax = m.userAcceleration.x * 9.81, ay = m.userAcceleration.y * 9.81
        if hypot(ax, ay) < 0.12 {
            calmSamples += 1
            if calmSamples > 6 { vx = 0; vy = 0; return }   // at rest → kill integration drift
        } else {
            calmSamples = 0
        }
        vx = (vx + ax * dt) * 0.97
        vy = (vy + ay * dt) * 0.97
        var dx = vx * dt * pointsPerMetre
        var dy = -vy * dt * pointsPerMetre
        if invertX { dx = -dx }
        if invertY { dy = -dy }
        if abs(dx) > 0.05 || abs(dy) > 0.05 { onDelta?(dx, dy) }
    }
}
