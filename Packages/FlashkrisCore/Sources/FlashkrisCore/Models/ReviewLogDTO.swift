import Foundation

public struct ReviewLogDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let cardId: String
    public let deckId: String
    public let categoryPath: [String]
    public let reviewedAt: String
    public let selectedLetter: String?
    public let isCorrect: Bool
    public let wasSkipped: Bool
    public let fsrsRating: Int
    public let responseTimeMs: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case cardId = "card_id"
        case deckId = "deck_id"
        case categoryPath = "category_path"
        case reviewedAt = "reviewed_at"
        case selectedLetter = "selected_letter"
        case isCorrect = "is_correct"
        case wasSkipped = "was_skipped"
        case fsrsRating = "fsrs_rating"
        case responseTimeMs = "response_time_ms"
    }

    public init(
        id: String,
        cardId: String,
        deckId: String,
        categoryPath: [String],
        reviewedAt: String,
        selectedLetter: String?,
        isCorrect: Bool,
        wasSkipped: Bool,
        fsrsRating: Int,
        responseTimeMs: Int?
    ) {
        self.id = id
        self.cardId = cardId
        self.deckId = deckId
        self.categoryPath = categoryPath
        self.reviewedAt = reviewedAt
        self.selectedLetter = selectedLetter
        self.isCorrect = isCorrect
        self.wasSkipped = wasSkipped
        self.fsrsRating = fsrsRating
        self.responseTimeMs = responseTimeMs
    }
}
