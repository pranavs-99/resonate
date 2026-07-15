import Foundation

/// Every [TUNABLE] from the spec lives here and ONLY here.
/// Do not scatter magic numbers through the codebase.
enum Tunables {

    // MARK: Core loop

    /// After a Level 2 event the app goes silent for this long, regardless
    /// of what HRV does. It keeps logging; it never taps. There is no Level 3.
    static let refractoryPeriodMinutes: Double = 15

    /// Check-in auto-dismisses after this long and logs a no-response.
    static let checkInTimeoutSeconds: Double = 15

    // MARK: Detection

    /// Rolling session baseline is established over the first N minutes.
    /// No detection fires until the baseline window is complete.
    static let baselineWindowMinutes: Double = 5

    /// Fractional RMSSD drop below baseline that counts as deviation.
    /// 0.25 = RMSSD must fall below 75% of baseline.
    static let level1DeviationThreshold: Double = 0.25

    /// Deviation must be sustained (every valid window deviating, no gaps
    /// longer than `sustainGapToleranceSeconds`) this long before Level 1.
    static let level1SustainSeconds: Double = 120

    /// If deviation persists this long AFTER Level 1 fired, fire Level 2.
    static let level2SustainSeconds: Double = 180

    /// Precision-over-recall: if the gap between valid samples inside a
    /// sustain period exceeds this, the sustain clock RESETS. Ambiguous
    /// signal ⇒ stay silent. Silence is a feature.
    static let sustainGapToleranceSeconds: Double = 90

    // MARK: Signal quality

    /// Mean user-acceleration magnitude (in g) above which a window is
    /// motion-contaminated. Failed windows are DISCARDED, never interpolated.
    static let motionThreshold: Double = 0.05

    /// Length of the rolling window over which RMSSD is computed.
    static let hrvWindowSeconds: Double = 60

    // MARK: Study design

    /// A/B arm. Arm A: Level 2 check-in shows the four-action menu.
    /// Arm B: bare prompt ("Change something around you"), no menu.
    /// Debug settings can override at runtime; this is the default.
    static let defaultStudyArm: StudyArm = .a

    // MARK: Simulation

    /// Cadence of simulated HRV samples.
    static let simulatedSampleIntervalSeconds: Double = 10

    /// Time compression for simulated scenarios. 1.0 = real time.
    /// 6.0 makes a 30-minute scripted session play back in 5 minutes.
    static let simulatedTimeScale: Double = 6.0
}

enum StudyArm: String, Codable, CaseIterable, Identifiable {
    case a = "A" // four-action menu
    case b = "B" // bare prompt, no menu
    var id: String { rawValue }
}
