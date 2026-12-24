import SwiftUI
import FlashkrisCore

struct ChoiceOptionButton: View {
    @ScaledMetric(relativeTo: .headline) private var badgeSize: CGFloat = 30

    let choice: ChoiceDTO
    let state: ChoiceVisualState
    let isEnabled: Bool
    let isSpeakingChoice: Bool
    let highlightedRange: NSRange?
    let action: () -> Void

    private var badgeColor: Color {
        switch state {
        case .neutral: .accentColor
        case .correct: FlashkrisTheme.Colors.correct
        case .wrong: FlashkrisTheme.Colors.wrong
        }
    }

    private var backgroundTint: Color {
        switch state {
        case .neutral: Color(.secondarySystemGroupedBackground)
        case .correct: FlashkrisTheme.Colors.correct.opacity(0.14)
        case .wrong: FlashkrisTheme.Colors.wrong.opacity(0.14)
        }
    }

    private var borderColor: Color {
        switch state {
        case .neutral: isSpeakingChoice ? FlashkrisTheme.Colors.speechHighlightBorder : Color(.separator).opacity(0.45)
        case .correct: FlashkrisTheme.Colors.correct
        case .wrong: FlashkrisTheme.Colors.wrong
        }
    }

    private var statusIcon: String? {
        switch state {
        case .neutral: nil
        case .correct: "checkmark.circle.fill"
        case .wrong: "xmark.circle.fill"
        }
    }

    private var accessibilityStatusValue: String {
        switch state {
        case .neutral: ""
        case .correct: "Correct answer"
        case .wrong: "Incorrect selection"
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: FlashkrisTheme.Spacing.md) {
                Text(choice.letter)
                    .font(.headline.bold())
                    .frame(width: badgeSize, height: badgeSize)
                    .background(
                        state == .neutral ? badgeColor.opacity(0.16) : badgeColor,
                        in: Circle()
                    )
                    .foregroundStyle(state == .neutral ? badgeColor : .white)

                SpeechHighlightedText(
                    text: choice.text,
                    highlightedRange: highlightedRange
                )
                .font(.body)
                .multilineTextAlignment(.leading)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)

                if let statusIcon {
                    Image(systemName: statusIcon)
                        .font(.title3)
                        .foregroundStyle(badgeColor)
                        .accessibilityHidden(true)
                }
            }
            .padding(FlashkrisTheme.Spacing.md)
            .frame(minHeight: 48)
            .background(backgroundTint, in: .rect(cornerRadius: FlashkrisTheme.Radius.medium))
            .overlay(
                RoundedRectangle(cornerRadius: FlashkrisTheme.Radius.medium)
                    .stroke(
                        borderColor,
                        lineWidth: (state == .neutral && !isSpeakingChoice) ? FlashkrisTheme.Stroke.hairline : FlashkrisTheme.Stroke.selected
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityValue(accessibilityStatusValue)
        .accessibilityAddTraits(state != .neutral ? .isSelected : [])
        .accessibilityInputLabels([choice.letter, "Option \(choice.letter)"])
    }
}
