import Foundation

public struct CardStateDTO: Codable, Sendable, Equatable {
    public let cardId: String
    public let due: String
    public let stability: Double
    public let difficulty: Double
    public let elapsedDays: Double
    public let scheduledDays: Double
    public let learningSteps: Int
    public let reps: Int
    public let lapses: Int
    public let state: Int
    public let lastReview: String?
    public let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case cardId = "card_id"
        case due
        case stability
        case difficulty
        case elapsedDays = "elapsed_days"
        case scheduledDays = "scheduled_days"
        case learningSteps = "learning_steps"
        case reps
        case lapses
        case state
        case lastReview = "last_review"
        case updatedAt = "updated_at"
    }

    public init(
        cardId: String,
        due: String,
        stability: Double,
        difficulty: Double,
        elapsedDays: Double,
        scheduledDays: Double,
        learningSteps: Int,
        reps: Int,
        lapses: Int,
        state: Int,
        lastReview: String?,
        updatedAt: String
    ) {
        self.cardId = cardId
        self.due = due
        self.stability = stability
        self.difficulty = difficulty
        self.elapsedDays = elapsedDays
        self.scheduledDays = scheduledDays
        self.learningSteps = learningSteps
        self.reps = reps
        self.lapses = lapses
        self.state = state
        self.lastReview = lastReview
        self.updatedAt = updatedAt
    }
}
