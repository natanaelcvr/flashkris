import Foundation

public struct CategoryAccuracyStat: Sendable, Equatable, Identifiable {
    public var id: String { categoryLabel }
    public let categoryPath: [String]
    public let categoryLabel: String
    public let answeredCount: Int
    public let correctCount: Int

    public var accuracyFraction: Double {
        guard answeredCount > 0 else { return 0 }
        return Double(correctCount) / Double(answeredCount)
    }

    public var accuracyPercent: Double {
        accuracyFraction * 100.0
    }

    public init(categoryPath: [String], answeredCount: Int, correctCount: Int) {
        self.categoryPath = categoryPath
        self.categoryLabel = categoryPath.joined(separator: " › ")
        self.answeredCount = answeredCount
        self.correctCount = correctCount
    }
}
