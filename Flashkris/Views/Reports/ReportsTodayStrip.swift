import SwiftUI
import FlashkrisCore

struct ReportsTodayStrip: View {
    let today: TodayStats

    private var progressFraction: Double {
        let target = max(1, today.dailyGoal)
        return Double(today.answeredCount) / Double(target)
    }

    private var ringColor: Color {
        today.goalReached ? FlashkrisTheme.Colors.correct : .accentColor
    }

    var body: some View {
        HStack(spacing: FlashkrisTheme.Spacing.md) {
            kpiCard(
                accessibilityText: "Today: \(today.answeredCount) of \(today.dailyGoal) cards"
            ) {
                ProgressRingView(
                    progress: progressFraction,
                    tint: ringColor,
                    lineWidth: FlashkrisTheme.Stroke.miniRing,
                    size: 32
                )
                Text("\(today.answeredCount)/\(today.dailyGoal)")
                    .font(.headline.bold())
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("Today")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            kpiCard(
                accessibilityText: "Today's accuracy: \(Int(today.accuracyPercent.rounded())) percent"
            ) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(FlashkrisTheme.Colors.correct)
                    .frame(height: 32)
                    .accessibilityHidden(true)
                Text("\(Int(today.accuracyPercent.rounded()))%")
                    .font(.headline.bold())
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("Accuracy")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            kpiCard(
                accessibilityText: "Current streak: \(today.currentStreakDays) days"
            ) {
                Image(systemName: "flame.fill")
                    .font(.title2)
                    .foregroundStyle(FlashkrisTheme.Colors.streak)
                    .frame(height: 32)
                    .accessibilityHidden(true)
                Text("\(today.currentStreakDays)d")
                    .font(.headline.bold())
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("Streak")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    private func kpiCard<Content: View>(
        accessibilityText: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: FlashkrisTheme.Spacing.xs) {
            content()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, FlashkrisTheme.Spacing.md)
        .padding(.horizontal, FlashkrisTheme.Spacing.sm)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: .rect(cornerRadius: FlashkrisTheme.Radius.medium)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}
