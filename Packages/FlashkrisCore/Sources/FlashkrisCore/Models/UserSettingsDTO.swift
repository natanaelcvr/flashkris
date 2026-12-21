import Foundation

public struct UserSettingsDTO: Codable, Sendable, Equatable {
    public let dailyGoalCards: Int
    public let dailyNewCardsLimit: Int
    public let speechRate: Double
    public let voiceIdentifier: String?
    public let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case dailyGoalCards = "daily_goal_cards"
        case dailyNewCardsLimit = "daily_new_cards_limit"
        case speechRate = "speech_rate"
        case voiceIdentifier = "voice_identifier"
        case updatedAt = "updated_at"
    }

    public init(
        dailyGoalCards: Int = 50,
        dailyNewCardsLimit: Int = 60,
        speechRate: Double = 0.5,
        voiceIdentifier: String? = nil,
        updatedAt: String
    ) {
        self.dailyGoalCards = dailyGoalCards
        self.dailyNewCardsLimit = dailyNewCardsLimit
        self.speechRate = speechRate
        self.voiceIdentifier = voiceIdentifier
        self.updatedAt = updatedAt
    }
}
