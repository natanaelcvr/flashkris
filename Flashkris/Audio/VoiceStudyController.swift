import Foundation
import Observation
import SwiftData
import FlashkrisCore

enum VoiceSessionPhase: String, Sendable {
    case idle = "Ready"
    case readingQuestion = "Reading Question"
    case readingChoices = "Reading Choices"
    case listening = "Listening (A–E)"
    case repeatingChoices = "Repeating Choices"
    case revealing = "Feedback"
    case explaining = "Explanation"
    case paused = "Paused"
    case completed = "Session Complete"
}

/// Orchestrates the hands-free voice study loop:
/// Question -> Choices -> Listen (8s timeout, repeat choices once, then pause without error) ->
/// Validate -> Reveal -> Optional "Explain" -> Daily goal announcement -> Next card.
@MainActor
@Observable
final class VoiceStudyController {
    private(set) var phase: VoiceSessionPhase = .idle
    private(set) var currentCard: CardDTO?
    private(set) var lastTranscript: String = ""
    private(set) var lastFeedback: String = ""
    private(set) var sessionAnswered: Int = 0
    private(set) var sessionCorrect: Int = 0
    private(set) var remainingCount: Int = 0
    private(set) var errorMessage: String?

    private let audioSession = AudioSessionManager()
    private let synthesizer = SpeechSynthesizerService()
    private let recognizer = SpeechRecognizerService()
    private let scheduler = FSRSScheduler()
    private let queueBuilder = StudyQueueBuilder()

    private var queue: [CardDTO] = []
    private var loopTask: Task<Void, Never>?
    private var modelContext: ModelContext?
    private var speechRate: Float = 0.5
    private var voiceIdentifier: String?
    private var dailyGoal: Int = 50
    private var answeredTodayBeforeSession: Int = 0
    private var announcedDailyGoal: Bool = false

    func startSession(
        cards: [CardDTO],
        modelContext: ModelContext,
        settings: UserSettingsModel,
        answeredToday: Int
    ) {
        stopSession()
        guard !cards.isEmpty else {
            errorMessage = "No due or new cards available for this selection."
            return
        }

        self.modelContext = modelContext
        self.queue = cards
        self.remainingCount = cards.count
        self.speechRate = Float(settings.speechRate)
        self.voiceIdentifier = settings.voiceIdentifier
        self.dailyGoal = settings.dailyGoalCards
        self.answeredTodayBeforeSession = answeredToday
        self.announcedDailyGoal = answeredToday >= settings.dailyGoalCards
        self.sessionAnswered = 0
        self.sessionCorrect = 0
        self.errorMessage = nil

        loopTask = Task { @MainActor [weak self] in
            await self?.runLoop()
        }
    }

    func pauseSession() {
        loopTask?.cancel()
        loopTask = nil
        synthesizer.stop()
        recognizer.cancel()
        audioSession.deactivate()
        phase = .paused
    }

    func stopSession() {
        loopTask?.cancel()
        loopTask = nil
        synthesizer.stop()
        recognizer.cancel()
        audioSession.deactivate()
        phase = .idle
        currentCard = nil
    }

    private func runLoop() async {
        let granted = await recognizer.requestPermissions()
        guard granted else {
            errorMessage = "Microphone and Speech Recognition permissions are required."
            phase = .idle
            return
        }

        do {
            try audioSession.activateForStudy()
        } catch {
            errorMessage = "Unable to activate audio session: \(error.localizedDescription)"
            phase = .idle
            return
        }

        defer { audioSession.deactivate() }

        while !Task.isCancelled && !queue.isEmpty {
            let card = queue.removeFirst()
            currentCard = card
            remainingCount = queue.count + 1
            lastTranscript = ""
            lastFeedback = ""

            let shouldContinue = await processCard(card)
            if !shouldContinue || Task.isCancelled {
                phase = .paused
                return
            }
        }

        if !Task.isCancelled {
            phase = .completed
            let accuracy = sessionAnswered > 0 ? Int((Double(sessionCorrect) / Double(sessionAnswered)) * 100) : 0
            await synthesizer.speak(
                "Session complete. You answered \(sessionAnswered) cards with \(accuracy) percent accuracy.",
                rate: speechRate,
                voiceIdentifier: voiceIdentifier
            )
        }
    }

