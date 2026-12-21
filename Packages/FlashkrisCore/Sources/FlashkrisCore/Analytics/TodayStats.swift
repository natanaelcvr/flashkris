import Foundation

public struct TodayStats: Sendable, Equatable {
    public let answeredCount: Int
    public let correctCount: Int
    public let dailyGoal: Int
    public let currentStreakDays: Int

    public var accuracyFraction: Double {
        guard answeredCount > 0 else { return 0 }
        return Double(correctCount) / Double(answeredCount)
    }

    public var accuracyPercent: Double {
        accuracyFraction * 100.0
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
