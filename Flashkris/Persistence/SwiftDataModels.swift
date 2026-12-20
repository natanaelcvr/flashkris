import Foundation
import SwiftData
import FlashkrisCore

@Model
final class DeckModel {
    @Attribute(.unique) var id: String
    var name: String
    var descriptionText: String
    var language: String
    var version: Int
    var updatedAt: String

    init(id: String, name: String, descriptionText: String, language: String, version: Int, updatedAt: String) {
        self.id = id
        self.name = name
        self.descriptionText = descriptionText
        self.language = language
        self.version = version
        self.updatedAt = updatedAt
    }
}

@Model
final class CardModel {
    @Attribute(.unique) var id: String
    var deckId: String
    var categoryPathJSON: Data
    var question: String
    var choicesJSON: Data
    var correctLetter: String
    var explanation: String?
    var tagsJSON: Data

    init(
        id: String,
        deckId: String,
        categoryPath: [String],
        question: String,
        choices: [ChoiceDTO],
        correctLetter: String,
        explanation: String?,
        tags: [String]
    ) {
        self.id = id
        self.deckId = deckId
        self.categoryPathJSON = (try? JSONEncoder().encode(categoryPath)) ?? Data("[]".utf8)
        self.question = question
        self.choicesJSON = (try? JSONEncoder().encode(choices)) ?? Data("[]".utf8)
        self.correctLetter = correctLetter.uppercased()
        self.explanation = explanation
        self.tagsJSON = (try? JSONEncoder().encode(tags)) ?? Data("[]".utf8)
    }

    var categoryPath: [String] {
        (try? JSONDecoder().decode([String].self, from: categoryPathJSON)) ?? []
    }

    var choices: [ChoiceDTO] {
        (try? JSONDecoder().decode([ChoiceDTO].self, from: choicesJSON)) ?? []
    }

    var tags: [String] {
        (try? JSONDecoder().decode([String].self, from: tagsJSON)) ?? []
    }

    func toDTO() -> CardDTO {
        CardDTO(
            id: id,
            categoryPath: categoryPath,
            question: question,
            choices: choices,
            correctLetter: correctLetter,
            explanation: explanation,
            tags: tags
        )
    }
}

@Model
final class CardStateModel {
    @Attribute(.unique) var cardId: String
    var due: String
    var stability: Double
    var difficulty: Double
    var elapsedDays: Double
    var scheduledDays: Double
    var learningSteps: Int
    var reps: Int
    var lapses: Int
    var state: Int
    var lastReview: String?
    var updatedAt: String
    var synced: Bool

    init(from dto: CardStateDTO, synced: Bool = false) {
        self.cardId = dto.cardId
        self.due = dto.due
        self.stability = dto.stability
        self.difficulty = dto.difficulty
        self.elapsedDays = dto.elapsedDays
        self.scheduledDays = dto.scheduledDays
        self.learningSteps = dto.learningSteps
        self.reps = dto.reps
        self.lapses = dto.lapses
        self.state = dto.state
        self.lastReview = dto.lastReview
        self.updatedAt = dto.updatedAt
        self.synced = synced
    }

    func apply(dto: CardStateDTO, synced: Bool) {
        due = dto.due
        stability = dto.stability
        difficulty = dto.difficulty
        elapsedDays = dto.elapsedDays
        scheduledDays = dto.scheduledDays
        learningSteps = dto.learningSteps
        reps = dto.reps
        lapses = dto.lapses
        state = dto.state
        lastReview = dto.lastReview
        updatedAt = dto.updatedAt
        self.synced = synced
    }

    func toDTO() -> CardStateDTO {
        CardStateDTO(
            cardId: cardId,
            due: due,
            stability: stability,
            difficulty: difficulty,
            elapsedDays: elapsedDays,
            scheduledDays: scheduledDays,
            learningSteps: learningSteps,
            reps: reps,
            lapses: lapses,
            state: state,
            lastReview: lastReview,
            updatedAt: updatedAt
        )
    }
}

@Model
final class ReviewLogModel {
    @Attribute(.unique) var id: String
    var cardId: String
    var deckId: String
    var categoryPathJSON: Data
    var reviewedAt: String
    var selectedLetter: String?
    var isCorrect: Bool
    var wasSkipped: Bool
    var fsrsRating: Int
    var responseTimeMs: Int?
    var synced: Bool

    init(from dto: ReviewLogDTO, synced: Bool = false) {
        self.id = dto.id
        self.cardId = dto.cardId
        self.deckId = dto.deckId
        self.categoryPathJSON = (try? JSONEncoder().encode(dto.categoryPath)) ?? Data("[]".utf8)
        self.reviewedAt = dto.reviewedAt
        self.selectedLetter = dto.selectedLetter
        self.isCorrect = dto.isCorrect
        self.wasSkipped = dto.wasSkipped
        self.fsrsRating = dto.fsrsRating
        self.responseTimeMs = dto.responseTimeMs
        self.synced = synced
    }

    var categoryPath: [String] {
        (try? JSONDecoder().decode([String].self, from: categoryPathJSON)) ?? []
    }

    func toDTO() -> ReviewLogDTO {
        ReviewLogDTO(
            id: id,
            cardId: cardId,
            deckId: deckId,
            categoryPath: categoryPath,
            reviewedAt: reviewedAt,
            selectedLetter: selectedLetter,
            isCorrect: isCorrect,
            wasSkipped: wasSkipped,
            fsrsRating: fsrsRating,
            responseTimeMs: responseTimeMs
        )
    }
}

@Model
final class CategoryGroupModel {
    @Attribute(.unique) var id: String
    var name: String
    var categoryPrefixesJSON: Data
    var updatedAt: String
    var deleted: Bool

    init(id: String = UUID().uuidString, name: String, categoryPrefixes: [[String]], updatedAt: String = ISO8601.format(Date()), deleted: Bool = false) {
        self.id = id
        self.name = name
        self.categoryPrefixesJSON = (try? JSONEncoder().encode(categoryPrefixes)) ?? Data("[]".utf8)
        self.updatedAt = updatedAt
        self.deleted = deleted
    }

    var categoryPrefixes: [[String]] {
        (try? JSONDecoder().decode([[String]].self, from: categoryPrefixesJSON)) ?? []
    }

    func toDTO() -> CategoryGroupDTO {
        CategoryGroupDTO(
            id: id,
            name: name,
            categoryPrefixes: categoryPrefixes,
            updatedAt: updatedAt,
            deleted: deleted
        )
    }
}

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

    init(
        key: String = "default",
        dailyGoalCards: Int = 50,
        dailyNewCardsLimit: Int = 20,
        speechRate: Double = 0.5,
        voiceIdentifier: String? = nil,
        serverURL: String = "",
        lastSyncCursor: String? = nil,
        updatedAt: String = ISO8601.format(Date())
    ) {
        self.key = key
        self.dailyGoalCards = dailyGoalCards
        self.dailyNewCardsLimit = dailyNewCardsLimit
        self.speechRate = speechRate
        self.voiceIdentifier = voiceIdentifier
        self.serverURL = serverURL
        self.lastSyncCursor = lastSyncCursor
        self.updatedAt = updatedAt
    }
}