    /// Returns `false` if the user paused or timed out twice.
    private func processCard(_ card: CardDTO) async -> Bool {
        let allowedLetters = Set(card.choices.compactMap(\.choiceLetter))
        var repeatedChoicesOnce = false
        var shouldReadQuestion = true

        while !Task.isCancelled {
            if shouldReadQuestion {
                phase = .readingQuestion
                await synthesizer.speak(card.question, rate: speechRate, voiceIdentifier: voiceIdentifier)
                if Task.isCancelled { return false }
            }

            phase = repeatedChoicesOnce ? .repeatingChoices : .readingChoices
            let choicesSpeech = card.choices.map { "\($0.letter). \($0.text)." }.joined(separator: " ")
            await synthesizer.speak(choicesSpeech, rate: speechRate, voiceIdentifier: voiceIdentifier)
            if Task.isCancelled { return false }

            phase = .listening
            let listenStart = Date()
            let result = await recognizer.listenOnce(allowedLetters: allowedLetters, timeoutSeconds: 8.0) { [weak self] text in
                self?.lastTranscript = text
            }
            if Task.isCancelled { return false }

            switch result {
            case .cancelled:
                return false

            case .timedOut:
                if !repeatedChoicesOnce {
                    repeatedChoicesOnce = true
                    shouldReadQuestion = false
                    continue
                } else {
                    // Second 8s silence -> pause without counting as wrong
                    await synthesizer.speak("Session paused.", rate: speechRate, voiceIdentifier: voiceIdentifier)
                    return false
                }

            case .command(let command, _):
                switch command {
                case .pause:
                    await synthesizer.speak("Session paused.", rate: speechRate, voiceIdentifier: voiceIdentifier)
                    return false

                case .repeatCard:
                    repeatedChoicesOnce = false
                    shouldReadQuestion = true
                    continue

                case .explain:
                    if let explanation = card.explanation, !explanation.isEmpty {
                        phase = .explaining
                        await synthesizer.speak(explanation, rate: speechRate, voiceIdentifier: voiceIdentifier)
                    } else {
                        await synthesizer.speak("No explanation available for this card.", rate: speechRate, voiceIdentifier: voiceIdentifier)
                    }
                    shouldReadQuestion = false
                    continue

                case .skip:
                    let elapsedMs = Int(Date().timeIntervalSince(listenStart) * 1000)
                    let continueAfterReveal = await handleAnswer(
                        card: card,
                        selected: nil,
                        isCorrect: false,
                        wasSkipped: true,
                        responseTimeMs: elapsedMs
                    )
                    return continueAfterReveal

                case .answer(let letter):
                    let elapsedMs = Int(Date().timeIntervalSince(listenStart) * 1000)
                    let isCorrect = letter.rawValue.caseInsensitiveCompare(card.correctLetter) == .orderedSame
                    let continueAfterReveal = await handleAnswer(
                        card: card,
                        selected: letter,
                        isCorrect: isCorrect,
                        wasSkipped: false,
                        responseTimeMs: elapsedMs
                    )
                    return continueAfterReveal
                }
            }
        }

        return false
    }

    private func handleAnswer(
        card: CardDTO,
        selected: ChoiceLetter?,
        isCorrect: Bool,
        wasSkipped: Bool,
        responseTimeMs: Int
    ) async -> Bool {
        phase = .revealing
        sessionAnswered += 1
        if isCorrect {
            sessionCorrect += 1
        } else {
            queue = queueBuilder.requeueWrongCard(card, into: queue, offsetRange: 3...5)
        }

        persistReview(
            card: card,
            selected: selected,
            isCorrect: isCorrect,
            wasSkipped: wasSkipped,
            responseTimeMs: responseTimeMs
        )

        let correctText = card.correctChoice?.text ?? ""
        let feedback: String
        if isCorrect {
            feedback = "Correct! \(card.correctLetter), \(correctText)."
        } else if wasSkipped {
            feedback = "Skipped. The correct answer is \(card.correctLetter), \(correctText)."
        } else {
            feedback = "Wrong. The correct answer is \(card.correctLetter), \(correctText)."
        }
        lastFeedback = feedback
        await synthesizer.speak(feedback, rate: speechRate, voiceIdentifier: voiceIdentifier)
        if Task.isCancelled { return false }

        // Announce daily goal once when crossed
        if !announcedDailyGoal && (answeredTodayBeforeSession + sessionAnswered) >= dailyGoal {
            announcedDailyGoal = true
            await synthesizer.speak("Daily goal reached!", rate: speechRate, voiceIdentifier: voiceIdentifier)
            if Task.isCancelled { return false }
        }

        // Brief 3-second window to say "explain" or "pause" if the card has an explanation
        if let explanation = card.explanation, !explanation.isEmpty {
            let followUp = await recognizer.listenOnce(allowedLetters: [], timeoutSeconds: 3.0) { [weak self] text in
                self?.lastTranscript = text
            }
            if case .command(.pause, _) = followUp {
                await synthesizer.speak("Session paused.", rate: speechRate, voiceIdentifier: voiceIdentifier)
                return false
            }
            if case .command(.explain, _) = followUp {
                phase = .explaining
                await synthesizer.speak(explanation, rate: speechRate, voiceIdentifier: voiceIdentifier)
            }
        }

        return !Task.isCancelled
    }

    private func persistReview(
        card: CardDTO,
        selected: ChoiceLetter?,
        isCorrect: Bool,
        wasSkipped: Bool,
        responseTimeMs: Int
    ) {
        guard let modelContext else { return }
        let now = Date()

        let cardId = card.id
        let descriptor = FetchDescriptor<CardStateModel>(predicate: #Predicate { $0.cardId == cardId })
        let existingState = (try? modelContext.fetch(descriptor))?.first

        guard let fsrsResult = try? scheduler.review(
            cardId: card.id,
            currentState: existingState?.toDTO(),
            isCorrect: isCorrect,
            now: now
        ) else {
            return
        }

        if let existingState {
            existingState.apply(dto: fsrsResult.updatedState, synced: false)
        } else {
            modelContext.insert(CardStateModel(from: fsrsResult.updatedState, synced: false))
        }

        let cardDescriptor = FetchDescriptor<CardModel>(predicate: #Predicate { $0.id == cardId })
        let deckId = (try? modelContext.fetch(cardDescriptor))?.first?.deckId ?? "unknown"

        let logDTO = ReviewLogDTO(
            id: UUID().uuidString,
            cardId: card.id,
            deckId: deckId,
            categoryPath: card.categoryPath,
            reviewedAt: ISO8601.format(now),
            selectedLetter: selected?.rawValue,
            isCorrect: isCorrect,
            wasSkipped: wasSkipped,
            fsrsRating: fsrsResult.rating,
            responseTimeMs: responseTimeMs
        )
        modelContext.insert(ReviewLogModel(from: logDTO, synced: false))
        try? modelContext.save()
    }
}
