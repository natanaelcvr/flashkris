import Foundation
import SwiftData
import FlashkrisCore

@Model
final class CardStateModel {
    @Attribute(.unique) var cardId: String
    var due: String
    var stability: Double
    var difficulty: Double
    var elapsedDays: Double
    var scheduledDays: Double
    var learningSteps: Int
    var reps: Int
    var lapses: Int
    var state: Int
    var lastReview: String?
    var updatedAt: String
    var synced: Bool

    init(from dto: CardStateDTO, synced: Bool = false) {
        self.cardId = dto.cardId
        self.due = dto.due
        self.stability = dto.stability
        self.difficulty = dto.difficulty
        self.elapsedDays = dto.elapsedDays
        self.scheduledDays = dto.scheduledDays
        self.learningSteps = dto.learningSteps
        self.reps = dto.reps
        self.lapses = dto.lapses
        self.state = dto.state
        self.lastReview = dto.lastReview
        self.updatedAt = dto.updatedAt
        self.synced = synced
    }

    func apply(dto: CardStateDTO, synced: Bool) {
        due = dto.due
        stability = dto.stability
        difficulty = dto.difficulty
        elapsedDays = dto.elapsedDays
        scheduledDays = dto.scheduledDays
        learningSteps = dto.learningSteps
        reps = dto.reps
        lapses = dto.lapses
        state = dto.state
        lastReview = dto.lastReview
        updatedAt = dto.updatedAt
        self.synced = synced
    }

    func toDTO() -> CardStateDTO {
        CardStateDTO(
            cardId: cardId,
            due: due,
            stability: stability,
            difficulty: difficulty,
            elapsedDays: elapsedDays,
            scheduledDays: scheduledDays,
            learningSteps: learningSteps,
            reps: reps,
            lapses: lapses,
            state: state,
            lastReview: lastReview,
            updatedAt: updatedAt
        )
    }
}
