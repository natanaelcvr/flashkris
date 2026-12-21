import Foundation
import Observation
import FlashkrisCore

/// Computes and caches 30-day analytics outside `ReportsView.body` so UI interactions (e.g. chart metric switch) stay instant.
@MainActor
@Observable
final class ReportsViewModel {
    private(set) var today = TodayStats(answeredCount: 0, correctCount: 0, dailyGoal: 50, currentStreakDays: 0)
    private(set) var history30: [DailyHistoryPoint] = []
    private(set) var activeHistory30: [DailyHistoryPoint] = []
    private(set) var categoryStats: [CategoryAccuracyStat] = []
    private(set) var mostMissed: [MissedCardStat] = []
    private(set) var rankedMissedCards: [CardDTO] = []
    private(set) var questionsByID: [String: String] = [:]

    @ObservationIgnored private let calculator = StatsCalculator()
    @ObservationIgnored private let queueBuilder = StudyQueueBuilder()
    @ObservationIgnored private var cachedCardDTOs: [CardDTO] = []
    @ObservationIgnored private var cachedReviewDTOs: [ReviewLogDTO] = []

    func refresh(
        cards: [CardModel],
        reviews: [ReviewLogModel],
        dailyGoal: Int
    ) {
        let now = Date.now
        let cardDTOs = cards.map { $0.toDTO() }
        let cardsByID = Dictionary(uniqueKeysWithValues: cardDTOs.map { ($0.id, $0) })
        let reviewDTOs = reviews.map { $0.toDTO() }

        cachedCardDTOs = cardDTOs
        cachedReviewDTOs = reviewDTOs
        questionsByID = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0.question) })

        today = calculator.todayStats(reviews: reviewDTOs, dailyGoal: dailyGoal, now: now)
        let historyPoints = calculator.history(reviews: reviewDTOs, days: 30, now: now)
        history30 = historyPoints
        activeHistory30 = historyPoints.filter { $0.answeredCount > 0 }
        categoryStats = calculator.accuracyByCategory(reviews: reviewDTOs)

        let missed = calculator.mostMissedCards(reviews: reviewDTOs, limit: 25)
        mostMissed = missed
        rankedMissedCards = missed.compactMap { cardsByID[$0.cardId] }
    }

    func buildCategorySessionCards(
        categoryPath: [String],
        states: [CardStateModel],
        dailyNewLimit: Int
    ) -> [CardDTO] {
        let stateMap = Dictionary(uniqueKeysWithValues: states.map { ($0.cardId, $0.toDTO()) })
        let remainingNew = calculator.remainingNewCardsLimit(reviews: cachedReviewDTOs, dailyLimit: dailyNewLimit)
        let scope: StudyScope = categoryPath == ["Uncategorized"] ? .uncategorized : .categoryPrefix(categoryPath)
        var scopedCards = queueBuilder.buildQueue(
            cards: cachedCardDTOs,
            statesByCardID: stateMap,
            scope: scope,
            remainingNewLimit: remainingNew
        )
        if scopedCards.isEmpty {
            scopedCards = cachedCardDTOs.filter { scope.matches(card: $0) }
        }
        return scopedCards
    }
}
