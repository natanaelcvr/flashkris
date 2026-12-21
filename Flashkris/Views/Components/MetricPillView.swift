import SwiftUI

/// Compact pill badge displaying an icon and concise metric label.
struct MetricPillView: View {
    let text: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: FlashkrisTheme.Spacing.xs) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .accessibilityHidden(true)

            Text(text)
                .monospacedDigit()
                .lineLimit(1)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.primary)
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, FlashkrisTheme.Spacing.md)
        .padding(.vertical, FlashkrisTheme.Spacing.xs)
        .background(Color(.tertiarySystemFill), in: Capsule())
    }
}

#Preview {
    HStack {
        MetricPillView(text: "84% Accuracy", systemImage: "checkmark.circle.fill", tint: .green)
        MetricPillView(text: "7d Streak", systemImage: "flame.fill", tint: .orange)
    }
    .padding()
}
