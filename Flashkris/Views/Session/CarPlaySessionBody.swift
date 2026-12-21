import SwiftUI
import FlashkrisCore

/// Distraction-free CarPlay HUD: hides question/answer text, shows question image only before reveal,
/// and presents oversized A–F tactile pads or an open-card Reveal control.
struct CarPlaySessionBody: View {
    let controller: VoiceStudyController

    @AccessibilityFocusState private var isCategoryFocused: Bool

    private let columns = [
        GridItem(.flexible(), spacing: FlashkrisTheme.Spacing.md),
        GridItem(.flexible(), spacing: FlashkrisTheme.Spacing.md),
    ]

    private var availableLetters: [ChoiceLetter] {
        guard let card = controller.currentCard else { return ChoiceLetter.allCases }
        let letters = card.choices.compactMap(\.choiceLetter)
        return letters.isEmpty ? ChoiceLetter.allCases : letters
    }

    var body: some View {
        VStack(spacing: FlashkrisTheme.Spacing.lg) {
            if let card = controller.currentCard {
                Text(card.categoryPath.joined(separator: " › "))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .accessibilityFocused($isCategoryFocused)

                if !controller.hasRevealedAnswerForCurrentCard,
                   (!card.questionImages.isEmpty || card.questionImage != nil) {
                    CardImageCarouselView(
                        imageSources: card.questionImages.isEmpty ? [card.questionImage].compactMap { $0 } : card.questionImages,
                        maxHeight: 190,
                        subject: "Question"
                    )
                    .id(card.id)
                }
            }

            if controller.phase != .completed {
                if !controller.lastTranscript.isEmpty {
                    Text("Heard: \"\(controller.lastTranscript)\"")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if let isCorrect = controller.lastAnswerWasCorrect {
                    FeedbackBanner(
                        message: isCorrect ? "Correct!" : "Incorrect",
                        isCorrect: isCorrect
                    )
                } else if !controller.lastFeedback.isEmpty
                    && !(controller.currentCard?.isOpenCard == true && controller.hasRevealedAnswerForCurrentCard) {
                    FeedbackBanner(
                        message: controller.lastFeedback,
                        isCorrect: nil
                    )
                }
            }

            Spacer(minLength: FlashkrisTheme.Spacing.sm)

            if controller.phase == .completed {
                ContentUnavailableView(
                    "Session Complete",
                    systemImage: "checkmark.seal.fill",
                    description: Text("You answered \(controller.sessionAnswered) cards (\(controller.sessionCorrect) correct).")
                )
            } else if let card = controller.currentCard, card.isOpenCard {
                if !controller.hasRevealedAnswerForCurrentCard {
                    Button {
                        controller.revealCurrentCard()
                    } label: {
                        Label("Reveal Answer", systemImage: "eye.fill")
                            .font(.title2.bold())
                            .frame(maxWidth: .infinity, minHeight: 84)
                    }
                    .buttonStyle(.borderedProminent)
                    .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.large))
                    .disabled(!controller.canRevealCurrentCard)
                    .keyboardShortcut(.space, modifiers: [])
                }
            } else if controller.currentCard != nil {
                LazyVGrid(columns: columns, spacing: FlashkrisTheme.Spacing.md) {
                    ForEach(availableLetters, id: \.self) { letter in
                        let visualState = letterState(for: letter)
                        Button {
                            controller.submitManualAnswer(letter)
                        } label: {
                            Text(letter.rawValue)
                                .font(.largeTitle.bold())
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 72)
                                .background(
                                    padBackground(for: visualState),
                                    in: .rect(cornerRadius: FlashkrisTheme.Radius.large)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: FlashkrisTheme.Radius.large)
                                        .stroke(
                                            padBorder(for: visualState),
                                            lineWidth: visualState == .neutral ? FlashkrisTheme.Stroke.hairline : FlashkrisTheme.Stroke.selected
                                        )
                                )
                                .overlay(alignment: .topTrailing) {
                                    if let icon = padIcon(for: visualState) {
                                        Image(systemName: icon)
                                            .font(.headline)
                                            .foregroundStyle(.white)
                                            .padding(FlashkrisTheme.Spacing.sm)
                                            .accessibilityHidden(true)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .disabled(!controller.canAnswerCurrentCard)
                        .keyboardShortcut(KeyEquivalent(Character(letter.rawValue.lowercased())), modifiers: [])
                        .accessibilityInputLabels([letter.rawValue, "Option \(letter.rawValue)"])
                        .accessibilityValue(padAccessibilityValue(for: visualState))
                        .accessibilityAddTraits(visualState != .neutral ? .isSelected : [])
                    }
                }
            }

            Spacer(minLength: FlashkrisTheme.Spacing.sm)
        }
        .accessibilityDefaultFocus($isCategoryFocused, true)
        .onChange(of: controller.currentCard?.id) { _, newID in
            if newID != nil {
                isCategoryFocused = true
            }
        }
    }

    private func letterState(for letter: ChoiceLetter) -> ChoiceVisualState {
        guard let card = controller.currentCard, controller.lastAnswerWasCorrect != nil else {
            return .neutral
        }
        if letter.rawValue == card.correctLetter {
            return .correct
        }
        if controller.selectedLetterForCurrentCard == letter {
            return .wrong
        }
        return .neutral
    }

    private func padBackground(for state: ChoiceVisualState) -> Color {
        switch state {
        case .neutral: FlashkrisTheme.Colors.hudSurface
        case .correct: FlashkrisTheme.Colors.correct
        case .wrong: FlashkrisTheme.Colors.wrong
        }
    }

    private func padBorder(for state: ChoiceVisualState) -> Color {
        switch state {
        case .neutral: FlashkrisTheme.Colors.hudBorder
        case .correct: .white.opacity(0.65)
        case .wrong: .white.opacity(0.65)
        }
    }

    private func padIcon(for state: ChoiceVisualState) -> String? {
        switch state {
        case .neutral: nil
        case .correct: "checkmark.circle.fill"
        case .wrong: "xmark.circle.fill"
        }
    }

    private func padAccessibilityValue(for state: ChoiceVisualState) -> String {
        switch state {
        case .neutral: ""
        case .correct: "Correct answer"
        case .wrong: "Incorrect selection"
        }
    }
}
