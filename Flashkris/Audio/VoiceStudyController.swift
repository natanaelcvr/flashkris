import Foundation
import Observation
import OSLog
import SwiftData
import FlashkrisCore

/// Orchestrates the hands-free voice study loop for both MCQ (A–F) and open flashcards:
/// - MCQ: Question -> Choices -> Listen (8s timeout, repeat once, then pause) -> Feedback -> Repeat / Explain / Next
/// - Open: Question -> Listen ("reveal"/"answer", 8s timeout, repeat once, then pause) -> Short Answer -> Explain / Got It / Missed
/// - Paused: Keeps listening for "resume" or save-and-exit ("stop" / "exit" / "close") while half-duplex idle.
@MainActor
@Observable
final class VoiceStudyController {
    private static let logger = Logger(subsystem: "com.natanaelcvr.flashkris", category: "VoiceStudyController")

    private(set) var phase: VoiceSessionPhase = .idle
    private(set) var currentCard: CardDTO?
    private(set) var lastTranscript: String = ""
    private(set) var lastFeedback: String = ""
    private(set) var selectedLetterForCurrentCard: ChoiceLetter?
    private(set) var lastAnswerWasCorrect: Bool?
    private(set) var hasRevealedAnswerForCurrentCard: Bool = false
    private(set) var hasRequestedExplanationForCurrentCard: Bool = false
    private(set) var hasAnsweredCurrentCard: Bool = false
    private(set) var canAdvanceToNextCard: Bool = false
    private(set) var sessionAnswered: Int = 0
    private(set) var sessionCorrect: Int = 0
    private(set) var remainingCount: Int = 0
    private(set) var dailyGoalTarget: Int = 50
    private(set) var micInputLevel: Float = 0
    private(set) var isListeningWhilePaused: Bool = false
    private(set) var activeSpeechHighlight: ActiveSpeechHighlight?
    private(set) var errorMessage: String?

