import SwiftUI

struct FeedbackBanner: View {
    let message: String
    let isCorrect: Bool?

    private var bannerColor: Color {
        switch isCorrect {
        case .some(true): FlashkrisTheme.Colors.correct
        case .some(false): FlashkrisTheme.Colors.wrong
        case .none: .secondary
        }
    }

    var body: some View {
        HStack(spacing: FlashkrisTheme.Spacing.md) {
            if let isCorrect {
                Image(systemName: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(bannerColor)
                    .accessibilityHidden(true)
            }
            Text(message)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(FlashkrisTheme.Spacing.md)
        .background(bannerColor.opacity(0.14), in: .rect(cornerRadius: FlashkrisTheme.Radius.medium))
        .overlay(
            RoundedRectangle(cornerRadius: FlashkrisTheme.Radius.medium)
                .stroke(bannerColor.opacity(0.28), lineWidth: FlashkrisTheme.Stroke.hairline)
        )
        .onChange(of: message) { _, newValue in
            guard !newValue.isEmpty else { return }
            AccessibilityNotification.Announcement(newValue).post()
        }
    }
}
