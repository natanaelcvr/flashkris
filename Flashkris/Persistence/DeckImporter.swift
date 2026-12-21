import Foundation
import SwiftData
import FlashkrisCore

@MainActor
enum DeckImporter {
    static func upsertDeck(_ payload: DeckPayload, into context: ModelContext) throws {
        let deckId = payload.id
        let existingDeckDesc = FetchDescriptor<DeckModel>(predicate: #Predicate { $0.id == deckId })
        let updatedAt = payload.updatedAt ?? ISO8601.format(Date())

        if let existing = try context.fetch(existingDeckDesc).first {
            existing.name = payload.name
            existing.descriptionText = payload.description
            existing.language = payload.language
            existing.version = payload.version
            existing.updatedAt = updatedAt
        } else {
            context.insert(DeckModel(
                id: payload.id,
                name: payload.name,
                descriptionText: payload.description,
                language: payload.language,
                version: payload.version,
                updatedAt: updatedAt
            ))
        }

        // Replace deck cards while keeping CardStateModel & ReviewLogModel intact by cardId
        let existingCardsDesc = FetchDescriptor<CardModel>(predicate: #Predicate { $0.deckId == deckId })
        for oldCard in try context.fetch(existingCardsDesc) {
            context.delete(oldCard)
        }

        for card in payload.cards {
            context.insert(CardModel(
                id: card.id,
                deckId: payload.id,
                cardType: card.cardType,
                categoryPath: card.categoryPath,
                question: card.question,
                questionImage: card.questionImage,
                questionImages: card.questionImages,
                choices: card.choices,
                correctLetter: card.correctLetter,
                answer: card.answer,
                answerImage: card.answerImage,
                answerImages: card.answerImages,
                answerTable: card.answerTable,
                explanation: card.explanation,
                tags: card.tags
            ))
        }

        try context.save()
    }

    static func ensureSettings(in context: ModelContext) -> UserSettingsModel {
        let desc = FetchDescriptor<UserSettingsModel>(predicate: #Predicate { $0.key == "default" })
        if let existing = (try? context.fetch(desc))?.first {
            return existing
        }
        let created = UserSettingsModel()
        context.insert(created)
        try? context.save()
        return created
    }
}
