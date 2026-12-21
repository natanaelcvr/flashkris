import SwiftUI

struct SessionStatusHeader: View {
    let phase: VoiceSessionPhase
    let routeName: String
    let isCarPlay: Bool
    let isListeningWhilePaused: Bool
    let micInputLevel: Float
    let answeredToday: Int
    let dailyGoal: Int
    let remainingCount: Int
    let onExit: () -> Void

    private var isMicActive: Bool {
        phase == .listening || (phase == .paused && isListeningWhilePaused)
    }

    private var statusTitle: String {
        if phase == .paused && isListeningWhilePaused {
            "Paused · Say Resume"
        } else {
            phase.rawValue
        }
    }

    private var phaseIcon: String {
        if isMicActive {
            return "mic.fill"
        }
        return switch phase {
        case .listening: "mic.fill"
        case .readingQuestion, .readingChoices, .repeatingChoices, .explaining: "waveform"
        case .revealing: "checkmark.bubble.fill"
        case .awaitingGrade: "hand.thumbsup.fill"
        case .awaitingNext: "arrow.right.circle.fill"
        case .paused, .interrupted: "pause.circle.fill"
        case .completed: "flag.checkered"
        case .idle: "circle"
        }
    }

    private var progressFraction: Double {
        let target = max(1, dailyGoal)
        return min(max(Double(answeredToday) / Double(target), 0), 1)
    }

    var body: some View {
        VStack(spacing: FlashkrisTheme.Spacing.sm) {
            HStack(spacing: FlashkrisTheme.Spacing.sm) {
                HStack(spacing: FlashkrisTheme.Spacing.sm) {
                    Label(statusTitle, systemImage: phaseIcon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isMicActive ? FlashkrisTheme.Colors.correct : .primary)
                        .lineLimit(1)

                    if isMicActive {
                        MicLevelBars(level: micInputLevel)
                    }
                }
                .padding(.horizontal, FlashkrisTheme.Spacing.md)
                .padding(.vertical, FlashkrisTheme.Spacing.sm)
                .background(
                    isMicActive
                        ? AnyShapeStyle(FlashkrisTheme.Colors.correct.opacity(isCarPlay ? 0.24 : 0.16))
                        : AnyShapeStyle(.thinMaterial),
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .stroke(
                            isMicActive ? FlashkrisTheme.Colors.correct.opacity(0.55) : .clear,
                            lineWidth: FlashkrisTheme.Stroke.hairline
                        )
                )

                Spacer(minLength: FlashkrisTheme.Spacing.xs)

                Label(routeName, systemImage: isCarPlay ? "car.fill" : "speaker.wave.2.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, FlashkrisTheme.Spacing.sm)
                    .padding(.vertical, FlashkrisTheme.Spacing.xs)
                    .background(Color(.tertiarySystemFill), in: Capsule())

                Button("Exit", role: .destructive, action: onExit)
                    .font(.subheadline.bold())
                    .foregroundStyle(FlashkrisTheme.Colors.wrong)
                    .padding(.horizontal, FlashkrisTheme.Spacing.md)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(FlashkrisTheme.Colors.wrong.opacity(isCarPlay ? 0.20 : 0.12), in: Capsule())
                    .keyboardShortcut(.escape, modifiers: [])
            }

            VStack(spacing: FlashkrisTheme.Spacing.xs) {
                HStack {
                    Text("\(answeredToday) / \(dailyGoal) Today")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(remainingCount) Remaining")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(.secondary)
                }

                ProgressView(value: progressFraction)
                    .tint(isMicActive ? FlashkrisTheme.Colors.correct : .accentColor)
                    .accessibilityHidden(true)
            }
        }
    }
}
