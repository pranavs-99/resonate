import SwiftUI

@main
struct ResonateApp: App {
    @StateObject private var controller = SessionController()
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    var body: some Scene {
        WindowGroup {
            Group {
                if !hasCompletedOnboarding {
                    // The meaning of each tap MUST be taught, or the
                    // environmental-change intervention never happens.
                    OnboardingView {
                        hasCompletedOnboarding = true
                    }
                } else {
                    rootView
                }
            }
            .environmentObject(controller)
        }
    }

    @ViewBuilder
    private var rootView: some View {
        switch controller.phase {
        case .idle:
            StartView()
        case .running:
            ActiveSessionView()
                // The Level 2 check-in takes over the watch face.
                .fullScreenCover(isPresented: Binding(
                    get: { controller.activeCheckIn != nil },
                    set: { shown in
                        // Interactive dismissal (crown/swipe) counts as "Not now"
                        // so the cover can't re-present in a loop.
                        if !shown && controller.activeCheckIn != nil {
                            controller.recordCheckIn(.notNow)
                        }
                    }
                )) {
                    CheckInView()
                }
        case .summary(let log):
            SummaryView(log: log)
        }
    }
}
