import XCTest
@testable import FlashkrisCore

final class StatsCalculatorTests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func makeLog(
        id: String,
        cardId: String,
        category: [String],
        date: Date,
        correct: Bool
    ) -> ReviewLogDTO {
        ReviewLogDTO(
            id: id,
            cardId: cardId,
            deckId: "deck-1",
            categoryPath: category,
            reviewedAt: ISO8601.format(date),
            selectedLetter: correct ? "A" : "B",
            isCorrect: correct,
            wasSkipped: false,
            fsrsRating: correct ? 3 : 1,
            responseTimeMs: 2500
        )
    }

    func testAccuracyByCategorySortsWorstFirstAndMostMissedRanksByMisses() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let logs = [
            makeLog(id: "1", cardId: "c1", category: ["Cardiology"], date: now, correct: true),
            makeLog(id: "2", cardId: "c1", category: ["Cardiology"], date: now, correct: true),
            makeLog(id: "3", cardId: "c2", category: ["Renal"], date: now, correct: false),
            makeLog(id: "4", cardId: "c2", category: ["Renal"], date: now, correct: false),
            makeLog(id: "5", cardId: "c3", category: ["Renal"], date: now, correct: true),
        ]

        let calc = StatsCalculator(calendar: calendar)
        let byCategory = calc.accuracyByCategory(reviews: logs)
        XCTAssertEqual(byCategory.first?.categoryPath, ["Renal"])
        XCTAssertEqual(byCategory.last?.categoryPath, ["Cardiology"])

        let missed = calc.mostMissedCards(reviews: logs)
        XCTAssertEqual(missed.count, 1)
        XCTAssertEqual(missed.first?.cardId, "c2")
        XCTAssertEqual(missed.first?.missCount, 2)
    }

    func testDailyStreakCountsConsecutiveGoalDays() {
        let calc = StatsCalculator(calendar: calendar)
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 10))!
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: now)!

        let logs = [
            makeLog(id: "1", cardId: "c1", category: ["Med"], date: now, correct: true),
            makeLog(id: "2", cardId: "c2", category: ["Med"], date: now, correct: true),
            makeLog(id: "3", cardId: "c1", category: ["Med"], date: yesterday, correct: true),
            makeLog(id: "4", cardId: "c2", category: ["Med"], date: yesterday, correct: false),
            makeLog(id: "5", cardId: "c1", category: ["Med"], date: twoDaysAgo, correct: true),
        ]

        let today = calc.todayStats(reviews: logs, dailyGoal: 2, now: now)
        XCTAssertEqual(today.answeredCount, 2)
        XCTAssertEqual(today.currentStreakDays, 2)
        XCTAssertTrue(today.goalReached)
    }

    func testNewCardsIntroducedTodayExcludesPreviouslyReviewedCardsAndDeduplicates() {
        let calc = StatsCalculator(calendar: calendar)
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 15))!
        let earlierToday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9))!
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!

        let logs = [
            // c1 reviewed yesterday and today -> NOT new today
            makeLog(id: "1", cardId: "c1", category: ["Med"], date: yesterday, correct: true),
            makeLog(id: "2", cardId: "c1", category: ["Med"], date: now, correct: true),
            // c2 reviewed twice today -> counts as 1 new card today
            makeLog(id: "3", cardId: "c2", category: ["Med"], date: earlierToday, correct: false),
            makeLog(id: "4", cardId: "c2", category: ["Med"], date: now, correct: true),
            // c3 first reviewed today -> counts as 1 new card today
            makeLog(id: "5", cardId: "c3", category: ["Med"], date: now, correct: true),
        ]

        XCTAssertEqual(calc.newCardsIntroducedTodayCount(reviews: logs, now: now), 2)
        XCTAssertEqual(calc.remainingNewCardsLimit(reviews: logs, dailyLimit: 5, now: now), 3)
        XCTAssertEqual(calc.remainingNewCardsLimit(reviews: logs, dailyLimit: 1, now: now), 0)
    }
}
