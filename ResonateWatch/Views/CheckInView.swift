import SwiftUI

/// Screen 3 of 4 — raised by the Level 2 tap. One tap to answer.
/// Auto-dismisses after `checkInTimeoutSeconds` (handled by the controller)
/// and logs an explicit no-response.
///
/// The wording reinforces the Level 2 meaning EVERY time it fires, so the
/// association never fades. The menu is a scaffold of suggestions, not a
/// prescription — "I did something else" is always available, and nothing
/// implies the four are exhaustive.
struct CheckInView: View {
    @EnvironmentObject private var controller: SessionController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Change something around you — did you?")
                    .font(.headline)
                    .padding(.bottom, 4)

                switch controller.studyArm {
                case .a:
                    // Arm A: full four-action menu.
                    ForEach(CheckInResponse.menuActions) { action in
                        responseButton(action)
                    }
                    responseButton(.somethingElse)
                case .b:
                    // Arm B: bare prompt. No menu, no examples.
                    responseButton(.somethingElse, overrideLabel: "I changed something")
                }

                responseButton(.notNow)
                    .tint(.gray)
            }
            .padding(.horizontal, 4)
        }
    }

    private func responseButton(
        _ response: CheckInResponse, overrideLabel: String? = nil
    ) -> some View {
        Button {
            controller.recordCheckIn(response)
        } label: {
            Text(overrideLabel ?? response.label)
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.bordered)
    }
}
