import SwiftUI

struct MicLevelBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let level: Float
    var activeColor: Color = FlashkrisTheme.Colors.correct

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<5, id: \.self) { index in
                let threshold = Float(index + 1) * 0.18
                let isActive = level >= threshold
                Capsule()
                    .fill(isActive ? activeColor : Color.secondary.opacity(0.35))
                    .frame(width: 3, height: CGFloat(6 + (index % 3) * 4))
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: level)
        .accessibilityHidden(true)
    }
}

#Preview {
    MicLevelBars(level: 0.7)
        .padding()
}
