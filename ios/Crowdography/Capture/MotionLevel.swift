import CoreMotion
import Foundation

/// Build 28 (Jeff 2026-12-01): how the phone is held, for the level line and for turning the camera buttons when filming
/// sideways. The screen itself stays upright; like the phone's own camera, the buttons turn and the picture is saved the
/// way the phone is held.
final class MotionLevel: ObservableObject {
    /// Tilt of the phone around the screen's center, in degrees: 0 upright, -90 turned left onto its side, 90 turned right.
    @Published private(set) var roll: Double = 0
    /// The nearest of 0, 90, -90 or 180: how the phone is held.
    @Published private(set) var quadrant: Double = 0
    /// Lying nearly flat: no level line then, because there is no horizon to show.
    @Published private(set) var flat = false
    private let manager = CMMotionManager()

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }
            let r = Self.roll(gx: g.x, gy: g.y)
            self.roll = r
            self.flat = abs(g.z) > 0.85
            // Changes the held way only well past the halfway point, so the buttons do not flicker at 45 degrees.
            if abs(Self.difference(r, self.quadrant)) > 55 { self.quadrant = Self.nearestQuadrant(r) }
        }
    }
    func stop() { manager.stopDeviceMotionUpdates() }

    static func roll(gx: Double, gy: Double) -> Double { atan2(gx, -gy) * 180 / .pi }
    static func nearestQuadrant(_ r: Double) -> Double {
        let q = (r / 90).rounded() * 90
        return q == -180 ? 180 : q
    }
    /// The smallest angle from b to a, between -180 and 180.
    static func difference(_ a: Double, _ b: Double) -> Double {
        var d = (a - b).truncatingRemainder(dividingBy: 360)
        if d > 180 { d -= 360 } else if d < -180 { d += 360 }
        return d
    }
}
