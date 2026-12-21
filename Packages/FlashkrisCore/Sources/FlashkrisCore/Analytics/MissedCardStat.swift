import Foundation

public struct MissedCardStat: Sendable, Equatable, Identifiable {
    public var id: String { cardId }
    public let cardId: String
    public let missCount: Int
    public let totalAttempts: Int
    public let lastReviewedAt: Date?

    public var accuracyFraction: Double {
        guard totalAttempts > 0 else { return 0 }
        return Double(totalAttempts - missCount) / Double(totalAttempts)
    }

    public var accuracyPercent: Double {
        accuracyFraction * 100.0
    }

    public init(cardId: String, missCount: Int, totalAttempts: Int, lastReviewedAt: Date?) {
        self.cardId = cardId
        self.missCount = missCount
        self.totalAttempts = totalAttempts
        self.lastReviewedAt = lastReviewedAt
    }
}
