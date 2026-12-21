import Foundation
import SwiftData
import FlashkrisCore

@Model
final class ReviewLogModel {
    @Attribute(.unique) var id: String
    var cardId: String
    var deckId: String
    var categoryPathJSON: Data
    var reviewedAt: String
    var selectedLetter: String?
    var isCorrect: Bool
    var wasSkipped: Bool
    var fsrsRating: Int
    var responseTimeMs: Int?
    var synced: Bool

    init(from dto: ReviewLogDTO, synced: Bool = false) {
        self.id = dto.id
        self.cardId = dto.cardId
        self.deckId = dto.deckId
        self.categoryPathJSON = (try? JSONEncoder().encode(dto.categoryPath)) ?? Data("[]".utf8)
        self.reviewedAt = dto.reviewedAt
        self.selectedLetter = dto.selectedLetter
        self.isCorrect = dto.isCorrect
        self.wasSkipped = dto.wasSkipped
        self.fsrsRating = dto.fsrsRating
        self.responseTimeMs = dto.responseTimeMs
        self.synced = synced
    }

    var categoryPath: [String] {
        (try? JSONDecoder().decode([String].self, from: categoryPathJSON)) ?? []
    }

    func toDTO() -> ReviewLogDTO {
        ReviewLogDTO(
            id: id,
            cardId: cardId,
            deckId: deckId,
            categoryPath: categoryPath,
            reviewedAt: reviewedAt,
            selectedLetter: selectedLetter,
            isCorrect: isCorrect,
            wasSkipped: wasSkipped,
            fsrsRating: fsrsRating,
            responseTimeMs: responseTimeMs
        )
    }
}
