import SwiftUI

struct SessionActionControls: View {
    let controller: VoiceStudyController

    private var isPausedOrInterrupted: Bool {
        controller.phase == .paused || controller.phase == .interrupted
    }

    private var isPauseResumeDisabled: Bool {
        controller.phase == .completed
            || controller.phase == .idle
            || (isPausedOrInterrupted && !controller.canResume)
    }

    var body: some View {
        VStack(spacing: FlashkrisTheme.Spacing.sm) {
            HStack(spacing: FlashkrisTheme.Spacing.sm) {
                Button(action: togglePauseResume) {
                    Label(
                        isPausedOrInterrupted ? "Resume" : "Pause",
                        systemImage: isPausedOrInterrupted ? "play.fill" : "pause.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.medium))
                .disabled(isPauseResumeDisabled)

                Button(action: controller.repeatCurrentCard) {
                    Label("Repeat", systemImage: "arrow.counterclockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.medium))
                .disabled(!controller.canRepeatCurrentCard)
                .keyboardShortcut("r", modifiers: [])

                Button(action: controller.skipCurrentCard) {
                    Label("Skip", systemImage: "forward.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.medium))
                .disabled(!controller.canAnswerCurrentCard)
            }

            if controller.canGradeOpenCard {
                HStack(spacing: FlashkrisTheme.Spacing.sm) {
                    if controller.hasExplanationForCurrentCard {
                        Button(action: controller.explainCurrentCard) {
                            Label("Explain", systemImage: "text.bubble")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(FlashkrisTheme.Colors.explain)
                        .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.medium))
                        .disabled(!controller.canExplainCurrentCard)
                    }

                    Button {
                        controller.submitOpenCardGrade(isCorrect: false)
                    } label: {
                        Label("Missed", systemImage: "xmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(FlashkrisTheme.Colors.wrong)
                    .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.medium))

                    Button {
                        controller.submitOpenCardGrade(isCorrect: true)
                    } label: {
                        Label("Got It", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(FlashkrisTheme.Colors.correct)
                    .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.medium))
                }
            } else if controller.hasAnsweredCurrentCard && controller.phase != .completed {
                HStack(spacing: FlashkrisTheme.Spacing.sm) {
                    Button(action: controller.explainCurrentCard) {
                        Label("Explain", systemImage: "text.bubble")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(FlashkrisTheme.Colors.explain)
                    .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.medium))
                    .disabled(!controller.canExplainCurrentCard)

                    Button(action: controller.nextCard) {
                        Label("Next", systemImage: "arrow.right.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.medium))
                    .disabled(!controller.canAdvanceToNextCard)
                    .keyboardShortcut(.return, modifiers: [])
                }
            }
        }
    }

    private func togglePauseResume() {
        if isPausedOrInterrupted {
            controller.resumeSession()
        } else {
            controller.pauseSession()
        }
    }
}
