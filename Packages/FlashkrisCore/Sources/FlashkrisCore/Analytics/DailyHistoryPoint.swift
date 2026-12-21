import Foundation

public struct DailyHistoryPoint: Sendable, Equatable, Identifiable {
    public var id: Date { day }
    public let day: Date
    public let answeredCount: Int
    public let correctCount: Int

    public var accuracyFraction: Double {
        guard answeredCount > 0 else { return 0 }
        return Double(correctCount) / Double(answeredCount)
    }

    public var accuracyPercent: Double {
        accuracyFraction * 100.0
    }

    public init(day: Date, answeredCount: Int, correctCount: Int) {
        self.day = day
        self.answeredCount = answeredCount
        self.correctCount = correctCount
    }
}
