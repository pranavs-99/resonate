import SwiftUI

/// Screen 1 of 4. One button. Gear → hidden debug settings.
struct StartView: View {
    @EnvironmentObject private var controller: SessionController
    @State private var showDebug = false

    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Text("Resonate")
                .font(.headline)
            Button {
                controller.startSession()
            } label: {
                Text("Begin Focus Session")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
            Spacer()
            HStack {
                Spacer()
                Button {
                    showDebug = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .sheet(isPresented: $showDebug) {
            DebugSettingsView()
        }
    }
}
