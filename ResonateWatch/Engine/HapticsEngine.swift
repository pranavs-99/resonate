import Foundation
import WatchKit

/// Exactly two signals. The vocabulary is capped at two — do not add a third.
///
/// watchOS third-party apps play haptics through `WKInterfaceDevice.play(_:)`
/// (Core Haptics custom patterns are not available on watchOS), so each
/// candidate "feel" is a timed sequence of system haptic primitives.
/// 3 candidates per level are exposed in the debug screen; the final choice
/// is an empirical on-wrist decision, not a design one.
final class HapticsEngine {

    struct Candidate: Identifiable {
        let id: Int
        let name: String
        /// (haptic, delay before playing it)
        let sequence: [(WKHapticType, TimeInterval)]
    }

    // MARK: Level 1 — "Notice": single gentle tap.
    // Meaning: your attention has drifted; notice where it went.
    static let level1Candidates: [Candidate] = [
        Candidate(id: 0, name: "Click (subtlest)",
                  sequence: [(.click, 0)]),
        Candidate(id: 1, name: "Direction up",
                  sequence: [(.directionUp, 0)]),
        Candidate(id: 2, name: "Soft double-click",
                  sequence: [(.click, 0), (.click, 0.12)]),
    ]

    // MARK: Level 2 — "Act": firmer, rhythmic multi-pulse.
    // Meaning: change something in your surrounding environment.
    // Must be clearly distinguishable from Level 1 by rhythm AND intensity,
    // and from standard system notification haptics.
    static let level2Candidates: [Candidate] = [
        Candidate(id: 0, name: "Triple notification",
                  sequence: [(.notification, 0), (.notification, 0.4), (.notification, 0.4)]),
        Candidate(id: 1, name: "Rising start-start-stop",
                  sequence: [(.start, 0), (.start, 0.3), (.stop, 0.3)]),
        Candidate(id: 2, name: "Double-double burst",
                  sequence: [(.click, 0), (.click, 0.15), (.click, 0.5), (.click, 0.15),
                             (.notification, 0.4)]),
    ]

    /// Debug-selected candidate indices (persisted via UserDefaults so the
    /// debug picker survives relaunch).
    static var selectedLevel1: Int {
        get { UserDefaults.standard.integer(forKey: "haptic.level1.candidate") }
        set { UserDefaults.standard.set(newValue, forKey: "haptic.level1.candidate") }
    }
    static var selectedLevel2: Int {
        get { UserDefaults.standard.integer(forKey: "haptic.level2.candidate") }
        set { UserDefaults.standard.set(newValue, forKey: "haptic.level2.candidate") }
    }

    func play(_ level: TapLevel) {
        let candidate: Candidate
        switch level {
        case .notice:
            candidate = Self.level1Candidates[
                min(Self.selectedLevel1, Self.level1Candidates.count - 1)]
        case .act:
            candidate = Self.level2Candidates[
                min(Self.selectedLevel2, Self.level2Candidates.count - 1)]
        }
        play(candidate)
    }

    /// Also used by the debug screen and onboarding to audition candidates.
    func play(_ candidate: Candidate) {
        Task { @MainActor in
            for (haptic, delay) in candidate.sequence {
                if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
                WKInterfaceDevice.current().play(haptic)
            }
        }
    }
}
