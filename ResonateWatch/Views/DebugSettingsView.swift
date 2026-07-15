import SwiftUI

/// Hidden behind the gear on the Start screen. Developer-facing only:
/// haptic candidate auditioning, source toggle, scenario picker, A/B arm.
struct DebugSettingsView: View {
    // Same keys SessionController reads at session start.
    @AppStorage(SessionController.DebugKeys.useSimulatedSource)
    private var useSimulatedSource = true
    @AppStorage(SessionController.DebugKeys.scenario)
    private var scenarioRaw = SimulatedHRVSource.Scenario.singleDrift.rawValue
    @AppStorage(SessionController.DebugKeys.studyArm)
    private var studyArmRaw = Tunables.defaultStudyArm.rawValue

    @State private var level1Choice = HapticsEngine.selectedLevel1
    @State private var level2Choice = HapticsEngine.selectedLevel2

    private let haptics = HapticsEngine()

    var body: some View {
        List {
            Section("Signal source") {
                Toggle("Simulated source", isOn: $useSimulatedSource)
                if useSimulatedSource {
                    Picker("Scenario", selection: $scenarioRaw) {
                        ForEach(SimulatedHRVSource.Scenario.allCases) { s in
                            Text(s.label).tag(s.rawValue)
                        }
                    }
                }
            }

            Section("Study arm") {
                Picker("Arm", selection: $studyArmRaw) {
                    Text("A — action menu").tag(StudyArm.a.rawValue)
                    Text("B — bare prompt").tag(StudyArm.b.rawValue)
                }
            }

            // Haptic feel cannot be evaluated in the simulator — audition
            // each candidate on-wrist and pick empirically.
            Section("Level 1 — Notice") {
                ForEach(HapticsEngine.level1Candidates) { c in
                    candidateRow(c, selected: $level1Choice) {
                        HapticsEngine.selectedLevel1 = c.id
                    }
                }
            }
            Section("Level 2 — Act") {
                ForEach(HapticsEngine.level2Candidates) { c in
                    candidateRow(c, selected: $level2Choice) {
                        HapticsEngine.selectedLevel2 = c.id
                    }
                }
            }
        }
    }

    private func candidateRow(
        _ candidate: HapticsEngine.Candidate,
        selected: Binding<Int>,
        onSelect: @escaping () -> Void
    ) -> some View {
        Button {
            selected.wrappedValue = candidate.id
            onSelect()
            haptics.play(candidate) // audition on selection
        } label: {
            HStack {
                Text(candidate.name).font(.caption)
                Spacer()
                if selected.wrappedValue == candidate.id {
                    Image(systemName: "checkmark")
                        .font(.caption2)
                        .foregroundStyle(.blue)
                }
            }
        }
    }
}
