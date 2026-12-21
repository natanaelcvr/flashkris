import SwiftUI
import FlashkrisCore

struct ReportsMostMissedSection: View {
    let mostMissed: [MissedCardStat]
    let rankedMissedCards: [CardDTO]
    let questionsByID: [String: String]
    let onPracticeMissed: () -> Void

    var body: some View {
        if mostMissed.isEmpty {
            Text("No missed cards recorded yet.")
                .foregroundStyle(.secondary)
        } else {
            Button(action: onPracticeMissed) {
                HStack(spacing: FlashkrisTheme.Spacing.md) {
                    Image(systemName: "arrow.counterclockwise.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Practice \(rankedMissedCards.count) Most-Missed Cards")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("Sorted by most frequent lapses")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, FlashkrisTheme.Spacing.xs)
            }
            .disabled(rankedMissedCards.isEmpty)

            ForEach(mostMissed) { item in
                let question = questionsByID[item.cardId] ?? item.cardId
                VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.xs) {
                    Text(question)
                        .lineLimit(2)
                        .font(.subheadline)
                    Text("Missed \(item.missCount) of \(item.totalAttempts) attempts (\(item.accuracyFraction.formatted(.percent.precision(.fractionLength(0)))))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(FlashkrisTheme.Colors.wrong)
                }
                .padding(.vertical, FlashkrisTheme.Spacing.xs)
            }
        }
    }
}