    var totalAnsweredToday: Int { answeredTodayBeforeSession + sessionAnswered }
    var canResume: Bool { (phase == .paused || phase == .interrupted) && !queue.isEmpty }
    var canAnswerCurrentCard: Bool { currentCard != nil && phase.isAnsweringWindow }
    var canRevealCurrentCard: Bool {
        guard let card = currentCard else { return false }
        return card.isOpenCard && !hasRevealedAnswerForCurrentCard && phase.isAnsweringWindow
    }
    var canGradeOpenCard: Bool {
        guard let card = currentCard else { return false }
        return card.isOpenCard && hasRevealedAnswerForCurrentCard && !hasAnsweredCurrentCard && phase.isActiveLoop
    }
    var canRepeatCurrentCard: Bool {
        currentCard != nil && (canAnswerCurrentCard || canGradeOpenCard || canAdvanceToNextCard)
    }
    var canExplainCurrentCard: Bool {
        hasRevealedAnswerForCurrentCard
            && hasExplanationForCurrentCard
            && phase != .explaining
            && phase.isActiveLoop
            && (canAdvanceToNextCard || canGradeOpenCard)
    }
    var hasExplanationForCurrentCard: Bool {
        guard let explanation = currentCard?.explanation else { return false }
        return !explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ObservationIgnored var onSessionDidPauseOrFinish: (@MainActor () -> Void)?
    @ObservationIgnored var onSessionShouldClose: (@MainActor () -> Void)?

    private let audioSession: any AudioSessionManaging
    @ObservationIgnored private let synthesizer: any SpeechSynthesizing
    @ObservationIgnored private let recognizer: any SpeechRecognizing
    @ObservationIgnored private let scheduler = FSRSScheduler()
    @ObservationIgnored private let queueBuilder = StudyQueueBuilder()

    @ObservationIgnored private var queue: [CardDTO] = []
    @ObservationIgnored private var loopTask: Task<Void, Never>?
    @ObservationIgnored private var pauseListenTask: Task<Void, Never>?
    @ObservationIgnored private var loopGeneration: Int = 0
    @ObservationIgnored private var modelContext: ModelContext?
    @ObservationIgnored private var speechRate: Float = 0.5
    @ObservationIgnored private var voiceIdentifier: String?
    @ObservationIgnored private var answeredTodayBeforeSession: Int = 0
    @ObservationIgnored private var announcedDailyGoal: Bool = false
    @ObservationIgnored private var currentCardAnswered: Bool = false
    @ObservationIgnored private var pausedByInterruption: Bool = false
    @ObservationIgnored private var pendingManualCommand: VoiceCommand?
    @ObservationIgnored private var manualWaitContinuation: CheckedContinuation<VoiceCommand?, Never>?
    @ObservationIgnored private var voiceInputAvailable: Bool = false
    @ObservationIgnored private var currentCardStartedAt: Date = .now

    init(
        audioSession: any AudioSessionManaging = AudioSessionManager(),
        synthesizer: any SpeechSynthesizing = SpeechSynthesizerService(),
        recognizer: any SpeechRecognizing = SpeechRecognizerService()
    ) {
        self.audioSession = audioSession
        self.synthesizer = synthesizer
        self.recognizer = recognizer
        wireAudioCallbacks()
    }

    func startSession(
        cards: [CardDTO],
        modelContext: ModelContext,
        settings: UserSettingsModel,
        answeredToday: Int
    ) {
        stopSession(notifySync: false)
        guard !cards.isEmpty else {
            errorMessage = "No due or new cards available for this selection."
            return
        }

        self.modelContext = modelContext
        self.queue = cards
        self.remainingCount = cards.count
        self.speechRate = Float(settings.speechRate)
        self.voiceIdentifier = settings.voiceIdentifier
        self.dailyGoalTarget = settings.dailyGoalCards
        self.answeredTodayBeforeSession = answeredToday
        self.announcedDailyGoal = answeredToday >= settings.dailyGoalCards
        self.sessionAnswered = 0
        self.sessionCorrect = 0
        self.lastTranscript = ""
        self.lastFeedback = ""
        self.selectedLetterForCurrentCard = nil
        self.lastAnswerWasCorrect = nil
        self.hasRevealedAnswerForCurrentCard = false
        self.hasRequestedExplanationForCurrentCard = false
        self.hasAnsweredCurrentCard = false
        self.canAdvanceToNextCard = false
        self.currentCardAnswered = false
        self.pausedByInterruption = false
        self.pendingManualCommand = nil
        self.activeSpeechHighlight = nil
        self.errorMessage = nil

        launchLoop()
    }

    func pauseSession() {
        pausedByInterruption = false
        pauseInternal(targetPhase: .paused, notifySync: true, keepListeningForResume: true)
    }

    func resumeSession() {
        guard phase == .paused || phase == .interrupted else { return }
        stopPausedListener()
        pausedByInterruption = false
        pendingManualCommand = nil
        errorMessage = nil
        if queue.isEmpty {
            markCompletedAndClearCard()
            onSessionDidPauseOrFinish?()
            return
        }
        launchLoop()
    }

    func stopSession(notifySync: Bool = true) {
        loopGeneration &+= 1
        stopPausedListener()
        pausedByInterruption = false
        pendingManualCommand = nil
        resumeManualWait(with: nil)
        loopTask?.cancel()
        loopTask = nil
        synthesizer.stop()
        recognizer.cancel()
        audioSession.deactivate()
        queue = []
        remainingCount = 0
        micInputLevel = 0
        activeSpeechHighlight = nil
        phase = .idle
        currentCard = nil
        selectedLetterForCurrentCard = nil
        lastAnswerWasCorrect = nil
        lastTranscript = ""
        lastFeedback = ""
        hasRevealedAnswerForCurrentCard = false
        hasRequestedExplanationForCurrentCard = false
        hasAnsweredCurrentCard = false
        canAdvanceToNextCard = false
        currentCardAnswered = false
        if notifySync {
            onSessionDidPauseOrFinish?()
        }
    }

    // MARK: - Manual Controls

    func submitManualAnswer(_ letter: ChoiceLetter) {
        guard canAnswerCurrentCard, let card = currentCard, !card.isOpenCard else { return }
        let allowed = Set(card.choices.compactMap(\.choiceLetter))
        guard allowed.contains(letter) else { return }
        enqueueManualCommand(.answer(letter))
    }

    func revealCurrentCard() {
        guard canRevealCurrentCard else { return }
        enqueueManualCommand(.reveal)
    }

    func submitOpenCardGrade(isCorrect: Bool) {
        guard canGradeOpenCard else { return }
        enqueueManualCommand(isCorrect ? .markCorrect : .markWrong)
    }

    func repeatCurrentCard() {
        guard canRepeatCurrentCard else { return }
        enqueueManualCommand(.repeatCard)
    }

    func skipCurrentCard() {
        guard canAnswerCurrentCard else { return }
        enqueueManualCommand(.skip)
    }

    func explainCurrentCard() {
        guard canExplainCurrentCard else { return }
        enqueueManualCommand(.explain)
    }

    func nextCard() {
        guard canAdvanceToNextCard, phase.isActiveLoop else { return }
        enqueueManualCommand(.next)
    }

    // MARK: - Private Loop & Audio Interruption Handling

    private func wireAudioCallbacks() {
        audioSession.onInterruptionBegan = { [weak self] in
            self?.handleInterruptionBegan()
        }
        audioSession.onInterruptionEnded = { [weak self] shouldResume in
            self?.handleInterruptionEnded(shouldResume: shouldResume)
        }
        audioSession.onRouteDisconnected = { [weak self] in
            self?.handleRouteDisconnected()
        }
    }

    private func handleInterruptionBegan() {
        guard loopTask != nil || pauseListenTask != nil, phase.isActiveLoop || phase == .paused else { return }
        pausedByInterruption = true
        lastFeedback = "Audio interrupted — will resume automatically."
        pauseInternal(targetPhase: .interrupted, notifySync: false, keepListeningForResume: false)
    }

    private func handleInterruptionEnded(shouldResume: Bool) {
        guard pausedByInterruption else { return }
        pausedByInterruption = false
        if shouldResume && !queue.isEmpty {
            lastFeedback = ""
            resumeSession()
        } else {
            phase = .paused
            lastFeedback = "Session paused after audio interruption."
            onSessionDidPauseOrFinish?()
        }
    }

    private func handleRouteDisconnected() {
        guard loopTask != nil || pauseListenTask != nil || phase == .interrupted else { return }
        pausedByInterruption = false
        lastFeedback = "Audio device disconnected — session paused."
        pauseInternal(targetPhase: .paused, notifySync: true, keepListeningForResume: false)
    }

    private func pauseInternal(
        targetPhase: VoiceSessionPhase,
        notifySync: Bool,
        keepListeningForResume: Bool
    ) {
        loopGeneration &+= 1
        stopPausedListener()
        pendingManualCommand = nil
        resumeManualWait(with: nil)
        loopTask?.cancel()
        loopTask = nil
        synthesizer.stop()
        recognizer.cancel()

        if let card = currentCard, !currentCardAnswered {
            if queue.first?.id != card.id {
                queue.insert(card, at: 0)
            }
        }
        remainingCount = queue.count
        micInputLevel = 0
        activeSpeechHighlight = nil

        if targetPhase == .paused && queue.isEmpty {
            audioSession.deactivate()
            markCompletedAndClearCard()
        } else {
            phase = targetPhase
            if keepListeningForResume && targetPhase == .paused && voiceInputAvailable && !queue.isEmpty {
                launchPausedListener()
            } else {
                audioSession.deactivate()
            }
        }

        if notifySync {
            onSessionDidPauseOrFinish?()
        }
    }

    private func stopPausedListener() {
        pauseListenTask?.cancel()
        pauseListenTask = nil
        isListeningWhilePaused = false
        micInputLevel = 0
    }

    /// Keeps listening in `.paused` mode for `"resume"` or save-and-exit (`"stop"`, `"exit"`, `"close"`).
    /// Respects half-duplex mic discipline: only runs after TTS has stopped and the main loop is paused.
    private func launchPausedListener() {
        stopPausedListener()
        let generation = loopGeneration
        isListeningWhilePaused = true

        pauseListenTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.loopGeneration == generation {
                    self.isListeningWhilePaused = false
                    self.micInputLevel = 0
                    self.pauseListenTask = nil
                }
            }

            do {
                try await self.audioSession.activateForStudy()
            } catch {
                Self.logger.warning("Could not keep audio session active while paused: \(error.localizedDescription, privacy: .public)")
                return
            }

            while !Task.isCancelled && self.loopGeneration == generation && self.phase == .paused && !self.queue.isEmpty {
                let result = await self.recognizer.listenOnce(
                    mode: .paused,
                    timeoutSeconds: 15.0,
                    onTranscriptUpdate: { [weak self] text in
                        self?.lastTranscript = text
                    },
                    onAudioLevelUpdate: { [weak self] level in
                        self?.micInputLevel = level
                    }
                )
                self.micInputLevel = 0
                guard !Task.isCancelled, self.loopGeneration == generation, self.phase == .paused else {
                    return
                }

                switch result {
                case .command(.resume, _):
                    self.resumeSession()
                    return
                case .command(.stop, _):
                    self.isListeningWhilePaused = false
                    await self.speakNormalized("Session stopped and saved.")
                    guard self.loopGeneration == generation else { return }
                    self.stopSession(notifySync: true)
                    self.onSessionShouldClose?()
                    return
                case .timedOut:
                    continue
                case .cancelled, .unavailable, .command:
                    return
                }
            }
        }
    }

    private func markCompletedAndClearCard() {
        currentCard = nil
        selectedLetterForCurrentCard = nil
        lastAnswerWasCorrect = nil
        lastTranscript = ""
        lastFeedback = ""
        hasRevealedAnswerForCurrentCard = false
        hasRequestedExplanationForCurrentCard = false
        hasAnsweredCurrentCard = false
        canAdvanceToNextCard = false
        currentCardAnswered = false
        remainingCount = 0
        micInputLevel = 0
        activeSpeechHighlight = nil
        isListeningWhilePaused = false
        phase = .completed
    }

    private func enqueueManualCommand(_ command: VoiceCommand) {
        if let cont = manualWaitContinuation {
            manualWaitContinuation = nil
            cont.resume(returning: command)
            return
        }
        pendingManualCommand = command
        synthesizer.stop()
        recognizer.cancel()
    }

    private func resumeManualWait(with command: VoiceCommand?) {
        let cont = manualWaitContinuation
        manualWaitContinuation = nil
        cont?.resume(returning: command)
    }

    private func waitForManualCommand() async -> VoiceCommand? {
        if let pending = takePendingManualCommand() {
            return pending
        }
        return await withCheckedContinuation { continuation in
            self.manualWaitContinuation = continuation
        }
    }

    private func takePendingManualCommand() -> VoiceCommand? {
        let cmd = pendingManualCommand
        pendingManualCommand = nil
        return cmd
    }

    private func launchLoop() {
        stopPausedListener()
        loopGeneration &+= 1
        let generation = loopGeneration
        loopTask?.cancel()
        loopTask = Task { @MainActor [weak self] in
            await self?.runLoop(generation: generation)
        }
    }

    private func speakNormalized(
        _ rawText: String,
        highlightTarget: SpeechHighlightTarget? = nil,
        spokenPrefix: String = ""
    ) async {
        guard let highlightTarget else {
            let spoken = SpeechTextNormalizer.normalize(spokenPrefix + rawText)
            await synthesizer.speak(spoken, rate: speechRate, voiceIdentifier: voiceIdentifier)
            return
        }

        let normalized = SpeechTextNormalizer.normalizeWithMapping(rawText)
        let prefixNormalized = spokenPrefix.isEmpty ? "" : spokenPrefix
        let fullSpoken = prefixNormalized + normalized.spokenText
        let prefixUTF16Length = (prefixNormalized as NSString).length
        let bodyUTF16Length = (normalized.spokenText as NSString).length

        defer { activeSpeechHighlight = nil }
        await synthesizer.speak(
            fullSpoken,
            rate: speechRate,
            voiceIdentifier: voiceIdentifier
        ) { [weak self] spokenRange in
            guard let self else { return }
            let adjustedStart = spokenRange.location - prefixUTF16Length
            if adjustedStart >= 0, adjustedStart < bodyUTF16Length {
                let clampedLen = min(spokenRange.length, bodyUTF16Length - adjustedStart)
                let localRange = NSRange(location: adjustedStart, length: clampedLen)
                let mapped = normalized.originalRange(forSpokenRange: localRange)
                self.activeSpeechHighlight = ActiveSpeechHighlight(target: highlightTarget, utf16Range: mapped)
            } else if prefixUTF16Length > 0 {
                self.activeSpeechHighlight = ActiveSpeechHighlight(target: highlightTarget, utf16Range: nil)
            }
        }
    }

    private func speakChoices(_ choices: [ChoiceDTO]) async {
        defer { activeSpeechHighlight = nil }
        for choice in choices {
            if Task.isCancelled || pendingManualCommand != nil { return }
            guard let letter = choice.choiceLetter else { continue }
            let prefix = "\(letter.rawValue). "
            let normalized = SpeechTextNormalizer.normalizeWithMapping(choice.text)
            let fullSpoken = prefix + normalized.spokenText + "."
            let prefixUTF16Length = (prefix as NSString).length
            let bodyUTF16Length = (normalized.spokenText as NSString).length

            await synthesizer.speak(
                fullSpoken,
                rate: speechRate,
                voiceIdentifier: voiceIdentifier
            ) { [weak self] spokenRange in
                guard let self else { return }
                let adjustedStart = spokenRange.location - prefixUTF16Length
                if adjustedStart >= 0, adjustedStart < bodyUTF16Length {
                    let clampedLen = min(spokenRange.length, bodyUTF16Length - adjustedStart)
                    let localRange = NSRange(location: adjustedStart, length: clampedLen)
                    let mapped = normalized.originalRange(forSpokenRange: localRange)
                    self.activeSpeechHighlight = ActiveSpeechHighlight(
                        target: .choice(letter),
                        utf16Range: mapped
                    )
                } else {
                    self.activeSpeechHighlight = ActiveSpeechHighlight(
                        target: .choice(letter),
                        utf16Range: nil
                    )
                }
            }
        }
    }

    private func presentAndSpeakExplanation(for card: CardDTO) async {
        if let explanation = card.explanation?.trimmingCharacters(in: .whitespacesAndNewlines),
           !explanation.isEmpty {
            hasRequestedExplanationForCurrentCard = true
            phase = .explaining
            await speakNormalized(explanation, highlightTarget: .explanation)
        } else {
            await speakNormalized("No explanation available for this card.")
        }
    }

    private func runLoop(generation: Int) async {
        voiceInputAvailable = await recognizer.requestPermissions()
        guard !Task.isCancelled, generation == loopGeneration else { return }

        do {
            try await audioSession.activateForStudy()
        } catch {
            Self.logger.warning("AVAudioSession activation failed: \(error.localizedDescription, privacy: .public)")
            voiceInputAvailable = false
            lastFeedback = "Audio session unavailable — touch controls remain active."
        }

        defer {
            if generation == loopGeneration {
                resumeManualWait(with: nil)
                if phase != .paused || !isListeningWhilePaused {
                    audioSession.deactivate()
                }
                loopTask = nil
            }
        }

        while !Task.isCancelled && !queue.isEmpty {
            let card = queue.removeFirst()
            currentCard = card
            currentCardAnswered = false
            hasRevealedAnswerForCurrentCard = false
            hasRequestedExplanationForCurrentCard = false
            hasAnsweredCurrentCard = false
            canAdvanceToNextCard = false
            currentCardStartedAt = .now
            selectedLetterForCurrentCard = nil
            lastAnswerWasCorrect = nil
            remainingCount = queue.count + 1
            lastTranscript = ""
            lastFeedback = ""
            activeSpeechHighlight = nil

            let outcome = await processCard(card)
            guard generation == loopGeneration else { return }
            switch outcome {
            case .continueSession:
                continue
            case .pauseSession:
                if !currentCardAnswered, queue.first?.id != card.id {
                    queue.insert(card, at: 0)
                }
                remainingCount = queue.count
                micInputLevel = 0
                if queue.isEmpty {
                    markCompletedAndClearCard()
                } else {
                    phase = .paused
                    if voiceInputAvailable {
                        launchPausedListener()
                    }
                }
                onSessionDidPauseOrFinish?()
                return
            case .stopSession:
                stopSession(notifySync: true)
                onSessionShouldClose?()
                return
            case .cancelled:
                return
            }
        }

        if !Task.isCancelled && generation == loopGeneration {
            markCompletedAndClearCard()
            let accuracy = sessionAnswered > 0 ? Int((Double(sessionCorrect) / Double(sessionAnswered)) * 100) : 0
            await speakNormalized(
                "Session complete. You answered \(sessionAnswered) cards with \(accuracy) percent accuracy."
            )
            if generation == loopGeneration {
                onSessionDidPauseOrFinish?()
            }
        }
    }

    private enum CardOutcome {
        case continueSession
        case pauseSession
        case stopSession
        case cancelled
    }

    private func processCard(_ card: CardDTO) async -> CardOutcome {
        let allowedLetters = Set(card.choices.compactMap(\.choiceLetter))
        let listenMode: VoiceListenMode = card.isOpenCard ? .openPreReveal : .mcq(allowedLetters: allowedLetters)
        var repeatedPromptOnce = false
        var shouldReadQuestion = true

        while !Task.isCancelled {
            if let manual = takePendingManualCommand() {
                if let resolved = await handleCommand(
                    manual,
                    card: card,
                    listenStart: currentCardStartedAt,
                    repeatedPromptOnce: &repeatedPromptOnce,
                    shouldReadQuestion: &shouldReadQuestion
                ) {
                    return resolved
                }
                continue
            }

            if shouldReadQuestion {
                phase = .readingQuestion
                await speakNormalized(card.question, highlightTarget: .question)
                if Task.isCancelled { return .cancelled }
                if let manual = takePendingManualCommand() {
                    if let resolved = await handleCommand(
                        manual,
                        card: card,
                        listenStart: currentCardStartedAt,
                        repeatedPromptOnce: &repeatedPromptOnce,
                        shouldReadQuestion: &shouldReadQuestion
                    ) {
                        return resolved
                    }
                    continue
                }
            }

            if !card.isOpenCard {
                phase = repeatedPromptOnce ? .repeatingChoices : .readingChoices
                await speakChoices(card.choices)
                if Task.isCancelled { return .cancelled }
                if let manual = takePendingManualCommand() {
                    if let resolved = await handleCommand(
                        manual,
                        card: card,
                        listenStart: currentCardStartedAt,
                        repeatedPromptOnce: &repeatedPromptOnce,
                        shouldReadQuestion: &shouldReadQuestion
                    ) {
                        return resolved
                    }
                    continue
                }
            }

            phase = .listening
            let listenStart = Date.now
            let result: SpeechListenResult
            if voiceInputAvailable {
                result = await recognizer.listenOnce(
                    mode: listenMode,
                    timeoutSeconds: 8.0,
                    onTranscriptUpdate: { [weak self] text in
                        self?.lastTranscript = text
                    },
                    onAudioLevelUpdate: { [weak self] level in
                        self?.micInputLevel = level
                    }
                )
                micInputLevel = 0
            } else {
                result = .unavailable
            }
            if Task.isCancelled { return .cancelled }

            if let manual = takePendingManualCommand() {
                if let resolved = await handleCommand(
                    manual,
                    card: card,
                    listenStart: listenStart,
                    repeatedPromptOnce: &repeatedPromptOnce,
                    shouldReadQuestion: &shouldReadQuestion
                ) {
                    return resolved
                }
                continue
            }

            switch result {
            case .cancelled:
                return .cancelled

            case .unavailable:
                if lastFeedback.isEmpty {
                    let hint: String
                    if card.isOpenCard {
                        hint = "tap Reveal when ready."
                    } else {
                        let letters = card.choices.map(\.letter).joined(separator: ", ")
                        hint = "tap \(letters) to answer."
                    }
                    if let reason = recognizer.lastUnavailableReason {
                        lastFeedback = "\(reason) — \(hint)"
                    } else {
                        lastFeedback = "Voice input unavailable — \(hint)"
                    }
                }
                guard let manual = await waitForManualCommand(), !Task.isCancelled else {
                    return .cancelled
                }
                if let resolved = await handleCommand(
                    manual,
                    card: card,
                    listenStart: listenStart,
                    repeatedPromptOnce: &repeatedPromptOnce,
                    shouldReadQuestion: &shouldReadQuestion
                ) {
                    return resolved
                }

            case .timedOut:
                if !repeatedPromptOnce {
                    repeatedPromptOnce = true
                    shouldReadQuestion = card.isOpenCard
                    continue
                } else {
                    // Second 8s silence -> pause without counting as wrong
                    await speakNormalized("Session paused.")
                    return .pauseSession
                }

            case .command(let command, _):
                if let resolved = await handleCommand(
                    command,
                    card: card,
                    listenStart: listenStart,
                    repeatedPromptOnce: &repeatedPromptOnce,
                    shouldReadQuestion: &shouldReadQuestion
                ) {
                    return resolved
                }
            }
        }

        return .cancelled
    }

    /// Returns `nil` to stay on the current card loop, or a `CardOutcome` to finish/pause the card.
    private func handleCommand(
        _ command: VoiceCommand,
        card: CardDTO,
        listenStart: Date,
        repeatedPromptOnce: inout Bool,
        shouldReadQuestion: inout Bool
    ) async -> CardOutcome? {
        switch command {
        case .pause:
            await speakNormalized("Session paused.")
            return .pauseSession

        case .stop:
            await speakNormalized("Session stopped and saved.")
            return .stopSession

        case .repeatCard:
            repeatedPromptOnce = false
            shouldReadQuestion = true
            return nil

        case .explain:
            await presentAndSpeakExplanation(for: card)
            if Task.isCancelled { return .cancelled }
            shouldReadQuestion = false
            return nil

        case .reveal:
            guard card.isOpenCard else { return nil }
            hasRevealedAnswerForCurrentCard = true
            phase = .revealing
            let shortAnswer = card.resolvedShortAnswer
            lastFeedback = shortAnswer
            await speakNormalized(shortAnswer, highlightTarget: .openAnswer)
            if Task.isCancelled { return .cancelled }
            return await waitForOpenGrade(card: card, listenStart: listenStart)

        case .skip:
            let elapsedMs = max(0, Int(Date.now.timeIntervalSince(listenStart) * 1000))
            return await handleAnswer(
                card: card,
                selected: nil,
                isCorrect: false,
                wasSkipped: true,
                responseTimeMs: elapsedMs
            )

        case .answer(let letter):
            guard !card.isOpenCard, let correctLetter = card.correctLetter else { return nil }
            let elapsedMs = max(0, Int(Date.now.timeIntervalSince(listenStart) * 1000))
            let isCorrect = letter.rawValue.caseInsensitiveCompare(correctLetter) == .orderedSame
            return await handleAnswer(
                card: card,
                selected: letter,
                isCorrect: isCorrect,
                wasSkipped: false,
                responseTimeMs: elapsedMs
            )

        case .markCorrect, .markWrong, .next, .resume:
            return nil
        }
    }

    private func waitForOpenGrade(card: CardDTO, listenStart: Date) async -> CardOutcome {
        while !Task.isCancelled {
            phase = .awaitingGrade

            let command: VoiceCommand
            if let manual = takePendingManualCommand() {
                command = manual
            } else if voiceInputAvailable {
                let result = await recognizer.listenOnce(
                    mode: .openGrading,
                    timeoutSeconds: 15.0,
                    onTranscriptUpdate: { [weak self] text in
                        self?.lastTranscript = text
                    },
                    onAudioLevelUpdate: { [weak self] level in
                        self?.micInputLevel = level
                    }
                )
                micInputLevel = 0
                if Task.isCancelled { return .cancelled }

                if let manual = takePendingManualCommand() {
                    command = manual
                } else {
                    switch result {
                    case .cancelled:
                        return .cancelled
                    case .timedOut:
                        continue
                    case .unavailable:
                        guard let manual = await waitForManualCommand(), !Task.isCancelled else {
                            return .cancelled
                        }
                        command = manual
                    case .command(let spoken, _):
                        command = spoken
                    }
                }
            } else {
                guard let manual = await waitForManualCommand(), !Task.isCancelled else {
                    return .cancelled
                }
                command = manual
            }

            switch command {
            case .markCorrect, .markWrong:
                let isCorrect = (command == .markCorrect)
                let elapsedMs = max(0, Int(Date.now.timeIntervalSince(listenStart) * 1000))
                recordOpenGrade(card: card, isCorrect: isCorrect, responseTimeMs: elapsedMs)
                if !announcedDailyGoal && (answeredTodayBeforeSession + sessionAnswered) >= dailyGoalTarget {
                    announcedDailyGoal = true
                    await speakNormalized("Daily goal reached!")
                    if Task.isCancelled { return .cancelled }
                }
                return .continueSession

            case .explain:
                await presentAndSpeakExplanation(for: card)
                if Task.isCancelled { return .cancelled }
                continue

            case .repeatCard:
                phase = .revealing
                await speakNormalized(card.resolvedShortAnswer, highlightTarget: .openAnswer)
                if Task.isCancelled { return .cancelled }
                continue

            case .pause:
                await speakNormalized("Session paused.")
                return .pauseSession

            case .stop:
                await speakNormalized("Session stopped and saved.")
                return .stopSession

            case .answer, .reveal, .skip, .next, .resume:
                continue
            }
        }

        return .cancelled
    }

    private func recordOpenGrade(card: CardDTO, isCorrect: Bool, responseTimeMs: Int) {
        currentCardAnswered = true
        hasAnsweredCurrentCard = true
        lastAnswerWasCorrect = isCorrect
        sessionAnswered += 1
        if isCorrect {
            sessionCorrect += 1
        } else {
            queue = queueBuilder.requeueWrongCard(card, into: queue, offsetRange: 3...5)
        }
        remainingCount = queue.count

        persistReview(
            card: card,
            selected: nil,
            isCorrect: isCorrect,
            wasSkipped: false,
            responseTimeMs: responseTimeMs
        )
    }

    private func handleAnswer(
        card: CardDTO,
        selected: ChoiceLetter?,
        isCorrect: Bool,
        wasSkipped: Bool,
        responseTimeMs: Int
    ) async -> CardOutcome {
        phase = .revealing
        hasRevealedAnswerForCurrentCard = true
        currentCardAnswered = true
        hasAnsweredCurrentCard = true
        canAdvanceToNextCard = false
        selectedLetterForCurrentCard = selected
        lastAnswerWasCorrect = isCorrect
        sessionAnswered += 1
        if isCorrect {
            sessionCorrect += 1
        } else {
            queue = queueBuilder.requeueWrongCard(card, into: queue, offsetRange: 3...5)
        }
        remainingCount = queue.count

        persistReview(
            card: card,
            selected: selected,
            isCorrect: isCorrect,
            wasSkipped: wasSkipped,
            responseTimeMs: responseTimeMs
        )

        let feedback: String
        if card.isOpenCard {
            feedback = "Skipped. The answer is \(card.resolvedShortAnswer)"
            lastFeedback = feedback
            await speakNormalized(
                card.resolvedShortAnswer,
                highlightTarget: .openAnswer,
                spokenPrefix: "Skipped. The answer is "
            )
        } else {
            let letter = card.correctLetter ?? ""
            let correctText = card.correctChoice?.text ?? ""
            let prefix: String
            if isCorrect {
                prefix = "Correct! \(letter), "
            } else if wasSkipped {
                prefix = "Skipped. The correct answer is \(letter), "
            } else {
                prefix = "Wrong. The correct answer is \(letter), "
            }
            feedback = "\(prefix)\(correctText)."
            lastFeedback = feedback
            if let correctChoiceLetter = card.correctChoice?.choiceLetter {
                await speakNormalized(
                    correctText,
                    highlightTarget: .choice(correctChoiceLetter),
                    spokenPrefix: prefix
                )
            } else {
                await speakNormalized(feedback)
            }
        }
        if Task.isCancelled { return .cancelled }

        // Announce daily goal once when crossed
        if !announcedDailyGoal && (answeredTodayBeforeSession + sessionAnswered) >= dailyGoalTarget {
            announcedDailyGoal = true
            await speakNormalized("Daily goal reached!")
            if Task.isCancelled { return .cancelled }
        }

        // Answer reading is finished: enable Next and wait explicitly for "repeat", "explain", or "next".
        canAdvanceToNextCard = true
        return await waitForExplainOrNext(card: card)
    }

    private func waitForExplainOrNext(card: CardDTO) async -> CardOutcome {
        while !Task.isCancelled {
            phase = .awaitingNext

            let command: VoiceCommand
            if let manual = takePendingManualCommand() {
                command = manual
            } else if voiceInputAvailable {
                let result = await recognizer.listenOnce(
                    mode: .postAnswer,
                    timeoutSeconds: 15.0,
                    onTranscriptUpdate: { [weak self] text in
                        self?.lastTranscript = text
                    },
                    onAudioLevelUpdate: { [weak self] level in
                        self?.micInputLevel = level
                    }
                )
                micInputLevel = 0
                if Task.isCancelled { return .cancelled }

                if let manual = takePendingManualCommand() {
                    command = manual
                } else {
                    switch result {
                    case .cancelled:
                        return .cancelled
                    case .timedOut:
                        // Stay on this card until the user explicitly says or taps "repeat", "explain", "next", or "pause".
                        continue
                    case .unavailable:
                        guard let manual = await waitForManualCommand(), !Task.isCancelled else {
                            return .cancelled
                        }
                        command = manual
                    case .command(let spoken, _):
                        command = spoken
                    }
                }
            } else {
                guard let manual = await waitForManualCommand(), !Task.isCancelled else {
                    return .cancelled
                }
                command = manual
            }

            switch command {
            case .next:
                return .continueSession

            case .repeatCard:
                let repeatText = lastFeedback.isEmpty ? card.resolvedShortAnswer : lastFeedback
                if !repeatText.isEmpty {
                    phase = .revealing
                    await speakNormalized(repeatText)
                    if Task.isCancelled { return .cancelled }
                }
                continue

            case .explain:
                await presentAndSpeakExplanation(for: card)
                if Task.isCancelled { return .cancelled }

                if let manual = takePendingManualCommand() {
                    if manual == .next { return .continueSession }
                    if manual == .pause {
                        await speakNormalized("Session paused.")
                        return .pauseSession
                    }
                    if manual == .stop {
                        await speakNormalized("Session stopped and saved.")
                        return .stopSession
                    }
                }
                continue

            case .pause:
                await speakNormalized("Session paused.")
                return .pauseSession

            case .stop:
                await speakNormalized("Session stopped and saved.")
                return .stopSession

            case .answer, .reveal, .markCorrect, .markWrong, .skip, .resume:
                continue
            }
        }

        return .cancelled
    }

    private func persistReview(
        card: CardDTO,
        selected: ChoiceLetter?,
        isCorrect: Bool,
        wasSkipped: Bool,
        responseTimeMs: Int
    ) {
        guard let modelContext else { return }
        let now = Date.now

        let cardId = card.id
        let descriptor = FetchDescriptor<CardStateModel>(predicate: #Predicate { $0.cardId == cardId })
        let existingState = (try? modelContext.fetch(descriptor))?.first

        let fsrsResult: FSRSUpdateResult
        do {
            fsrsResult = try scheduler.review(
                cardId: card.id,
                currentState: existingState?.toDTO(),
                isCorrect: isCorrect,
                now: now
            )
        } catch {
            Self.logger.error("FSRS scheduling failed for card \(card.id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            errorMessage = "Could not update schedule for this card."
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

        do {
            try modelContext.save()
        } catch {
            Self.logger.error("Failed to save review log: \(error.localizedDescription, privacy: .public)")
            errorMessage = "Could not save review progress locally."
        }
    }
}
