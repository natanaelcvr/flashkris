import SwiftUI

/// Circular progress indicator using uniform stroke width for track and fill.
struct ProgressRingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let progress: Double
    let tint: Color
    let lineWidth: CGFloat
    let size: CGFloat

    private var clampedProgress: Double {
        min(max(progress, 0), 1)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.15), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: clampedProgress)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: clampedProgress)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

#Preview {
    HStack(spacing: 24) {
        ProgressRingView(progress: 0.64, tint: .accentColor, lineWidth: 8, size: 96)
        ProgressRingView(progress: 1.0, tint: .green, lineWidth: 4, size: 36)
    }
    .padding()
}
