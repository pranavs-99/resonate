import Foundation
import SwiftUI

/// Orchestrates one focus session: source → detector → haptics → check-in →
/// refractory → logging. Owns no detection logic and no signal logic.
@MainActor
final class SessionController: ObservableObject {

    enum Phase: Equatable {
        case idle
        case running
        case summary(SessionLog)

        static func == (lhs: Phase, rhs: Phase) -> Bool {
            switch (lhs, rhs) {
            case (.idle, .idle), (.running, .running): return true
            case (.summary(let a), .summary(let b)): return a.id == b.id
            default: return false
            }
        }
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var sessionStart: Date?
    @Published private(set) var signalCoverage: Double = 1.0
    /// Non-nil while the Level 2 check-in is on screen.
    @Published var activeCheckIn: Date?

    // Debug-configurable. DebugSettingsView writes these UserDefaults keys
    // via @AppStorage; the controller only reads them at session start.
    // (@AppStorage inside an ObservableObject doesn't publish — avoided.)
    enum DebugKeys {
        static let useSimulatedSource = "debug.useSimulatedSource"
        static let scenario = "debug.scenario"
        static let studyArm = "debug.studyArm"
    }

    var useSimulatedSource: Bool {
        UserDefaults.standard.object(forKey: DebugKeys.useSimulatedSource) as? Bool ?? true
    }
    var scenario: SimulatedHRVSource.Scenario {
        SimulatedHRVSource.Scenario(
            rawValue: UserDefaults.standard.string(forKey: DebugKeys.scenario) ?? ""
        ) ?? .singleDrift
    }
    var studyArm: StudyArm {
        StudyArm(
            rawValue: UserDefaults.standard.string(forKey: DebugKeys.studyArm) ?? ""
        ) ?? Tunables.defaultStudyArm
    }

    private var source: HRVSource?
    private let detector = DriftDetector()
    private let haptics = HapticsEngine()
    private let store = SessionStore()
    private var log = SessionLog(startedAt: Date(), sourceKind: .simulated, studyArm: .a)
    private var consumeTask: Task<Void, Never>?
    private var checkInTimeoutTask: Task<Void, Never>?
    /// Open while inside a refractory window, collecting the recovery curve.
    private var openRecoveryIndex: Int?

    // MARK: Lifecycle

    func startSession(calendarBlockIdentifier: String? = nil) {
        let now = Date()
        let scenario = self.scenario

        let source: HRVSource
        if useSimulatedSource {
            source = SimulatedHRVSource(scenario: scenario)
        } else {
            let hk = HealthKitHRVSource(motionGate: MotionGate())
            hk.onSampleArrival = { [weak self] date in
                Task { @MainActor in self?.log.sampleArrivalTimestamps.append(date) }
            }
            source = hk
        }
        self.source = source

        log = SessionLog(
            startedAt: now,
            calendarBlockIdentifier: calendarBlockIdentifier,
            sourceKind: useSimulatedSource ? .simulated : .healthKit,
            studyArm: studyArm,
            scenarioName: useSimulatedSource ? scenario.rawValue : nil
        )
        detector.begin(at: now)
        openRecoveryIndex = nil
        sessionStart = now
        signalCoverage = 1.0
        phase = .running

        consumeTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await source.start()
            } catch {
                // Source failed to start (e.g., HealthKit denied). End cleanly;
                // the summary will show an empty session rather than a crash.
                self.endSession()
                return
            }
            for await sample in source.samples {
                self.handle(sample)
            }
        }
    }

    func endSession() {
        consumeTask?.cancel()
        checkInTimeoutTask?.cancel()
        source?.stop()
        source = nil
        activeCheckIn = nil
        log.endedAt = Date()
        store.save(log)
        phase = .summary(log)
        sessionStart = nil
    }

    func returnToStart() {
        phase = .idle
    }

    // MARK: Sample handling

    private func handle(_ sample: HRVSample) {
        // 1. Log every sample, gate pass or fail.
        log.samples.append(sample)
        signalCoverage = log.signalCoverage

        // 2. If inside a refractory window, extend the recovery curve.
        //    Logged, never acted on: if drift continues after the user's
        //    environmental change, that is a RESULT, not a bug. v1 records
        //    it and stays silent.
        if detector.isInRefractory, let i = openRecoveryIndex {
            log.recoveryWindows[i].samples.append(sample)
        }

        // 3. Feed detection.
        for event in detector.feed(sample) {
            switch event {
            case .baselineEstablished(let rmssd, let at):
                log.baselineHistory.append(.init(timestamp: at, rmssd: rmssd))

            case .level1(let tap):
                log.tapEvents.append(tap)
                haptics.play(.notice)
                // Deliberately no UI. The user does the returning.

            case .level2(let tap):
                log.tapEvents.append(tap)
                haptics.play(.act)
                log.recoveryWindows.append(RecoveryWindow(level2Timestamp: tap.timestamp))
                openRecoveryIndex = log.recoveryWindows.count - 1
                presentCheckIn()

            case .refractoryEnded:
                openRecoveryIndex = nil
            }
        }
    }

    // MARK: Check-in

    private func presentCheckIn() {
        activeCheckIn = Date()
        checkInTimeoutTask?.cancel()
        checkInTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Tunables.checkInTimeoutSeconds))
            guard let self, !Task.isCancelled else { return }
            self.recordCheckIn(.noResponse)
        }
    }

    func recordCheckIn(_ response: CheckInResponse) {
        guard let promptedAt = activeCheckIn else { return }
        checkInTimeoutTask?.cancel()
        log.checkIns.append(CheckInEvent(
            promptedAt: promptedAt,
            respondedAt: response == .noResponse ? nil : Date(),
            response: response,
            arm: studyArm
        ))
        activeCheckIn = nil
    }
}
