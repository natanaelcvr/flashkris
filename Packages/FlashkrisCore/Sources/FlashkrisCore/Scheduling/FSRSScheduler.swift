import Foundation
import FSRS

public struct FSRSUpdateResult: Sendable, Equatable {
    public let updatedState: CardStateDTO
    public let rating: Int

    public init(updatedState: CardStateDTO, rating: Int) {
        self.updatedState = updatedState
        self.rating = rating
    }
}

/// Thin immutable wrapper around swift-fsrs (FSRS-6).
/// Maps correct answers to `.good` (3) and wrong/skipped answers to `.again` (1).
public struct FSRSScheduler: Sendable {
    private let fsrs: FSRS

    public init(parameters: FSRSParameters = FSRSParameters(w: FSRSDefaults.defaultWv6)) {
        self.fsrs = FSRS(parameters: parameters)
    }

    public func review(
        cardId: String,
        currentState: CardStateDTO?,
        isCorrect: Bool,
        now: Date = Date()
    ) throws -> FSRSUpdateResult {
        let rating: Rating = isCorrect ? .good : .again
        let fsrsCard = Self.toFSRSCard(state: currentState, now: now)
        let record = try fsrs.next(card: fsrsCard, now: now, grade: rating)
        let nextState = Self.toDTO(cardId: cardId, card: record.card, updatedAt: now)
        return FSRSUpdateResult(updatedState: nextState, rating: rating.rawValue)
    }

    public static func toFSRSCard(state: CardStateDTO?, now: Date) -> FSRS.Card {
        guard let state else {
            return FSRSDefaults().createEmptyCard(now: now)
        }
        let due = ISO8601.parse(state.due) ?? now
        let lastReview = state.lastReview.flatMap(ISO8601.parse)
        let fsrsState = FSRS.CardState(rawValue: state.state) ?? .new

        return FSRS.Card(
            due: due,
            stability: state.stability,
            difficulty: state.difficulty,
            elapsedDays: state.elapsedDays,
            scheduledDays: state.scheduledDays,
            learningSteps: state.learningSteps,
            reps: state.reps,
            lapses: state.lapses,
            state: fsrsState,
            lastReview: lastReview
        )
    }

    public static func toDTO(cardId: String, card: FSRS.Card, updatedAt: Date) -> CardStateDTO {
        CardStateDTO(
            cardId: cardId,
            due: ISO8601.format(card.due),
            stability: card.stability,
            difficulty: card.difficulty,
            elapsedDays: card.elapsedDays,
            scheduledDays: card.scheduledDays,
            learningSteps: card.learningSteps,
            reps: card.reps,
            lapses: card.lapses,
            state: card.state.rawValue,
            lastReview: card.lastReview.map(ISO8601.format),
            updatedAt: ISO8601.format(updatedAt)
        )
    }
}

public enum ISO8601 {
    public static func format(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    public static func parse(_ string: String) -> Date? {
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFrac.date(from: string) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: string)
    }
}
