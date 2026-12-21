import SwiftUI

struct ActiveSessionView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(VoiceStudyController.self) private var controller

    @State private var screenManager = SessionScreenManager()

    let onClose: () -> Void

    var body: some View {
        VStack(spacing: FlashkrisTheme.Spacing.lg) {
            SessionStatusHeader(
                phase: controller.phase,
                isListeningWhilePaused: controller.isListeningWhilePaused,
                micInputLevel: controller.micInputLevel,
                answeredToday: controller.totalAnsweredToday,
                dailyGoal: controller.dailyGoalTarget,
                remainingCount: controller.remainingCount,
                onExit: handleExit
            )

            SessionBody(controller: controller)

            SessionActionControls(controller: controller)
        }
        .padding(.horizontal, FlashkrisTheme.Spacing.lg)
        .padding(.vertical, FlashkrisTheme.Spacing.md)
        .background(
            Color(.systemGroupedBackground),
            ignoresSafeAreaEdges: .all
        )
        .simultaneousGesture(
            TapGesture().onEnded {
                screenManager.handleUserInteraction()
            }
        )
        .onAppear {
            screenManager.beginSession()
        }
        .onDisappear {
            screenManager.endSession()
        }
        .onChange(of: scenePhase) { _, newPhase in
            screenManager.handleScenePhaseChange(newPhase)
        }
    }

    private func handleExit() {
        screenManager.endSession()
        onClose()
    }
}
