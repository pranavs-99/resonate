import SwiftUI
import CoreTransferable

/// Screen 4 of 4. Duration, tap counts, actions taken, signal coverage,
/// and HRV recovery after each Level 2. Export button.
/// No streaks. No scores. No gamification.
struct SummaryView: View {
    @EnvironmentObject private var controller: SessionController
    let log: SessionLog

    private let store = SessionStore()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Session Summary")
                    .font(.headline)

                row("Duration", formattedDuration)
                row("Notice taps (L1)", "\(log.level1Count)")
                row("Act taps (L2)", "\(log.level2Count)")
                row("Signal coverage",
                    "\(Int((log.signalCoverage * 100).rounded()))%")

                if !log.checkIns.isEmpty {
                    Divider()
                    Text("Actions taken").font(.caption.bold())
                    ForEach(Array(log.checkIns.enumerated()), id: \.offset) { _, checkIn in
                        Text("• \(checkIn.response.label)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if !log.recoveryWindows.isEmpty {
                    Divider()
                    Text("Recovery after L2").font(.caption.bold())
                    ForEach(Array(log.recoveryWindows.enumerated()), id: \.offset) { i, window in
                        recoveryRow(index: i + 1, window: window)
                    }
                }

                Divider()

                ShareLink(
                    item: SessionExportFile(data: store.exportData(for: log),
                                            startedAt: log.startedAt),
                    preview: SharePreview("Resonate session JSON")
                ) {
                    Label("Export JSON", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)

                Button("Done") {
                    controller.returnToStart()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: Rows

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.caption.monospacedDigit())
        }
    }

    /// Recovery expressed as RMSSD delta from trigger to end of window —
    /// a summary of the primary outcome measure. The full curve is in the export.
    private func recoveryRow(index: Int, window: RecoveryWindow) -> some View {
        let valid = window.samples.filter(\.motionGatePassed)
        let text: String
        if let first = valid.first, let last = valid.last, valid.count >= 2 {
            let delta = last.rmssd - first.rmssd
            text = String(format: "%+.1f ms over %dm", delta,
                          Int(last.timestamp.timeIntervalSince(first.timestamp) / 60))
        } else {
            text = "insufficient signal"
        }
        return row("L2 #\(index)", text)
    }

    private var formattedDuration: String {
        let s = Int(log.durationSeconds)
        return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
}

// MARK: - Export wrapper

struct SessionExportFile: Transferable {
    let data: Data
    let startedAt: Date

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in
            file.data
        }
        .suggestedFileName { file in
            "resonate-session-\(ISO8601DateFormatter().string(from: file.startedAt)).json"
        }
    }
}
