import Foundation
import SwiftData
import FlashkrisCore

@Model
final class UserSettingsModel {
    @Attribute(.unique) var key: String
    var dailyGoalCards: Int
    var dailyNewCardsLimit: Int
    var speechRate: Double
    var voiceIdentifier: String?
    var serverURL: String
    var lastSyncCursor: String?
    var updatedAt: String
    var synced: Bool = true

    init(
        key: String = "default",
        dailyGoalCards: Int = 50,
        dailyNewCardsLimit: Int = 20,
        speechRate: Double = 0.5,
        voiceIdentifier: String? = nil,
        serverURL: String = "",
        lastSyncCursor: String? = nil,
        updatedAt: String = "1970-01-01T00:00:00Z",
        synced: Bool = true
    ) {
        self.key = key
        self.dailyGoalCards = dailyGoalCards
        self.dailyNewCardsLimit = dailyNewCardsLimit
        self.speechRate = speechRate
        self.voiceIdentifier = voiceIdentifier
        self.serverURL = serverURL
        self.lastSyncCursor = lastSyncCursor
        self.updatedAt = updatedAt
        self.synced = synced
    }

    func markDirty(now: Date = .now) {
        updatedAt = ISO8601.format(now)
        synced = false
    }

    func apply(dto: UserSettingsDTO, synced: Bool) {
        dailyGoalCards = dto.dailyGoalCards
        dailyNewCardsLimit = dto.dailyNewCardsLimit
        speechRate = dto.speechRate
        voiceIdentifier = dto.voiceIdentifier
        updatedAt = dto.updatedAt
        self.synced = synced
    }

    func toDTO() -> UserSettingsDTO {
        UserSettingsDTO(
            dailyGoalCards: dailyGoalCards,
            dailyNewCardsLimit: dailyNewCardsLimit,
            speechRate: speechRate,
            voiceIdentifier: voiceIdentifier,
            updatedAt: updatedAt
        )
    }
}
