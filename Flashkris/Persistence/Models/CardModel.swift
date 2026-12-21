import Foundation
import SwiftData
import FlashkrisCore

@Model
final class CardModel {
    @Attribute(.unique) var id: String
    var deckId: String
    var cardTypeRaw: String?
    var categoryPathJSON: Data
    var question: String
    var questionImage: String?
    var questionImagesJSON: Data?
    var choicesJSON: Data
    var correctLetter: String
    var answer: String?
    var answerImage: String?
    var answerImagesJSON: Data?
    var answerTableJSON: Data?
    var explanation: String?
    var tagsJSON: Data

    init(
        id: String,
        deckId: String,
        cardType: CardType = .mcq,
        categoryPath: [String],
        question: String,
        questionImage: String? = nil,
        questionImages: [String] = [],
        choices: [ChoiceDTO] = [],
        correctLetter: String? = nil,
        answer: String? = nil,
        answerImage: String? = nil,
        answerImages: [String] = [],
        answerTable: CardTableDTO? = nil,
        explanation: String? = nil,
        tags: [String] = []
    ) {
        self.id = id
        self.deckId = deckId
        self.cardTypeRaw = cardType.rawValue
        self.categoryPathJSON = (try? JSONEncoder().encode(categoryPath)) ?? Data("[]".utf8)
        self.question = question
        self.questionImage = questionImage
        self.questionImagesJSON = questionImages.isEmpty ? nil : (try? JSONEncoder().encode(questionImages))
        self.choicesJSON = (try? JSONEncoder().encode(choices)) ?? Data("[]".utf8)
        self.correctLetter = correctLetter?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
        self.answer = answer
        self.answerImage = answerImage
        self.answerImagesJSON = answerImages.isEmpty ? nil : (try? JSONEncoder().encode(answerImages))
        self.answerTableJSON = answerTable.flatMap { try? JSONEncoder().encode($0) }
        self.explanation = explanation
        self.tagsJSON = (try? JSONEncoder().encode(tags)) ?? Data("[]".utf8)
    }

    var categoryPath: [String] {
        (try? JSONDecoder().decode([String].self, from: categoryPathJSON)) ?? []
    }

    var questionImages: [String] {
        guard let questionImagesJSON else { return [] }
        return (try? JSONDecoder().decode([String].self, from: questionImagesJSON)) ?? []
    }

    var answerImages: [String] {
        guard let answerImagesJSON else { return [] }
        return (try? JSONDecoder().decode([String].self, from: answerImagesJSON)) ?? []
    }

    var answerTable: CardTableDTO? {
        guard let answerTableJSON else { return nil }
        return try? JSONDecoder().decode(CardTableDTO.self, from: answerTableJSON)
    }

    var choices: [ChoiceDTO] {
        (try? JSONDecoder().decode([ChoiceDTO].self, from: choicesJSON)) ?? []
    }

    var tags: [String] {
        (try? JSONDecoder().decode([String].self, from: tagsJSON)) ?? []
    }

    func toDTO() -> CardDTO {
        let decodedChoices = choices
        let resolvedType = cardTypeRaw.flatMap(CardType.init(rawValue:)) ?? (decodedChoices.isEmpty ? .open : .mcq)
        let normalizedLetter = correctLetter.trimmingCharacters(in: .whitespacesAndNewlines)
        return CardDTO(
            id: id,
            cardType: resolvedType,
            categoryPath: categoryPath,
            question: question,
            questionImage: questionImage,
            questionImages: questionImages,
            choices: decodedChoices,
            correctLetter: normalizedLetter.isEmpty ? nil : normalizedLetter,
            answer: answer,
            answerImage: answerImage,
            answerImages: answerImages,
            answerTable: answerTable,
            explanation: explanation,
            tags: tags
        )
    }
}
