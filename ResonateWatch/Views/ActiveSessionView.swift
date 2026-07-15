import SwiftUI

/// Screen 2 of 4. DELIBERATELY BORING. The user should not be looking at
/// this. No live HRV number, no graph, no score — anything glanceable
/// becomes a new distraction and defeats the purpose.
struct ActiveSessionView: View {
    @EnvironmentObject private var controller: SessionController

    var body: some View {
        VStack(spacing: 16) {
            if let start = controller.sessionStart {
                // Elapsed timer — a system-updating text, no per-second state churn.
                Text(start, style: .timer)
                    .font(.title2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            // Small signal-coverage indicator. A dot, not a dashboard.
            HStack(spacing: 6) {
                Circle()
                    .fill(coverageColor)
                    .frame(width: 8, height: 8)
                Text("signal")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Button("End") {
                controller.endSession()
            }
            .buttonStyle(.bordered)
        }
        .padding()
    }

    private var coverageColor: Color {
        switch controller.signalCoverage {
        case 0.8...: return .green
        case 0.5..<0.8: return .yellow
        default: return .orange
        }
    }
}
