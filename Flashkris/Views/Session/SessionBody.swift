import SwiftUI
import FlashkrisCore

/// Displays the active question card, optional images, and A–F options or Open reveal.
struct SessionBody: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let controller: VoiceStudyController

    @AccessibilityFocusState private var isQuestionFocused: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.md) {
                    if let card = controller.currentCard {
                        VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.md) {
                            HStack(spacing: FlashkrisTheme.Spacing.sm) {
                                Text(card.categoryPath.joined(separator: " › "))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, FlashkrisTheme.Spacing.sm)
                                    .padding(.vertical, FlashkrisTheme.Spacing.xs)
                                    .background(Color.accentColor.opacity(0.12), in: Capsule())

                                Spacer(minLength: FlashkrisTheme.Spacing.xs)
                            }

                            SpeechHighlightedText(
                                text: card.question,
                                highlightedRange: highlightedRange(for: .question)
                            )
                            .font(.title3.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityFocused($isQuestionFocused)

                            if !card.questionImages.isEmpty || card.questionImage != nil {
                                CardImageCarouselView(
                                    imageSources: card.questionImages.isEmpty ? [card.questionImage].compactMap { $0 } : card.questionImages,
                                    maxHeight: 220,
                                    subject: "Question"
                                )
                                .id(card.id)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(FlashkrisTheme.Spacing.lg)
                        .background(
                            Color(.secondarySystemGroupedBackground),
                            in: .rect(cornerRadius: FlashkrisTheme.Radius.large)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: FlashkrisTheme.Radius.large)
                                .stroke(Color(.separator).opacity(0.35), lineWidth: FlashkrisTheme.Stroke.hairline)
                        )

                        if card.isOpenCard {
                            if controller.hasRevealedAnswerForCurrentCard {
                                VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.sm) {
                                    Text("Answer")
                                        .font(.caption.bold())
                                        .foregroundStyle(Color.accentColor)
                                    SpeechHighlightedText(
                                        text: card.resolvedShortAnswer,
                                        highlightedRange: highlightedRange(for: .openAnswer)
                                    )
                                    .font(.body.weight(.semibold))
                                    .fixedSize(horizontal: false, vertical: true)
                                    if let table = card.answerTable {
                                        AnswerTableView(table: table)
                                    }
                                    if !card.answerImages.isEmpty || card.answerImage != nil {
                                        CardImageCarouselView(
                                            imageSources: card.answerImages.isEmpty ? [card.answerImage].compactMap { $0 } : card.answerImages,
                                            maxHeight: 220,
                                            subject: "Answer"
                                        )
                                        .id("\(card.id)-answer")
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(FlashkrisTheme.Spacing.lg)
                                .background(
                                    Color.accentColor.opacity(0.10),
                                    in: .rect(cornerRadius: FlashkrisTheme.Radius.large)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: FlashkrisTheme.Radius.large)
                                        .stroke(Color.accentColor.opacity(0.35), lineWidth: FlashkrisTheme.Stroke.selected)
                                )
                            } else {
                                Button {
                                    controller.revealCurrentCard()
                                } label: {
                                    Label("Reveal Answer", systemImage: "eye.fill")
                                        .font(.headline.bold())
                                        .frame(maxWidth: .infinity, minHeight: 52)
                                }
                                .buttonStyle(.borderedProminent)
                                .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.medium))
                                .disabled(!controller.canRevealCurrentCard)
                                .keyboardShortcut(.space, modifiers: [])
                            }
                        } else {
                            VStack(spacing: FlashkrisTheme.Spacing.sm) {
                                ForEach(card.choices, id: \.letter) { choice in
                                    if let letter = choice.choiceLetter {
                                        ChoiceOptionButton(
                                            choice: choice,
                                            state: choiceState(for: letter, card: card),
                                            isEnabled: controller.canAnswerCurrentCard,
                                            isSpeakingChoice: controller.activeSpeechHighlight?.target == .choice(letter),
                                            highlightedRange: highlightedRange(for: .choice(letter))
                                        ) {
                                            controller.submitManualAnswer(letter)
                                        }
                                        .keyboardShortcut(KeyEquivalent(Character(letter.rawValue.lowercased())), modifiers: [])
                                    }
                                }

                                if controller.hasRevealedAnswerForCurrentCard {
                                    if let table = card.answerTable {
                                        AnswerTableView(table: table)
                                    }
                                    if !card.answerImages.isEmpty || card.answerImage != nil {
                                        CardImageCarouselView(
                                            imageSources: card.answerImages.isEmpty ? [card.answerImage].compactMap { $0 } : card.answerImages,
                                            maxHeight: 220,
                                            subject: "Answer"
                                        )
                                        .id("\(card.id)-answer")
                                    }
                                }
                            }
                        }
                    } else if controller.phase == .completed {
                        ContentUnavailableView(
                            "Session Complete",
                            systemImage: "checkmark.seal.fill",
                            description: Text("You answered \(controller.sessionAnswered) cards (\(controller.sessionCorrect) correct).")
                        )
                        .padding(.vertical, FlashkrisTheme.Spacing.xxl)
                    }

                    if controller.phase != .completed {
                        if !controller.lastTranscript.isEmpty {
                            Text("Heard: \"\(controller.lastTranscript)\"")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }

                        if !controller.lastFeedback.isEmpty
                            && !(controller.currentCard?.isOpenCard == true && !controller.hasAnsweredCurrentCard) {
                            FeedbackBanner(
                                message: controller.lastFeedback,
                                isCorrect: controller.lastAnswerWasCorrect
                            )
                        }

                        if controller.hasRequestedExplanationForCurrentCard,
                           let explanation = controller.currentCard?.explanation?.trimmingCharacters(in: .whitespacesAndNewlines),
                           !explanation.isEmpty {
                            VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.sm) {
                                Label("Explanation", systemImage: "text.bubble.fill")
                                    .font(.caption.bold())
                                    .foregroundStyle(FlashkrisTheme.Colors.explain)
                                SpeechHighlightedText(
                                    text: explanation,
                                    highlightedRange: highlightedRange(for: .explanation)
                                )
                                .font(.body)
                                .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(FlashkrisTheme.Spacing.lg)
                            .background(
                                FlashkrisTheme.Colors.explain.opacity(0.10),
                                in: .rect(cornerRadius: FlashkrisTheme.Radius.large)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: FlashkrisTheme.Radius.large)
                                    .stroke(FlashkrisTheme.Colors.explain.opacity(0.35), lineWidth: FlashkrisTheme.Stroke.selected)
                            )
                            .id("explanation-section")
                        }
                    }
                }
                .padding(.vertical, FlashkrisTheme.Spacing.xs)
            }
            .accessibilityDefaultFocus($isQuestionFocused, true)
            .onChange(of: controller.currentCard?.id) { _, newID in
                if newID != nil {
                    isQuestionFocused = true
                }
            }
            .onChange(of: controller.hasRequestedExplanationForCurrentCard) { _, isShowing in
                guard isShowing else { return }
                withAnimation(reduceMotion ? nil : .default) {
                    proxy.scrollTo("explanation-section", anchor: .top)
                }
            }
        }
    }

    private func highlightedRange(for target: SpeechHighlightTarget) -> NSRange? {
        guard let highlight = controller.activeSpeechHighlight, highlight.target == target else {
            return nil
        }
        return highlight.utf16Range
    }

    private func choiceState(for letter: ChoiceLetter, card: CardDTO) -> ChoiceVisualState {
        guard controller.lastAnswerWasCorrect != nil else { return .neutral }
        if letter.rawValue == card.correctLetter {
            return .correct
        }
        if controller.selectedLetterForCurrentCard == letter {
            return .wrong
        }
        return .neutral
    }
}
