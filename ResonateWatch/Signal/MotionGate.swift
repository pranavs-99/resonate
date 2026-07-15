import Foundation
import CoreMotion

/// CoreMotion quality gate. PPG-derived HRV is unreliable under wrist motion,
/// so HRV windows are only trusted when motion stayed below threshold.
/// Failed windows are DISCARDED by detection (still logged). Never interpolated.
final class MotionGate {

    private let motionManager = CMMotionManager()
    private let queue = OperationQueue()
    /// (timestamp, user-acceleration magnitude in g)
    private var readings: [(Date, Double)] = []
    private let lock = NSLock()

    var isAvailable: Bool { motionManager.isDeviceMotionAvailable }

    func start() {
        guard motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = 0.1 // 10 Hz is plenty for a gate
        motionManager.startDeviceMotionUpdates(to: queue) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let a = motion.userAcceleration
            let magnitude = sqrt(a.x * a.x + a.y * a.y + a.z * a.z)
            self.lock.lock()
            self.readings.append((Date(), magnitude))
            // Keep a bounded history: twice the HRV window is enough.
            let cutoff = Date().addingTimeInterval(-2 * Tunables.hrvWindowSeconds)
            self.readings.removeAll { $0.0 < cutoff }
            self.lock.unlock()
        }
    }

    func stop() {
        motionManager.stopDeviceMotionUpdates()
        lock.lock(); readings.removeAll(); lock.unlock()
    }

    /// True if mean user-acceleration over [start, end] was below threshold.
    /// If motion data is unavailable for the interval, FAIL the window —
    /// an unverifiable window is an untrusted window (precision over recall).
    func windowPassed(from start: Date, to end: Date) -> Bool {
        lock.lock()
        let window = readings.filter { $0.0 >= start && $0.0 <= end }
        lock.unlock()
        guard !window.isEmpty else { return false }
        let mean = window.map(\.1).reduce(0, +) / Double(window.count)
        return mean < Tunables.motionThreshold
    }
}
