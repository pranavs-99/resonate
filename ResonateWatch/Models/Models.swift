import Foundation

// MARK: - HRV sample

struct HRVSample: Codable, Sendable {
    let timestamp: Date
    /// RMSSD in milliseconds. From the simulated source this is scripted;
    /// from HealthKit it is derived from beat-to-beat intervals
    /// (HKHeartbeatSeriesSample) — NOT the ready-made SDNN quantity.
    let rmssd: Double
    /// Whether the motion gate passed for the window this sample covers.
    /// Failed samples are logged but never fed to detection.
    let motionGatePassed: Bool
    let source: SourceKind

    enum SourceKind: String, Codable, Sendable {
        case simulated
        case healthKit
    }
}

// MARK: - Check-in

/// Per-action logging is the point: without knowing WHICH action was taken
/// we cannot learn which kind of environmental change works.
enum CheckInResponse: String, Codable, CaseIterable, Identifiable {
    case lookedOutWindow   // visual restoration / soft fascination
    case phoneOutOfReach   // distractor removal
    case wentSomewhereElse // postural / spatial change
    case changedLightOrAir // ambient conditions
    case somethingElse     // the menu is a scaffold, never exhaustive
    case notNow
    case noResponse        // timeout — logged explicitly

    var id: String { rawValue }

    /// Menu label. Copy notes from the spec are honored here.
    var label: String {
        switch self {
        case .lookedOutWindow:   return "Looked out a window"
        case .phoneOutOfReach:   return "Put phone out of reach"
        case .wentSomewhereElse: return "Went somewhere different"
        case .changedLightOrAir: return "Changed the light or air"
        case .somethingElse:     return "I did something else"
        case .notNow:            return "Not now"
        case .noResponse:        return "No response"
        }
    }

    /// The four menu actions, in evidence order. Arm A shows these;
    /// Arm B shows none of them.
    static var menuActions: [CheckInResponse] {
        [.lookedOutWindow, .phoneOutOfReach, .wentSomewhereElse, .changedLightOrAir]
    }
}

// MARK: - Events

enum TapLevel: Int, Codable {
    case notice = 1 // "Your attention has drifted. Notice where it went."
    case act = 2    // "Change something in your surrounding environment."
}

struct TapEvent: Codable {
    let level: TapLevel
    let timestamp: Date
    /// RMSSD and baseline at the moment of firing — the values that triggered it.
    let rmssdAtTrigger: Double
    let baselineAtTrigger: Double
}

struct CheckInEvent: Codable {
    let promptedAt: Date
    let respondedAt: Date?
    let response: CheckInResponse
    let arm: StudyArm
}

/// HRV trajectory through the refractory window after a Level 2 —
/// the recovery curve is the PRIMARY outcome measure.
struct RecoveryWindow: Codable {
    let level2Timestamp: Date
    var samples: [HRVSample] = []
}

// MARK: - Session log (the thesis data)

struct SessionLog: Codable, Identifiable {
    var id = UUID()
    var startedAt: Date
    var endedAt: Date?
    /// EventKit identifier if the session was calendar-gated; nil if started manually.
    var calendarBlockIdentifier: String?
    var sourceKind: HRVSample.SourceKind
    var studyArm: StudyArm
    var scenarioName: String? // simulated sessions only

    /// EVERY sample, including motion-gate failures.
    var samples: [HRVSample] = []
    /// Baseline value each time it was (re)computed, so its evolution is visible.
    var baselineHistory: [BaselineSnapshot] = []
    var tapEvents: [TapEvent] = []
    var checkIns: [CheckInEvent] = []
    var recoveryWindows: [RecoveryWindow] = []
    /// Arrival instrumentation for the HealthKit source: timestamp of every
    /// sample delivery, so real cadence can be measured before any tuning.
    var sampleArrivalTimestamps: [Date] = []

    struct BaselineSnapshot: Codable {
        let timestamp: Date
        let rmssd: Double
    }

    // Derived, computed at export time for convenience.
    var durationSeconds: Double {
        (endedAt ?? Date()).timeIntervalSince(startedAt)
    }
    var level1Count: Int { tapEvents.filter { $0.level == .notice }.count }
    var level2Count: Int { tapEvents.filter { $0.level == .act }.count }
    /// % of session covered by motion-gate-passing samples.
    var signalCoverage: Double {
        guard !samples.isEmpty else { return 0 }
        return Double(samples.filter(\.motionGatePassed).count) / Double(samples.count)
    }
}
