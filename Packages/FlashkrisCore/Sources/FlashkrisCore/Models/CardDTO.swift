import Foundation

public struct CardDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let cardType: CardType
    public let categoryPath: [String]
    public let question: String
    public let questionImage: String?
    public let questionImages: [String]
    public let choices: [ChoiceDTO]
    public let correctLetter: String?
    public let answer: String?
    public let answerImage: String?
    public let answerImages: [String]
    public let answerTable: CardTableDTO?
    public let explanation: String?
    public let tags: [String]

    enum CodingKeys: String, CodingKey {
        case id
        case cardType = "card_type"
        case categoryPath = "category_path"
        case question
        case questionImage = "question_image"
        case questionImages = "question_images"
        case choices
        case correctLetter = "correct_letter"
        case answer
        case answerImage = "answer_image"
        case answerImages = "answer_images"
        case answerTable = "answer_table"
        case explanation
        case tags
    }

    public init(
        id: String,
        cardType: CardType? = nil,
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
        self.cardType = cardType ?? (choices.isEmpty ? .open : .mcq)
        self.categoryPath = categoryPath
        self.question = question
        self.questionImage = questionImage
        self.questionImages = questionImages
        self.choices = choices
        let trimmedLetter = correctLetter?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.correctLetter = (trimmedLetter?.isEmpty == false) ? trimmedLetter?.uppercased() : nil
        self.answer = answer
        self.answerImage = answerImage
        self.answerImages = answerImages
        self.answerTable = answerTable
        self.explanation = explanation
        self.tags = tags
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.categoryPath = try container.decode([String].self, forKey: .categoryPath)
        self.question = try container.decode(String.self, forKey: .question)
        self.questionImage = try container.decodeIfPresent(String.self, forKey: .questionImage)
        self.questionImages = try container.decodeIfPresent([String].self, forKey: .questionImages) ?? []
        let decodedChoices = try container.decodeIfPresent([ChoiceDTO].self, forKey: .choices) ?? []
        self.choices = decodedChoices
        let rawLetter = try container.decodeIfPresent(String.self, forKey: .correctLetter)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.correctLetter = (rawLetter?.isEmpty == false) ? rawLetter?.uppercased() : nil
        self.answer = try container.decodeIfPresent(String.self, forKey: .answer)
        self.answerImage = try container.decodeIfPresent(String.self, forKey: .answerImage)
        self.answerImages = try container.decodeIfPresent([String].self, forKey: .answerImages) ?? []
        self.answerTable = try container.decodeIfPresent(CardTableDTO.self, forKey: .answerTable)
        self.explanation = try container.decodeIfPresent(String.self, forKey: .explanation)
        self.tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        self.cardType = try container.decodeIfPresent(CardType.self, forKey: .cardType)
            ?? (decodedChoices.isEmpty ? .open : .mcq)
    }

    public var isOpenCard: Bool {
        cardType == .open || choices.isEmpty
    }

    public var correctChoice: ChoiceDTO? {
        guard let correctLetter else { return nil }
        return choices.first { $0.letter.caseInsensitiveCompare(correctLetter) == .orderedSame }
    }

    public var resolvedShortAnswer: String {
        if let answer {
            let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return correctChoice?.text ?? ""
    }

    /// Returns all question images in display order (`question_images` if present, otherwise `question_image`).
    public var allQuestionImageData: [Data] {
        Self.decodeImageList(images: questionImages, fallbackSingle: questionImage)
    }

    /// Decodes the first question image whether it is raw base64 or a `data:image/...;base64,...` data URI.
    public var questionImageData: Data? {
        allQuestionImageData.first
    }

    /// Returns all answer/explanation images in display order (`answer_images` if present, otherwise `answer_image`).
    public var allAnswerImageData: [Data] {
        Self.decodeImageList(images: answerImages, fallbackSingle: answerImage)
    }

    /// Decodes the first answer image whether it is raw base64 or a `data:image/...;base64,...` data URI.
    public var answerImageData: Data? {
        allAnswerImageData.first
    }

    private static func decodeImageList(images: [String], fallbackSingle: String?) -> [Data] {
        let rawSources: [String]
        if !images.isEmpty {
            rawSources = images
        } else if let fallbackSingle {
            rawSources = [fallbackSingle]
        } else {
            rawSources = []
        }
        return rawSources.compactMap(decodeBase64Image)
    }

    private static func decodeBase64Image(_ raw: String) -> Data? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let base64Part: String
        if let commaIndex = trimmed.firstIndex(of: ","),
           trimmed[..<commaIndex].lowercased().contains("base64") {
            base64Part = String(trimmed[trimmed.index(after: commaIndex)...])
        } else {
            base64Part = trimmed
        }
        return Data(base64Encoded: base64Part, options: .ignoreUnknownCharacters)
    }
}
