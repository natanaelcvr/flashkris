import Foundation

public struct TodayStats: Sendable, Equatable {
    public let answeredCount: Int
    public let correctCount: Int
    public let dailyGoal: Int
    public let currentStreakDays: Int

    public var accuracyPercent: Double {
        guard answeredCount > 0 else { return 0 }
        return (Double(correctCount) / Double(answeredCount)) * 100.0
    }

    public var goalReached: Bool {
        answeredCount >= dailyGoal
    }

    public init(answeredCount: Int, correctCount: Int, dailyGoal: Int, currentStreakDays: Int) {
        self.answeredCount = answeredCount
        self.correctCount = correctCount
        self.dailyGoal = dailyGoal
        self.currentStreakDays = currentStreakDays
    }
}

public struct DailyHistoryPoint: Sendable, Equatable, Identifiable {
    public var id: Date { day }
    public let day: Date
    public let answeredCount: Int
    public let correctCount: Int

    public var accuracyPercent: Double {
        guard answeredCount > 0 else { return 0 }
        return (Double(correctCount) / Double(answeredCount)) * 100.0
    }

    public init(day: Date, answeredCount: Int, correctCount: Int) {
        self.day = day
        self.answeredCount = answeredCount
        self.correctCount = correctCount
    }
}

public struct CategoryAccuracyStat: Sendable, Equatable, Identifiable {
    public var id: String { categoryLabel }
    public let categoryPath: [String]
    public let categoryLabel: String
    public let answeredCount: Int
    public let correctCount: Int

    public var accuracyPercent: Double {
        guard answeredCount > 0 else { return 0 }
        return (Double(correctCount) / Double(answeredCount)) * 100.0
    }

    public init(categoryPath: [String], answeredCount: Int, correctCount: Int) {
        self.categoryPath = categoryPath
        self.categoryLabel = categoryPath.joined(separator: " › ")
        self.answeredCount = answeredCount
        self.correctCount = correctCount
    }
}

public struct MissedCardStat: Sendable, Equatable, Identifiable {
    public var id: String { cardId }
    public let cardId: String
    public let missCount: Int
    public let totalAttempts: Int
    public let lastReviewedAt: Date?

    public var accuracyPercent: Double {
        guard totalAttempts > 0 else { return 0 }
        return (Double(totalAttempts - missCount) / Double(totalAttempts)) * 100.0
    }

    public init(cardId: String, missCount: Int, totalAttempts: Int, lastReviewedAt: Date?) {
        self.cardId = cardId
        self.missCount = missCount
        self.totalAttempts = totalAttempts
        self.lastReviewedAt = lastReviewedAt
    }
}

public struct StatsCalculator: Sendable {
    private let calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public func todayStats(
        reviews: [ReviewLogDTO],
        dailyGoal: Int,
        now: Date = Date()
    ) -> TodayStats {
        let todayStart = calendar.startOfDay(for: now)
        let parsed: [(Date, ReviewLogDTO)] = reviews.compactMap { log in
            guard let date = ISO8601.parse(log.reviewedAt) else { return nil }
            return (date, log)
        }

        let todayLogs = parsed.filter { calendar.startOfDay(for: $0.0) == todayStart }
        let answered = todayLogs.count
        let correct = todayLogs.filter { $0.1.isCorrect }.count

        let countsByDay = Dictionary(grouping: parsed) { calendar.startOfDay(for: $0.0) }
            .mapValues(\.count)

        let streak = computeStreak(countsByDay: countsByDay, dailyGoal: dailyGoal, todayStart: todayStart)
        return TodayStats(
            answeredCount: answered,
            correctCount: correct,
            dailyGoal: dailyGoal,
            currentStreakDays: streak
        )
    }

