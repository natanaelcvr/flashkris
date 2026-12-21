import SwiftUI

struct HomeStartSessionDock: View {
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: action) {
                Label("Start Study Session", systemImage: "play.fill")
                    .font(.headline.bold())
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.vertical, FlashkrisTheme.Spacing.xs)
            }
            .buttonStyle(.borderedProminent)
            .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.large))
            .disabled(isDisabled)
        }
        .padding(.horizontal, FlashkrisTheme.Spacing.lg)
        .padding(.top, FlashkrisTheme.Spacing.sm)
        .padding(.bottom, FlashkrisTheme.Spacing.sm)
    }
}
