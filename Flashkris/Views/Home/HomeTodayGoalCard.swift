import SwiftUI
import FlashkrisCore

struct HomeTodayGoalCard: View {
    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 88

    let todayStats: TodayStats

    private var progressFraction: Double {
        let target = max(1, todayStats.dailyGoal)
        return Double(todayStats.answeredCount) / Double(target)
    }

    private var remainingToGoal: Int {
        max(0, todayStats.dailyGoal - todayStats.answeredCount)
    }

    private var ringColor: Color {
        todayStats.goalReached ? FlashkrisTheme.Colors.correct : .accentColor
    }

    private var accuracyText: String {
        "\(todayStats.accuracyFraction.formatted(.percent.precision(.fractionLength(0)))) Accuracy"
    }

    var body: some View {
        HStack(spacing: FlashkrisTheme.Spacing.lg) {
            ZStack {
                ProgressRingView(
                    progress: progressFraction,
                    tint: ringColor,
                    lineWidth: FlashkrisTheme.Stroke.heroRing,
                    size: min(ringSize, 120)
                )

                Text("\(todayStats.answeredCount)/\(todayStats.dailyGoal)")
                    .font(.headline.bold())
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
                    .padding(.horizontal, FlashkrisTheme.Spacing.sm)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Today's progress: \(todayStats.answeredCount) of \(todayStats.dailyGoal) cards")

            VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.sm) {
                VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.xs) {
                    Text(todayStats.goalReached ? "Daily Goal Reached" : "Today's Goal")
                        .font(.headline)

                    Text(
                        todayStats.goalReached
                            ? "Great consistency — keep going or review weak areas."
                            : "\(remainingToGoal) cards left to reach your target"
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: FlashkrisTheme.Spacing.sm) {
                        MetricPillView(
                            text: accuracyText,
                            systemImage: "checkmark.circle.fill",
                            tint: FlashkrisTheme.Colors.correct
                        )
                        MetricPillView(
                            text: "\(todayStats.currentStreakDays)d Streak",
                            systemImage: "flame.fill",
                            tint: FlashkrisTheme.Colors.streak
                        )
                    }

                    VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.xs) {
                        MetricPillView(
                            text: accuracyText,
                            systemImage: "checkmark.circle.fill",
                            tint: FlashkrisTheme.Colors.correct
                        )
                        MetricPillView(
                            text: "\(todayStats.currentStreakDays)d Streak",
                            systemImage: "flame.fill",
                            tint: FlashkrisTheme.Colors.streak
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, FlashkrisTheme.Spacing.xs)
    }
}

#Preview {
    List {
        Section("Today") {
            HomeTodayGoalCard(
                todayStats: TodayStats(
                    answeredCount: 32,
                    correctCount: 27,
                    dailyGoal: 50,
                    currentStreakDays: 7
                )
            )
        }
    }
}