    public func history(
        reviews: [ReviewLogDTO],
        days: Int = 30,
        now: Date = Date()
    ) -> [DailyHistoryPoint] {
        let clampedDays = max(1, days)
        let todayStart = calendar.startOfDay(for: now)

        var grouped: [Date: (answered: Int, correct: Int)] = [:]
        for log in reviews {
            guard let date = ISO8601.parse(log.reviewedAt) else { continue }
            let day = calendar.startOfDay(for: date)
            let current = grouped[day] ?? (0, 0)
            grouped[day] = (current.answered + 1, current.correct + (log.isCorrect ? 1 : 0))
        }

        return (0..<clampedDays).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: todayStart) else {
                return nil
            }
            let counts = grouped[day] ?? (0, 0)
            return DailyHistoryPoint(day: day, answeredCount: counts.answered, correctCount: counts.correct)
        }
    }

    /// Returns category accuracy sorted worst-first (lowest accuracy first, ties broken by higher attempt count).
    public func accuracyByCategory(reviews: [ReviewLogDTO]) -> [CategoryAccuracyStat] {
        var bucket: [[String]: (answered: Int, correct: Int)] = [:]
        for log in reviews {
            let key = log.categoryPath.isEmpty ? ["Uncategorized"] : log.categoryPath
            let current = bucket[key] ?? (0, 0)
            bucket[key] = (current.answered + 1, current.correct + (log.isCorrect ? 1 : 0))
        }

        return bucket
            .map { CategoryAccuracyStat(categoryPath: $0.key, answeredCount: $0.value.answered, correctCount: $0.value.correct) }
            .sorted { lhs, rhs in
                if lhs.accuracyPercent != rhs.accuracyPercent {
                    return lhs.accuracyPercent < rhs.accuracyPercent
                }
                if lhs.answeredCount != rhs.answeredCount {
                    return lhs.answeredCount > rhs.answeredCount
                }
                return lhs.categoryLabel < rhs.categoryLabel
            }
    }

    /// Returns cards with at least one miss, sorted by highest miss count first.
    public func mostMissedCards(reviews: [ReviewLogDTO], limit: Int = 50) -> [MissedCardStat] {
        var bucket: [String: (misses: Int, total: Int, lastDate: Date?)] = [:]
        for log in reviews {
            let date = ISO8601.parse(log.reviewedAt)
            let current = bucket[log.cardId] ?? (0, 0, nil)
            let latest: Date? = switch (current.lastDate, date) {
            case let (lhs?, rhs?): max(lhs, rhs)
            case let (lhs?, nil): lhs
            case let (nil, rhs?): rhs
            case (nil, nil): nil
            }
            bucket[log.cardId] = (
                current.misses + (log.isCorrect ? 0 : 1),
                current.total + 1,
                latest
            )
        }

        return bucket
            .filter { $0.value.misses > 0 }
            .map { MissedCardStat(cardId: $0.key, missCount: $0.value.misses, totalAttempts: $0.value.total, lastReviewedAt: $0.value.lastDate) }
            .sorted { lhs, rhs in
                if lhs.missCount != rhs.missCount {
                    return lhs.missCount > rhs.missCount
                }
                return lhs.accuracyPercent < rhs.accuracyPercent
            }
            .prefix(max(0, limit))
            .map { $0 }
    }

    /// Counts unique cards whose very first recorded review occurred today.
    public func newCardsIntroducedTodayCount(
        reviews: [ReviewLogDTO],
        now: Date = Date()
    ) -> Int {
        let todayStart = calendar.startOfDay(for: now)
        var earliestByCard: [String: Date] = [:]
        for log in reviews {
            guard let date = ISO8601.parse(log.reviewedAt) else { continue }
            if let existing = earliestByCard[log.cardId] {
                if date < existing {
                    earliestByCard[log.cardId] = date
                }
            } else {
                earliestByCard[log.cardId] = date
            }
        }
        return earliestByCard.values.filter { calendar.startOfDay(for: $0) == todayStart }.count
    }

    /// Returns how many new cards can still be introduced today without exceeding `dailyLimit`.
    public func remainingNewCardsLimit(
        reviews: [ReviewLogDTO],
        dailyLimit: Int,
        now: Date = Date()
    ) -> Int {
        let introduced = newCardsIntroducedTodayCount(reviews: reviews, now: now)
        return max(0, dailyLimit - introduced)
    }

    private func computeStreak(countsByDay: [Date: Int], dailyGoal: Int, todayStart: Date) -> Int {
        guard dailyGoal > 0 else { return 0 }
        var streak = 0
        var cursor = todayStart

        // If today hasn't met the goal yet, check if yesterday keeps an active streak alive.
        if (countsByDay[todayStart] ?? 0) < dailyGoal {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: todayStart) else {
                return 0
            }
            cursor = yesterday
        }

        while (countsByDay[cursor] ?? 0) >= dailyGoal {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else {
                break
            }
            cursor = previous
        }

        return streak
    }
}
