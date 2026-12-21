import SwiftUI

struct ActiveSessionView: View {
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(VoiceStudyController.self) private var controller

    let onClose: () -> Void

    var body: some View {
        VStack(spacing: FlashkrisTheme.Spacing.lg) {
            SessionStatusHeader(
                phase: controller.phase,
                routeName: controller.routeDisplayName,
                isCarPlay: controller.isCarPlayConnected,
                isListeningWhilePaused: controller.isListeningWhilePaused,
                micInputLevel: controller.micInputLevel,
                answeredToday: controller.totalAnsweredToday,
                dailyGoal: controller.dailyGoalTarget,
                remainingCount: controller.remainingCount,
                onExit: onClose
            )

            if controller.isCarPlayConnected {
                CarPlaySessionBody(controller: controller)
            } else {
                StandardSessionBody(controller: controller)
            }

            SessionActionControls(controller: controller)
        }
        .padding(.horizontal, FlashkrisTheme.Spacing.lg)
        .padding(.vertical, FlashkrisTheme.Spacing.md)
        .background(
            controller.isCarPlayConnected
                ? FlashkrisTheme.Colors.hudBackground
                : Color(.systemGroupedBackground),
            ignoresSafeAreaEdges: .all
        )
        .environment(\.colorScheme, controller.isCarPlayConnected ? .dark : systemColorScheme)
    }
}
