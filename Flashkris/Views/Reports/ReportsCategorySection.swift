import SwiftUI
import FlashkrisCore

struct ReportsCategorySection: View {
    let categoryStats: [CategoryAccuracyStat]
    let onPracticeCategory: ([String]) -> Void

    var body: some View {
        if categoryStats.isEmpty {
            Text("No reviews yet.")
                .foregroundStyle(.secondary)
        } else {
            ForEach(categoryStats) { stat in
                let isWeak = stat.accuracyPercent < 70
                Button {
                    onPracticeCategory(stat.categoryPath)
                } label: {
                    HStack(spacing: FlashkrisTheme.Spacing.md) {
                        VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.xs) {
                            Text(stat.categoryLabel)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)

                            Text("\(stat.correctCount)/\(stat.answeredCount) correct")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: FlashkrisTheme.Spacing.sm)

                        VStack(alignment: .trailing, spacing: FlashkrisTheme.Spacing.xs) {
                            HStack(spacing: FlashkrisTheme.Spacing.xs) {
                                if isWeak {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.caption)
                                        .foregroundStyle(FlashkrisTheme.Colors.wrong)
                                        .accessibilityHidden(true)
                                }
                                Text(stat.accuracyFraction, format: .percent.precision(.fractionLength(0)))
                                    .font(.headline)
                                    .monospacedDigit()
                                    .foregroundStyle(isWeak ? FlashkrisTheme.Colors.wrong : .primary)
                            }

                            ProgressView(value: stat.accuracyPercent, total: 100)
                                .tint(isWeak ? FlashkrisTheme.Colors.wrong : FlashkrisTheme.Colors.correct)
                                .frame(width: 68)
                                .accessibilityHidden(true)
                        }

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, FlashkrisTheme.Spacing.xs)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Starts a study session for this category")
            }
        }
    }
}
