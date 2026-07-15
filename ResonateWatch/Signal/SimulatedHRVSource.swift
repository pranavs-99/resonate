import Foundation

/// Scripted HRV playback. THE DEFAULT SOURCE for v1 development.
/// Lets the full loop — detection → L1 → L2 → check-in → refractory →
/// recovery logging — be exercised on a physical watch immediately,
/// without waiting on HealthKit.
final class SimulatedHRVSource: HRVSource {

    // MARK: Scenarios

    enum Scenario: String, CaseIterable, Identifiable {
        case cleanSession    // (a) no drift: app should stay completely silent
        case singleDrift     // (b) one mid-session drift → L1 → L2 → recovery
        case repeatedDrift   // (c) "bad afternoon": drift, recover, drift again

        var id: String { rawValue }

        var label: String {
            switch self {
            case .cleanSession:  return "Clean session (no drift)"
            case .singleDrift:   return "Single mid-session drift"
            case .repeatedDrift: return "Repeated drift (bad afternoon)"
            }
        }

        /// Piecewise-linear RMSSD script: (offset seconds, target rmssd ms).
        /// Values interpolate linearly between keyframes. Baseline ≈ 45 ms;
        /// drift ≈ 28 ms (well past a 25% deviation threshold).
        var keyframes: [(offset: Double, rmssd: Double)] {
            switch self {
            case .cleanSession:
                return [(0, 45), (1800, 45)]
            case .singleDrift:
                return [
                    (0, 45), (600, 45),      // 10 min of clean baseline
                    (660, 28),               // drift onset
                    (1200, 28),              // sustained — L1 then L2 fire here
                    (1320, 44), (1800, 45),  // recovery after the (assumed) action
                ]
            case .repeatedDrift:
                return [
                    (0, 45), (480, 45),
                    (540, 27), (900, 27),    // first drift → L1, L2
                    (960, 43), (1500, 43),   // partial recovery (refractory covers this)
                    (1560, 26), (2100, 26),  // second drift AFTER refractory ends
                    (2160, 44), (2400, 45),
                ]
            }
        }
    }

    // MARK: HRVSource

    let scenario: Scenario
    /// Fraction of simulated samples that randomly fail the motion gate,
    /// so coverage accounting is exercised too.
    private let motionFailureRate: Double = 0.1

    // Stream created eagerly so no sample yielded after start() is ever
    // dropped waiting for a consumer to touch `samples`.
    let samples: AsyncStream<HRVSample>
    private let continuation: AsyncStream<HRVSample>.Continuation
    private var task: Task<Void, Never>?
    private var rng = SystemRandomNumberGenerator()

    init(scenario: Scenario) {
        self.scenario = scenario
        (samples, continuation) = AsyncStream.makeStream(of: HRVSample.self)
    }

    func start() async throws {
        task = Task { [weak self] in
            guard let self else { return }
            let interval = Tunables.simulatedSampleIntervalSeconds
            let timeScale = Tunables.simulatedTimeScale
            let script = scenario.keyframes
            let endOffset = script.last?.offset ?? 0
            var simulatedElapsed: Double = 0

            while !Task.isCancelled && simulatedElapsed <= endOffset {
                let value = Self.interpolate(script, at: simulatedElapsed)
                let noise = Double.random(in: -2.5...2.5, using: &rng)
                let gatePassed = Double.random(in: 0...1, using: &rng) > motionFailureRate
                continuation.yield(HRVSample(
                    timestamp: Date(),
                    rmssd: max(5, value + noise),
                    motionGatePassed: gatePassed,
                    source: .simulated
                ))
                simulatedElapsed += interval
                let wallClockDelay = interval / timeScale
                try? await Task.sleep(for: .seconds(wallClockDelay))
            }
            continuation.finish()
        }
    }

    func stop() {
        task?.cancel()
        continuation.finish()
    }

    private static func interpolate(
        _ keyframes: [(offset: Double, rmssd: Double)], at t: Double
    ) -> Double {
        guard let first = keyframes.first else { return 0 }
        if t <= first.offset { return first.rmssd }
        for i in 1..<keyframes.count {
            let (t0, v0) = keyframes[i - 1]
            let (t1, v1) = keyframes[i]
            if t <= t1 {
                let f = (t - t0) / (t1 - t0)
                return v0 + f * (v1 - v0)
            }
        }
        return keyframes.last!.rmssd
    }
}
