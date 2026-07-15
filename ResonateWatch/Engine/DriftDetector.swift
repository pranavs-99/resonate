import Foundation

/// Pure detection state machine. No UI, no haptics, no HealthKit — it takes
/// samples in and emits events out, so it can be driven identically by the
/// simulated and real sources.
///
/// Bias: PRECISION OVER RECALL. A false tap during genuine flow is far worse
/// than a missed drift. Every ambiguity below resolves toward silence:
/// - motion-gate-failed samples never advance detection
/// - a gap in valid samples resets the sustain clock
/// - no detection at all until the baseline window is complete
final class DriftDetector {

    enum Event {
        case baselineEstablished(rmssd: Double, at: Date)
        case level1(TapEvent)
        case level2(TapEvent)
        case refractoryEnded(at: Date)
    }

    private enum State {
        case baselining
        case monitoring
        case level1Fired(at: Date)
        case refractory(until: Date)
    }

    private var state: State = .baselining
    private var sessionStart: Date?
    private var baseline: Double?
    private var baselineAccumulator: [Double] = []

    /// Start of the current sustained-deviation run (valid samples only).
    private var deviationStart: Date?
    /// Timestamp of the last motion-gate-passing sample, for gap detection.
    private var lastValidSampleAt: Date?

    var isInRefractory: Bool {
        if case .refractory = state { return true }
        return false
    }

    func begin(at date: Date) {
        sessionStart = date
        state = .baselining
        baseline = nil
        baselineAccumulator = []
        deviationStart = nil
        lastValidSampleAt = nil
    }

    /// Feed one sample; returns zero or more events.
    func feed(_ sample: HRVSample) -> [Event] {
        guard let sessionStart else { return [] }
        var events: [Event] = []

        // Refractory expiry is checked on every sample so the machine can
        // move on even though it emitted nothing during the window.
        if case .refractory(let until) = state, sample.timestamp >= until {
            state = .monitoring
            deviationStart = nil
            lastValidSampleAt = nil
            events.append(.refractoryEnded(at: until))
        }

        // Gate: contaminated samples are logged upstream but never advance
        // detection. They also don't count as "recovered" — they count as nothing.
        guard sample.motionGatePassed else { return events }

        switch state {
        case .baselining:
            baselineAccumulator.append(sample.rmssd)
            let elapsed = sample.timestamp.timeIntervalSince(sessionStart)
            if elapsed >= Tunables.baselineWindowMinutes * 60,
               !baselineAccumulator.isEmpty {
                let b = baselineAccumulator.reduce(0, +) / Double(baselineAccumulator.count)
                baseline = b
                state = .monitoring
                events.append(.baselineEstablished(rmssd: b, at: sample.timestamp))
            }

        case .monitoring:
            if let start = updateSustain(with: sample),
               sample.timestamp.timeIntervalSince(start) >= Tunables.level1SustainSeconds {
                let tap = TapEvent(level: .notice,
                                   timestamp: sample.timestamp,
                                   rmssdAtTrigger: sample.rmssd,
                                   baselineAtTrigger: baseline ?? 0)
                state = .level1Fired(at: sample.timestamp)
                events.append(.level1(tap))
            }

        case .level1Fired(let firedAt):
            if isDeviating(sample) {
                // Gap tolerance applies here too: a silent stretch of signal
                // must not be treated as continuous dysregulation.
                if let last = lastValidSampleAt,
                   sample.timestamp.timeIntervalSince(last) > Tunables.sustainGapToleranceSeconds {
                    state = .monitoring
                    deviationStart = nil
                } else if sample.timestamp.timeIntervalSince(firedAt) >= Tunables.level2SustainSeconds {
                    let tap = TapEvent(level: .act,
                                       timestamp: sample.timestamp,
                                       rmssdAtTrigger: sample.rmssd,
                                       baselineAtTrigger: baseline ?? 0)
                    let until = sample.timestamp.addingTimeInterval(
                        Tunables.refractoryPeriodMinutes * 60)
                    state = .refractory(until: until)
                    deviationStart = nil
                    events.append(.level2(tap))
                }
            } else {
                // Recovered after L1 alone — the notice was enough. Back to
                // monitoring; no L2, no credit, no penalty.
                state = .monitoring
                deviationStart = nil
            }

        case .refractory:
            // Absolute silence. No escalation, no re-tap, no Level 3.
            // Recovery-curve logging happens upstream in the logger.
            break
        }

        lastValidSampleAt = sample.timestamp
        return events
    }

    // MARK: Helpers

    private func isDeviating(_ sample: HRVSample) -> Bool {
        guard let baseline else { return false }
        return sample.rmssd < baseline * (1 - Tunables.level1DeviationThreshold)
    }

    /// Advance or reset the sustained-deviation clock. Returns the start of
    /// the current run if the sample continues one.
    private func updateSustain(with sample: HRVSample) -> Date? {
        guard isDeviating(sample) else {
            deviationStart = nil
            return nil
        }
        if let last = lastValidSampleAt,
           sample.timestamp.timeIntervalSince(last) > Tunables.sustainGapToleranceSeconds {
            // Ambiguous stretch ⇒ start over. Silence is a feature.
            deviationStart = sample.timestamp
            return deviationStart
        }
        if deviationStart == nil { deviationStart = sample.timestamp }
        return deviationStart
    }
}
