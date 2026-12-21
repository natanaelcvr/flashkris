import Foundation

public enum ChoiceLetter: String, Codable, CaseIterable, Sendable, Hashable {
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"
    case e = "E"
    case f = "F"

    public init?(parsing raw: String) {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        self.init(rawValue: normalized)
    }
}

public enum CardType: String, Codable, Sendable, Equatable, Hashable {
    case mcq
    case open
}

public struct ChoiceDTO: Codable, Sendable, Equatable, Hashable {
    public let letter: String
    public let text: String

    public init(letter: String, text: String) {
        self.letter = letter.uppercased()
        self.text = text
    }

    public var choiceLetter: ChoiceLetter? {
        ChoiceLetter(parsing: letter)
    }
}

public struct CardTableDTO: Codable, Sendable, Equatable, Hashable {
    public let headers: [String]
    public let rows: [[String]]

    public init(headers: [String], rows: [[String]]) {
        self.headers = headers
        self.rows = rows
    }
}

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

public struct DeckPayload: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let description: String
    public let language: String
    public let version: Int
    public let updatedAt: String?
    public let cards: [CardDTO]

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case language
        case version
        case updatedAt = "updated_at"
        case cards
    }

    public init(
        id: String,
        name: String,
        description: String = "",
        language: String = "en-US",
        version: Int = 1,
        updatedAt: String? = nil,
        cards: [CardDTO]
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.language = language
        self.version = version
        self.updatedAt = updatedAt
        self.cards = cards
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
        self.language = try container.decodeIfPresent(String.self, forKey: .language) ?? "en-US"
        self.version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        self.updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
        self.cards = try container.decode([CardDTO].self, forKey: .cards)
    }
}

public struct DeckSummaryDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let description: String
    public let language: String
    public let version: Int
    public let cardCount: Int
    public let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case language
        case version
        case cardCount = "card_count"
        case updatedAt = "updated_at"
    }
}

public struct CategoryGroupDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let categoryPrefixes: [[String]]
    public let updatedAt: String
    public let deleted: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case categoryPrefixes = "category_prefixes"
        case updatedAt = "updated_at"
        case deleted
    }

    public init(
        id: String,
        name: String,
        categoryPrefixes: [[String]],
        updatedAt: String,
        deleted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.categoryPrefixes = categoryPrefixes
        self.updatedAt = updatedAt
        self.deleted = deleted
    }
}

public struct ReviewLogDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let cardId: String
    public let deckId: String
    public let categoryPath: [String]
    public let reviewedAt: String
    public let selectedLetter: String?
    public let isCorrect: Bool
    public let wasSkipped: Bool
    public let fsrsRating: Int
    public let responseTimeMs: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case cardId = "card_id"
        case deckId = "deck_id"
        case categoryPath = "category_path"
        case reviewedAt = "reviewed_at"
        case selectedLetter = "selected_letter"
        case isCorrect = "is_correct"
        case wasSkipped = "was_skipped"
        case fsrsRating = "fsrs_rating"
        case responseTimeMs = "response_time_ms"
    }

    public init(
        id: String,
        cardId: String,
        deckId: String,
        categoryPath: [String],
        reviewedAt: String,
        selectedLetter: String?,
        isCorrect: Bool,
        wasSkipped: Bool,
        fsrsRating: Int,
        responseTimeMs: Int?
    ) {
        self.id = id
        self.cardId = cardId
        self.deckId = deckId
        self.categoryPath = categoryPath
        self.reviewedAt = reviewedAt
        self.selectedLetter = selectedLetter
        self.isCorrect = isCorrect
        self.wasSkipped = wasSkipped
        self.fsrsRating = fsrsRating
        self.responseTimeMs = responseTimeMs
    }
}

public struct CardStateDTO: Codable, Sendable, Equatable {
    public let cardId: String
    public let due: String
    public let stability: Double
    public let difficulty: Double
    public let elapsedDays: Double
    public let scheduledDays: Double
    public let learningSteps: Int
    public let reps: Int
    public let lapses: Int
    public let state: Int
    public let lastReview: String?
    public let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case cardId = "card_id"
        case due
        case stability
        case difficulty
        case elapsedDays = "elapsed_days"
        case scheduledDays = "scheduled_days"
        case learningSteps = "learning_steps"
        case reps
        case lapses
        case state
        case lastReview = "last_review"
        case updatedAt = "updated_at"
    }

    public init(
        cardId: String,
        due: String,
        stability: Double,
        difficulty: Double,
        elapsedDays: Double,
        scheduledDays: Double,
        learningSteps: Int,
        reps: Int,
        lapses: Int,
        state: Int,
        lastReview: String?,
        updatedAt: String
    ) {
        self.cardId = cardId
        self.due = due
        self.stability = stability
        self.difficulty = difficulty
        self.elapsedDays = elapsedDays
        self.scheduledDays = scheduledDays
        self.learningSteps = learningSteps
        self.reps = reps
        self.lapses = lapses
        self.state = state
        self.lastReview = lastReview
        self.updatedAt = updatedAt
    }
}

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
        dailyNewCardsLimit: Int = 20,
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

public struct APIEnvelope<T: Codable & Sendable>: Codable, Sendable {
    public let success: Bool
    public let data: T?
    public let error: String?
}

public struct SyncReviewsRequestDTO: Codable, Sendable {
    public let reviews: [ReviewLogDTO]
    public let cardStates: [CardStateDTO]

    enum CodingKeys: String, CodingKey {
        case reviews
        case cardStates = "card_states"
    }

    public init(reviews: [ReviewLogDTO], cardStates: [CardStateDTO]) {
        self.reviews = reviews
        self.cardStates = cardStates
    }
}

public struct SyncReviewsResponseDTO: Codable, Sendable {
    public let reviewsInserted: Int
    public let reviewsDuplicate: Int
    public let cardStatesUpserted: Int
    public let serverTime: String

    enum CodingKeys: String, CodingKey {
        case reviewsInserted = "reviews_inserted"
        case reviewsDuplicate = "reviews_duplicate"
        case cardStatesUpserted = "card_states_upserted"
        case serverTime = "server_time"
    }
}

public struct SyncStateResponseDTO: Codable, Sendable {
    public let serverTime: String
    public let reviews: [ReviewLogDTO]
    public let cardStates: [CardStateDTO]
    public let groups: [CategoryGroupDTO]
    public let settings: UserSettingsDTO?

    enum CodingKeys: String, CodingKey {
        case serverTime = "server_time"
        case reviews
        case cardStates = "card_states"
        case groups
        case settings
    }
}
