import SwiftUI

/// First-run flow. Not configuration — TEACHING. The meaning of each tap
/// must be explicitly learned or the environmental-change intervention
/// doesn't happen and the study claim is void.
struct OnboardingView: View {
    let onComplete: () -> Void

    @State private var page = 0
    private let haptics = HapticsEngine()

    var body: some View {
        TabView(selection: $page) {
            noticePage.tag(0)
            actPage.tag(1)
            actionsPage.tag(2)
        }
        .tabViewStyle(.verticalPage) // watchOS 10 paging style
    }

    // Page 1 — Level 1: Notice
    private var noticePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("The Notice tap").font(.headline)
                Text("A single gentle tap means your attention has drifted. Notice where it went. You do the returning — it is not a command to get back to work.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Feel it") {
                    haptics.play(.notice)
                }
                .buttonStyle(.bordered)
                Button("Next") { page = 1 }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    // Page 2 — Level 2: Act
    private var actPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("The Act tap").font(.headline)
                Text("A firmer, rhythmic tap means: change something in your surrounding environment.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Feel it") {
                    haptics.play(.act)
                }
                .buttonStyle(.bordered)
                Button("Next") { page = 2 }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    // Page 3 — the four actions, framed as suggestions, not rules.
    private var actionsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text("Some ideas").font(.headline)
                Text("These are suggestions, not rules. You know your space — change whatever fits.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                ForEach(CheckInResponse.menuActions) { action in
                    Text("• \(action.label)")
                        .font(.caption)
                }
                Button("Start using Resonate") {
                    onComplete()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}
