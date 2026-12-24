import SwiftUI

private struct SpokenWordHighlightAttribute: TextAttribute {}

private struct SpokenWordTextRenderer: TextRenderer {
    let fillColor: Color
    let borderColor: Color
    let scaleFactor: CGFloat

    var displayPadding: EdgeInsets {
        EdgeInsets(top: 4, leading: 6, bottom: 4, trailing: 6)
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        // Pass 1: Draw all non-highlighted runs cleanly at normal scale.
        for line in layout {
            for run in line where run[SpokenWordHighlightAttribute.self] == nil {
                ctx.draw(run)
            }
        }

        // Pass 2: Draw the active spoken word on top with a bordered pill and subtle scale pop.
        for line in layout {
            for run in line where run[SpokenWordHighlightAttribute.self] != nil {
                let bounds = run.typographicBounds.rect
                let pillRect = bounds.insetBy(dx: -4, dy: -2)
                let pillPath = RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .path(in: pillRect)

                var runContext = ctx
                if scaleFactor != 1.0 {
                    let center = CGPoint(x: bounds.midX, y: bounds.midY)
                    runContext.translateBy(x: center.x, y: center.y)
                    runContext.scaleBy(x: scaleFactor, y: scaleFactor)
                    runContext.translateBy(x: -center.x, y: -center.y)
                }

                runContext.fill(pillPath, with: .color(fillColor))
                runContext.stroke(
                    pillPath,
                    with: .color(borderColor),
                    lineWidth: 1.5
                )
                runContext.draw(run)
            }
        }
    }
}

/// Renders text with real-time bold, scaled, bordered highlighting on the word currently spoken by TTS.
struct SpeechHighlightedText: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let text: String
    let highlightedRange: NSRange?

    private var composedText: Text {
        guard let highlightedRange,
              let swiftRange = Range(highlightedRange, in: text),
              !swiftRange.isEmpty else {
            return Text(text)
        }

        let prefix = String(text[..<swiftRange.lowerBound])
        let activeWord = String(text[swiftRange])
        let suffix = String(text[swiftRange.upperBound...])

        let highlightedPart = Text(activeWord)
            .bold()
            .foregroundStyle(FlashkrisTheme.Colors.speechHighlightText)
            .customAttribute(SpokenWordHighlightAttribute())

        return Text("\(Text(prefix))\(highlightedPart)\(Text(suffix))")
    }

    var body: some View {
        composedText
            .textRenderer(
                SpokenWordTextRenderer(
                    fillColor: FlashkrisTheme.Colors.speechHighlightFill,
                    borderColor: FlashkrisTheme.Colors.speechHighlightBorder,
                    scaleFactor: reduceMotion ? 1.0 : 1.12
                )
            )
    }
}
